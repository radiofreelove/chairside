import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/testing.dart';

import 'ai_desk.dart';
import 'fake_d1.dart';
import 'fake_github.dart';
import 'fake_pages.dart';
import 'fake_services.dart';
import 'fake_sources.dart';
import 'repository.dart';
import 'sample_stories.dart';
import 'study_records.dart';

/// The whole pipeline, with an invented world around it.
final class NewsRoom {
  /// Creates a news room with one journal and the FDA.
  NewsRoom();

  /// The services that take a key.
  final FakeServices services = FakeServices();

  /// What the public sources list.
  final FakeSources sources = FakeSources();

  /// The registry with both sources.
  final SourceRegistry registry = sourcesFrom([
    sourceJson('journal'),
    sourceJson('fda', host: 'two.example.org', isRegulator: true),
  ]);

  /// What Crossref says about a DOI: kinds of notices, or an outage.
  final Map<String, List<String>> notices = {};

  /// DOIs that Crossref gives no answer about.
  final Set<String> unreachable = {};

  /// Optional hook called on each registry lookup before answering.
  Future<void> Function(Uri url)? onRegistry;

  /// Every registry URL asked during this room's lifetime.
  List<Uri> get registryRequests => _registryPages.asked;

  /// Whether Crossref batch requests fail with a connection error.
  bool crossrefDown = false;

  /// Whether ClinicalTrials.gov batch requests fail with a connection error.
  bool trialsDown = false;

  /// NCTs that ClinicalTrials.gov omits from batch responses (not found).
  final Set<String> missingTrials = {};

  /// Statuses ClinicalTrials.gov reports by NCT (defaults to COMPLETED).
  final Map<String, String> trialStatuses = {};

  /// The time on the wall.
  DateTime now = DateTime.utc(2027, 1, 15, 8, 20);

  /// How long the run has been going.
  Duration elapsed = Duration.zero;

  /// Everything that went to the public log.
  final StringBuffer log = StringBuffer();

  int _runs = 0;
  int _stories = 0;

  /// The private database.
  FakeD1 get database => services.database;

  /// The stores, for a test to look into.
  late final PipelineStores stores = PipelineStores(
    database.client(),
    registry,
  );

  /// Closes the database.
  void close() => database.close();

  /// Lists the study [number] in the journal.
  void listStudy(
    int number, {
    String publishedOn = '2027-01-10',
    String text = inventedAbstract,
    String? nct,
  }) => _list(
    'journal',
    studyRecord(
      sourceId: 'journal',
      title: 'Study $number of zelvorafine for nausea after lung surgery',
      text: text,
      url: 'https://one.example.org/study-$number',
      publishedOn: publishedOn,
      identifiers: SourceIdentifiers(doi: '10.5555/example.$number', nct: nct),
      licenseTier: LicenseTier.openAccess,
    ),
  );

  /// Lists the FDA notice [number].
  void listFdaNotice(
    int number, {
    String text = inventedAbstract,
    String? doi,
    String? nct,
  }) => _list(
    'fda',
    fdaRecord(
      sourceId: 'fda',
      title: 'Notice $number: FDA approves zelvorafine for lung cancer',
      text: text,
      url: 'https://two.example.org/notice-$number',
      identifiers: SourceIdentifiers(doi: doi, nct: nct),
    ),
  );

  void _list(String sourceId, SourceRecord record) {
    final items = sources.listings.putIfAbsent(sourceId, () => <ListedItem>[]);
    (items as List<ListedItem>).add(
      ListedItem(record: record, page: Uri.parse(record.url)),
    );
  }

  late final _client = MockClient(services.answer);
  late final _registryPages = FakePages(_registryAnswer);
  late final _integrity = IntegrityChecker(_registryPages);
  late final _alerts = AlertDesk(
    client: _client,
    log: log,
    token: testGitHubToken,
    repository: testRepository,
    wait: (_) async {},
  );

  /// Signs and uploads editions.
  Future<EditionPublisher> publisher() async {
    final signer = await sampleEditionSigner();
    return EditionPublisher(
      signer: signer,
      trustedKeys: {sampleKeyId: signer.publicKey},
      headers: File('${repositoryRoot()}/edge/edition_headers')
          .readAsStringSync(),
      upload: DirectUpload(
        accountId: testAccount,
        apiToken: testToken,
        client: _client,
        wait: (_) async {},
      ),
      client: _client,
      stories: stores.stories,
      now: () => now,
      wait: (_) async {},
    );
  }

