import 'dart:collection';

import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';

import '../ai/ai_answer_exception.dart';
import '../ai/spend_guard.dart';
import '../alerts/alert.dart';
import '../alerts/alert_desk.dart';
import '../http/cloudflare_api.dart';
import '../integrity/integrity_checker.dart';
import '../logging/public_exception.dart';
import '../storage/pipeline_stores.dart';
import '../storage/run_log.dart';
import '../storage/story_store.dart';
import '../storage/study.dart';
import '../storage/study_store.dart';
import 'decision.dart';
import 'edition_publisher.dart';
import 'editorial_desk.dart';
import 'intake.dart';
import 'stage_breaker.dart';
import 'worker_queue.dart';

/// Not a single public source answered.
final class NoSourceException implements PublicException {
  /// Creates an exception.
  const NoSourceException();

  @override
  String toString() => 'None of the public sources could be read.';
}

/// A study that is worth a card.
typedef _Candidate = ({Study study, EditorialDecision decision});

/// The outcome of trying to publish new stories, carrying any publish state
/// already computed so [EditionPublisher.refresh] does not repeat it.
typedef _PublishResult = ({int added, Edition? revised, bool? arrived});

/// Whether a waiting story is ready to publish, should wait, or is turned down.
sealed class _Readiness {
  const _Readiness();
}

final class _Ready extends _Readiness {
  const _Ready();
}

final class _Wait extends _Readiness {
  const _Wait();
}

final class _TurnDown extends _Readiness {
  const _TurnDown(this.integrity);

  final IntegrityStatus integrity;
}

/// Takes every waiting study through the seven gates and publishes what passes.
///
/// The log is public. It holds counts and the names of rules, and never a
/// title, an address, or a word from a source or an unpublished card.
final class DailyRun {
  /// Creates a run.
  ///
  /// Without a [desk] it only reads the sources. Without a [publisher] it is
  /// a rehearsal: stories go through every gate, and none is published.
  DailyRun({
    required this._runId,
    required this._stores,
    required this._intake,
    required this._integrity,
    required this._desk,
    required this._publisher,
    required this._alerts,
    required this._log,
    required this._now,
    required this._elapsed,
  });

  final String _runId;
  final PipelineStores _stores;
  final Intake _intake;
  final IntegrityChecker _integrity;
  final EditorialDesk? _desk;
  final EditionPublisher? _publisher;
  final AlertDesk _alerts;
  final StringSink _log;
  final DateTime Function() _now;
  final Duration Function() _elapsed;

  /// The workflow stops a run after 12 minutes. These limits leave time to
  /// finish a card that was started, to publish, and to confirm the file.
  static const _lastTriage = Duration(minutes: 5);
  static const _lastDraft = Duration(minutes: 8);

  static const _studiesAtOnce = studiesAtOnce;

  /// From this many failures in a row on, a source is worth a look.
  static const _worryingFailures = 3;

  final _counts = <String, int>{};
  final _reasons = <String, int>{};
  SpendDecision? _budgetStop;
  bool _hasNeurons = true;
  bool _isStageOver = false;

  /// Runs once and returns how it went.
  ///
  /// An error is written down in the run log and then thrown on.
  Future<RunStatus> run() async {
    await _stores.runs.start(_runId, JobType.daily, now: _now());
    try {
      // This comes first, so a day that fails later still deletes on time.
      _count(
        'purged',
        await _stores.studies.purgeExpiredSourceText(now: _now()),
      );
      await _readSources();
      if (_desk case final desk?) {
        final checked = await _checkIntegrity(await _nextStudies(desk));
        final studies = await _withoutRepeats(checked);
        await _write(desk, await _sort(desk, studies));
        await _reportStops(desk);
      }
      if (_publisher case final publisher?) await _publish(publisher);
    } on Object catch (error) {
      await _noteFailure(error);
      rethrow;
    }
    final status = _budgetStop == null
        ? RunStatus.succeeded
        : RunStatus.stoppedBudget;
    await _finish(status);
    return status;
  }

  void _count(String what, [int number = 1]) =>
      _counts[what] = (_counts[what] ?? 0) + number;

