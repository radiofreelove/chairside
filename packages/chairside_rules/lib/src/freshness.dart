/// Freshness windows for candidates.
library;

import 'package:chairside_model/chairside_model.dart';

/// Most items must be at most this many days old.
const int standardFreshnessDays = 30;

/// Guidelines, Cochrane reviews and other systematic reviews may be this
/// old.
const int reviewFreshnessDays = 90;

final _reviewWords = RegExp(
  r'\b(?:guidelines?|cochrane|systematic reviews?|meta-analys[ie]s|'
  r'metaanalys[ie]s|consensus statement|practice parameter)\b',
  caseSensitive: false,
);

/// The freshness window in days. The longer window applies when the
/// evidence stage is a guideline or systematic review, or, before triage
/// has set a stage, when the title or publisher names one.
int freshnessWindowDays({
  EvidenceStage? stage,
  String title = '',
  String publisher = '',
}) {
  if (stage == EvidenceStage.clinicalGuideline ||
      stage == EvidenceStage.systematicReview) {
    return reviewFreshnessDays;
  }
  if (stage == null && _reviewWords.hasMatch('$title\n$publisher')) {
    return reviewFreshnessDays;
  }
  return standardFreshnessDays;
}

/// Whether an item published on [publishedOn] is fresh on [today].
///
/// A date one day in the future is allowed, because sources date items in
/// their own time zone.
bool isFresh({
  required CalendarDate publishedOn,
  required CalendarDate today,
  required int windowDays,
}) {
  final age = publishedOn.daysUntil(today);
  return age >= -1 && age <= windowDays;
}
