/// Europe PMC's REST search.
library;

import '../fetched_item.dart';
import '../sources/source_config.dart';
import '../text/html_text.dart';
import 'adapter.dart';

/// Searches Europe PMC for recent articles. Keeps titles and abstracts only;
/// the source's license tier is abstract-only whatever each article's
/// license says, because Europe PMC's own copyright page could not be read.
final class EuropePmcAdapter implements SourceAdapter {
  const EuropePmcAdapter();

  @override
  Future<List<FetchedItem>> fetch(
    SourceConfig source,
    AdapterContext context,
  ) async {
    final from = context.today.addDays(-source.queryInt('days', 10));
    final query =
        '(${source.queryString('term')}) AND '
        'FIRST_PDATE:[$from TO ${context.today}]';
    final result = await context.fetcher.get(
      source.url.replace(
        queryParameters: {
          'query': query,
          'format': 'json',
          'resultType': 'core',
          'pageSize': '${source.maxItems}',
          'sort': 'FIRST_PDATE_D desc',
        },
      ),
      accept: 'application/json',
    );
    return newestFirst(
      parseEuropePmc(source, result.jsonObject),
      source.maxItems,
    );
  }
}

/// Parses a Europe PMC search response. Exposed for tests.
List<FetchedItem> parseEuropePmc(
  SourceConfig source,
  Map<String, Object?> json,
) {
  final list = json['resultList'];
  final results = list is Map<String, Object?> ? list['result'] : null;
  if (results is! List<Object?>) {
    throw AdapterException(source.id, 'No result list');
  }
  final items = <FetchedItem>[];
  for (final entry in results.whereType<Map<String, Object?>>()) {
    final id = _text(entry['id']);
    final origin = _text(entry['source']);
    final title = tidyText(fragmentText(_text(entry['title']) ?? ''));
    if (id == null || origin == null || title.isEmpty) continue;
    final pmid = _text(entry['pmid']);
    final doi = _text(entry['doi']);
    final journalInfo = entry['journalInfo'];
    final journal = journalInfo is Map<String, Object?>
        ? journalInfo['journal']
        : null;
    final types = entry['pubTypeList'];
    final typeList = types is Map<String, Object?> ? types['pubType'] : null;
    items.add(
      FetchedItem(
        source: source,
        url: pmid != null
            ? 'https://europepmc.org/article/MED/$pmid'
            : 'https://europepmc.org/article/$origin/$id',
        title: title.replaceAll('\n', ' '),
        publicText: fragmentText(_text(entry['abstractText']) ?? ''),
        publisher: journal is Map<String, Object?>
            ? _text(journal['isoabbreviation']) ?? _text(journal['title'])
            : _text(entry['journalTitle']),
        publishedOn: parseSourceDate(_text(entry['firstPublicationDate'])),
        doi: doi != null && RegExp(r'^10\.\d{4,9}/\S+$').hasMatch(doi)
            ? doi
            : null,
        pmid: pmid != null && RegExp(r'^[1-9]\d{0,8}$').hasMatch(pmid)
            ? pmid
            : null,
        publicationTypes: typeList is List<Object?>
            ? typeList.whereType<String>().toList()
            : const [],
      ),
    );
  }
  return items;
}

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
