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
}) {
  final age = today.differenceInDays(source.publishedOn);
  final limit = isGuidelineOrReview(source) ? maxReviewAgeDays : maxAgeDays;
  return [
    if (age > limit)
      Finding(
        RuleId.freshnessStale,
        'The record is $age days old. The limit is $limit.',
        excerpt: '${source.publishedOn}',
      ),
    if (age < -maxFutureDays)
      Finding(
        RuleId.freshnessFutureDate,
        'The record is dated ${-age} days in the future.',
        excerpt: '${source.publishedOn}',
      ),
  ];
}

/// Whether [source] is a practice guideline or a systematic review.
bool isGuidelineOrReview(SourceRecord source) =>
    source.sourceId == 'pubmed_cochrane' ||
    source.publicationTypes.any(
      (type) => _reviewTypes.contains(type.toLowerCase()),
    ) ||
    _reviewTitle.hasMatch(source.title);

const _reviewTypes = {
  'guideline',
  'practice guideline',
  'consensus development conference',
  'systematic review',
  'meta-analysis',
  'network meta-analysis',
};
final _reviewTitle = RegExp(
  r'\bguidelines?\b|\bsystematic review\b|\bmeta-analysis\b',
  caseSensitive: false,
);
