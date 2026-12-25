import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'd1_client.dart';
import 'study.dart';

/// One decision to record for a [study].
@immutable
final class StudyDecision {
  /// Creates a decision.
  const StudyDecision({
    required this.study,
    required this.status,
    this.integrity,
    this.reason,
  });

  /// The study whose wait is ending.
  final Study study;

  /// Where the study ends up.
  final StudyStatus status;

  /// The integrity status to save, or null to keep what is there.
  final IntegrityStatus? integrity;

  /// Rule names or a few plain words, and never any text from the source.
  final String? reason;
}

/// One integrity check to record for a [study], with an optional [decision].
@immutable
final class StudyCheck {
  /// Creates an integrity check entry.
  const StudyCheck({required this.study, required this.status, this.decision});

  /// The study after applying its integrity report.
  final Study study;

  /// What the integrity services said.
  final IntegrityStatus status;

  /// A decision that ends the study's wait in the same transaction, if any.
  final StudyDecision? decision;
}

/// How long journal text may be kept after a decision.
const sourceTextDays = 14;

/// How long another paper about a trial counts as a repeat of its story.
const repeatedTrialDays = 90;

/// The most undecided studies that one run looks at.
const maxPendingStudies = 200;

/// Remembers the pages that were seen and the studies that came of them.
final class StudyStore {
  /// Creates a store in [_database] for the sources in [_sources].
  StudyStore(this._database, this._sources);

  final D1Client _database;
  final SourceRegistry _sources;

  /// What became of those [urls] that an earlier run opened, by fingerprint.
  Future<Map<String, SeenStatus>> seenPages(Iterable<String> urls) async {
    final hashes = {for (final url in urls) urlFingerprint(url)};
    if (hashes.isEmpty) return const {};
    final rows = await _database.run(
      'SELECT url_hash, status FROM seen_urls '
      'WHERE url_hash IN (SELECT value FROM json_each(?))',
      [
        jsonEncode([...hashes]),
      ],
    );
    return {
      for (final row in rows.map(JsonObject.of))
        row.text('url_hash'): row.choice('status', SeenStatus.tryParse),
    };
  }

  /// Which of [keys] belong to a study from an earlier run.
  ///
  /// The number of a paper always counts. The number of a trial counts only for
  /// [repeatedTrialDays] after a story about it was approved: a side paper that
  /// was turned down must not hold back the main one, and the same trial can
  /// make news again, for example with its final survival results.
  Future<Set<String>> knownStudyKeys(
    Set<String> keys, {
    required DateTime now,
  }) async {
    if (keys.isEmpty) return const {};
    final dois = [
      for (final key in keys)
        if (key.startsWith('doi:')) key.substring(4).toLowerCase(),
    ];
    final pmids = [
      for (final key in keys)
        if (key.startsWith('pmid:')) key.substring(5),
    ];
    final ncts = [
      for (final key in keys)
        if (key.startsWith('nct:')) key.substring(4),
    ];
    final cutoff = formatUtcTimestamp(
      now.subtract(const Duration(days: repeatedTrialDays)),
    );
    return _texts(
      await _database.run(
        'SELECT cluster_key AS it FROM studies '
        'WHERE cluster_key IN (SELECT value FROM json_each(?)) '
        "UNION ALL SELECT 'doi:' || lower(doi) FROM studies "
        'WHERE doi IS NOT NULL '
        'AND lower(doi) IN (SELECT value FROM json_each(?)) '
        "UNION ALL SELECT 'pmid:' || pmid FROM studies "
        'WHERE pmid IS NOT NULL '
        'AND pmid IN (SELECT value FROM json_each(?)) '
        "UNION ALL SELECT 'nct:' || nct FROM studies "
        'WHERE nct IS NOT NULL '
        'AND nct IN (SELECT value FROM json_each(?)) '
        'AND pipeline_status IN (?, ?) '
        'AND decision_at > ?',
        [
          jsonEncode([...keys]),
          jsonEncode(dois),
          jsonEncode(pmids),
          jsonEncode(ncts),
          StudyStatus.approved.wire,
          StudyStatus.published.wire,
          cutoff,
        ],
      ),
    );
  }

