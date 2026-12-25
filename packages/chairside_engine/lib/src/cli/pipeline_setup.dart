import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:http/http.dart' as http;

import '../ai/ai_models.dart';
import '../ai/gemini_helium.dart';
import '../ai/prompt_contract.dart';
import '../ai/spend_guard.dart';
import '../ai/workers_ai.dart';
import '../alerts/alert_desk.dart';
import '../deploy/cf_direct.dart';
import '../http/cloudflare_api.dart';
import '../http/safe_http.dart';
import '../integrity/integrity_checker.dart';
import '../logging/public_exception.dart';
import '../pipeline/credits.dart';
import '../pipeline/edition_publisher.dart';
import '../pipeline/editorial_desk.dart';
import '../pipeline/intake.dart';
import '../sources/source_reader.dart';
import '../storage/d1_client.dart';
import '../storage/pipeline_stores.dart';
import 'engine_context.dart';

/// A settings file, a variable, or a secret cannot be used.
final class SettingsException implements PublicException {
  /// Creates an exception with a [message] that names the setting.
  const SettingsException(this.message);

  /// What is wrong. It never repeats the value of a secret.
  final String message;

  @override
  String toString() => message;
}

/// Puts the pipeline together from the committed settings and from the
/// variables and secrets in the environment.
///
/// Every part is built when it is first asked for, so a command needs only
/// the secrets that it uses.
final class PipelineSetup {
  PipelineSetup._(this._context) : _client = _context.newClient();

  /// Does [work] with a new setup and closes its connections afterwards.
  static Future<int> use(
    EngineContext context,
    Future<int> Function(PipelineSetup setup) work,
  ) async {
    final setup = PipelineSetup._(context);
    try {
      return await work(setup);
    } finally {
      setup._pages?.close();
      setup._client.close();
    }
  }

  final EngineContext _context;
  final http.Client _client;

  /// The name of this run in the database.
  late final String runId = switch ((
    _optional('GITHUB_RUN_ID'),
    _optional('GITHUB_RUN_ATTEMPT'),
  )) {
    (final id?, final attempt?) => '$id-$attempt',
    _ => _context.newId(),
  };

  /// The public sources.
  late final SourceRegistry sources = _parse(
    'config/sources.json',
    SourceRegistry.parse,
  );

  /// The models with their limits.
  ///
  /// The repository's variables can lower a spending cap and never raise one.
  late final AiModels models = () {
    final committed = _parse('config/ai_models.json', AiModels.parse);
    return committed.withCaps(
      committed.caps.loweredBy(
        perDayMicroUsd: _microUsd('GEMINI_DAILY_HARD_CAP_MICRO_USD'),
        perMonthMicroUsd: _microUsd('GEMINI_MONTHLY_HARD_CAP_MICRO_USD'),
        warnMonthMicroUsd: _microUsd('GEMINI_MONTHLY_WARN_MICRO_USD'),
      ),
    );
  }();

  late final CloudflareApi _cloudflare = CloudflareApi(
    accountId: _context.require('CLOUDFLARE_ACCOUNT_ID'),
    apiToken: _context.require('CLOUDFLARE_API_TOKEN'),
    client: _client,
    wait: _context.wait,
  );

  late final D1Client _database = D1Client(
    _cloudflare,
    databaseId: _context.require('CLOUDFLARE_D1_DATABASE_ID'),
  );

  /// What the private database remembers.
  late final PipelineStores stores = PipelineStores(_database, sources);

  /// Creates the tables that the database does not have yet.
  ///
  /// Every statement in `migrations/` can be repeated, so this runs at the
  /// start of each command that writes.
  Future<void> prepareDatabase() async {
    final files = [
      for (final file in _context.folder('migrations').listSync())
        if (file is File && file.path.endsWith('.sql')) file,
    ]..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      await applySchema(_database, file.readAsStringSync());
    }
  }

  /// Opens issues, or only writes to the log when there is no token.
  late final AlertDesk alerts = AlertDesk(
    client: _client,
    log: _context.out,
    token: _optional('GITHUB_TOKEN'),
    repository: _optional('GITHUB_REPOSITORY'),
    wait: _context.wait,
  );

  PageFetcher? _pages;

  PageFetcher get _pageFetcher => _pages ??= _context.newPages();

  /// Asks the registries about notices.
  late final IntegrityChecker integrity = IntegrityChecker(_pageFetcher);

  /// Reads the public sources.
  late final Intake intake = Intake(
    registry: sources,
    library: SourceReader(_pageFetcher),
    studies: stores.studies,
    runs: stores.runs,
    now: _context.now,
  );

  /// Asks Gemini, within the caps.
  late final GeminiHelium gemini = GeminiHelium(
    apiKey: _context.require('GEMINI_API_KEY'),
    client: _client,
    guard: SpendBudgetGuard(
      ledger: stores.ledger,
      caps: models.caps,
      runId: runId,
      now: _context.now,
    ),
    wait: _context.wait,
    elapsed: _context.elapsed,
  );

  /// Asks the auditors, within the free quota.
  late final WorkersAi auditors = WorkersAi(
    api: _cloudflare,
    guard: NeuronBudgetGuard(
      ledger: stores.ledger,
      caps: models.neurons,
      runId: runId,
      now: _context.now,
    ),
  );

  /// Writes and checks stories.
  late final EditorialDesk desk = EditorialDesk(
    models: models,
    prompts: PromptContracts.load(_context.folder('prompts').path),
    gemini: gemini,
    auditors: auditors,
    creditOf: (source) => creditFor(
      source,
      sources: sources,
      readOn: CalendarDate.fromInstant(_context.now()),
    ),
    newId: _context.newId,
    now: _context.now,
  );

  /// The public keys that released apps accept.
  late final EditionKeyring keyring = _parse(
    'config/edition_keys.json',
    EditionKeyring.parse,
  );

  /// Whether there is a signing key in the environment.
  bool get hasSigningKey => _optional(_signingKey) != null;

  static const _signingKey = 'EDITION_SIGNING_KEY';

  /// The key that signs editions.
  Future<Ed25519Signer> signer() async {
    final pem = _context.require(_signingKey);
    try {
      return await Ed25519Signer.fromPkcs8Pem(pem);
    } on FormatException catch (error) {
      throw SettingsException('$_signingKey: ${error.message}');
    }
  }

  /// Signs and publishes editions.
  Future<EditionPublisher> publisher() async => EditionPublisher(
    signer: await signer(),
    trustedKeys: keyring.trustedKeys,
    headers: _context.file('edge/edition_headers').readAsStringSync(),
    upload: DirectUpload(
      accountId: _context.require('CLOUDFLARE_ACCOUNT_ID'),
      apiToken: _context.require('CLOUDFLARE_API_TOKEN'),
      client: _client,
      wait: _context.wait,
    ),
    client: _client,
    stories: stores.stories,
    now: _context.now,
    wait: _context.wait,
  );

  T _parse<T>(String path, T Function(String text) read) {
    try {
      return read(_context.file(path).readAsStringSync());
    } on EditionFormatException catch (error) {
      throw SettingsException('$path is broken: $error');
    } on FormatException {
      throw SettingsException('$path is not JSON.');
    }
  }

  String? _optional(String name) {
    final value = _context.environment[name]?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  int? _microUsd(String name) {
    final text = _optional(name);
    if (text == null) return null;
    if (!_wholeNumber.hasMatch(text)) {
      throw SettingsException('$name must be a whole number of micro USD.');
    }
    return int.parse(text);
  }

  static final _wholeNumber = RegExp(r'^\d{1,12}$');
}
