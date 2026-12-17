/// The real desk: Supabase Postgres, signed in as `chairside_pipeline`.
///
/// Every statement here runs inside that role's grants and row policies
/// (supabase/migrations/20261215090100_desk_security.sql). The role cannot
/// publish, approve, or touch a draft once the editor has acted on it.
library;

import 'dart:convert';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart' show identifierKeys;
import 'package:postgres/postgres.dart';

import '../ai/drafting.dart';
import '../ai/fact_check.dart';
import '../ai/ledger.dart';
import '../ai/steps.dart';
import '../ai/triage.dart';
import '../desk_enums.dart';
import '../intake.dart';
import '../screen/screener.dart';
import '../sources/source_config.dart';
import '../sweep.dart';
import 'desk.dart';

/// The connection string is unusable. The message never repeats it, since
/// it holds a password.
final class DeskUrlException implements Exception {
  const DeskUrlException(this.message);

  final String message;

  @override
  String toString() => 'DeskUrlException: $message';
}

/// Checks a desk connection string and fills in safe defaults.
///
/// A remote host must use TLS (`sslmode=require` or stricter; added when
/// missing). A Unix socket (a `host` parameter that is a path) is local and
/// may go without. Timeouts are added when missing.
String checkedDeskUrl(String raw) {
  final Uri uri;
  try {
    uri = Uri.parse(raw.trim());
  } on FormatException {
    throw const DeskUrlException('The desk connection string does not parse');
  }
  if (uri.scheme != 'postgresql' && uri.scheme != 'postgres') {
    throw const DeskUrlException(
      'The desk connection string must start with postgresql://',
    );
  }
  final query = {...uri.queryParameters};
  final local = (query['host'] ?? '').startsWith('/');
  final mode = query['sslmode'];
  if (mode == null) {
    query['sslmode'] = local ? 'disable' : 'require';
  } else if (!local &&
      !const {'require', 'verify-ca', 'verify-full'}.contains(mode)) {
    throw const DeskUrlException(
      'The desk connection must use TLS: set sslmode=require',
    );
  }
  query.putIfAbsent('connect_timeout', () => '30');
  query.putIfAbsent('query_timeout', () => '120');
  query.putIfAbsent('application_name', () => 'chairside_pipeline');
  return uri.replace(queryParameters: query).toString();
}

/// The candidate columns [deskCandidateFromColumns] reads, from a query
/// that names `public.candidates` as `c`.
const deskCandidateColumns = '''
  c.id::text as id, c.source_id, c.url, c.title, c.license_tier::text as tier,
  c.status::text as status, c.attempts, c.public_text, c.publisher,
  c.published_on::text as published_on, c.doi, c.nct, c.pmid,
  c.registry_metadata, c.triage::text as triage, c.editor_note''';

/// The desk in Supabase Postgres.
final class PostgresDesk implements Desk, SweepDesk {
  PostgresDesk(this._db);

  /// Opens a connection from a connection string (see [checkedDeskUrl]).
  static Future<PostgresDesk> open(String url) async =>
      PostgresDesk(await Connection.openFromUrl(checkedDeskUrl(url)));

  final Connection _db;

  Future<void> close() => _db.close();

  Future<Result> _run(String sql, [Map<String, Object?> values = const {}]) =>
      _db.execute(Sql.named(sql), parameters: values);

  @override
  Future<int> startRun({String? githubRunId}) async {
    await _run('''
      update public.pipeline_runs
      set status = 'failed', finished_at = now(),
        stop_reason = 'The run did not finish'
      where job = 'nightly' and status = 'running'
        and started_at < now() - interval '7 hours'
    ''');
    final rows = await _run(
      '''
      insert into public.pipeline_runs (job, github_run_id)
      values ('nightly', @github:text)
      returning id
      ''',
      {'github': githubRunId},
    );
    return rows.single[0]! as int;
  }

  @override
  Future<int> startSweepRun({String? githubRunId}) async {
    await _run('''
      update public.pipeline_runs
      set status = 'failed', finished_at = now(),
        stop_reason = 'The run did not finish'
      where job = 'sweep' and status = 'running'
        and started_at < now() - interval '2 hours'
    ''');
    final rows = await _run(
      '''
      insert into public.pipeline_runs (job, github_run_id)
      values ('sweep', @github:text)
      returning id
      ''',
      {'github': githubRunId},
    );
    return rows.single[0]! as int;
  }