  /// Runs the weekly sweep once.
  Future<void> sweep() => RetractionSweep(
    runId: 'sweep-${++_runs}',
    stores: stores,
    integrity: _integrity,
    newPublisher: publisher,
    alerts: _alerts,
    log: log,
    now: () => now,
  ).run();

  /// Carries out one decision by the owner.
  Future<void> override(
    OverrideAction action,
    String storyId, {
    String note = '',
  }) => EditorialOverride(
    runId: 'override-${++_runs}',
    stores: stores,
    newPublisher: publisher,
    log: log,
    now: () => now,
  ).run(action, storyId: storyId, note: note);

  /// Runs the pipeline once.
  ///
  /// Without [isLive] it is a rehearsal. Without [hasModels] it only reads.
  Future<RunStatus> run({bool isLive = true, bool hasModels = true}) async {
    final runId = 'run-${++_runs}';
    return DailyRun(
      runId: runId,
      stores: stores,
      intake: Intake(
        registry: registry,
        library: sources,
        studies: stores.studies,
        runs: stores.runs,
        now: () => now,
      ),
      integrity: _integrity,
      desk: hasModels
          ? deskFor(
              services,
              now: () => now,
              runId: runId,
              newId: () => storyId(++_stories),
            )
          : null,
      publisher: isLive && hasModels ? await publisher() : null,
      alerts: _alerts,
      log: log,
      now: () => now,
      elapsed: () => elapsed,
    ).run();
  }

  Future<FetchedPage> _registryAnswer(Uri url) async {
    await onRegistry?.call(url);
    return switch (url.host) {
      'api.crossref.org' => _crossrefAnswer(url),
      'clinicaltrials.gov' => _trialAnswer(url),
      _ => throw StateError('Not expected: $url'),
    };
  }

  FetchedPage _crossrefAnswer(Uri url) {
    if (crossrefDown) throw const PageFetchException('No answer.');
    if (url.pathSegments.length == 1 && url.pathSegments.single == 'works') {
      final filter = url.queryParameters['filter'] ?? '';
      final dois = [
        for (final part in filter.split(','))
          if (part.startsWith('doi:')) part.substring(4),
      ];
      return fakePage({
        'message': {
          'items': [
            for (final doi in dois)
              if (!unreachable.contains(doi))
                {
                  'DOI': doi,
                  'title': ['A title.'],
                  'updated-by': [
                    for (final type in notices[doi] ?? const <String>[])
                      {'type': type},
                  ],
                },
          ],
        },
      });
    }
    return _paper(url.pathSegments.skip(1).join('/'));
  }

  FetchedPage _trialAnswer(Uri url) {
    if (trialsDown) throw const PageFetchException('No answer.');
    if (url.path == '/api/v2/studies') {
      final ids = url.queryParameters['filter.ids'] ?? '';
      final ncts = [
        for (final id in ids.split(','))
          if (id.isNotEmpty) id,
      ];
      return fakePage({
        'studies': [
          for (final nct in ncts)
            if (!missingTrials.contains(nct)) _trialBody(nct),
        ],
      });
    }
    final nct = url.pathSegments.last;
    if (missingTrials.contains(nct)) return fakePage('not found', status: 404);
    return fakePage(_trialBody(nct));
  }

  Map<String, Object?> _trialBody(String nct) => {
    'protocolSection': {
      'identificationModule': {'nctId': nct},
      'statusModule': {'overallStatus': trialStatuses[nct] ?? 'COMPLETED'},
      'designModule': {
        'phases': ['PHASE3'],
        'designInfo': {'allocation': 'RANDOMIZED'},
      },
    },
  };

  FetchedPage _paper(String doi) {
    if (unreachable.contains(doi)) {
      throw const PageFetchException('No answer.');
    }
    return fakePage({
      'message': {
        'DOI': doi,
        'title': ['A title.'],
        'updated-by': [
          for (final type in notices[doi] ?? const <String>[]) {'type': type},
        ],
      },
    });
  }

  /// Where every study stands: its number or notice and its status.
  Map<String, Object?> standing() => {
    for (final row in database.rows(
      'SELECT primary_url, pipeline_status FROM studies ORDER BY primary_url',
    ))
      (row['primary_url']! as String).split('/').last: row['pipeline_status'],
  };

  /// The titles of all open and closed alerts.
  List<Object?> alerts() => [
    for (final issue in services.gitHub.issues) issue['title'],
  ];

  /// The edition that readers get.
  Future<Edition?> liveEdition() async => services.liveEdition == null
      ? null
      : (await verifyAndParseEdition(services.liveEdition!, {
          sampleKeyId: (await sampleEditionSigner()).publicKey,
        }, now: now)).edition;
}