  /// Saves what one run found: every page it [seen], and the new [studies].
  ///
  /// Pages and studies that are already there stay as they are. Only a page that
  /// nobody could read takes its new answer.
  Future<void> saveIntake({
    required List<Study> studies,
    required List<SeenPage> seen,
    required DateTime now,
  }) => _database.batch([
    if (seen.isNotEmpty)
      Sql(
        'INSERT INTO seen_urls (url_hash, source_id, canonical_url, '
        'first_seen_at, status, drop_reason) SELECT ${_fields(_seenFields)} '
        'FROM json_each(?) WHERE true ON CONFLICT (url_hash) DO UPDATE SET '
        'status = excluded.status, drop_reason = excluded.drop_reason '
        "WHERE seen_urls.status = '${SeenStatus.unreadable.wire}'",
        [
          jsonEncode([
            for (final page in seen)
              [
                urlFingerprint(page.url),
                page.sourceId,
                canonicalUrl(page.url),
                formatUtcTimestamp(now),
                page.status.wire,
                page.reason,
              ],
          ]),
        ],
      ),
    for (final some in studies.slices(_studiesPerStatement))
      Sql(
        'INSERT INTO studies (cluster_key, primary_source_id, authority, '
        'license_tier, primary_url, title, published_on, doi, nct, pmid, '
        'source_text, registry_metadata_json, source_fetched_at, '
        'integrity_status, pipeline_status) SELECT ${_fields(_studyFields)} '
        'FROM json_each(?) WHERE true ON CONFLICT (cluster_key) DO NOTHING',
        [
          jsonEncode([for (final study in some) _valuesOf(study)]),
        ],
      ),
  ]);

  static const _seenFields = 6;
  static const _studyFields = 15;

  /// One value of a statement may hold two megabytes. Twenty studies stay far
  /// below that.
  static const _studiesPerStatement = 20;

  static String _fields(int count) =>
      [for (var i = 0; i < count; i++) "json_extract(value, '\$[$i]')"]
          .join(', ');

  static List<Object?> _valuesOf(Study study) {
    final source = study.source;
    return [
      study.clusterKey,
      source.sourceId,
      source.authority.wire,
      source.licenseTier.wire,
      source.url,
      source.title,
      '${source.publishedOn}',
      source.identifiers.doi,
      source.identifiers.nct,
      source.identifiers.pmid,
      source.text,
      _metadataOf(study),
      formatUtcTimestamp(study.fetchedAt),
      IntegrityStatus.unavailable.name,
      StudyStatus.pending.wire,
    ];
  }

  /// What the public indexes say about a record, next to its text.
  static String _metadataOf(Study study) => jsonEncode({
    'publisher': study.source.publisher,
    'publication_types': study.source.publicationTypes,
    'trial': study.source.registry?.toJson(),
    'tries': study.tries,
  });

  /// The studies that wait for a decision, newest first.
  ///
  /// A study from a source that was taken out of the registry is left out,
  /// because its terms are no longer on record.
  Future<List<Study>> pending() async {
    final rows = await _database.run(
      'SELECT * FROM studies WHERE pipeline_status = ? '
      'AND source_text IS NOT NULL '
      'ORDER BY published_on DESC, cluster_key LIMIT $maxPendingStudies',
      [StudyStatus.pending.wire],
    );
    return [for (final row in rows) ?_studyFrom(JsonObject.of(row))];
  }

  /// The pending studies without their source text, newest first.
  ///
  /// Call [sourceTexts] for the selected [Study.clusterKey] values once stale
  /// or excess studies have been filtered out.
  Future<List<Study>> pendingMetadata() async {
    final rows = await _database.run(
      'SELECT cluster_key, primary_source_id, primary_url, title, '
      'published_on, doi, nct, pmid, registry_metadata_json, '
      'source_fetched_at FROM studies WHERE pipeline_status = ? '
      'AND source_text IS NOT NULL '
      'ORDER BY published_on DESC, cluster_key LIMIT $maxPendingStudies',
      [StudyStatus.pending.wire],
    );
    return [for (final row in rows) ?_studyFrom(JsonObject.of(row), text: '')];
  }

