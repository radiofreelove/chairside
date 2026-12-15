/// ClinicalTrials.gov API v2 study search.
library;

import '../fetched_item.dart';
import '../registry/ct_study.dart';
import '../sources/source_config.dart';
import 'adapter.dart';

/// Finds studies whose results were first posted recently.
///
/// The record text is public: ClinicalTrials.gov is a U.S. Government
/// database. Its terms ask users to attribute the data to ClinicalTrials.gov
/// and say when it was processed; each story cites the record itself.
final class ClinicalTrialsAdapter implements SourceAdapter {
  const ClinicalTrialsAdapter();

  @override
  Future<List<FetchedItem>> fetch(
    SourceConfig source,
    AdapterContext context,
  ) async {
    final from = context.today.addDays(-source.queryInt('days', 10));
    final phases = source.queryList('phases');
    final phaseFilter = phases.isEmpty
        ? ''
        : ' AND (${phases.map((p) => 'AREA[Phase]$p').join(' OR ')})';
    final result = await context.fetcher.get(
      source.url.replace(
        queryParameters: {
          'query.cond': source.queryString('condition'),
          'filter.advanced':
              'AREA[ResultsFirstPostDate]RANGE[$from,MAX]$phaseFilter',
          'sort': 'ResultsFirstPostDate:desc',
          'pageSize': '${source.maxItems}',
          'fields': ctStudyFields.join(','),
          'format': 'json',
        },
      ),
      accept: 'application/json',
    );
    return newestFirst(
      parseClinicalTrials(source, result.jsonObject),
      source.maxItems,
    );
  }
}

/// Parses a study search response. Exposed for tests.
List<FetchedItem> parseClinicalTrials(
  SourceConfig source,
  Map<String, Object?> json,
) {
  final studies = json['studies'];
  if (studies is! List<Object?>) {
    throw AdapterException(source.id, 'No studies list');
  }
  return [
    for (final entry in studies.whereType<Map<String, Object?>>())
      if (CtStudy.fromJson(entry) case final study?)
        FetchedItem(
          source: source,
          url: study.url,
          title: study.title,
          publicText: study.toPublicText(),
          publisher: 'ClinicalTrials.gov',
          publishedOn: study.resultsFirstPosted,
          nct: study.nct,
          registryMetadata: study.toRegistryMetadata(),
        ),
  ];
}
