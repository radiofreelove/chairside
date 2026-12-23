import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';

import 'fake_d1.dart';
import 'fake_github.dart';
import 'fake_services.dart';
import 'fake_web.dart';
import 'repository.dart';
import 'run_engine.dart';
import 'sample_stories.dart';

/// The engine's command line in a copy of the repository, with an invented
/// world around it.
///
/// Everything else is real: the committed sources, prompts, models, header
/// rules, and database schema.
final class ControlRoom {
  ControlRoom._(this._signer) {
    root
        .file('config/edition_keys.json')
        .writeAsStringSync(
          jsonEncode({
            'format': 'chairside.edition-keys',
            'version': 1,
            'active_key_id': keyId,
            'next_key_id': '2027-02',
            'placeholder_key_ids': ['2027-02'],
            'keys': {
              keyId: base64.encode(_signer.publicKey),
              '2027-02': base64.encode(Uint8List(32)..[0] = 9),
            },
          }),
        );
  }

  /// Makes the copy.
  static Future<ControlRoom> open() async =>
      ControlRoom._(await Ed25519Signer.fromSeed(_seed));

  /// The id of the key that signs in this room.
  static const keyId = '2027-01';

  static final _seed = Uint8List.fromList(
    List.generate(32, (index) => 200 - index),
  );

  /// The signing key as the secret holds it. It is put together here, so that
  /// no private key stands in the repository.
  static String signingKeyPem(Uint8List seed) {
    const frame = [
      ...[0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06],
      ...[0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20],
    ];
    const name = 'PRIVATE KEY';
    return '-----BEGIN $name-----\n${base64.encode([...frame, ...seed])}\n'
        '-----END $name-----\n';
  }

  final Ed25519Signer _signer;

  /// The copy of the repository.
  final Directory root = copyOfRepository([
    'config',
    'prompts',
    'edge/edition_headers',
    'migrations',
  ]);

  /// The services that take a key.
  final FakeServices services = FakeServices(schema: false);

  /// The public sites.
  final FakeWeb web = FakeWeb();

  /// The time on the wall.
  DateTime now = DateTime.utc(2027, 1, 15, 8, 20);

  /// The variables and secrets of the workflow.
  late final Map<String, String> environment = {
    'AUTOPUBLISH_ENABLED': 'true',
    'CLOUDFLARE_ACCOUNT_ID': testAccount,
    'CLOUDFLARE_API_TOKEN': testToken,
    'CLOUDFLARE_D1_DATABASE_ID': testDatabase,
    'EDITION_SIGNING_KEY': signingKeyPem(_seed),
    'GEMINI_API_KEY': testGeminiKey,
    'GITHUB_REPOSITORY': testRepository,
    'GITHUB_RUN_ATTEMPT': '1',
    'GITHUB_TOKEN': testGitHubToken,
  };

  /// Everything that was printed, in every run.
  final StringBuffer printed = StringBuffer();

  int _runs = 0;
  int _ids = 0;

  /// The private database.
  FakeD1 get database => services.database;

  /// Runs one command line.
  Future<EngineResult> run(List<String> arguments) async {
    environment['GITHUB_RUN_ID'] = '${1000 + ++_runs}';
    final result = await runInProcess(
      arguments,
      root: root,
      environment: environment,
      answer: services.answer,
      pages: web.pages,
      now: () => now,
      newId: () => storyId(++_ids),
    );
    printed
      ..write(result.out)
      ..write(result.err);
    return result;
  }

  /// Notes a Gemini call from before this test, for its cost.
  void spend(int microUsd, {String day = '2027-01-15'}) => database.execute(
    'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, stage, '
    'model_id, thinking_level, store_flag, input_tokens, output_tokens, '
    'thought_tokens, billable_output_tokens, cost_micro_usd, status, '
    "created_at) VALUES (?, ?, 'earlier', 'google_gemini', 'draft', 'x', "
    "'low', 0, 1, 1, 0, 1, ?, 'completed', ?)",
    [day.substring(0, 7), day, microUsd, '${day}T08:00:00Z'],
  );

  /// The last run on record.
  Map<String, Object?> lastRun() => database
      .rows('SELECT * FROM pipeline_runs ORDER BY rowid DESC LIMIT 1')
      .single;

  /// The titles of all alerts.
  List<Object?> alerts() => [
    for (final issue in services.gitHub.issues) issue['title'],
  ];

  /// The edition that readers get.
  Future<Edition?> liveEdition() async => services.liveEdition == null
      ? null
      : (await verifyAndParseEdition(services.liveEdition!, {
          keyId: _signer.publicKey,
        }, now: now)).edition;

  /// Deletes the copy and closes the database.
  void close() {
    database.close();
    root.deleteSync(recursive: true);
  }
}

/// Files by their path in the repository.
extension RepositoryFiles on Directory {
  /// The file at [path], which uses `/`.
  File file(String path) => File('${this.path}/$path');
}
