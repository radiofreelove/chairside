/// Checking one passage of reader text against a source: the draft rules a
/// person can try by hand with `dart run bin/check.dart`, and the worked
/// examples on the wiki's Rules explained page.
library;

import 'findings.dart';
import 'grounding.dart';
import 'language.dart';
import 'limits.dart';

/// Runs the draft rules that apply to one passage of [field]: its word and
/// sentence limits, every language rule, the headline rule when [field] is
/// the headline, and every grounding rule against [source].
///
/// The source URL rule needs a whole draft and is not run. The result is
/// the same as [validateDraft] reports for that field.
List<Finding> checkPassage(
  String text,
  String source, {
  DraftField field = DraftField.whyItMatters,
}) => [
  ...checkFieldLimits(field, text),
  ...checkLanguage(field.wire, text),
  if (field == DraftField.headline) ...checkOmnibusHeadline(text),
  ...checkGrounding({field: text}, source),
];

/// The invented source on the wiki's Rules explained page. It describes no
/// real study.
const String exampleSource =
    'Median progression-free survival was 11.2 months with osimertinib and '
    '7.9 months with placebo (hazard ratio 0.72). Overall survival data '
    'were immature at the time of analysis. Osimertinib was worse than '
    'placebo on quality of life.';

/// The example sentences on the Rules explained page, in page order. Each
/// is checked as the first layer of a story (`why_it_matters`) against
/// [exampleSource]; test/passage_test.dart holds the result for each.
const List<String> exampleSentences = [
  'Osimertinib cut the risk of progression by 30 percent.',
  'Osimertinib lowered the relative risk of progression by 28 percent '
      '(hazard ratio 0.72).',
  'Progression-free survival was 11.2 months with osimertinib and 7.9 '
      'months with placebo, a 28 percent lower relative risk of progression '
      '(hazard ratio 0.72).',
  'Overall survival was 11.2 months with osimertinib.',
  'People on osimertinib lived longer.',
  'It is not yet known whether people live longer.',
  'Osimertinib versus gefitinib slowed growth by 3.3 months.',
  'Osimertinib was better than placebo on quality of life.',
  'A breakthrough in the fight against lung cancer.',
  'The medicine eased breakthrough pain.',
  'Infection-fighting white blood cells recovered sooner.',
];
