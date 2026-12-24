import '../model/calendar_date.dart';
import 'findings.dart';
import 'source_record.dart';

/// How many days an ordinary record stays news.
const maxAgeDays = 30;

/// How many days a guideline or systematic review stays news.
const maxReviewAgeDays = 90;

/// How many days ahead a date may be, to allow for time zones.
const maxFutureDays = 1;

/// Checks that [source] is recent and not dated in the future.
List<Finding> checkFreshness(
  SourceRecord source, {
  required CalendarDate today,
}) => checkAge(
  source.publishedOn,
  isReview: isGuidelineOrReview(source),
  today: today,
);

/// Checks that something from [publishedOn] is still news [today].
///
/// A guideline or a review of trials stays news for longer.
List<Finding> checkAge(
  CalendarDate publishedOn, {
  required bool isReview,
  required CalendarDate today,
}) {
  final age = today.differenceInDays(publishedOn);
  final limit = isReview ? maxReviewAgeDays : maxAgeDays;
  return [
    if (age > limit)
      Finding(
        RuleId.freshnessStale,
        'The record is $age days old. The limit is $limit.',
        excerpt: '$publishedOn',
      ),
    if (age < -maxFutureDays)
      Finding(
        RuleId.freshnessFutureDate,
        'The record is dated ${-age} days in the future.',
        excerpt: '$publishedOn',
      ),
  ];
}

/// Whether [source] is a practice guideline or a systematic review.
bool isGuidelineOrReview(SourceRecord source) =>
    isGuideline(source) || isSystematicReview(source);

/// Whether [source] gives recommendations for practice.
bool isGuideline(SourceRecord source) =>
    _hasType(source, _guidelineTypes) ||
    (_guidelineTitle.hasMatch(source.title) &&
        !_notAGuidelineTitle.hasMatch(source.title));

/// Whether [source] sums up several trials by a set method.
bool isSystematicReview(SourceRecord source) =>
    source.sourceId == 'pubmed_cochrane' ||
    _hasType(source, _reviewTypes) ||
    _reviewTitle.hasMatch(source.title);

bool _hasType(SourceRecord source, Set<String> types) =>
    source.publicationTypes.any((type) => types.contains(type.toLowerCase()));

const _guidelineTypes = {
  'guideline',
  'practice guideline',
  'consensus development conference',
};
const _reviewTypes = {
  'systematic review',
  'meta-analysis',
  'network meta-analysis',
};
final _guidelineTitle = RegExp(
  r'\bguidelines?\b(?![ -](?:concordant|recommended|directed|adherent|based|'
  r'informed|adherence|concordance|compliance))',
  caseSensitive: false,
);
final _notAGuidelineTitle = RegExp(
  r'\b(?:retrospective|cohort|case-control|cross-sectional|observational|'
  r'survey|adherence to|compliance with|concordance with|'
  r'phase (?:[1-4]|I{1,3}|IV))\b',
  caseSensitive: false,
);
final _reviewTitle = RegExp(
  r'\bsystematic review\b|\bmeta-analysis\b',
  caseSensitive: false,
);
