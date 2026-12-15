/// Story credits: what each source's terms ask readers to be told.
library;

import 'package:chairside_model/chairside_model.dart';

import '../sources/source_config.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// A date written for readers, for example `14 December 2026`.
String readableDate(CalendarDate date) =>
    '${date.day} ${_months[date.month - 1]} ${date.year}';

/// The credit printed under a story's source link, or null when the
/// source's terms ask for none.
///
/// ClinicalTrials.gov asks users to attribute it, show when a record was
/// processed and say that the information was changed. So whenever a story
/// draws on a trial record (because the source is the registry, or because
/// registry details were added to the candidate), the credit names the
/// record and the UTC date it was read, and says the text is a summary.
/// Other sources contribute their fixed credit from config/sources.json.
///
/// Throws [ArgumentError] if the result would be longer than the edition
/// format allows.
String? storyCredit({
  required SourceConfig source,
  String? nct,
  DateTime? registryReadAt,
}) {
  final parts = <String>[];
  final trial = nct != null && registryReadAt != null
      ? 'Trial details from ClinicalTrials.gov record $nct, read on '
            '${readableDate(CalendarDate.ofUtc(registryReadAt))}'
            ', summarized by Chairside.'
      : null;
  if (source.adapter == AdapterKind.clinicalTrials) {
    parts.add(trial ?? source.credit ?? 'Source: ClinicalTrials.gov.');
  } else {
    if (source.credit case final credit?) parts.add(credit);
    if (trial != null) parts.add(trial);
  }
  if (parts.isEmpty) return null;
  final credit = parts.join(' ');
  if (credit.runes.length > maxCreditLength) {
    throw ArgumentError.value(
      credit,
      'credit',
      'is longer than $maxCreditLength characters',
    );
  }
  return credit;
}