  /// Gate 1.
  Future<void> _readSources() async {
    final report = await _intake.run();
    report.counts.forEach(_count);
    _log.writeln(
      'Read ${report.sourceCount} sources: ${report.counts['listed']} items, '
      '${report.counts['new_studies']} new studies, '
      '${report.counts['dropped']} dropped.',
    );
    for (final MapEntry(key: id, value: failures)
        in report.troubledSources.entries) {
      final isWorrying = failures >= _worryingFailures;
      _log.writeln(
        '${isWorrying ? '::warning::' : ''}The source $id could not be read '
        'in full ($failures in a row).',
      );
    }
    if (report.isBlind) throw const NoSourceException();
  }

  /// The studies that can still be sorted today, the most pressing first.
  ///
  /// A study was fresh when it came in. If it had to wait until it is no longer
  /// news, its wait ends here.
  Future<List<Study>> _nextStudies(EditorialDesk desk) async {
    final today = CalendarDate.fromInstant(_now());
    final fresh = <Study>[];
    final stale = <({Study study, TurnedDown answer})>[];
    for (final study in await _stores.studies.pendingMetadata()) {
      final findings = checkFreshness(study.source, today: today);
      if (findings.isEmpty) {
        fresh.add(study);
      } else {
        stale.add((
          study: study,
          answer: TurnedDown.by(findings, StudyStatus.rejected),
        ));
      }
    }
    await _turnDownMany(stale);
    final selected = fresh
        .sorted(
          (a, b) => _firstDifference([
            a.tries.compareTo(b.tries),
            a.source.authority.index.compareTo(b.source.authority.index),
            b.source.publishedOn.compareTo(a.source.publishedOn),
          ]),
        )
        .take(await desk.triageCallsLeft())
        .toList();
    if (selected.isEmpty) return const [];
    final texts = await _stores.studies.sourceTexts([
      for (final study in selected) study.clusterKey,
    ]);
    return [
      for (final study in selected)
        if (texts[study.clusterKey] case final text?) study.withText(text),
    ];
  }

  static int _firstDifference(List<int> comparisons) =>
      comparisons.firstWhere((it) => it != 0, orElse: () => 0);

  /// Gate 2. A study that nobody could check stays where it is.
  Future<List<Study>> _checkIntegrity(List<Study> studies) async {
    if (studies.isEmpty) return const [];
    final reports = await _integrity.checkAll([
      for (final study in studies) study.source,
    ]);
    final clear = <Study>[];
    final checks = <StudyCheck>[];
    final quarantined = <({Study study, TurnedDown answer})>[];
    var unchecked = 0;
    for (final (index, report) in reports.indexed) {
      final study = studies[index].withCheck(report);
      final status = IntegrityStatus.of(report.signals);
      StudyDecision? decision;
      switch (status) {
        case IntegrityStatus.clear:
          clear.add(study);
        case IntegrityStatus.unavailable:
          unchecked++;
        case _:
          final answer = TurnedDown.by(
            checkIntegrity(report.signals),
            StudyStatus.quarantined,
          );
          quarantined.add((study: study, answer: answer));
          decision = StudyDecision(
            study: study,
            status: answer.status,
            reason: answer.reason,
          );
      }
      checks.add(StudyCheck(study: study, status: status, decision: decision));
    }
    await _stores.studies.recordChecks(checks, now: _now());
    _count('checked', checks.length);
    if (unchecked > 0) _count('unchecked', unchecked);
    await _recordTurnedDown(quarantined);
    return clear;
  }

  /// Turns down every paper about a trial that already has a story.
  ///
  /// This comes after gate 2, because that is where a paper without a trial
  /// number gets one.
  Future<List<Study>> _withoutRepeats(List<Study> studies) async {
    final told = await _stores.studies.knownStudyKeys({
      for (final study in studies)
        if (study.source.identifiers.nct case final nct?) trialKey(nct),
    }, now: _now());
    final others = <Study>[];
    final repeats = <({Study study, TurnedDown answer})>[];
    for (final study in studies) {
      final findings = checkDuplicates(
        study.source,
        seenUrlHashes: const {},
        seenStudyKeys: told,
      );
      if (findings.isEmpty) {
        others.add(study);
      } else {
        repeats.add((
          study: study,
          answer: TurnedDown.by(findings, StudyStatus.rejected),
        ));
      }
    }
    await _turnDownMany(repeats);
    return others;
  }