  /// The stored source text for each study in [clusterKeys], keyed by cluster
  /// key.
  Future<Map<String, String>> sourceTexts(Iterable<String> clusterKeys) async {
    final keys = {...clusterKeys};
    if (keys.isEmpty) return const {};
    final rows = await _database.run(
      'SELECT cluster_key, source_text FROM studies '
      'WHERE cluster_key IN (SELECT value FROM json_each(?)) '
      'AND source_text IS NOT NULL',
      [
        jsonEncode([...keys]),
      ],
    );
    return {
      for (final row in rows.map(JsonObject.of))
        row.text('cluster_key'): row.text('source_text'),
    };
  }

  Study? _studyFrom(JsonObject row, {String? text}) {
    final config = _sources[row.text('primary_source_id')];
    if (config == null) return null;
    final metadata = JsonObject.of(
      jsonDecode(row.text('registry_metadata_json')),
      path: 'registry_metadata_json',
    );
    return Study(
      clusterKey: row.text('cluster_key'),
      fetchedAt: row.timestamp('source_fetched_at'),
      tries: _triesOf(metadata),
      source: SourceRecord(
        sourceId: config.id,
        authority: config.authority,
        title: row.text('title'),
        text: text ?? row.text('source_text'),
        url: row.text('primary_url'),
        publishedOn: row.date('published_on'),
        identifiers: SourceIdentifiers(
          doi: row.optionalText('doi'),
          nct: row.optionalText('nct'),
          pmid: row.optionalText('pmid'),
        ),
        publisher: metadata.text('publisher'),
        licenseTier: config.licenseTier,
        publicationTypes: metadata.texts('publication_types'),
        regulator: config.regulator,
        registry: metadata.raw['trial'] == null
            ? null
            : TrialRegistryRecord.fromJson(metadata.object('trial').raw),
      ),
    );
  }

  static int _triesOf(JsonObject metadata) => switch (metadata.raw['tries']) {
    // Cloudflare D1 bound numbers as SQLite REAL before tryLater cast them.
    final double count
        when count >= 0 &&
            count.isFinite &&
            count == count.truncateToDouble() =>
      count.toInt(),
    _ => metadata.count('tries'),
  };

  /// Saves the trial that an integrity check found, and its [status].
  Future<void> recordCheck(Study study, IntegrityStatus status) =>
      _database.run(
        'UPDATE studies SET doi = ?, nct = ?, pmid = ?, '
        'registry_metadata_json = ?, integrity_status = ? '
        'WHERE cluster_key = ?',
        [
          study.source.identifiers.doi,
          study.source.identifiers.nct,
          study.source.identifiers.pmid,
          _metadataOf(study),
          status.name,
          study.clusterKey,
        ],
      );

  /// Saves integrity [checks] and any attached decisions in one transaction.
  Future<void> recordChecks(
    List<StudyCheck> checks, {
    required DateTime now,
  }) async {
    if (checks.isEmpty) return;
    final at = formatUtcTimestamp(now);
    final decisions = [for (final check in checks) ?check.decision];
    await _database.batch([
      for (final some in checks.slices(_studiesPerStatement))
        Sql(
          'UPDATE studies SET '
          "doi = json_extract(v.value, '\$[1]'), "
          "nct = json_extract(v.value, '\$[2]'), "
          "pmid = json_extract(v.value, '\$[3]'), "
          "registry_metadata_json = json_extract(v.value, '\$[4]'), "
          "integrity_status = json_extract(v.value, '\$[5]') "
          'FROM json_each(?) AS v '
          "WHERE studies.cluster_key = json_extract(v.value, '\$[0]')",
          [
            jsonEncode([
              for (final check in some)
                [
                  check.study.clusterKey,
                  check.study.source.identifiers.doi,
                  check.study.source.identifiers.nct,
                  check.study.source.identifiers.pmid,
                  _metadataOf(check.study),
                  check.status.name,
                ],
            ]),
          ],
        ),
      ..._decideStatements(decisions, at: at),
    ]);
  }

  /// Leaves [study] waiting after a model gave no usable answer about it.
  Future<void> tryLater(Study study) => _database.run(
    'UPDATE studies SET registry_metadata_json = '
    "json_set(registry_metadata_json, '\$.tries', cast(? as integer)) "
    'WHERE cluster_key = ?',
    [study.tries + 1, study.clusterKey],
  );

