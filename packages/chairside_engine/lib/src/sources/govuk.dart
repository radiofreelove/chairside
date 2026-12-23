import 'package:chairside_core/chairside_core.dart';

import '../http/safe_http.dart';
import '../json/json_at.dart';
import 'html_text.dart';
import 'identifiers.dart';
import 'source_visit.dart';
import 'written_date.dart';

/// Searches GOV.UK.
Future<List<ListedItem>> listGovukResults(SourceVisit visit) async {
  final source = visit.source;
  final answer = await visit.getJson(
    source.endpoint.replace(
      queryParameters: {
        ...source.parameters,
        'count': '${source.maxItems}',
        'fields':
            'title,link,public_timestamp,description,'
            'content_store_document_type',
      },
    ),
  );
  final results = jsonAt<List<Object?>>(answer, 'results');
  if (results == null) visit.failShape();
  return [for (final result in results) ?_itemFrom(result, visit)];
}

ListedItem? _itemFrom(Object? result, SourceVisit visit) {
  final title = plainText(jsonAt(result, 'title') ?? '');
  final url = visit.ownPage(jsonAt(result, 'link') ?? '');
  final date = writtenDate(jsonAt(result, 'public_timestamp') ?? '');
  if (title.isEmpty || url == null || date == null) return null;
  return ListedItem(
    record: visit.record(
      title: title,
      text: plainText(jsonAt(result, 'description') ?? ''),
      url: '$url',
      publishedOn: date,
    ),
    page: url.replace(path: '/api/content${url.path}'),
  );
}

/// Fills [record] with the text of its [page] from the GOV.UK content API.
///
/// Gives null when the page was withdrawn or has no text of its own.
SourceRecord? openGovukPage(
  SourceVisit visit,
  SourceRecord record,
  FetchedPage page,
) {
  final content = visit.jsonOf(page);
  final body = jsonAt<String>(content, 'details.body') ?? '';
  final notice = jsonAt<Map<String, Object?>>(content, 'withdrawn_notice');
  final text = plainText(body);
  if (text.isEmpty || (notice ?? const {}).isNotEmpty) return null;
  return record.withPage(
    text: shorten(text, visit.source.maxTextCharacters),
    identifiers: identifiersIn([text, body]),
    // The search gives the day of the last change. A story must give the day
    // on which the news came out.
    publishedOn: writtenDate(jsonAt(content, 'first_published_at') ?? ''),
  );
}
