/// The desk over Supabase's REST interface, signed in as the editor.
///
/// Reads go to tables the editor may read under row-level security. Every
/// change goes through one of the desk's functions, which check the second
/// factor and the editor list again, lock the row, compare `updated_at` and
/// write the decision and audit log in one transaction.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:supabase/supabase.dart';

import 'desk.dart';
import 'models.dart';

final class SupabaseDesk implements EditorDesk {
  SupabaseDesk(this._client);

  final SupabaseClient _client;

  /// Most drafts a list loads at once.
  static const listLimit = 200;

  Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DeskException {
      rethrow;
    } on FormatException {
      rethrow;
    } on PostgrestException catch (error) {
      throw DeskException.fromCode(error.code, error.message);
    } on AuthException catch (error) {
      throw DeskException(DeskFailure.signIn, error.message);
    } on Object catch (error) {
      throw DeskException(DeskFailure.unavailable, '$error');
    }
  }

  List<DraftSummary> _summaries(List<Map<String, dynamic>> rows) => [
    for (final row in rows) DraftSummary.fromJson(row),
  ];

  @override
  Future<List<DraftSummary>> queue() => _call(
    () async => _summaries(
      await _client
          .from('drafts')
          .select(draftSummaryColumns)
          .inFilter('status', ['needs_review', 'held'])
          .order('created_at', ascending: false)
          .limit(listLimit),
    ),
  );

  @override
  Future<ReviewBundle> review(String draftId) => _call(() async {
    final row = await _client
        .from('drafts')
        .select(draftDetailColumns)
        .eq('id', draftId)
        .single();
    final draft = DraftDetail.fromJson(row);
    final decisions = await _client
        .from('decisions')
        .select('action, from_status, to_status, reason, created_at')
        .eq('draft_id', draftId)
        .order('created_at');
    final versions = await _client
        .from('drafts')
        .select('id, version, status')
        .eq('candidate_id', draft.summary.candidateId)
        .order('version');
    final userId = _client.auth.currentUser?.id;
    final ratingsQuery = _client
        .from('draft_ratings')
        .select('rating, notes')
        .eq('draft_id', draftId);
    final ratings =
        await (userId == null
                ? ratingsQuery
                : ratingsQuery.eq('rated_by', userId))
            .limit(1);
    return ReviewBundle(
      draft: draft,
      decisions: [for (final d in decisions) DecisionRow.fromJson(d)],
      versions: [for (final v in versions) DraftVersion.fromJson(v)],
      rating: ratings.isEmpty ? null : DraftRating.fromJson(ratings.first),
    );
  });

  @override
  Future<void> transition(
    String draftId,
    RowVersion expected,
    DraftAction action, {
    String? reason,
  }) => _call(
    () => _client.rpc<Object?>(
      'transition_draft',
      params: {
        'p_draft_id': draftId,
        'p_action': action.wire,
        'p_expected_updated_at': expected.value,
        'p_reason': reason,
      },
    ),
  );

  @override
  Future<void> rate(String draftId, int rating, {String? notes}) => _call(
    () => _client.rpc<Object?>(
      'rate_draft',
      params: {'p_draft_id': draftId, 'p_rating': rating, 'p_notes': notes},
    ),
  );

  @override
  Future<void> edit(
    String draftId,
    RowVersion expected,
    DraftEdit text,
    Map<String, Object?> check,
  ) => _call(
    () => _client.rpc<Object?>(
      'edit_draft',
      params: {
        'p_draft_id': draftId,
        'p_expected_updated_at': expected.value,
        'p_text': text.toTextJson(),
        'p_check': check,
      },
    ),
  );

  @override
  Future<void> requestRedraft(
    String draftId,
    RowVersion expected,
    String note,
  ) => _call(
    () => _client.rpc<Object?>(
      'request_redraft',
      params: {
        'p_draft_id': draftId,
        'p_expected_updated_at': expected.value,
        'p_note': note,
      },
    ),
  );

  @override
  Future<void> correct(
    String draftId,
    RowVersion expected,
    String note, {
    DraftEdit? text,
    Map<String, Object?>? check,
  }) => _call(
    () => _client.rpc<Object?>(
      'correct_story',
      params: {
        'p_draft_id': draftId,
        'p_expected_updated_at': expected.value,
        'p_correction_note': note,
        'p_text': text?.toTextJson(),
        'p_check': check,
      },
    ),
  );

  @override
  Future<List<DraftSummary>> approved() => _call(
    () async => _summaries(
      await _client
          .from('drafts')
          .select(draftSummaryColumns)
          .eq('status', 'approved')
          .eq('retraction_status', 'clear')
          .order('approved_at')
          .limit(listLimit),
    ),
  );

  @override
  Future<List<DraftSummary>> published() => _call(() async {
    final flagged = _summaries(
      await _client
          .from('drafts')
          .select(draftSummaryColumns)
          .inFilter('status', ['published', 'archived'])
          .eq('retraction_status', 'flagged')
          .order('flagged_at', ascending: false),
    );
    final recent = _summaries(
      await _client
          .from('drafts')
          .select(draftSummaryColumns)
          .inFilter('status', ['published', 'archived'])
          .order('published_at', ascending: false)
          .limit(listLimit),
    );
    final byId = <String, DraftSummary>{};
    for (final story in [...flagged, ...recent]) {
      byId.putIfAbsent(story.id, () => story);
    }
    int rank(DraftSummary d) => switch (d.retraction) {
      RetractionStatus.flagged => 0,
      RetractionStatus.clear => 1,
      _ => 2,
    };
    return byId.values.toList()..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      final ap = a.publishedAt ?? a.createdAt;
      final bp = b.publishedAt ?? b.createdAt;
      return bp.compareTo(ap);
    });
  });

  @override
  Future<List<DraftSummary>> storiesById(Iterable<String> ids) {
    final list = ids.toSet().toList();
    if (list.isEmpty) return Future.value(const []);
    return _call(
      () async => _summaries(
        await _client
            .from('drafts')
            .select(draftSummaryColumns)
            .inFilter('id', list),
      ),
    );
  }

  @override
  Future<List<EditionRow>> editions() => _call(
    () async => [
      for (final row
          in await _client
              .from('editions')
              .select()
              .order('edition_date', ascending: false)
              .limit(30))
        EditionRow.fromJson(row),
    ],
  );

  @override
  Future<void> queueEdition(CalendarDate date, List<String> storyIds) => _call(
    () => _client.rpc<Object?>(
      'queue_edition',
      params: {'p_edition_date': '$date', 'p_story_ids': storyIds},
    ),
  );

  @override
  Future<void> cancelEdition(CalendarDate date) => _call(
    () => _client.rpc<Object?>(
      'cancel_queued_edition',
      params: {'p_edition_date': '$date'},
    ),
  );

  @override
  Future<HealthReport> health() => _call(() async {
    final runs = await _client
        .from('pipeline_runs')
        .select()
        .order('started_at', ascending: false)
        .limit(30);
    final sources = await _client
        .from('sources')
        .select(
          'id, name, lane, enabled, consecutive_failures, last_attempt_at, '
          'last_success_at, last_error, last_item_count',
        )
        .order('id');
    final spend = await _client.rpc<Object?>('ai_spend_month_to_date_micros');
    return HealthReport(
      runs: [for (final r in runs) RunRow.fromJson(r)],
      sources: [for (final s in sources) SourceRow.fromJson(s)],
      spendMicros: switch (spend) {
        final num value => value.toInt(),
        final String value => int.parse(value),
        _ => throw const FormatException('The desk sent no spend figure'),
      },
    );
  });
}
