import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import 'd1_client.dart';
import 'study.dart';

/// An approved story with everything the pipeline remembers about it.
@immutable
final class StoredStory {
  /// Creates a stored story.
  const StoredStory({
    required this.story,
    required this.clusterKey,
    required this.approvedOn,
    required this.status,
    required this.notices,
    required this.dismissed,
  });

  /// The story as readers get it.
  final Story story;

  /// The study that it was written from.
  final String clusterKey;

  /// The day of its approval, and later the day of its edition.
  final CalendarDate approvedOn;

  /// Whether a notice stands against it.
  final RetractionStatus status;

  /// Notices that wait for a person.
  final Set<IntegritySignal> notices;

  /// Notices that a person has read and dismissed.
  final Set<IntegritySignal> dismissed;
}

/// The identifiers and notices of a published story, for a retraction sweep.
@immutable
final class SweepStory {
  /// Creates a sweep record.
  const SweepStory({
    required this.storyId,
    required this.clusterKey,
    required this.identifiers,
    required this.notices,
    required this.dismissed,
  });

  /// The id of the published story.
  final String storyId;

  /// The study that it was written from.
  final String clusterKey;

  /// Public identifiers for the study.
  final SourceIdentifiers identifiers;

  /// Notices that wait for a person.
  final Set<IntegritySignal> notices;

  /// Notices that a person has read and dismissed.
  final Set<IntegritySignal> dismissed;
}

/// An edition together with the signed envelope around it.
typedef SignedEdition = ({SignedEditionEnvelope envelope, Edition edition});

/// A flag to save on a published [story].
@immutable
final class StoryFlag {
  /// Creates a flag update.
  const StoryFlag({required this.story, required this.notices});

  /// The published story to flag.
  final StoredStory story;

  /// The notices that wait for a person.
  final Set<IntegritySignal> notices;
}

/// A retraction or withdrawal to save on a published [story].
@immutable
final class StoryRetraction {
  /// Creates a retraction update.
  const StoryRetraction({
    required this.story,
    required this.status,
    required this.note,
  });

  /// The published story to take down.
  final StoredStory story;

  /// Whether the study was retracted or withdrawn.
  final RetractionStatus status;

  /// The public note explaining why the story was taken down.
  final String note;
}

/// A waiting [story] to turn down with its [integrity] status.
@immutable
final class StoryTurnDown {
  /// Creates a turn-down update.
  const StoryTurnDown({required this.story, required this.integrity});

  /// The waiting story to take out for good.
  final StoredStory story;

  /// The integrity status recorded for the story's study.
  final IntegrityStatus integrity;
}

/// Remembers approved stories and signed editions.
final class StoryStore {
  /// Creates a store in [_database].
  StoryStore(this._database);

  final D1Client _database;

  /// Saves a [story] that passed every gate.
  ///
  /// The [audit] record stays private. With [isLive] false the story belongs
  /// to a rehearsal and can never enter an edition.
  Future<void> approve(
    Story story, {
    required Study study,
    required Map<String, Object?> audit,
    required bool isLive,
    required DateTime now,
  }) {
    final at = formatUtcTimestamp(now);
    return _database.batch([
      Sql(
        'INSERT INTO published_stories (story_id, cluster_key, edition_date, '
        'story_json, audit_json, composite_score, is_supportive_care, '
        'updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?) '
        'ON CONFLICT (story_id) DO NOTHING',
        [
          story.id,
          study.clusterKey,
          '${CalendarDate.fromInstant(now)}',
          jsonEncode(story.toJson()),
          jsonEncode({'mode': isLive ? _live : _rehearsal, ...audit}),
          story.audit.compositeScore,
          if (story.isSupportiveCare) 1 else 0,
          at,
        ],
      ),
      Sql(
        'UPDATE studies SET pipeline_status = ?, decision_at = ? '
        'WHERE cluster_key = ?',
        [StudyStatus.approved.wire, at, study.clusterKey],
      ),
    ]);
  }

  static const _live = 'live';
  static const _rehearsal = 'shadow';

