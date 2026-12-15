import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

import 'support/fake_gemini.dart';
import 'support/nightly_fixtures.dart';

/// A clock both the desk and the runner read; sleeping moves it on.
final class _Clock {
  DateTime now = DateTime.utc(2026, 12, 16, 8, 17);

  Future<void> sleep(Duration d) async => now = now.add(d);
}

String _id(int n) => '00000000-0000-4000-8000-${'$n'.padLeft(12, '0')}';

void main() {
  final sources = realSources();
  final config = realModelConfig();
  final prompts = PromptSet.load('prompts');

  NightlyRun nightly(
    MemoryDesk desk,
    BatchApi api,
    _Clock clock, {
    List<ScreenedCandidate> items = const [],
    RunIntake? intake,
    NightlyLimits limits = const NightlyLimits(),
    bool useModels = true,
    Duration maxWait = const Duration(minutes: 100),
  }) => NightlyRun(
    desk: desk,
    sources: sources,
    intake: intake ?? fakeIntake(items),
    api: api,
    config: config,
    prompts: prompts,
    limits: limits,
    useModels: useModels,
    maxWait: maxWait,
    resumeWait: maxWait,
    sleep: clock.sleep,
    now: () => clock.now,
  );

  test('stores, triages, drafts and fact-checks in one run', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    final api = FakeBatchApi(
      (display, key, request) => goodAnswers(
        display,
        key,
        request,
        triageFor: (key) => switch (key) {
          final k when k == _id(2) => triageAnswer(news: false),
          final k when k == _id(3) => triageAnswer(stage: 'phase2_trial'),
          _ => triageAnswer(),
        },
      ),
    );
    final report = await nightly(
      desk,
      api,
      clock,
      items: [
        for (final n in [1, 2, 3])
          screened(sources, sourceId: 'pubmed_major_journals', n: n),
        screened(
          sources,
          sourceId: 'pubmed_major_journals',
          n: 4,
          status: CandidateStatus.filteredOut,
        ),
        screened(
          sources,
          sourceId: 'pubmed_major_journals',
          n: 5,
          status: CandidateStatus.quarantined,
        ),
      ],
    ).run();

    expect(report.status, RunStatus.succeeded);
    expect(report.counts, {
      'sources_read': 1,
      'sources_failed': 0,
      'new_items': 5,
      'new_awaiting_triage': 3,
      'new_filtered_out': 1,
      'new_quarantined': 1,
      'stored': 5,
      'triage_news': 1,
      'triage_not_news': 1,
      'triage_failed': 1,
      'drafted': 1,
      'drafts_passing_gate': 1,
      'fact_checked': 1,
      'fact_check_flags': 1,
      'batches_left_running': 0,
      'purged': 0,
    });
    expect(api.displayNames, [
      'chairside-run-1-triage',
      'chairside-run-1-draft',
      'chairside-run-1-fact_check',
    ]);

    final rows = {for (final c in desk.candidateRows) c.id: c};
    expect(rows[_id(1)]!.status, CandidateStatus.drafted);
    expect(rows[_id(2)]!.status, CandidateStatus.notNews);
    expect(
      rows[_id(2)]!.textPurgeAfter,
      clock.now.add(const Duration(days: 14)),
    );
    expect(rows[_id(3)]!.status, CandidateStatus.awaitingTriage);
    expect(rows[_id(3)]!.attempts, 1);
    expect(rows[_id(3)]!.lastError, contains('never says phase 2'));
    expect(rows[_id(4)]!.status, CandidateStatus.filteredOut);
    expect(rows[_id(4)]!.publicText, isNull);
    expect(rows[_id(5)]!.status, CandidateStatus.quarantined);
    expect(rows[_id(5)]!.textPurgeAfter, isNotNull);

    final draft = desk.draftRows.single;
    expect(draft.row['candidate_id'], _id(1));
    expect(draft.row['cancer_tag'], 'Supportive Care');
    expect(draft.row['gate_passes'], isTrue);
    expect(draft.row['findings'], isEmpty);
    expect(draft.row['model'], config.modelFor('draft'));
    expect(
      draft.row['prompt_version'],
      matches(
        RegExp(r'^draft\.v1\+[0-9a-f]{12}, fact_check\.v1\+[0-9a-f]{12}$'),
      ),
    );
    expect(draft.row['primary_source'], {
      'title':
          'Added medicine for chemotherapy nausea: a randomized phase 3 trial',
      'publisher': 'Example J Oncol',
      'url': 'https://pubmed.ncbi.nlm.nih.gov/43000001/',
      'published_on': '2026-12-10',
      'identifiers': {'pmid': '43000001'},
    });
    expect(draft.factCheckFlags, 1);
    expect(draft.factCheck, hasLength(2));

    expect(desk.ledgerRows, hasLength(5));
    expect(desk.ledgerRows.every((r) => r.$1 == report.runId), isTrue);
    final run = desk.runs.single;
    expect(run.status, 'succeeded');
    expect(run.spendMicros, greaterThan(0));
    expect(run.pending, isEmpty);
  });

  test('retries a failing candidate until the third attempt', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    final api = FakeBatchApi((_, _, _) => '{"not": "triage"}');
    final items = [screened(sources, sourceId: 'pubmed_major_journals', n: 1)];
    for (var night = 1; night <= 4; night++) {
      await nightly(
        desk,
        api,
        clock,
        items: night == 1 ? items : const [],
      ).run();
      clock.now = clock.now.add(const Duration(days: 1));
    }
    final row = desk.candidateRows.single;
    expect(row.attempts, 3);
    expect(row.status, CandidateStatus.failed);
    expect(row.textPurgeAfter, isNotNull);
    expect(api.displayNames, hasLength(3), reason: 'no fourth attempt');
  });

  test(
    'purges text 14 days after the pipeline decides, except public domain',
    () async {
      final clock = _Clock();
      final desk = MemoryDesk(now: () => clock.now);
      final api = FakeBatchApi(
        (display, key, request) => goodAnswers(
          display,
          key,
          request,
          triageFor: (_) => triageAnswer(news: false),
        ),
      );
      await nightly(
        desk,
        api,
        clock,
        items: [
          screened(sources, sourceId: 'pubmed_major_journals', n: 1),
          screened(sources, sourceId: 'clinicaltrials_phase3_results', n: 2),
        ],
      ).run();
      expect(
        desk.candidateRows.map((c) => c.status),
        everyElement(CandidateStatus.notNews),
      );

      clock.now = clock.now.add(const Duration(days: 13));
      var report = await nightly(desk, api, clock, useModels: false).run();
      expect(report.counts['purged'], 0);

      clock.now = clock.now.add(const Duration(days: 2));
      report = await nightly(desk, api, clock, useModels: false).run();
      expect(report.counts['purged'], 1);
      expect(desk.candidateRows[0].publicText, isNull, reason: 'abstract only');
      expect(
        desk.candidateRows[1].publicText,
        isNotNull,
        reason: 'public domain',
      );
    },
  );

  test('the spend guard stops the run before anything is sent', () async {
    final clock = _Clock();
    final desk = MemoryDesk(
      now: () => clock.now,
      startingSpendMicros: 29900000,
    );
    final api = FakeBatchApi(goodAnswers);
    final report = await nightly(
      desk,
      api,
      clock,
      items: [screened(sources, sourceId: 'pubmed_major_journals', n: 1)],
    ).run();
    expect(report.status, RunStatus.stopped);
    expect(report.stopReason, isNotEmpty);
    expect(api.displayNames, isEmpty);
    expect(desk.candidateRows.single.status, CandidateStatus.awaitingTriage);
    expect(desk.candidateRows.single.attempts, 0);
    expect(desk.runs.single.status, 'stopped');
    expect(report.counts['stored'], 1, reason: 'intake still ran');
  });

  test(
    'a batch still running is collected the next night, not resent',
    () async {
      final clock = _Clock();
      final desk = MemoryDesk(now: () => clock.now);
      final api = FakeBatchApi(goodAnswers, runningPolls: 1000);
      final first = await nightly(
        desk,
        api,
        clock,
        items: [screened(sources, sourceId: 'pubmed_major_journals', n: 1)],
        maxWait: const Duration(minutes: 10),
      ).run();
      expect(first.counts['batches_left_running'], 1);
      expect(desk.runs.single.pending.keys, ['batches/b1']);
      expect(desk.candidateRows.single.attempts, 0);
      expect(desk.ledgerRows, isEmpty);

      api.runningPolls = 0;
      clock.now = clock.now.add(const Duration(days: 1));
      final second = await nightly(desk, api, clock).run();
      expect(second.status, RunStatus.succeeded);
      expect(second.counts['batches_collected'], 1);
      expect(api.displayNames, [
        'chairside-run-1-triage',
        'chairside-run-2-draft',
        'chairside-run-2-fact_check',
      ]);
      expect(desk.runs.first.pending, isEmpty);
      expect(desk.candidateRows.single.status, CandidateStatus.drafted);
      expect(desk.ledgerRows.map((r) => r.$1), [2, 2, 2]);
    },
  );

  test(
    'a batch still running keeps its candidates out of new batches',
    () async {
      final clock = _Clock();
      final desk = MemoryDesk(now: () => clock.now);
      final api = FakeBatchApi(goodAnswers, runningPolls: 1000);
      final items = [
        screened(sources, sourceId: 'pubmed_major_journals', n: 1),
      ];
      await nightly(
        desk,
        api,
        clock,
        items: items,
        maxWait: const Duration(minutes: 10),
      ).run();
      await nightly(
        desk,
        api,
        clock,
        maxWait: const Duration(minutes: 10),
      ).run();
      expect(api.displayNames, ['chairside-run-1-triage']);
      expect(desk.runs.first.pending, hasLength(1));
    },
  );

  test('drafts at most the nightly cap, most authoritative first', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    final api = FakeBatchApi(goodAnswers);
    await nightly(
      desk,
      api,
      clock,
      items: [
        screened(sources, sourceId: 'pubmed_major_journals', n: 1),
        screened(sources, sourceId: 'nci_cancer_currents', n: 2),
        screened(sources, sourceId: 'fda_press_releases', n: 3),
      ],
      limits: const NightlyLimits(drafts: 1),
    ).run();
    final drafted = desk.candidateRows.where(
      (c) => c.status == CandidateStatus.drafted,
    );
    expect(drafted.single.sourceId, 'fda_press_releases');
    expect(
      desk.candidateRows.where(
        (c) => c.status == CandidateStatus.awaitingDraft,
      ),
      hasLength(2),
    );
  });

  test(
    'the limits hold across a day of runs, and reset the next day',
    () async {
      final clock = _Clock();
      final desk = MemoryDesk(now: () => clock.now);
      final api = FakeBatchApi(goodAnswers);
      const limits = NightlyLimits(drafts: 1);
      await nightly(
        desk,
        api,
        clock,
        items: [
          for (final n in [1, 2, 3])
            screened(sources, sourceId: 'pubmed_major_journals', n: n),
        ],
        limits: limits,
      ).run();
      clock.now = clock.now.add(const Duration(hours: 3, minutes: 30));
      final followUp = await nightly(desk, api, clock, limits: limits).run();
      expect(followUp.counts.containsKey('drafted'), isFalse);
      expect(desk.draftRows, hasLength(1));

      clock.now = clock.now.add(const Duration(days: 1));
      final nextDay = await nightly(desk, api, clock, limits: limits).run();
      expect(nextDay.counts['drafted'], 1);
      expect(desk.draftRows, hasLength(2));
    },
  );

  test('requests in a pending batch count against the day', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    final api = FakeBatchApi(goodAnswers, runningPolls: 1000);
    await nightly(
      desk,
      api,
      clock,
      items: [
        for (final n in [1, 2])
          screened(sources, sourceId: 'pubmed_major_journals', n: n),
      ],
      maxWait: const Duration(minutes: 10),
    ).run();
    final used = await desk.requestsSince(DateTime.utc(2026, 12, 16));
    expect(used, {AiJob.triage: 2});
  });

  test(
    'an intake-only run records sources and candidates and calls no model',
    () async {
      final clock = _Clock();
      final desk = MemoryDesk(now: () => clock.now);
      final api = FakeBatchApi((_, _, _) => throw StateError('no model calls'));
      final report = await nightly(
        desk,
        api,
        clock,
        intake: fakeIntake(
          [screened(sources, sourceId: 'pubmed_major_journals', n: 1)],
          failing: ['fda_medwatch'],
        ),
        useModels: false,
      ).run();
      expect(report.status, RunStatus.succeeded);
      expect(api.displayNames, isEmpty);
      expect(desk.sources, hasLength(sources.sources.length));
      expect(desk.sources['esmo_news']!.enabled, isFalse);
      expect(desk.sources['fda_medwatch']!.consecutiveFailures, 1);
      expect(desk.sources['fda_medwatch']!.lastError, contains('503'));
      expect(desk.sources['pubmed_major_journals']!.lastItemCount, 1);
      expect(report.counts['sources_failed'], 1);
    },
  );

  test('a follow-up run reads no sources and finishes earlier work', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    final api = FakeBatchApi(goodAnswers, runningPolls: 1000);
    await nightly(
      desk,
      api,
      clock,
      items: [screened(sources, sourceId: 'pubmed_major_journals', n: 1)],
      maxWait: const Duration(minutes: 10),
    ).run();
    api.runningPolls = 0;
    var intakeCalls = 0;
    final followUp = await NightlyRun(
      desk: desk,
      sources: sources,
      intake: ({required knownUrlKeys, required knownClusterKeys}) {
        intakeCalls++;
        return fakeIntake(const [])(
          knownUrlKeys: knownUrlKeys,
          knownClusterKeys: knownClusterKeys,
        );
      },
      api: api,
      config: config,
      prompts: prompts,
      useIntake: false,
      sleep: clock.sleep,
      now: () => clock.now,
    ).run();
    expect(intakeCalls, 0);
    expect(followUp.counts.containsKey('sources_read'), isFalse);
    expect(followUp.counts['batches_collected'], 1);
    expect(followUp.counts['drafted'], 1);
  });

  test('a run that throws is recorded as failed', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    final report = await nightly(
      desk,
      FakeBatchApi(goodAnswers),
      clock,
      intake: ({required knownUrlKeys, required knownClusterKeys}) =>
          throw StateError('The source list is empty'),
    ).run();
    expect(report.status, RunStatus.failed);
    expect(report.stopReason, 'The source list is empty');
    expect(desk.runs.single.status, 'failed');
  });

  test('a run that never finished is marked failed by the next one', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    await desk.startRun();
    clock.now = clock.now.add(const Duration(hours: 8));
    await nightly(
      desk,
      FakeBatchApi(goodAnswers),
      clock,
      useModels: false,
    ).run();
    expect(desk.runs.first.status, 'failed');
    expect(desk.runs.first.stopReason, 'The run did not finish');
  });

  group('PendingBatch', () {
    test('round-trips through JSON, keeping request order', () {
      const batch = PendingBatch(
        job: AiJob.factCheck,
        name: 'batches/abc',
        estimateMicros: 1234,
        requests: [
          (key: 'z', candidateId: 'c1'),
          (key: 'a', candidateId: null),
        ],
      );
      final back = PendingBatch.fromJson('batches/abc', batch.toJson());
      expect(back.job, AiJob.factCheck);
      expect(back.estimateMicros, 1234);
      expect(back.requests, batch.requests);
    });

    test('refuses an incomplete record', () {
      expect(
        () => PendingBatch.fromJson('batches/x', {'job': 'triage'}),
        throwsFormatException,
      );
      expect(
        () => PendingBatch.fromJson('batches/x', {
          'job': 'triage',
          'estimate_micros': 1,
          'requests': [
            ['only-a-key'],
          ],
        }),
        throwsFormatException,
      );
    });
  });

  test('a redraft request is drafted again as the next version', () async {
    final clock = _Clock();
    final desk = MemoryDesk(now: () => clock.now);
    final prompts = <String>[];
    final api = FakeBatchApi((display, key, request) {
      prompts.add(request.prompt);
      return goodAnswers(display, key, request);
    });
    await nightly(
      desk,
      api,
      clock,
      items: [screened(sources, sourceId: 'pubmed_major_journals', n: 1)],
    ).run();
    expect(desk.draftRows, hasLength(1));
    expect(prompts.where((p) => p.contains('<editor_note>')), isEmpty);

    final candidate = desk.candidateRows.single;
    expect(candidate.status, CandidateStatus.drafted);

    // What the editor's public.request_redraft leaves behind.
    candidate
      ..status = CandidateStatus.awaitingDraft
      ..editorNote = 'Say how many people took part.';
    clock.now = clock.now.add(const Duration(days: 1));
    final report = await nightly(desk, api, clock).run();
    expect(report.counts['drafted'], 1, reason: report.stopReason);
    expect(desk.draftRows.map((d) => d.row['version']), [1, 2]);
    expect(candidate.status, CandidateStatus.drafted);
    expect(candidate.editorNote, isNull);
    expect(
      prompts.where(
        (p) => p.contains(
          '<editor_note>\nSay how many people took part.\n</editor_note>',
        ),
      ),
      hasLength(1),
    );
  });
}