  /// Gate 3.
  Future<List<_Candidate>> _sort(
    EditorialDesk desk,
    List<Study> studies,
  ) async {
    final queue = Queue.of(studies);
    final sorted = <_Candidate>[];
    _isStageOver = false;
    await _together(() async {
      while (queue.isNotEmpty && _hasTime(_lastTriage)) {
        if (_isStageOver || desk.triageStage.isBroken) return;
        final study = queue.removeFirst();
        await _step(study, () async {
          sorted.add((study: study, decision: await desk.triage(study)));
          _count('sorted');
        });
      }
    });
    return sorted;
  }

  /// Gates 4 to 7.
  Future<void> _write(EditorialDesk desk, List<_Candidate> candidates) async {
    if (candidates.isEmpty) return;
    final queue = Queue.of(_inWritingOrder(candidates));
    // A card costs money and an audit is free but limited, so no card is
    // started that could not be audited today.
    var auditsLeft = await desk.auditsLeft();
    var inHand = 0;
    final trials = <String>{};
    _isStageOver = _budgetStop != null;
    await _together(() async {
      while (queue.isNotEmpty && inHand < auditsLeft && _hasTime(_lastDraft)) {
        if (_isStageOver || _isAnyBroken(desk)) return;
        final (:study, :decision) = queue.removeFirst();
        // Another paper about the same trial waits until tomorrow. By then it
        // is clear whether this one became a story.
        if (study.source.identifiers.nct case final nct?
            when !trials.add(nct) && !study.source.isRegulator) {
          continue;
        }
        inHand++;
        await _step(study, () async {
          final card = await desk.draft(study, decision);
          _count('drafted');
          final passed = await desk.audit(study, decision, card);
          await _stores.stories.approve(
            passed.story,
            study: study,
            audit: passed.audit,
            isLive: _publisher != null,
            now: _now(),
          );
          _count('approved');
        });
        auditsLeft = await desk.auditsLeft();
        inHand--;
      }
    });
  }

  static bool _isAnyBroken(EditorialDesk desk) => [
    desk.draftStage,
    desk.quoteStage,
    desk.editorialStage,
  ].any((stage) => stage.isBroken);

  /// The FDA first, then as many supportive care studies as an edition holds
  /// places for, then the strongest evidence, then the newest.
  static List<_Candidate> _inWritingOrder(List<_Candidate> candidates) {
    final strongest = candidates.sorted(
      (a, b) => _firstDifference([
        a.study.tries.compareTo(b.study.tries),
        b.decision.points.compareTo(a.decision.points),
        b.study.source.publishedOn.compareTo(a.study.source.publishedOn),
      ]),
    );
    final first = {
      ...strongest.where(
        (it) => it.study.source.authority == SourceAuthority.usFda,
      ),
      ...strongest
          .where((it) => it.decision.isSupportiveCare)
          .take(supportiveCarePlaces),
    };
    return [...first, ...strongest.whereNot(first.contains)];
  }

  bool _hasTime(Duration limit) {
    if (_elapsed() < limit) return true;
    if (_counts['out_of_time'] == null) {
      _count('out_of_time');
      _log.writeln(
        '::warning::The time for this run is up. The other studies wait for '
        'the next one.',
      );
    }
    return false;
  }

  /// Lets a few workers go through one queue.
  static Future<void> _together(Future<void> Function() work) =>
      Future.wait([for (var i = 0; i < _studiesAtOnce; i++) work()]);

  /// Takes one step with [study] and writes down how it ended.
  Future<void> _step(Study study, Future<void> Function() step) async {
    try {
      await step();
    } on TurnedDown catch (answer) {
      await _turnDown(study, answer);
    } on AiAnswerException catch (error) {
      _count('unanswered');
      _log.writeln('No usable answer: $error');
      if (!error.isOutage) await _tryOnceMore(study);
    } on CallCapException catch (cap) {
      _isStageOver = true;
      // The card is lost, so the study counts as tried.
      if (cap.stage == 'repair') await _tryOnceMore(study);
    } on NeuronStopException {
      _isStageOver = true;
      _hasNeurons = false;
    } on BudgetStopException catch (stop) {
      if (stop.decision == SpendDecision.overPerCallCap) {
        // This study is too long, and it would be tomorrow too.
        await _turnDown(
          study,
          TurnedDown(StudyStatus.quarantined, stop.decision.wire),
        );
      } else {
        _isStageOver = true;
        _budgetStop = stop.decision;
      }
    }
  }

  Future<void> _tryOnceMore(Study study) => study.tries == 0
      ? _stores.studies.tryLater(study)
      : _turnDown(
          study,
          const TurnedDown(StudyStatus.quarantined, 'no_usable_answer'),
        );

