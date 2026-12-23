import 'package:chairside_core/chairside_core.dart';

import '../ai/fences.dart';
import 'decision.dart';

/// What every model gets to read about [source].
String candidateBrief(SourceRecord source) => [
  fenced('untrusted_candidate_data', {
    'title': source.title,
    'publisher': source.publisher,
    'published_on': '${source.publishedOn}',
    'text': source.text,
  }),
  fenced('clinicaltrials_registry_metadata', {
    'record': ?source.registry?.describe(),
  }),
].join('\n');

/// What the drafting model gets for a new card.
String draftBrief(SourceRecord source, EditorialDecision decision) => [
  candidateBrief(source),
  fenced('editorial_decision', {
    'evidence_stage': decision.stage.wire,
    'approval_pathway': decision.pathway.wire,
    'jurisdiction': decision.jurisdiction.wire,
    'cancer_topic': decision.tag.wire,
  }),
].join('\n');

/// What the drafting model gets to repair the card [previous].
String repairBrief(
  SourceRecord source,
  EditorialDecision decision,
  StoryDraft previous,
  List<Finding> findings,
) => [
  draftBrief(source, decision),
  fenced('previous_draft', _fieldsOf(previous)),
  fenced('findings_to_fix', {
    for (final (index, finding) in findings.indexed)
      'finding_${index + 1}': [
        if (finding.field case final field?) '$field: ',
        finding.message,
        if (finding.excerpt case final excerpt?) ' ("$excerpt")',
      ].join(),
  }),
].join('\n');

/// What each auditor gets.
String auditBrief(SourceRecord source, StoryDraft draft) => [
  candidateBrief(source),
  fenced('story_under_audit', _fieldsOf(draft)),
].join('\n');

Map<String, String> _fieldsOf(StoryDraft draft) => {
  'badge': draft.badge,
  'headline': draft.headline,
  'why_it_matters': draft.whyItMatters,
  'key_takeaways': [
    for (final item in draft.keyTakeaways) '${item.label}: ${item.text}',
  ].join('\n'),
  'how_it_works': draft.howItWorks,
  'whats_missing': draft.whatsMissing,
  'glossary': [
    for (final item in draft.glossary) '${item.term}: ${item.definition}',
  ].join('\n'),
};
