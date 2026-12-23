import 'package:chairside_core/chairside_core.dart';

import '../json/json_at.dart';
import 'html_text.dart';
import 'identifiers.dart';
import 'journal_name.dart';
import 'pubmed.dart';
import 'source_visit.dart';

/// Searches Europe PMC and reads the titles and abstracts it finds.
Future<List<ListedItem>> listEuropePmcRecords(
  SourceVisit visit, {
  required CalendarDate today,
}) async {
  final source = visit.source;
  final from = today.addDays(-(source.windowDays ?? 0));
  final answer = await visit.getJson(
    source.endpoint.replace(
      queryParameters: {
        ...source.parameters,
        'query': '(${source.query}) AND FIRST_PDATE:[$from TO $today]',
        'resultType': 'core',
        'format': 'json',
        'pageSize': '${source.maxItems}',
        'sort': 'FIRST_PDATE_D desc',
      },
    ),
  );
  final results = jsonAt<List<Object?>>(answer, 'resultList.result');
  if (results == null) visit.failShape();
  return [
    for (final result in results)
      if (_recordFrom(result, visit) case final record?)
        ListedItem(record: record),
  ];
}

SourceRecord? _recordFrom(Object? result, SourceVisit visit) {
  final title = withoutFinalPeriod(plainText(jsonAt(result, 'title') ?? ''));
  final text = plainText(jsonAt(result, 'abstractText') ?? '');
  final date = CalendarDate.tryParse(
    jsonAt(result, 'firstPublicationDate') ?? '',
  );
  final doi = jsonAt<String>(result, 'doi');
  final pmid = jsonAt<String>(result, 'pmid');
  final url = doi != null
      ? doiUrl(doi)
      : pmid != null
      ? 'https://europepmc.org/article/MED/$pmid'
      : null;
  if (title.isEmpty || text.isEmpty || date == null || url == null) return null;
  return visit.record(
    title: title,
    text: shorten(text, visit.source.maxTextCharacters),
    url: url,
    publishedOn: date,
    publisher: journalName(jsonAt(result, 'journalInfo.journal.title') ?? ''),
    publicationTypes: jsonTextsAt(result, 'pubTypeList.pubType'),
    identifiers: SourceIdentifiers(
      doi: doi,
      nct: onlyTrialIn(text),
      pmid: pmid,
    ),
  );
}