  @override
  Future<List<SweepStory>> storiesToSweep(DateTime since) async {
    final rows = await _run(
      '''
      select d.id::text as id, d.headline, d.published_at, c.doi, c.nct
      from public.drafts d
      join public.candidates c on c.id = d.candidate_id
      where d.status in ('published', 'archived')
        and d.retraction_status = 'clear'
        and d.published_at >= @since:timestamptz
      order by d.published_at, d.id
      ''',
      {'since': since.toUtc()},
    );
    return [
      for (final row in rows)
        switch (row.toColumnMap()) {
          final map => SweepStory(
            id: map['id']! as String,
            headline: map['headline']! as String,
            publishedAt: (map['published_at']! as DateTime).toUtc(),
            doi: map['doi'] as String?,
            nct: map['nct'] as String?,
          ),
        },
    ];
  }

  @override
  Future<bool> flagStory(String draftId, String reason) async {
    final rows = await _run(
      'select public.flag_story(cast(@id:text as uuid), @reason:text)',
      {'id': draftId, 'reason': reason},
    );
    return rows.single[0]! as bool;
  }

  @override
  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  }) async {
    await _run(
      '''
      update public.pipeline_runs
      set status = @status:text, finished_at = now(),
        stop_reason = @reason:text,
        counts = cast(@counts:text as jsonb) || jsonb_strip_nulls(
          jsonb_build_object('pending_batches',
            nullif(counts -> 'pending_batches', '{}'::jsonb))
        ),
        spend_micros = (
          select coalesce(sum(cost_micros), 0)
          from public.ai_ledger where run_id = @id:int8
        )
      where id = @id:int8
      ''',
      {
        'id': runId,
        'status': status.wire,
        'reason': stopReason == null ? null : shortText(stopReason),
        'counts': jsonEncode({...counts}..remove('pending_batches')),
      },
    );
  }

  @override
  Future<void> syncSources(List<SourceConfig> sources) async {
    await _db.runTx((tx) async {
      for (final s in sources) {
        await tx.execute(
          Sql.named('''
            insert into public.sources
              (id, name, lane, authority, license_tier, url, enabled)
            values (@id:text, @name:text,
              cast(@lane:text as public.source_lane),
              cast(@authority:text as public.source_authority),
              cast(@tier:text as public.license_tier),
              @url:text, @enabled:boolean)
            on conflict (id) do update set
              name = excluded.name, lane = excluded.lane,
              authority = excluded.authority,
              license_tier = excluded.license_tier,
              url = excluded.url, enabled = excluded.enabled
            where (sources.name, sources.lane, sources.authority,
                sources.license_tier, sources.url, sources.enabled)
              is distinct from (excluded.name, excluded.lane,
                excluded.authority, excluded.license_tier, excluded.url,
                excluded.enabled)
          '''),
          parameters: {
            'id': s.id,
            'name': s.name,
            'lane': s.lane.wire,
            'authority': s.authority.wire,
            'tier': s.licenseTier.wire,
            'url': s.url.toString(),
            'enabled': s.enabled,
          },
        );
      }
      await tx.execute(
        Sql.named('''
          update public.sources set enabled = false
          where enabled and not (id = any(@ids:_text))
        '''),
        parameters: {
          'ids': [for (final s in sources) s.id],
        },
      );
    });
  }

  @override
  Future<void> recordSourceHealth(List<SourceHealth> health) async {
    await _db.runTx((tx) async {
      for (final h in health) {
        await tx.execute(
          Sql.named(
            h.ok
                ? '''
                  update public.sources
                  set last_attempt_at = now(), last_success_at = now(),
                    last_item_count = @count:int4, consecutive_failures = 0
                  where id = @id:text
                  '''
                : '''
                  update public.sources
                  set last_attempt_at = now(), last_error_at = now(),
                    last_error = @error:text,
                    consecutive_failures = consecutive_failures + 1
                  where id = @id:text
                  ''',
          ),
          parameters: {
            'id': h.sourceId,
            if (h.ok) 'count': h.itemCount else 'error': shortText(h.error!),
          },
        );
      }
    });
  }

  @override
  Future<DateTime?> lastSourceAttempt() async {
    final rows = await _run(
      'select max(last_attempt_at) from public.sources where enabled',
    );
    return (rows.single[0] as DateTime?)?.toUtc();
  }

  @override
  Future<KnownKeys> knownKeys() async {
    final urls = await _run('''
      select url_key from public.candidates
      where fetched_at > now() - interval '180 days'
    ''');
    final clusters = await _run('''
      select cluster_key, doi, nct, pmid from public.candidates
      where status in ('awaiting_triage', 'awaiting_draft', 'drafted')
    ''');
    return (
      urlKeys: {for (final row in urls) row[0]! as String},
      clusterKeys: {
        for (final row in clusters) ...[
          if (row[0] case final String key) key,
          ...identifierKeys(
            doi: row[1] as String?,
            nct: row[2] as String?,
            pmid: row[3] as String?,
          ),
        ],
      },
    );
  }

  @override
  Future<int> storeCandidates(List<ScreenedCandidate> candidates) async {
    var stored = 0;
    await _db.runTx((tx) async {
      for (final candidate in candidates) {
        final item = candidate.item;
        final filtered = candidate.status == CandidateStatus.filteredOut;
        final result = await tx.execute(
          Sql.named('''
            insert into public.candidates (source_id, url, url_key,
              cluster_key, title, publisher, published_on, doi, nct, pmid,
              publication_types, license_tier, public_text,
              registry_metadata, status, status_reason, integrity,
              text_purge_after)
            values (@source:text, @url:text, @key:text, @cluster:text,
              @title:text, @publisher:text, cast(@on:text as date),
              @doi:text, @nct:text, @pmid:text, @types:_text,
              cast(@tier:text as public.license_tier), @text:text,
              @registry:text, cast(@status:text as public.candidate_status),
              @reason:text, cast(@integrity:text as jsonb),
              case when @status:text = 'quarantined'
                then now() + make_interval(days => @days:int4) end)
            on conflict (url_key) do nothing
          '''),
          parameters: {
            'source': item.source.id,
            'url': item.url,
            'key': candidate.urlKey,
            'cluster': candidate.clusterKey,
            'title': item.title.trim().isEmpty ? item.url : item.title,
            'publisher': item.publisher,
            'on': item.publishedOn?.toString(),
            'doi': validIdentifier(item.doi, doiPattern),
            'nct': validIdentifier(item.nct, nctPattern),
            'pmid': validIdentifier(item.pmid, pmidPattern),
            'types': item.publicationTypes,
            'tier': item.licenseTier.wire,
            'text': filtered ? null : item.publicText,
            'registry': filtered ? null : item.registryMetadata,
            'status': candidate.status.wire,
            'reason': candidate.reason,
            'integrity': jsonEncode(candidate.integrity),
            'days': sourceTextDays,
          },
        );
        stored += result.affectedRows;
      }
    });
    return stored;
  }

  static DeskCandidate _candidate(ResultRow row) =>
      deskCandidateFromColumns(row.toColumnMap());

  @override
  Future<List<DeskCandidate>> candidates(
    CandidateStatus status, {
    required int limit,
    Set<String> excluding = const {},
  }) async {
    final rows = await _run(
      '''
      select $deskCandidateColumns
      from public.candidates c
      join public.sources s on s.id = c.source_id
      where c.status = cast(@status:text as public.candidate_status)
        and c.attempts < @max:int4
        and c.public_text is not null
        and not (c.id = any(@excluding:_uuid))
      order by (c.editor_note is not null) desc, s.authority,
        c.published_on desc nulls last, c.fetched_at
      limit @limit:int4
      ''',
      {
        'status': status.wire,
        'max': maxAttempts,
        'excluding': excluding.toList(),
        'limit': limit,
      },
    );
    return [for (final row in rows) _candidate(row)];
  }

  @override
  Future<List<DeskCandidate>> candidatesById(Iterable<String> ids) async {
    final rows = await _run(
      'select $deskCandidateColumns from public.candidates c '
      'where c.id = any(@ids:_uuid)',
      {'ids': ids.toList()},
    );
    return [for (final row in rows) _candidate(row)];
  }

  @override
  Future<void> recordTriage(String candidateId, TriageDecision decision) async {
    await _run(
      '''
      update public.candidates
      set triage = cast(@triage:text as jsonb),
        status = cast(@status:text as public.candidate_status),
        attempts = case when @status:text = 'awaiting_draft'
          then 0 else attempts end,
        last_error = null,
        text_purge_after = case when @status:text = 'not_news'
          then now() + make_interval(days => @days:int4)
          else text_purge_after end
      where id = @id:uuid and status = 'awaiting_triage'
      ''',
      {
        'id': candidateId,
        'triage': jsonEncode(decision.toJson()),
        'status': statusAfterTriage(decision).wire,
        'days': sourceTextDays,
      },
    );
  }

  @override
  Future<void> recordFailure(String candidateId, String error) async {
    await _run(
      '''
      update public.candidates
      set attempts = attempts + 1, last_error = @error:text,
        status = case when attempts + 1 >= @max:int4
          then 'failed'::public.candidate_status else status end,
        text_purge_after = case when attempts + 1 >= @max:int4
          then now() + make_interval(days => @days:int4)
          else text_purge_after end
      where id = @id:uuid and attempts < @max:int4
      ''',
      {
        'id': candidateId,
        'error': shortText(error),
        'max': maxAttempts,
        'days': sourceTextDays,
      },
    );
  }

  @override
  Future<String?> storeDraft(
    AssessedDraft assessed, {
    required String promptVersion,
    required String model,
  }) async {
    final row = draftRow(assessed, promptVersion: promptVersion, model: model);
    return _db.runTx((tx) async {
      final inserted = await tx.execute(
        Sql.named('''
          insert into public.drafts (candidate_id, cancer_tag, evidence_stage,
            jurisdiction, approval_pathway, is_supportive_care, badge,
            headline, why_it_matters, layer_two_body, study_context, glossary,
            primary_source, findings, code_scores, model_scores, final_scores,
            composite, gate_passes, gate_reasons, prompt_version, model,
            version)
          select @candidate_id:uuid,
            cast(@cancer_tag:text as public.cancer_tag),
            cast(@evidence_stage:text as public.evidence_stage),
            cast(@jurisdiction:text as public.jurisdiction),
            cast(@approval_pathway:text as public.approval_pathway),
            @is_supportive_care:boolean, @badge:text, @headline:text,
            @why_it_matters:text, @layer_two_body:text, @study_context:text,
            cast(@glossary:text as jsonb), cast(@primary_source:text as jsonb),
            cast(@findings:text as jsonb), cast(@code_scores:text as jsonb),
            cast(@model_scores:text as jsonb),
            cast(@final_scores:text as jsonb), @composite:int4,
            @gate_passes:boolean, @gate_reasons:_text, @prompt_version:text,
            @model:text,
            (select coalesce(max(version), 0) + 1 from public.drafts
              where candidate_id = @candidate_id:uuid)
          -- Only a candidate still waiting for a draft gets one, so results
          -- applied twice never make a second copy. A redraft request puts
          -- the candidate back to waiting, and the new draft is the next
          -- version.
          where exists (
            select 1 from public.candidates
            where id = @candidate_id:uuid and status = 'awaiting_draft'
          )
          on conflict (candidate_id, version) do nothing
          returning id::text
        '''),
        parameters: {
          for (final MapEntry(:key, :value) in row.entries)
            key: switch (key) {
              'glossary' ||
              'primary_source' ||
              'findings' ||
              'code_scores' ||
              'model_scores' ||
              'final_scores' => jsonEncode(value),
              _ => value,
            },
        },
      );
      await tx.execute(
        Sql.named('''
          update public.candidates
          set status = 'drafted', last_error = null, editor_note = null
          where id = @id:uuid and status = 'awaiting_draft'
        '''),
        parameters: {'id': row['candidate_id']},
      );
      return inserted.isEmpty ? null : inserted.single[0]! as String;
    });
  }

  static const _draftColumns = '''
    d.id::text as draft_id, d.version, d.badge, d.headline, d.why_it_matters,
    d.layer_two_body, d.study_context, d.glossary::text as glossary,
    d.primary_source ->> 'url' as source_url''';

  static DraftAwaitingCheck _awaiting(ResultRow row) {
    final map = row.toColumnMap();
    return DraftAwaitingCheck(
      draftId: map['draft_id']! as String,
      candidate: _candidate(row),
      draft: draftFromRow(
        badge: map['badge']! as String,
        headline: map['headline']! as String,
        whyItMatters: map['why_it_matters']! as String,
        layerTwoBody: map['layer_two_body']! as String,
        studyContext: map['study_context']! as String,
        url: map['source_url']! as String,
        glossary: jsonDecode(map['glossary']! as String),
      ),
      isRedraft: (map['version']! as int) > 1,
    );
  }

  @override
  Future<List<DraftAwaitingCheck>> draftsAwaitingFactCheck({
    required int limit,
    Set<String> excluding = const {},
  }) async {
    final rows = await _run(
      '''
      select $_draftColumns, $deskCandidateColumns
      from public.drafts d
      join public.candidates c on c.id = d.candidate_id
      where d.status = 'needs_review' and d.fact_check is null
        and d.created_at > now() - interval '3 days'
        and c.public_text is not null
        and not (d.id = any(@excluding:_uuid))
      order by (d.version > 1) desc, d.created_at
      limit @limit:int4
      ''',
      {'excluding': excluding.toList(), 'limit': limit},
    );
    return [for (final row in rows) _awaiting(row)];
  }

  @override
  Future<DraftAwaitingCheck?> draftAwaitingCheck(String draftId) async {
    final rows = await _run(
      '''
      select $_draftColumns, $deskCandidateColumns
      from public.drafts d
      join public.candidates c on c.id = d.candidate_id
      where d.id = @id:uuid and d.status = 'needs_review'
        and d.fact_check is null and c.public_text is not null
      ''',
      {'id': draftId},
    );
    return rows.isEmpty ? null : _awaiting(rows.single);
  }

  @override
  Future<void> recordFactCheck(String draftId, FactCheck check) async {
    await _run(
      '''
      update public.drafts
      set fact_check = cast(@claims:text as jsonb),
        fact_check_flags = @flags:int4
      where id = @id:uuid and status = 'needs_review'
      ''',
      {
        'id': draftId,
        'claims': jsonEncode(check.toJson()),
        'flags': check.flags,
      },
    );
  }

  @override
  Future<void> addPendingBatch(int runId, PendingBatch batch) async {
    await _run(
      '''
      update public.pipeline_runs
      set counts = jsonb_set(counts, '{pending_batches}',
        coalesce(counts -> 'pending_batches', '{}'::jsonb)
          || jsonb_build_object(@name:text, cast(@batch:text as jsonb)))
      where id = @id:int8
      ''',
      {'id': runId, 'name': batch.name, 'batch': jsonEncode(batch.toJson())},
    );
  }

  @override
  Future<List<(int, PendingBatch)>> pendingBatches() async {
    final rows = await _run('''
      select r.id, b.key, b.value::text
      from public.pipeline_runs r
      cross join lateral jsonb_each(
        case when jsonb_typeof(r.counts -> 'pending_batches') = 'object'
          then r.counts -> 'pending_batches' else '{}'::jsonb end
      ) b
      where r.job = 'nightly'
      order by r.id, b.key
    ''');
    return [
      for (final row in rows)
        (
          row[0]! as int,
          PendingBatch.fromJson(
            row[1]! as String,
            jsonDecode(row[2]! as String),
          ),
        ),
    ];
  }

  @override
  Future<void> removePendingBatch(int runId, String name) async {
    await _run(
      '''
      update public.pipeline_runs
      set counts = counts #- array['pending_batches', @name:text]
      where id = @id:int8
      ''',
      {'id': runId, 'name': name},
    );
  }

  @override
  Future<Map<AiJob, int>> requestsSince(DateTime since) async {
    final rows = await _run(
      '''
      select job, count(*)::int from public.ai_ledger
      where created_at >= @since:timestamptz
      group by job
      union all
      select b.value ->> 'job',
        jsonb_array_length(b.value -> 'requests')
      from public.pipeline_runs r
      cross join lateral jsonb_each(
        case when jsonb_typeof(r.counts -> 'pending_batches') = 'object'
          then r.counts -> 'pending_batches' else '{}'::jsonb end
      ) b
      where r.job = 'nightly' and r.started_at >= @since:timestamptz
      ''',
      {'since': since.toUtc()},
    );
    final counts = <AiJob, int>{};
    for (final row in rows) {
      final job = AiJob.values.where((j) => j.wire == row[0]).firstOrNull;
      if (job == null) continue;
      counts.update(
        job,
        (v) => v + (row[1]! as int),
        ifAbsent: () => row[1]! as int,
      );
    }
    return counts;
  }

  @override
  Future<Set<AiJob>> unreadableJobsSince(DateTime since) async {
    final rows = await _run(
      '''
      select
        coalesce(bool_or(
          case when jsonb_typeof(counts -> 'triage_unreadable') = 'number'
            then (counts ->> 'triage_unreadable')::int > 0 else false end
        ), false) as triage,
        coalesce(bool_or(
          case when jsonb_typeof(counts -> 'draft_unreadable') = 'number'
            then (counts ->> 'draft_unreadable')::int > 0 else false end
        ), false) as draft,
        coalesce(bool_or(
          case when jsonb_typeof(counts -> 'fact_check_unreadable') = 'number'
            then (counts ->> 'fact_check_unreadable')::int > 0 else false end
        ), false) as fact_check
      from public.pipeline_runs
      where job = 'nightly' and started_at >= @since:timestamptz
      ''',
      {'since': since.toUtc()},
    );
    final row = rows.single;
    return {
      if (row[0] == true) AiJob.triage,
      if (row[1] == true) AiJob.draft,
      if (row[2] == true) AiJob.factCheck,
    };
  }

  @override
  Future<int> purgeExpiredText() async {
    final rows = await _run('select public.purge_expired_source_text()');
    return rows.single[0]! as int;
  }

  @override
  SpendLedger ledger(int runId) => _PostgresLedger(this, runId);
}