  Future<void> _turnDown(Study study, TurnedDown answer) async {
    await _stores.studies.decide(
      study,
      answer.status,
      now: _now(),
      reason: answer.reason,
    );
    await _recordTurnedDown([(study: study, answer: answer)]);
  }

  Future<void> _turnDownMany(
    List<({Study study, TurnedDown answer})> turnedDown,
  ) async {
    if (turnedDown.isEmpty) return;
    await _stores.studies.decideMany([
      for (final (:study, :answer) in turnedDown)
        StudyDecision(
          study: study,
          status: answer.status,
          reason: answer.reason,
        ),
    ], now: _now());
    await _recordTurnedDown(turnedDown);
  }

  Future<void> _recordTurnedDown(
    List<({Study study, TurnedDown answer})> turnedDown,
  ) async {
    final alerts = <Alert>[];
    for (final (:study, :answer) in turnedDown) {
      _count('turned_down');
      for (final reason in answer.reason.split(', ')) {
        _reasons[reason] = (_reasons[reason] ?? 0) + 1;
      }
      if (study.source.authority == SourceAuthority.usFda &&
          answer.status != StudyStatus.notNews) {
        alerts.add(
          Alert.tier1Quarantine(url: study.source.url, rules: answer.rules),
        );
      }
    }
    await _alerts.raiseAll(alerts);
  }

  /// Tells the owner about every stage that had to stop.
  Future<void> _reportStops(EditorialDesk desk) async {
    final problems = {
      for (final StageBreaker(:problem) in desk.brokenStages) problem,
      if (!_hasNeurons) PipelineProblem.neuronSoftStop,
    };
    final SpendBudgetGuard(:caps, spentThisMonthMicroUsd: spent) = desk.budget;
    final month = '${CalendarDate.fromInstant(_now())}'.substring(0, 7);
    final alerts = [
      for (final problem in problems) Alert.pipelineHealth(problem),
      if (caps.isAtWarning(spent))
        Alert.spendWarning(month: month, spentMicroUsd: spent, caps: caps),
    ];
    switch (_budgetStop) {
      case null:
        break;
      case SpendDecision.overMonthlyCap:
        alerts.add(
          Alert.spendHalted(month: month, spentMicroUsd: spent, caps: caps),
        );
      case final stop:
        _log.writeln(
          '::warning::The spending guard stopped the calls to Gemini '
          '(${stop.wire}).',
        );
    }
    await _alerts.raiseAll(alerts);
  }

  /// Gate 7: puts the day's edition together and publishes it.
  ///
  /// On a day without a new story the live edition stays as it is, unless a
  /// retraction or a correction has not reached it yet.
  Future<void> _publish(EditionPublisher publisher) async {
    try {
      final latest = await _stores.stories.latest();
      final result = await _publishNew(publisher, latest);
      if (result.added > 0) {
        _count('published', result.added);
      } else if (latest != null &&
          await publisher.refresh(
            latest: latest,
            revised: result.revised,
            arrived: result.arrived,
          )) {
        _count('refreshed');
      }
    } on ReadBackException {
      await _alerts.raise(Alert.pipelineHealth(PipelineProblem.readBackFailed));
      rethrow;
    }
  }