  static const _storiesFrom =
      'FROM published_stories p '
      'JOIN studies s ON s.cluster_key = p.cluster_key '
      "WHERE json_extract(p.audit_json, '\$.mode') = ?";

  static const _stories = 'SELECT p.* $_storiesFrom';

  /// Stories that passed every gate and are not in an edition, oldest first.
  Future<List<StoredStory>> waiting() => _find(
    'SELECT p.* FROM studies s '
    'CROSS JOIN published_stories p ON p.cluster_key = s.cluster_key '
    "WHERE json_extract(p.audit_json, '\$.mode') = ? "
    'AND s.pipeline_status = ? AND p.retraction_status = ? '
    'ORDER BY p.edition_date, p.story_id',
    [_live, StudyStatus.approved.wire, RetractionStatus.clear.wire],
  );

  /// Stories from rehearsals, newest first.
  Future<List<StoredStory>> rehearsed() => _find(
    '$_stories ORDER BY p.edition_date DESC, p.story_id LIMIT 200',
    [_rehearsal],
  );

  /// Published stories from [day] on that have not been retracted.
  Future<List<StoredStory>> publishedSince(CalendarDate day) => _find(
    '$_stories AND s.pipeline_status = ? AND p.edition_date >= ? '
    'AND p.retraction_status IN (?, ?) ORDER BY p.edition_date, p.story_id',
    [
      _live,
      StudyStatus.published.wire,
      '$day',
      RetractionStatus.clear.wire,
      RetractionStatus.flagged.wire,
    ],
  );

  /// Published stories from [day] on that have not been retracted, with only
  /// the fields a retraction sweep checks.
  Future<List<SweepStory>> publishedForSweepSince(CalendarDate day) async {
    final rows = await _database.run(
      'SELECT p.story_id, p.cluster_key, '
      "json_extract(p.story_json, '\$.primary_source.identifiers') "
      'AS identifiers_json, '
      "json_extract(p.audit_json, '\$.notices') AS notices_json, "
      "json_extract(p.audit_json, '\$.dismissed') AS dismissed_json "
      '$_storiesFrom AND s.pipeline_status = ? AND p.edition_date >= ? '
      'AND p.retraction_status IN (?, ?) ORDER BY p.edition_date, p.story_id',
      [
        _live,
        StudyStatus.published.wire,
        '$day',
        RetractionStatus.clear.wire,
        RetractionStatus.flagged.wire,
      ],
    );
    return [for (final row in rows) _sweepStoryFrom(JsonObject.of(row))];
  }

  /// The published story [id], or null when there is none.
  Future<StoredStory?> byId(String id) async => (await _find(
    '$_stories AND s.pipeline_status = ? AND p.story_id = ?',
    [_live, StudyStatus.published.wire, id],
  )).firstOrNull;

  /// The published stories in [ids], keyed by story id.
  Future<Map<String, StoredStory>> byIds(Iterable<String> ids) async {
    final unique = {...ids};
    if (unique.isEmpty) return const {};
    final found = await _find(
      '$_stories AND s.pipeline_status = ? '
      'AND p.story_id IN (SELECT value FROM json_each(?))',
      [
        _live,
        StudyStatus.published.wire,
        jsonEncode([...unique]),
      ],
    );
    return {for (final story in found) story.story.id: story};
  }

  Future<List<StoredStory>> _find(String sql, List<Object?> values) async => [
    for (final row in await _database.run(sql, values))
      _storyFrom(JsonObject.of(row)),
  ];

  static StoredStory _storyFrom(JsonObject row) {
    final audit = JsonObject.parse(row.text('audit_json'), path: 'audit_json');
    Set<IntegritySignal> signals(String key) => {
      if (audit.raw.containsKey(key))
        for (final name in audit.texts(key))
          IntegritySignal.values.byName(name),
    };
    return StoredStory(
      story: Story.fromJson(
        jsonDecode(row.text('story_json')),
        path: 'story_json',
      ),
      clusterKey: row.text('cluster_key'),
      approvedOn: row.date('edition_date'),
      status: row.choice('retraction_status', RetractionStatus.tryParse),
      notices: signals('notices'),
      dismissed: signals('dismissed'),
    );
  }