final class _PostgresLedger implements SpendLedger {
  _PostgresLedger(this._desk, this._runId);

  final PostgresDesk _desk;
  final int _runId;

  @override
  Future<int> monthToDateMicros() async {
    final rows = await _desk._run(
      'select public.ai_spend_month_to_date_micros()',
    );
    return rows.single[0]! as int;
  }

  @override
  Future<void> record(LedgerEntry entry) async {
    await _desk._run(
      '''
      insert into public.ai_ledger (run_id, job, model, model_version,
        prompt_tokens, output_tokens, thinking_tokens, cost_micros, is_batch,
        batch_name, candidate_id, ok)
      values (@run:int8, @job:text, @model:text, @version:text,
        @prompt:int4, @output:int4, @thinking:int4, @cost:int8,
        @batch:boolean, @batch_name:text, @candidate:uuid, @ok:boolean)
      ''',
      {
        'run': _runId,
        'job': entry.job.wire,
        'model': entry.model,
        'version': entry.modelVersion,
        'prompt': entry.usage.promptTokens,
        'output': entry.usage.outputTokens,
        'thinking': entry.usage.thinkingTokens,
        'cost': entry.costMicros,
        'batch': entry.isBatch,
        'batch_name': entry.batchName,
        'candidate': entry.candidateId,
        'ok': entry.ok,
      },
    );
  }
}

/// Reads the [deskCandidateColumns] of one row.
DeskCandidate deskCandidateFromColumns(Map<String, dynamic> map) {
  final triage = map['triage'] as String?;
  final published = map['published_on'] as String?;
  return DeskCandidate(
    id: map['id']! as String,
    sourceId: map['source_id']! as String,
    url: map['url']! as String,
    title: map['title']! as String,
    licenseTier: LicenseTier.fromWire(map['tier']! as String)!,
    status: CandidateStatus.fromWire(map['status']! as String)!,
    attempts: map['attempts']! as int,
    publicText: map['public_text'] as String?,
    publisher: map['publisher'] as String?,
    publishedOn: published == null ? null : CalendarDate.tryParse(published),
    doi: map['doi'] as String?,
    nct: map['nct'] as String?,
    pmid: map['pmid'] as String?,
    registryMetadata: map['registry_metadata'] as String?,
    triage: triage == null ? null : jsonDecode(triage) as Map<String, Object?>,
    editorNote: map['editor_note'] as String?,
  );
}
