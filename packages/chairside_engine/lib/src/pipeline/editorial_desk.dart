import 'dart:math' as math;

import 'package:chairside_core/chairside_core.dart';

import '../ai/ai_models.dart';
import '../ai/answers.dart';
import '../ai/gemini_helium.dart';
import '../ai/prompt_contract.dart';
import '../ai/spend_guard.dart';
import '../ai/workers_ai.dart';
import '../alerts/alert.dart';
import '../storage/study.dart';
import 'briefs.dart';
import 'decision.dart';
import 'stage_breaker.dart';

/// The most new cards that one day writes. Repairs come on top.
const maxDraftsPerDay = 10;

/// A card that passed every rule in code, with the writer's own scores.
typedef CheckedCard = ({StoryDraft draft, StoryScores ownScores});

/// A story that passed every gate, with the private record of how.
typedef PassedStory = ({Story story, Map<String, Object?> audit});

/// Gates 3 to 7 for one study: sorts it, writes a card, checks the card with
/// code, has it audited by two other companies' models, and scores it.
///
/// Every gate can only say no. A [TurnedDown] ends the study's way.
final class EditorialDesk {
  /// Creates a desk.
  EditorialDesk({
    required this._models,
    required this._prompts,
    required this._gemini,
    required this._auditors,
    required this._creditOf,
    required this._newId,
    required this._now,
  });

  final AiModels _models;
  final PromptContracts _prompts;
  final GeminiHelium _gemini;
  final WorkersAi _auditors;
  final String? Function(SourceRecord source) _creditOf;
  final String Function() _newId;
  final DateTime Function() _now;

  /// Watches the triage calls.
  final triageStage = StageBreaker(PipelineProblem.geminiAnswers);

  /// Watches the drafts and repairs.
  final draftStage = StageBreaker(PipelineProblem.geminiAnswers);

  /// Watches the quote auditor.
  final quoteStage = StageBreaker(PipelineProblem.auditorAnswers);

  /// Watches the editorial auditor.
  final editorialStage = StageBreaker(PipelineProblem.auditorAnswers);

  /// The stages that are over for this run.
  List<StageBreaker> get brokenStages => [
    for (final stage in [triageStage, draftStage, quoteStage, editorialStage])
      if (stage.isBroken) stage,
  ];

  /// The guard of everything that costs money.
  SpendBudgetGuard get budget => _gemini.guard;

  /// The guard of the free daily quota for audits.
  NeuronBudgetGuard get neurons => _auditors.guard;

  /// How many more studies can be sorted today.
  Future<int> triageCallsLeft() =>
      budget.callsLeft(role: _models.triage, stage: 'triage');

  /// How many more cards both auditors can read today.
  Future<int> auditsLeft() async => math.min(
    await neurons.callsLeft(_models.quoteAuditor),
    await neurons.callsLeft(_models.editorialAuditor),
  );

  /// Gate 3: decides what kind of news [study] is.
  Future<EditorialDecision> triage(Study study) async {
    final answer = await triageStage.watch(
      () => _gemini.ask(
        role: _models.triage,
        stage: 'triage',
        prompt: _prompts.triage,
        input: candidateBrief(study.source),
        read: TriageAnswer.fromJson,
      ),
    );
    return settleDecision(answer, study.source);
  }

  /// Gates 4 and 5: writes a card and repairs it once if a rule is broken.
  Future<CheckedCard> draft(Study study, EditorialDecision decision) async {
    final source = study.source;
    final (card, findings) = await _writeCard(
      source,
      decision,
      input: draftBrief(source, decision),
      stage: 'draft',
      stageCap: maxDraftsPerDay,
    );
    if (findings.isEmpty) return card;
    final (repaired, left) = await _writeCard(
      source,
      decision,
      input: repairBrief(source, decision, card.draft, findings),
      stage: 'repair',
    );
    _stopAt(left, StudyStatus.rejected);
    return repaired;
  }

