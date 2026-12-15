/// The FDA's oncology and hematologic malignancy approval notifications.
library;

import 'package:html/parser.dart' as html_parser;

import '../fetched_item.dart';
import '../sources/source_config.dart';
import '../text/html_text.dart';
import 'adapter.dart';

/// Reads the table on the FDA's approval notifications page. Each row has
/// the notice's page, a short description and a date.
final class FdaApprovalsAdapter implements SourceAdapter {
  const FdaApprovalsAdapter();

  @override
  Future<List<FetchedItem>> fetch(
    SourceConfig source,
    AdapterContext context,
  ) async {
    final result = await context.fetcher.get(source.url, accept: 'text/html');
    return newestFirst(parseFdaApprovals(source, result.text), source.maxItems);
  }
}

/// Parses the approvals table. Exposed for tests.
List<FetchedItem> parseFdaApprovals(SourceConfig source, String html) {
  final document = html_parser.parse(html);
  final table = document.querySelector('table');
  if (table == null) {
    throw AdapterException(source.id, 'No approvals table on the page');
  }
  final items = <FetchedItem>[];
  for (final row in table.querySelectorAll('tbody tr')) {
    final cells = row.querySelectorAll('td');
    if (cells.length < 3) continue;
    final anchor = cells[0].querySelector('a[href]');
    final href = anchor?.attributes['href'];
    final title = anchor == null ? '' : tidyText(anchor.text);
    final url = href == null ? null : httpsLink(href, source.url);
    if (url == null || title.isEmpty) continue;
    items.add(
      FetchedItem(
        source: source,
        url: url,
        title: title.replaceAll('\n', ' '),
        publicText: tidyText(cells[1].text),
        publisher: 'U.S. Food and Drug Administration',
        publishedOn: parseSourceDate(tidyText(cells[2].text)),
      ),
    );
  }
  if (items.isEmpty) {
    throw AdapterException(source.id, 'The approvals table had no rows');
  }
  return items;
}
