import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';

/// The credit line of a story about [source], or null when nobody asks for
/// one.
///
/// Facts from the trial registry have their own terms, whichever source the
/// study came from. [readOn] is the day on which they were read.
String? creditFor(
  SourceRecord source, {
  required SourceRegistry sources,
  required CalendarDate readOn,
}) {
  final nct = source.registry?.nct ?? source.identifiers.nct;
  final trials = sources.sources.firstWhereOrNull(
    (it) => it.adapter == SourceAdapter.clinicalTrials,
  );
  final credits = {
    ?sources[source.sourceId]?.credit,
    if (source.registry != null) ?trials?.credit,
  };
  if (credits.isEmpty) return null;
  return credits
      .join(' ')
      .replaceAll('{nct}', nct ?? '')
      .replaceAll('{read_on}', '$readOn');
}