  /// Ends the wait of [study] with [status].
  ///
  /// The [reason] holds rule names or a few plain words, and never any text
  /// from the source.
  Future<void> decide(
    Study study,
    StudyStatus status, {
    required DateTime now,
    IntegrityStatus? integrity,
    String? reason,
  }) => _database.batch([
    Sql(
      'UPDATE studies SET pipeline_status = ?, decision_at = ?, '
      'integrity_status = coalesce(?, integrity_status) WHERE cluster_key = ?',
      [status.wire, formatUtcTimestamp(now), integrity?.name, study.clusterKey],
    ),
    Sql('UPDATE seen_urls SET drop_reason = ? WHERE url_hash = ?', [
      if (reason == null) status.wire else '${status.wire}: $reason',
      urlFingerprint(study.source.url),
    ]),
  ]);

  /// Ends the wait of every study in [decisions] in one transaction.
  Future<void> decideMany(
    List<StudyDecision> decisions, {
    required DateTime now,
  }) async {
    if (decisions.isEmpty) return;
    await _database.batch(
      _decideStatements(decisions, at: formatUtcTimestamp(now)),
    );
  }

  static List<Sql> _decideStatements(
    List<StudyDecision> decisions, {
    required String at,
  }) => [
    for (final some in decisions.slices(_studiesPerStatement)) ...[
      Sql(
        'UPDATE studies SET '
        "pipeline_status = json_extract(v.value, '\$[1]'), "
        'decision_at = ?, '
        "integrity_status = coalesce(json_extract(v.value, '\$[2]'), "
        'integrity_status) '
        'FROM json_each(?) AS v '
        "WHERE studies.cluster_key = json_extract(v.value, '\$[0]')",
        [
          at,
          jsonEncode([
            for (final it in some)
              [it.study.clusterKey, it.status.wire, it.integrity?.name],
          ]),
        ],
      ),
      Sql(
        'UPDATE seen_urls SET '
        "drop_reason = json_extract(v.value, '\$[1]') "
        'FROM json_each(?) AS v '
        "WHERE seen_urls.url_hash = json_extract(v.value, '\$[0]')",
        [
          jsonEncode([
            for (final it in some)
              [
                urlFingerprint(it.study.source.url),
                if (it.reason == null)
                  it.status.wire
                else
                  '${it.status.wire}: ${it.reason}',
              ],
          ]),
        ],
      ),
    ],
  ];

  /// Deletes journal text, and quotes from it, two weeks after the decision.
  ///
  /// Text in the public domain stays. A study that nobody decided on in that
  /// time is turned down. Returns how many texts were deleted.
  Future<int> purgeExpiredSourceText({required DateTime now}) async {
    final at = formatUtcTimestamp(now);
    final cutoff = formatUtcTimestamp(
      now.subtract(const Duration(days: sourceTextDays)),
    );
    const isDue =
        "source_text IS NOT NULL AND license_tier != 'public_domain' AND "
        'coalesce(decision_at, source_fetched_at) <= ?';
    final results = await _database.batch([
      Sql(
        'UPDATE studies SET pipeline_status = ?, decision_at = ?, '
        'source_text = NULL, source_text_purged_at = ? '
        'WHERE pipeline_status = ? AND $isDue RETURNING cluster_key',
        [StudyStatus.rejected.wire, at, at, StudyStatus.pending.wire, cutoff],
      ),
      Sql(
        'UPDATE studies SET source_text = NULL, source_text_purged_at = ? '
        'WHERE $isDue RETURNING cluster_key',
        [at, cutoff],
      ),
      const Sql(
        'UPDATE published_stories '
        "SET audit_json = json_remove(audit_json, '\$.quotes') "
        "WHERE json_type(audit_json, '\$.quotes') IS NOT NULL "
        'AND EXISTS (SELECT 1 FROM studies s '
        'WHERE s.cluster_key = published_stories.cluster_key '
        'AND s.source_text_purged_at IS NOT NULL)',
      ),
    ]);
    return results[0].length + results[1].length;
  }

  static Set<String> _texts(List<Row> rows) => {
    for (final row in rows)
      if (row['it'] case final String text)
        text
      else
        throw unknownDatabaseAnswer,
  };
}
