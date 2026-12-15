/// PubMed through NCBI's E-utilities.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:xml/xml.dart';

import '../fetched_item.dart';
import '../sources/source_config.dart';
import '../text/html_text.dart';
import 'adapter.dart';

/// Searches PubMed by entry date and fetches the matching records.
///
/// NCBI asks scripts to send `tool` and `email`, make no more than three
/// requests a second, and run large jobs at night; the fetcher's pacing and
/// the nightly schedule cover that. Only titles and abstracts are kept,
/// because NLM does not claim copyright in abstracts but publishers may.
final class PubmedAdapter implements SourceAdapter {
  const PubmedAdapter();

  @override
  Future<List<FetchedItem>> fetch(
    SourceConfig source,
    AdapterContext context,
  ) async {
    final base = source.url;
    final identity = {
      'tool': context.contact.tool,
      'email': context.contact.email,
    };
    final search = await context.fetcher.get(
      base
          .resolve('esearch.fcgi')
          .replace(
            queryParameters: {
              'db': 'pubmed',
              'retmode': 'json',
              'sort': 'pub_date',
              'datetype': 'edat',
              'reldate': '${source.queryInt('days', 10)}',
              'retmax': '${source.maxItems}',
              'term': source.queryString('term'),
              ...identity,
            },
          ),
      accept: 'application/json',
    );
    final ids = pubmedIds(source, search.jsonObject);
    if (ids.isEmpty) return const [];
    final records = await context.fetcher.get(
      base
          .resolve('efetch.fcgi')
          .replace(
            queryParameters: {
              'db': 'pubmed',
              'retmode': 'xml',
              'id': ids.join(','),
              ...identity,
            },
          ),
      accept: 'application/xml',
    );
    return newestFirst(parsePubmed(source, records.text), source.maxItems);
  }
}

/// The PMIDs in an esearch JSON response. Exposed for tests.
List<String> pubmedIds(SourceConfig source, Map<String, Object?> json) {
  final result = json['esearchresult'];
  if (result is! Map<String, Object?>) {
    final error = json['error'];
    throw AdapterException(
      source.id,
      error is String ? 'PubMed search failed: $error' : 'No search result',
    );
  }
  final list = result['idlist'];
  if (list is! List<Object?>) return const [];
  return [
    for (final id in list)
      if (id is String && RegExp(r'^[1-9]\d{0,8}$').hasMatch(id)) id,
  ];
}

/// Parses efetch XML. Exposed for tests.
List<FetchedItem> parsePubmed(SourceConfig source, String xml) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(xml);
  } on XmlException catch (error) {
    throw AdapterException(source.id, 'PubMed XML: ${error.message}');
  }
  final items = <FetchedItem>[];
  for (final article in document.findAllElements('PubmedArticle')) {
    final citation = article.getElement('MedlineCitation');
    final pmid = citation?.getElement('PMID')?.innerText.trim();
    final body = citation?.getElement('Article');
    if (pmid == null || body == null) continue;
    final title = tidyText(body.getElement('ArticleTitle')?.innerText ?? '')
        .replaceAll('\n', ' ');
    if (title.isEmpty) continue;
    final abstract = [
      for (final part
          in body.getElement('Abstract')?.findElements('AbstractText') ??
              const <XmlElement>[])
        if (part.innerText.trim().isNotEmpty)
          switch (part.getAttribute('Label')) {
            final label? when label.trim().isNotEmpty =>
              '${_labelCase(label)}: ${part.innerText.trim()}',
            _ => part.innerText.trim(),
          },
    ].join('\n');
    final journal = body.getElement('Journal');
    final publisher =
        journal?.getElement('ISOAbbreviation')?.innerText.trim() ??
        journal?.getElement('Title')?.innerText.trim();
    final types = [
      for (final type in body.findAllElements('PublicationType'))
        type.innerText.trim(),
    ];
    final doi =
        _doiFrom(body.findElements('ELocationID')) ??
        _doiFrom(article.findAllElements('ArticleId'), attribute: 'IdType');
    final nct = _registryNct(body);
    items.add(
      FetchedItem(
        source: source,
        url: 'https://pubmed.ncbi.nlm.nih.gov/$pmid/',
        title: title,
        publicText: tidyText(abstract),
        publisher: publisher,
        publishedOn: _published(article, body),
        doi: doi,
        nct: nct,
        pmid: pmid,
        publicationTypes: types,
      ),
    );
  }
  return items;
}

String _labelCase(String label) {
  final trimmed = label.trim();
  if (trimmed != trimmed.toUpperCase()) return trimmed;
  final lower = trimmed.toLowerCase();
  return lower[0].toUpperCase() + lower.substring(1);
}

String? _doiFrom(Iterable<XmlElement> ids, {String attribute = 'EIdType'}) {
  for (final id in ids) {
    if (id.getAttribute(attribute) == 'doi') {
      final value = id.innerText.trim();
      if (RegExp(r'^10\.\d{4,9}/\S+$').hasMatch(value)) return value;
    }
  }
  return null;
}

String? _registryNct(XmlElement article) {
  for (final bank in article.findAllElements('DataBank')) {
    final name = bank.getElement('DataBankName')?.innerText.trim();
    if (name != 'ClinicalTrials.gov') continue;
    for (final number in bank.findAllElements('AccessionNumber')) {
      final value = number.innerText.trim().toUpperCase();
      if (RegExp(r'^NCT\d{8}$').hasMatch(value)) return value;
    }
  }
  return null;
}

CalendarDate? _published(XmlElement article, XmlElement body) {
  for (final date in body.findElements('ArticleDate')) {
    final parsed = _ymd(date);
    if (parsed != null) return parsed;
  }
  for (final date in article.findAllElements('PubMedPubDate')) {
    if (date.getAttribute('PubStatus') == 'entrez') {
      final parsed = _ymd(date);
      if (parsed != null) return parsed;
    }
  }
  final pubDate = body.getElement('Journal')?.findAllElements('PubDate');
  if (pubDate != null && pubDate.isNotEmpty) return _ymd(pubDate.first);
  return null;
}

CalendarDate? _ymd(XmlElement date) {
  final year = date.getElement('Year')?.innerText.trim();
  final month = date.getElement('Month')?.innerText.trim();
  final day = date.getElement('Day')?.innerText.trim() ?? '1';
  if (year == null || month == null) return null;
  final monthNumber = int.tryParse(month) ?? _monthName(month);
  final dayNumber = int.tryParse(day);
  if (monthNumber == null || dayNumber == null) return null;
  return parseSourceDate(
    '$year-${monthNumber.toString().padLeft(2, '0')}-'
    '${dayNumber.toString().padLeft(2, '0')}',
  );
}

int? _monthName(String month) {
  const names = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];
  final index = names.indexOf(month.toLowerCase().padRight(3).substring(0, 3));
  return index < 0 ? null : index + 1;
}