  static SweepStory _sweepStoryFrom(JsonObject row) {
    Set<IntegritySignal> signals(String column) {
      final raw = row.optionalText(column);
      if (raw == null) return const {};
      final list = JsonObject.of({
        'values': jsonDecode(raw),
      }, path: column).texts('values');
      return {for (final name in list) IntegritySignal.values.byName(name)};
    }

    return SweepStory(
      storyId: row.text('story_id'),
      clusterKey: row.text('cluster_key'),
      identifiers: SourceIdentifiers.fromJson(
        JsonObject.parse(
          row.text('identifiers_json'),
          path: 'identifiers_json',
        ),
      ),
      notices: signals('notices_json'),
      dismissed: signals('dismissed_json'),
    );
  }

  /// Takes a waiting story out for good.
  Future<void> turnDown(
    StoredStory story,
    IntegrityStatus integrity, {
    required DateTime now,
  }) => turnDownMany([
    StoryTurnDown(story: story, integrity: integrity),
  ], now: now);

  /// Takes every waiting story in [stories] out for good in one transaction.
  Future<void> turnDownMany(
    List<StoryTurnDown> stories, {
    required DateTime now,
  }) async {
    if (stories.isEmpty) return;
    final at = formatUtcTimestamp(now);
    await _database.batch([
      for (final some in stories.slices(_storiesPerStatement))
        Sql(
          'UPDATE studies SET '
          "pipeline_status = json_extract(v.value, '\$[1]'), "
          "integrity_status = json_extract(v.value, '\$[2]'), "
          'decision_at = ? '
          'FROM json_each(?) AS v '
          "WHERE studies.cluster_key = json_extract(v.value, '\$[0]')",
          [
            at,
            jsonEncode([
              for (final it in some)
                [
                  it.story.clusterKey,
                  if (it.integrity == IntegrityStatus.clear)
                    StudyStatus.rejected.wire
                  else
                    StudyStatus.quarantined.wire,
                  it.integrity.name,
                ],
            ]),
          ],
        ),
    ]);
  }

  /// What the newest edition says, or null when there is none.
  Future<Edition?> latestEdition() async => (await latest())?.edition;

  /// The newest edition that was signed, or null when there is none.
  Future<SignedEdition?> latest() async {
    final rows = await _database.run(
      'SELECT payload_sha256, envelope_json FROM editions '
      'ORDER BY edition_date DESC LIMIT 1',
    );
    if (rows.isEmpty) return null;
    final row = JsonObject.of(rows.single);
    final envelope = SignedEditionEnvelope.fromJson(
      jsonDecode(row.text('envelope_json')),
    );
    final payload = base64.decode(envelope.payload);
    if (_digest(payload) != row.text('payload_sha256')) {
      throw unknownDatabaseAnswer;
    }
    return (
      envelope: envelope,
      edition: Edition.fromJson(jsonDecode(utf8.decode(payload))),
    );
  }

  static String _digest(List<int> bytes) => '${sha256.convert(bytes)}';

  /// The [edition] as it would be now.
  ///
  /// Stories that were retracted since are gone, and the others come in their
  /// newest version.
  Future<Edition> revise(Edition edition) async {
    final [retractedRows, storyRows] = await _database.batch([
      _retractedIdsSql,
      Sql('$_stories AND p.story_id IN (SELECT value FROM json_each(?))', [
        _live,
        jsonEncode([for (final story in edition.stories) story.id]),
      ]),
    ]);
    final retracted = [
      for (final row in retractedRows) JsonObject.of(row).text('story_id'),
    ];
    final stored = [
      for (final row in storyRows) _storyFrom(JsonObject.of(row)),
    ];
    final newest = {for (final it in stored) it.story.id: it.story};
    return Edition(
      editionDate: edition.editionDate,
      publishedAt: edition.publishedAt,
      stories: [
        for (final story in edition.stories)
          if (!retracted.contains(story.id)) newest[story.id] ?? story,
      ],
      retractedIds: retracted,
    );
  }

