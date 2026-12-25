import 'package:html/parser.dart' as html;

import 'html_text.dart';
import 'source_visit.dart';
import 'written_date.dart';

/// Reads the FDA's table of cancer approvals, which is newest first.
Future<List<ListedItem>> listFdaApprovals(SourceVisit visit) async {
  final page = await visit.get(visit.source.endpoint);
  final table = html.parse(page.text).querySelector('table');
  if (table == null) visit.fail('has no table');
  final items = <ListedItem>[];
  for (final row in table.querySelectorAll('tr')) {
    final cells = row.querySelectorAll('td');
    final link = row.querySelector('td a[href]');
    if (cells.length < 3 || link == null) continue;
    final title = nodeText(link);
    final url = visit.ownPage(link.attributes['href']!);
    final date = writtenDate(nodeText(cells.last));
    if (title.isEmpty || url == null || date == null) continue;
    items.add(
      ListedItem(
        record: visit.record(
          title: title,
          text: nodeText(cells[1]),
          url: '$url',
          publishedOn: date,
        ),
        page: url,
      ),
    );
    if (items.length == visit.source.maxItems) break;
  }
  if (items.isEmpty) visit.fail('lists nothing');
  return items;
}
