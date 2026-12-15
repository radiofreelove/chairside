/// RSS 2.0 and Atom feeds.
library;

import 'package:xml/xml.dart';

import '../fetched_item.dart';
import '../sources/source_config.dart';
import '../text/html_text.dart';
import 'adapter.dart';

/// Reads an RSS 2.0 or Atom feed.
final class FeedAdapter implements SourceAdapter {
  const FeedAdapter();

  @override
  Future<List<FetchedItem>> fetch(
    SourceConfig source,
    AdapterContext context,
  ) async {
    final result = await context.fetcher.get(
      source.url,
      accept: 'application/rss+xml, application/atom+xml, application/xml',
    );
    return newestFirst(parseFeed(source, result.text), source.maxItems);
  }
}

/// Parses feed XML into items. Exposed for tests.
List<FetchedItem> parseFeed(SourceConfig source, String xml) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(xml);
  } on XmlException catch (error) {
    throw AdapterException(source.id, 'Feed is not XML: ${error.message}');
  }
  final root = document.rootElement;
  final items = <FetchedItem>[];
  if (root.localName == 'rss' || root.localName == 'RDF') {
    for (final item in root.descendantElements.where(
      (e) => e.localName == 'item',
    )) {
      final link = _child(item, 'link') ?? _guidLink(item);
      final made = _item(
        source,
        title: _child(item, 'title'),
        link: link,
        summary: _child(item, 'description') ?? _child(item, 'encoded'),
        date: _child(item, 'pubDate') ?? _child(item, 'date'),
      );
      if (made != null) items.add(made);
    }
  } else if (root.localName == 'feed') {
    for (final entry in root.childElements.where(
      (e) => e.localName == 'entry',
    )) {
      final made = _item(
        source,
        title: _child(entry, 'title'),
        link: _atomLink(entry),
        summary: _child(entry, 'summary') ?? _child(entry, 'content'),
        date: _child(entry, 'published') ?? _child(entry, 'updated'),
      );
      if (made != null) items.add(made);
    }
  } else {
    throw AdapterException(source.id, 'Not an RSS or Atom feed');
  }
  return items;
}

FetchedItem? _item(
  SourceConfig source, {
  required String? title,
  required String? link,
  required String? summary,
  required String? date,
}) {
  final cleanTitle = title == null ? '' : fragmentText(title);
  final url = link == null ? null : httpsLink(link, source.url);
  if (cleanTitle.isEmpty || url == null) return null;
  return FetchedItem(
    source: source,
    url: url,
    title: cleanTitle.replaceAll('\n', ' '),
    publicText: summary == null ? '' : fragmentText(summary),
    publisher: source.name,
    publishedOn: parseSourceDate(date),
  );
}

String? _child(XmlElement parent, String localName) {
  for (final child in parent.childElements) {
    if (child.localName == localName) {
      final text = child.innerText.trim();
      return text.isEmpty ? null : text;
    }
  }
  return null;
}

String? _guidLink(XmlElement item) {
  for (final child in item.childElements) {
    if (child.localName == 'guid' &&
        child.getAttribute('isPermaLink') != 'false') {
      final text = child.innerText.trim();
      if (text.startsWith('http')) return text;
    }
  }
  return null;
}

String? _atomLink(XmlElement entry) {
  String? fallback;
  for (final child in entry.childElements) {
    if (child.localName != 'link') continue;
    final href = child.getAttribute('href');
    if (href == null) continue;
    final rel = child.getAttribute('rel');
    if (rel == null || rel == 'alternate') return href;
    fallback ??= href;
  }
  return fallback;
}