  /// Every correction and retraction of a published story, oldest first.
  Future<List<CorrectionEntry>> corrections() async {
    final rows = await _database.run(
      '$_stories AND s.pipeline_status = ? AND p.correction_note IS NOT NULL '
      'ORDER BY p.story_id',
      [_live, StudyStatus.published.wire],
    );
    return [for (final row in rows) ..._changesIn(JsonObject.of(row))]
        .sorted((a, b) => a.date.compareTo(b.date));
  }

  static Iterable<CorrectionEntry> _changesIn(JsonObject row) sync* {
    final story = _storyFrom(row).story;
    CorrectionEntry entry(CorrectionKind kind, DateTime at, String note) =>
        CorrectionEntry(
          kind: kind,
          date: CalendarDate.fromInstant(at),
          storyId: story.id,
          headline: story.headline,
          note: note,
          sourceUrl: story.primarySource.url,
        );
    if (story.correctionNote case final note?) {
      yield entry(CorrectionKind.correction, story.updatedAt, note);
    }
    if (row.raw['retracted_at'] != null) {
      yield entry(
        CorrectionKind.retraction,
        row.timestamp('retracted_at'),
        row.text('correction_note'),
      );
    }
  }

  static final _retractedIdsSql = Sql(
    'SELECT p.story_id $_storiesFrom '
    'AND s.pipeline_status = ? AND p.retraction_status IN (?, ?) '
    'ORDER BY p.retracted_at, p.story_id',
    [
      _live,
      StudyStatus.published.wire,
      RetractionStatus.retracted.wire,
      RetractionStatus.withdrawn.wire,
    ],
  );

  /// Every story id that was published and later retracted, oldest first.
  Future<List<String>> retractedIds() async => [
    for (final row in await _database.run(
      _retractedIdsSql.text,
      _retractedIdsSql.values,
    ))
      JsonObject.of(row).text('story_id'),
  ];

  /// Saves the signed edition in [envelope] before it goes to readers.
  Future<void> recordEdition(SignedEditionEnvelope envelope) {
    final payload = base64.decode(envelope.payload);
    final edition = Edition.fromJson(jsonDecode(utf8.decode(payload)));
    final day = '${edition.editionDate}';
    final ids = jsonEncode([for (final story in edition.stories) story.id]);
    return _database.batch([
      Sql(
        'INSERT INTO editions (edition_date, published_at, key_id, '
        'story_count, payload_sha256, envelope_json) VALUES (?, ?, ?, ?, ?, ?) '
        'ON CONFLICT (edition_date) DO UPDATE SET '
        'published_at = excluded.published_at, key_id = excluded.key_id, '
        'story_count = excluded.story_count, '
        'payload_sha256 = excluded.payload_sha256, '
        'envelope_json = excluded.envelope_json',
        [
          day,
          formatUtcTimestamp(edition.publishedAt),
          envelope.keyId,
          edition.stories.length,
          _digest(payload),
          jsonEncode(envelope.toJson()),
        ],
      ),
      Sql(
        'UPDATE published_stories SET edition_date = ? '
        'WHERE story_id IN (SELECT value FROM json_each(?))',
        [day, ids],
      ),
      Sql(
        'UPDATE studies SET pipeline_status = ? WHERE cluster_key IN '
        '(SELECT cluster_key FROM published_stories WHERE story_id IN '
        '(SELECT value FROM json_each(?)))',
        [StudyStatus.published.wire, ids],
      ),
    ]);
  }

  /// Marks a published story as [status], which must end its life.
  Future<void> retract(
    StoredStory story,
    RetractionStatus status, {
    required String note,
    required DateTime now,
  }) {
    final at = formatUtcTimestamp(now);
    return _database.batch([
      Sql(
        'UPDATE published_stories SET retraction_status = ?, retracted_at = ?, '
        'correction_note = ?, updated_at = ? WHERE story_id = ?',
        [status.wire, at, note, at, story.story.id],
      ),
      Sql('UPDATE studies SET integrity_status = ? WHERE cluster_key = ?', [
        IntegrityStatus.retracted.name,
        story.clusterKey,
      ]),
    ]);
  }

