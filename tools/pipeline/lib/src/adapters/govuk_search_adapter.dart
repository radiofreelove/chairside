/// The GOV.UK search API.
library;

import '../fetched_item.dart';
import '../sources/source_config.dart';
import '../text/html_text.dart';
import 'adapter.dart';

/// Lists an organisation's newest GOV.UK pages, optionally matching a
/// search. GOV.UK content is under the Open Government Licence.
final class GovukSearchAdapter implements SourceAdapter {
  const GovukSearchAdapter();

  @override
  Future<List<FetchedItem>> fetch(
    SourceConfig source,
    AdapterContext context,
  ) async {
    final result = await context.fetcher.get(
      source.url.replace(
        queryParameters: {
          'q': ?source.queryString('term'),
          'filter_organisations': source.queryString('organisation'),
          'order': '-public_timestamp',
          'count': '${source.maxItems}',
          'fields': 'title,link,description,public_timestamp',
        },
      ),
      accept: 'application/json',
    );
    return newestFirst(
      parseGovukSearch(source, result.jsonObject),
      source.maxItems,
    );
  }
}

/// Parses a GOV.UK search response. Exposed for tests.
List<FetchedItem> parseGovukSearch(
  SourceConfig source,
  Map<String, Object?> json,
) {
  final results = json['results'];
  if (results is! List<Object?>) {
    throw AdapterException(source.id, 'No results list');
  }
  final items = <FetchedItem>[];
  for (final entry in results.whereType<Map<String, Object?>>()) {
    final title = entry['title'];
    final link = entry['link'];
    if (title is! String || link is! String) continue;
    final url = httpsLink(link, source.url);
    if (url == null || title.trim().isEmpty) continue;
    final description = entry['description'];
    final timestamp = entry['public_timestamp'];
    items.add(
      FetchedItem(
        source: source,
        url: url,
        title: tidyText(title).replaceAll('\n', ' '),
        publicText: description is String ? tidyText(description) : '',
        publisher: source.name,
        publishedOn: parseSourceDate(timestamp is String ? timestamp : null),
      ),
    );
  }
  return items;
}
