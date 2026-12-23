import 'package:xml/xml.dart';

import 'html_text.dart';
import 'source_visit.dart';
import 'written_date.dart';

/// Reads an RSS 2.0 or Atom feed.
Future<List<ListedItem>> listFeed(SourceVisit visit) async {
  final page = await visit.get(visit.source.endpoint);
  final XmlElement root;
  try {
    root = XmlDocument.parse(page.text).rootElement;
  } on XmlException {
    visit.fail('is not a feed');
  }
  final entries = switch (root.localName) {
    'rss' => [
      for (final item in root.findAllElements('item'))
        (
          title: item.getElement('title')?.innerText,
          link: item.getElement('link')?.innerText,
          about: item.getElement('description')?.innerText,
          date:
              item.getElement('pubDate')?.innerText ??
              item.getElement('dc:date')?.innerText,
        ),
    ],
    'feed' => [
      for (final entry in root.findElements('entry'))
        (
          title: entry.getElement('title')?.innerText,
          link: _alternateLink(entry),
          about:
              entry.getElement('summary')?.innerText ??
              entry.getElement('content')?.innerText,
          date:
              entry.getElement('published')?.innerText ??
              entry.getElement('updated')?.innerText,
        ),
    ],
    _ => visit.fail('is not a feed'),
  };
  return [
    for (final entry in entries)
      if (plainText(entry.title ?? '') case final title when title.isNotEmpty)
        if (visit.ownPage(entry.link ?? '') case final url?)
          if (writtenDate(entry.date ?? '') case final date?)
            ListedItem(
              record: visit.record(
                title: title,
                text: plainText(entry.about ?? ''),
                url: '$url',
                publishedOn: date,
              ),
              page: url,
            ),
  ];
}

String? _alternateLink(XmlElement entry) {
  for (final link in entry.findElements('link')) {
    final kind = link.getAttribute('rel') ?? 'alternate';
    if (kind == 'alternate') return link.getAttribute('href');
  }
  return null;
}