  /// Gates 6 and 7: has the [card] audited and scored.
  Future<PassedStory> audit(
    Study study,
    EditorialDecision decision,
    CheckedCard card,
  ) async {
    final source = study.source;
    final (:draft, :ownScores) = card;
    final audit = await _askAuditors(source, draft);

    final scores = StoryScores.lowest([
      codeScores(
        draft,
        source,
        stage: decision.stage,
        pathway: decision.pathway,
        randomized: decision.randomized,
        isSupportiveCare: decision.isSupportiveCare,
      ),
      ownScores,
      audit.verdict.scores,
    ]);
    _stopAt(checkScoreGate(scores), StudyStatus.rejected);

    final facts = audit.claims.where(
      (claim) => claim.category == ClaimCategory.sourceClaim,
    );
    return (
      story: Story(
        id: _newId(),
        cancerTag: decision.tag,
        evidenceStage: decision.stage,
        jurisdiction: decision.jurisdiction,
        approvalPathway: decision.pathway,
        isSupportiveCare: decision.isSupportiveCare,
        badge: draft.badge,
        headline: draft.headline,
        whyItMatters: draft.whyItMatters,
        keyTakeaways: draft.keyTakeaways,
        howItWorks: draft.howItWorks,
        whatsMissing: draft.whatsMissing,
        glossary: draft.glossary,
        primarySource: PrimarySource(
          title: source.title,
          publisher: source.publisher,
          url: draft.sourceUrl,
          publishedOn: source.publishedOn,
          credit: _creditOf(source),
          identifiers: source.identifiers,
        ),
        audit: AuditStamp(
          rulesPassed: RuleId.values.length,
          compositeScore: scores.composite,
          verifiedClaims: facts.length,
          drafterModel: _models.draft.modelId,
          auditorModels: audit.modelIds,
        ),
        correctionNote: null,
        updatedAt: _now(),
      ),
      audit: {
        'prompts': [
          _prompts.draft.stamp,
          _prompts.quoteAudit.stamp,
          _prompts.editorialAudit.stamp,
        ],
        'scores': scores.toJson(),
        'claims': [
          for (final claim in audit.claims)
            claim.toJson()..remove('source_quote'),
        ],
        'verdict': audit.verdict.toJson(),
        'quotes': [for (final claim in audit.claims) claim.sourceQuote],
      },
    );
  }

  Future<(CheckedCard, List<Finding>)> _writeCard(
    SourceRecord source,
    EditorialDecision decision, {
    required String input,
    required String stage,
    int? stageCap,
  }) async {
    final answer = await draftStage.watch(
      () => _gemini.ask(
        role: _models.draft,
        stage: stage,
        prompt: _prompts.draft,
        input: input,
        read: DraftAnswer.fromJson,
        stageCap: stageCap,
      ),
    );
    final draft = answer.toDraft(
      badge: badgeFor(
        source,
        stage: decision.stage,
        jurisdiction: decision.jurisdiction,
        pathway: decision.pathway,
        topic: answer.topic,
      ),
      sourceUrl: source.url,
    );
    return (
      (draft: draft, ownScores: answer.scores),
      checkDraft(draft, source),
    );
  }

  /// Asks both auditors at the same time. Both must agree.
  Future<
    ({
      List<AuditedClaim> claims,
      EditorialVerdict verdict,
      List<String> modelIds,
    })
  >
  _askAuditors(SourceRecord source, StoryDraft draft) async {
    final input = auditBrief(source, draft);
    final quotes = quoteStage.watch(
      () => _auditors.ask(
        role: _models.quoteAuditor,
        prompt: _prompts.quoteAudit,
        input: input,
        read: quoteAuditFromJson,
      ),
    );
    final editorial = editorialStage.watch(
      () => _auditors.ask(
        role: _models.editorialAuditor,
        prompt: _prompts.editorialAudit,
        input: input,
        read: verdictFromJson,
      ),
    );
    // Both calls are already counted, so both are always waited for.
    await Future.wait([quotes, editorial]);
    final (modelId: quoteModel, value: claims) = await quotes;
    final (modelId: editorialModel, value: verdict) = await editorial;
    _stopAt([
      ...checkVerbatimQuotes(claims, source),
      ...checkAuditorConsensus(claims: claims, verdict: verdict),
    ], StudyStatus.quarantined);
    return (
      claims: claims,
      verdict: verdict,
      modelIds: [quoteModel, editorialModel],
    );
  }

  static void _stopAt(List<Finding> findings, StudyStatus status) {
    if (findings.isNotEmpty) throw TurnedDown.by(findings, status);
  }
}