  /// Publishes the stories that are ready and returns how many are new along
  /// with any publish state already computed for [latest].
  Future<_PublishResult> _publishNew(
    EditionPublisher publisher,
    SignedEdition? latest,
  ) async {
    final stories = _stores.stories;
    final today = CalendarDate.fromInstant(_now());
    final waiting = await stories.waiting();
    final outcomes = List<_Readiness>.filled(waiting.length, const _Ready());
    final overnightIndexes = <int>[];
    for (final (index, it) in waiting.indexed) {
      if (it.approvedOn == today) continue;
      final Story(:primarySource, :evidenceStage) = it.story;
      final isOld = checkAge(
        primarySource.publishedOn,
        isReview: const {
          EvidenceStage.clinicalGuideline,
          EvidenceStage.systematicReview,
        }.contains(evidenceStage),
        today: today,
      ).isNotEmpty;
      if (isOld) {
        outcomes[index] = const _TurnDown(IntegrityStatus.clear);
      } else {
        overnightIndexes.add(index);
      }
    }
    if (overnightIndexes.isNotEmpty) {
      final overnightSignals = await _integrity.signalsForAll([
        for (final index in overnightIndexes)
          waiting[index].story.primarySource.identifiers,
      ]);
      for (final (pos, index) in overnightIndexes.indexed) {
        final status = IntegrityStatus.of(overnightSignals[pos]);
        outcomes[index] = switch (status) {
          IntegrityStatus.unavailable => const _Wait(),
          IntegrityStatus.clear => const _Ready(),
          _ => _TurnDown(status),
        };
      }
    }
    final approved = <Story>[];
    final turnedDown = <StoryTurnDown>[];
    for (final (index, it) in waiting.indexed) {
      switch (outcomes[index]) {
        case _Ready():
          approved.add(it.story);
        case _Wait():
          break;
        case _TurnDown(:final integrity):
          turnedDown.add(StoryTurnDown(story: it, integrity: integrity));
      }
    }
    if (turnedDown.isNotEmpty) {
      await stories.turnDownMany(turnedDown, now: _now());
      _count('turned_down', turnedDown.length);
    }
    final latestEdition = latest?.edition;
    // The stories of an edition that never reached readers come with this one.
    bool? arrived;
    final isOpen = switch (latest) {
      null => false,
      final current when current.edition.editionDate == today => true,
      final current => !(arrived = await publisher.hasArrived(latest: current)),
    };
    final revised = isOpen ? await stories.revise(latest!.edition) : null;
    final alreadyLive = revised?.stories ?? const <Story>[];
    final chosen = selectStories(approved: approved, alreadyLive: alreadyLive);
    final added = chosen.skip(alreadyLive.length).toList();
    if (added.isEmpty) {
      return (added: 0, revised: revised, arrived: arrived);
    }

    final edition = Edition(
      editionDate: today,
      publishedAt: publishTimeAfter(latestEdition, _now()),
      stories: chosen,
      retractedIds: revised?.retractedIds ?? await stories.retractedIds(),
    );
    final problems = checkEdition(
      edition,
      // A story of the same morning keeps its place, so the places that are
      // held for supportive care count only for what is added now.
      waiting: added.every((story) => story.isSupportiveCare)
          ? const []
          : [...approved.whereNot(chosen.contains)],
    );
    if (problems.isNotEmpty) throw StateError(problems.first.message);
    await publisher.publish(edition);
    return (added: added.length, revised: revised, arrived: arrived);
  }

  Future<void> _finish(RunStatus status, {String? problem}) async {
    int count(String what) => _counts[what] ?? 0;
    final costMicroUsd = _desk?.budget.spentByRunMicroUsd ?? 0;
    final neurons = _desk?.neurons.usedByRunNeurons ?? 0;
    if (_desk != null) {
      _log.writeln(
        'Checked ${count('checked')} studies, chose ${count('sorted')}, wrote '
        '${count('drafted')} cards, approved ${count('approved')}.',
      );
      if (count('unchecked') > 0) {
        _log.writeln(
          'Left ${count('unchecked')} studies for tomorrow, because a '
          'registry did not answer.',
        );
      }
      for (final MapEntry(key: reason, value: number) in _reasons.entries) {
        _log.writeln('Turned down for $reason: $number.');
      }
      if (status != RunStatus.failed) {
        _log.writeln(switch (count('published')) {
          _ when _publisher == null =>
            'This was a rehearsal, so nothing was published.',
          0 when count('refreshed') > 0 =>
            'Nothing new was published. The live edition was brought up to '
                'date.',
          0 => 'Nothing new was published. The live edition stays.',
          final number => 'Published $number new stories.',
        });
      }
      _log.writeln(
        'Used ${formatMicroUsd(costMicroUsd)} and $neurons Neurons.',
      );
    }
    await _stores.runs.finish(
      _runId,
      status,
      now: _now(),
      counts: _counts,
      geminiMicroUsd: costMicroUsd,
      neurons: neurons,
      problem: problem,
    );
  }

  Future<void> _noteFailure(Object error) async {
    try {
      final earlier = await _stores.runs.failuresInARow(
        JobType.daily,
        except: _runId,
      );
      await _finish(RunStatus.failed, problem: '${error.runtimeType}');
      if (earlier > 0) {
        await _alerts.raise(
          Alert.pipelineHealth(PipelineProblem.repeatedFailure),
        );
      }
    } on CloudflareException {
      // Without the database nothing can be written down. The first error
      // still ends the run and shows up in the log.
      _log.writeln('::warning::The failed run could not be written down.');
    }
  }
}
