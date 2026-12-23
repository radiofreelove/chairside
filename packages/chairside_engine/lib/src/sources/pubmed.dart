import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';
import 'package:xml/xml.dart';

import '../json/json_at.dart';
import 'html_text.dart';
import 'identifiers.dart';
import 'journal_name.dart';
import 'source_visit.dart';
import 'written_date.dart';

/// Searches PubMed and reads the titles and abstracts it finds.
///
/// The publisher's own page is never opened.
Future<List<ListedItem>> listPubmedRecords(SourceVisit visit) async {
  final source = visit.source;
  final found = await visit.getJson(
    _tool(visit, 'esearch.fcgi', {
      'db': 'pubmed',
      'term': ?source.query,
      'datetype': 'edat',
      'reldate': '${source.windowDays}',
      'retmax': '${source.maxItems}',
      'retmode': 'json',
    }),
  );
  final ids = jsonAt<List<Object?>>(found, 'esearchresult.idlist');
  if (ids == null || !ids.every(_isPubmedNumber)) visit.failShape();
  if (ids.isEmpty) return const [];

  final page = await visit.get(
    _tool(visit, 'efetch.fcgi', {
      'db': 'pubmed',
      'id': ids.join(','),
      'retmode': 'xml',
    }),
  );
  final XmlDocument document;
  try {
    document = XmlDocument.parse(page.text);
  } on XmlException {
    visit.failShape();
  }
  return [
    for (final article in document.findAllElements('PubmedArticle'))
      if (_recordFrom(article, visit) case final record?)
        ListedItem(record: record),
  ];
}

Uri _tool(SourceVisit visit, String name, Map<String, String> parameters) =>
    visit.source.endpoint
        .resolve(name)
        .replace(queryParameters: {...parameters, ...visit.source.parameters});

final _pubmedNumber = RegExp(r'^\d{1,9}$');

bool _isPubmedNumber(Object? value) =>
    value is String && _pubmedNumber.hasMatch(value);

SourceRecord? _recordFrom(XmlElement entry, SourceVisit visit) {
  final citation = entry.getElement('MedlineCitation');
  final article = citation?.getElement('Article');
  if (citation == null || article == null) return null;
  final title = withoutFinalPeriod(_text(article.getElement('ArticleTitle')));
  final pmid = _text(citation.getElement('PMID'));
  final date = _publishedOn(entry, article);
  if (title.isEmpty || date == null || !_isPubmedNumber(pmid)) return null;

  final abstract = [
    for (final part
        in article.getElement('Abstract')?.findElements('AbstractText') ??
            const <XmlElement>[])
      if (_text(part) case final words when words.isNotEmpty)
        switch (part.getAttribute('Label')) {
          final label? when label.isNotEmpty => '$label: $words',
          _ => words,
        },
  ].join('\n');
  final doi = _doi(entry, article);
  return visit.record(
    title: title,
    text: shorten(abstract, visit.source.maxTextCharacters),
    url: doi == null ? 'https://pubmed.ncbi.nlm.nih.gov/$pmid/' : doiUrl(doi),
    publishedOn: date,
    publisher: journalName(
      _text(article.getElement('Journal')?.getElement('Title')),
    ),
    publicationTypes: [
      for (final type in article.findAllElements('PublicationType'))
        _text(type),
    ],
    identifiers: SourceIdentifiers(
      doi: doi,
      nct: _trial(article, abstract),
      pmid: pmid,
    ),
  );
}

/// The words in [element], with raised figures kept apart from numbers.
String _text(XmlElement? element) =>
    element == null ? '' : plainText(element.innerXml).replaceAll('\n', ' ');

/// [title] without the period that indexes put after every title.
String withoutFinalPeriod(String title) =>
    title.endsWith('.') && !title.endsWith('..')
    ? title.substring(0, title.length - 1)
    : title;

String? _doi(XmlElement entry, XmlElement article) {
  final ids = [
    // Only the record's own list. The papers it cites have lists as well.
    ...?entry
        .getElement('PubmedData')
        ?.getElement('ArticleIdList')
        ?.findElements('ArticleId')
        .where((id) => id.getAttribute('IdType') == 'doi'),
    ...article
        .findElements('ELocationID')
        .where((id) => id.getAttribute('EIdType') == 'doi'),
  ];
  return ids
      .map((id) => id.innerText.trim())
      .firstWhereOrNull((doi) => doi.startsWith('10.'));
}

/// The one trial that the record is about, or null.
String? _trial(XmlElement article, String abstract) {
  final registered = [
    for (final number in article.findAllElements('AccessionNumber'))
      number.innerText,
  ].join(' ');
  return onlyTrialIn(registered) ?? onlyTrialIn(abstract);
}

/// The day the paper came out: online, in print, or in PubMed.
CalendarDate? _publishedOn(XmlElement entry, XmlElement article) {
  final online = _date(article.getElement('ArticleDate'));
  if (online != null) return online;
  final indexed = _date(
    entry
        .getElement('PubmedData')
        ?.getElement('History')
        ?.findElements('PubMedPubDate')
        .firstWhereOrNull((day) => day.getAttribute('PubStatus') == 'pubmed'),
  );
  final printed = _date(
    article
        .getElement('Journal')
        ?.getElement('JournalIssue')
        ?.getElement('PubDate'),
  );
  if (printed == null) return indexed;
  // An issue is often dated weeks after the paper can be read.
  final isStillToCome = indexed != null && printed.compareTo(indexed) > 0;
  return isStillToCome ? indexed : printed;
}

CalendarDate? _date(XmlElement? element) => element == null
    ? null
    : dateOf(
        element.getElement('Year')?.innerText,
        element.getElement('Month')?.innerText,
        element.getElement('Day')?.innerText,
      );
