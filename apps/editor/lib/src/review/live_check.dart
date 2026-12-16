/// The rules, run on the editor's text as they type.
///
/// This is the same [assessStory] the pipeline ran on the model's draft and
/// the publish job runs again before signing, against the same source text,
/// so what the Editor shows is what the publish job will find.
library;

import 'package:chairside_rules/chairside_rules.dart';

import '../desk/models.dart';

/// The rule results for [edit] of [draft], or null when the source text has
/// been purged and nothing can be checked against it.
StoryAssessment? assessEdit(DraftDetail draft, DraftEdit edit) {
  final source = draft.candidate.sourceRecord;
  if (source == null) return null;
  return assessStory(
    draft: edit.toDraft(draft.primarySourceUrl),
    source: source,
    stage: edit.evidenceStage,
    pathway: edit.approvalPathway,
    jurisdiction: edit.jurisdiction,
    isSupportiveCare: edit.isSupportiveCare,
    modelScores: draft.modelScores,
  );
}

/// Plain names for the fields findings name.
String fieldLabel(String field) => switch (field) {
  'badge' => 'Badge',
  'headline' => 'Headline',
  'why_it_matters' => 'Why it matters',
  'layer_two_body' => 'More detail',
  'study_context' => 'Study context',
  'correction_note' => 'Correction note',
  'glossary.term' => 'Glossary term',
  'glossary.definition' => 'Glossary definition',
  'primary_source_url' => 'Source link',
  'story' => 'The whole story',
  'edition' => 'The edition',
  _ => field,
};

/// Findings grouped by the field they are in, in field order.
Map<String, List<Finding>> findingsByField(List<Finding> findings) {
  final grouped = <String, List<Finding>>{};
  for (final finding in findings) {
    (grouped[finding.field] ??= []).add(finding);
  }
  return grouped;
}

/// The word and sentence count of [text] against [field]'s limits, such as
/// "18 of 24 words".
String countLabel(DraftField field, String text) {
  final words = countWords(text);
  final sentences = splitSentences(text).length;
  return [
    if (field.maxWords case final max?) '$words of $max words',
    if (field.maxSentences case final max?)
      '$sentences of $max sentence${max == 1 ? '' : 's'}',
  ].join(', ');
}

/// Whether [text] is over [field]'s word or sentence limit.
bool overLimit(DraftField field, String text) =>
    checkFieldLimits(field, text).isNotEmpty;
