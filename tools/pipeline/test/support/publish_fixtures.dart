/// Stories, a fake desk and a throwaway signing key for the publish tests.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:chairside_rules/chairside_rules.dart';

import 'nightly_fixtures.dart';

/// A lowercase UUID ending in [n].
String uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

/// A story built from the good nightly draft and its source, ready to
/// publish unless a test changes it.
StoryForPublish goodStory(
  int n, {
  EditorialStatus status = EditorialStatus.approved,
  CalendarDate? editionDate,
  RetractionStatus retraction = RetractionStatus.clear,
  String? headline,
  bool isSupportiveCare = true,
  String? correctionNote,
  String sourceId = 'pubmed_major_journals',
  String? publicText = nauseaAbstract,
  String? nct,
  String? registryMetadata,
  Subscores? modelScores,
  Map<String, Object?> integrity = const {},
}) {
  final answer = draftAnswer();
  final url = 'https://pubmed.ncbi.nlm.nih.gov/${43000000 + n}/';
  const title =
      'Added medicine for chemotherapy nausea: a randomized phase 3 trial';
  return StoryForPublish(
    id: uuid(n),
    status: status,
    retraction: retraction,
    gatePasses: true,
    editionDate: editionDate,
    approvedAt: DateTime.utc(2026, 12, 15, 9, n % 60),
    composite: 80,
    cancerTag: CancerTag.supportiveCare,
    evidenceStage: EvidenceStage.phase3Trial,
    jurisdiction: Jurisdiction.international,
    approvalPathway: ApprovalPathway.none,
    isSupportiveCare: isSupportiveCare,
    badge: answer['badge']! as String,
    headline: headline ?? answer['headline']! as String,
    whyItMatters: answer['why_it_matters']! as String,
    layerTwoBody: answer['layer_two_body']! as String,
    studyContext: answer['study_context']! as String,
    glossary: glossaryFromJson(answer['glossary']),
    primarySource: {
      'title': title,
      'publisher': 'Example J Oncol',
      'url': url,
      'published_on': '2026-12-10',
      'identifiers': {'nct': ?nct, 'pmid': '${43000000 + n}'},
    },
    correctionNote: correctionNote,
    modelScores:
        modelScores ??
        Subscores(
          evidenceStage: 22,
          patientRelevance: 20,
          clarity: 24,
          constructiveHope: 19,
        ),
    textChangedAt: DateTime.utc(2026, 12, 14, 8, 30, 15, 250),
    candidate: DeskCandidate(
      id: uuid(1000 + n),
      sourceId: sourceId,
      url: url,
      title: title,
      licenseTier: LicenseTier.abstractOnly,
      status: CandidateStatus.drafted,
      attempts: 0,
      publicText: publicText,
      publisher: 'Example J Oncol',
      publishedOn: CalendarDate(2026, 12, 10),
      nct: nct,
      pmid: '${43000000 + n}',
      registryMetadata: registryMetadata,
    ),
    fetchedAt: DateTime.utc(2026, 12, 10, 8, 20),
    integrity: integrity,
  );
}

/// The desk in memory, recording what the job asked of it.
final class FakePublishDesk implements PublishDesk {
  FakePublishDesk({
    List<QueuedEdition> queued = const [],
    List<StoryForPublish> stories = const [],
    this.others = const [],
    this.retracted = const [],
  }) : queued = [...queued],
       storiesById = {for (final s in stories) s.id: s};

  final List<QueuedEdition> queued;
  final Map<String, StoryForPublish> storiesById;
  List<EditionEntry> others;
  List<String> retracted;

  final claimed = <CalendarDate>[];
  final failed = <CalendarDate, String>{};
  final published = <PublishedEdition>[];
  final runs = <int, ({RunStatus status, String? reason})?>{};
  DateTime? retractedSinceAsked;
  Object? failMarkPublished;

  @override
  Future<List<QueuedEdition>> queuedEditions() async => [...queued];

  @override
  Future<void> startPublishing(CalendarDate date) async {
    claimed.add(date);
  }

  @override
  Future<List<StoryForPublish>> stories(List<String> ids) async => [
    for (final id in ids) ?storiesById[id],
  ];

  @override
  Future<List<EditionEntry>> otherApprovedStories(
    Set<String> excluding,
  ) async => [
    for (final e in others)
      if (!excluding.contains(e.id)) e,
  ];

  @override
  Future<List<String>> retractedSince(DateTime since) async {
    retractedSinceAsked = since;
    return retracted;
  }

  @override
  Future<void> markPublished(PublishedEdition edition) async {
    if (failMarkPublished case final error?) throw error;
    published.add(edition);
  }

  @override
  Future<void> markFailed(CalendarDate date, String reason) async {
    failed[date] = reason;
  }

  @override
  Future<int> startRun({String? githubRunId}) async {
    final id = runs.length + 1;
    runs[id] = null;
    return id;
  }

  @override
  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  }) async {
    runs[runId] = (status: status, reason: stopReason);
  }
}

/// A throwaway Ed25519 key made with OpenSSL, deleted by [delete].
final class TestKey {
  TestKey._(this.dir, this.path, this.publicKey);

  static Future<TestKey> create({String algorithm = 'ed25519'}) async {
    final dir = await Directory.systemTemp.createTemp('chairside_key_');
    final path = '${dir.path}/key.pem';
    final made = await Process.run('openssl', [
      'genpkey',
      '-algorithm',
      algorithm,
      if (algorithm == 'EC') ...['-pkeyopt', 'ec_paramgen_curve:P-256'],
      '-out',
      path,
    ]);
    if (made.exitCode != 0) throw StateError('openssl genpkey failed');
    final der = await Process.run('openssl', [
      'pkey',
      '-in',
      path,
      '-pubout',
      '-outform',
      'DER',
    ], stdoutEncoding: null);
    final bytes = Uint8List.fromList(der.stdout as List<int>);
    return TestKey._(dir, path, bytes.sublist(bytes.length - 32));
  }

  final Directory dir;
  final String path;
  final Uint8List publicKey;

  /// Trusted keys holding this one as the test key ID.
  Map<String, String> get keys => {'2000-01': base64.encode(publicKey)};

  Future<void> delete() => dir.delete(recursive: true);
}