  /// Adds a correction [note] to a story and returns the new version.
  Future<Story> correct(
    StoredStory story, {
    required String note,
    required DateTime now,
  }) async {
    final corrected = story.story.withCorrection(note: note, updatedAt: now);
    await _database.run(
      'UPDATE published_stories SET story_json = ?, correction_note = ?, '
      'updated_at = ? WHERE story_id = ?',
      [
        jsonEncode(corrected.toJson()),
        note,
        formatUtcTimestamp(now),
        corrected.id,
      ],
    );
    return corrected;
  }

  /// Asks for a person to look at [notices] about a story.
  Future<void> flag(
    StoredStory story,
    Set<IntegritySignal> notices, {
    required DateTime now,
  }) => _setNotices(
    story,
    RetractionStatus.flagged,
    notices: notices,
    dismissed: story.dismissed,
    now: now,
  );

  /// Notes that a person has [read] some notices and let the story stand.
  ///
  /// The story stays flagged as long as another notice waits.
  Future<void> dismiss(
    StoredStory story,
    Set<IntegritySignal> read, {
    required DateTime now,
  }) {
    final left = story.notices.difference(read);
    return _setNotices(
      story,
      left.isEmpty ? RetractionStatus.clear : RetractionStatus.flagged,
      notices: left,
      dismissed: {...story.dismissed, ...read},
      now: now,
    );
  }

  /// Saves [flags] and [retractions] in one transaction.
  Future<void> recordSweep({
    required DateTime now,
    List<StoryFlag> flags = const [],
    List<StoryRetraction> retractions = const [],
  }) async {
    if (flags.isEmpty && retractions.isEmpty) return;
    final at = formatUtcTimestamp(now);
    await _database.batch([
      for (final some in flags.slices(_storiesPerStatement))
        Sql(
          'UPDATE published_stories SET retraction_status = ?, updated_at = ?, '
          "audit_json = json_set(audit_json, '\$.notices', "
          "json(json_extract(v.value, '\$[1]')), '\$.dismissed', "
          "json(json_extract(v.value, '\$[2]'))) "
          'FROM json_each(?) AS v '
          "WHERE published_stories.story_id = json_extract(v.value, '\$[0]')",
          [
            RetractionStatus.flagged.wire,
            at,
            jsonEncode([
              for (final it in some)
                [
                  it.story.story.id,
                  [for (final signal in it.notices) signal.name],
                  [for (final signal in it.story.dismissed) signal.name],
                ],
            ]),
          ],
        ),
      for (final some in retractions.slices(_storiesPerStatement)) ...[
        Sql(
          'UPDATE published_stories SET '
          "retraction_status = json_extract(v.value, '\$[1]'), "
          'retracted_at = ?, '
          "correction_note = json_extract(v.value, '\$[2]'), "
          'updated_at = ? '
          'FROM json_each(?) AS v '
          "WHERE published_stories.story_id = json_extract(v.value, '\$[0]')",
          [
            at,
            at,
            jsonEncode([
              for (final it in some)
                [it.story.story.id, it.status.wire, it.note],
            ]),
          ],
        ),
        Sql(
          'UPDATE studies SET integrity_status = ? '
          'WHERE cluster_key IN (SELECT value FROM json_each(?))',
          [
            IntegrityStatus.retracted.name,
            jsonEncode([for (final it in some) it.story.clusterKey]),
          ],
        ),
      ],
    ]);
  }

  static const _storiesPerStatement = 20;

  Future<void> _setNotices(
    StoredStory story,
    RetractionStatus status, {
    required Set<IntegritySignal> notices,
    required Set<IntegritySignal> dismissed,
    required DateTime now,
  }) {
    String names(Set<IntegritySignal> signals) =>
        jsonEncode([for (final signal in signals) signal.name]);
    return _database.run(
      'UPDATE published_stories SET retraction_status = ?, updated_at = ?, '
      "audit_json = json_set(audit_json, '\$.notices', json(?), "
      "'\$.dismissed', json(?)) WHERE story_id = ?",
      [
        status.wire,
        formatUtcTimestamp(now),
        names(notices),
        names(dismissed),
        story.story.id,
      ],
    );
  }
}
