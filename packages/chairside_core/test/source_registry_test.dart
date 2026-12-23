import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import 'support/repository.dart';

String _committed() =>
    File('${repositoryRoot()}/config/sources.json').readAsStringSync();

/// The committed registry after [change] was made to its first source.
String _withFirst(void Function(Map<String, Object?> source) change) {
  final json = jsonDecode(_committed()) as Map<String, Object?>;
  change((json['sources']! as List<Object?>).first! as Map<String, Object?>);
  return jsonEncode(json);
}

void main() {
  final registry = SourceRegistry.parse(_committed());

  test('holds the 12 audited sources in order', () {
    expect(registry.sources.map((source) => source.id), [
      'fda_oncology_approvals',
      'fda_press_releases',
      'fda_medwatch',
      'ema_news',
      'mhra_cancer',
      'pubmed_major_journals',
      'pubmed_supportive_care',
      'pubmed_cochrane',
      'europe_pmc_open_access',
      'clinicaltrials_phase3_results',
      'nci_news_releases',
      'nci_cancer_currents',
    ]);
    expect(registry.sources.every((source) => source.enabled), isTrue);
  });

  test('reads every field of a source', () {
    final source = registry['pubmed_cochrane']!;
    expect(source.authority, SourceAuthority.peerReviewedJournal);
    expect(source.licenseTier, LicenseTier.abstractOnly);
    expect(source.adapter, SourceAdapter.pubmed);
    expect(source.endpoint.host, 'eutils.ncbi.nlm.nih.gov');
    expect(source.jurisdiction, Jurisdiction.international);
    expect(source.maxItems, 10);
    expect(source.windowDays, 30);
    expect(source.fetchItemPages, isFalse);
    expect(source.requireOncologyTerms, isFalse);
    expect(source.maxTextCharacters, 12000);
    expect(source.minSpacing, const Duration(milliseconds: 400));
    expect(source.query, startsWith('"Cochrane Database Syst Rev"[ta]'));
    expect(source.parameters, {
      'tool': 'chairside',
      'email': 'editorial@readchairside.com',
    });
    expect(source.credit, isNull);
    expect(source.termsUrl, startsWith('https://www.ncbi.nlm.nih.gov/'));
    expect(source.termsCheckedOn, CalendarDate.parse('2026-12-23'));
    expect(registry['ema_news']!.windowDays, isNull);
    expect(registry['no_such_source'], isNull);
  });

  test('names the publisher, except where each record names its own', () {
    expect(
      {for (final source in registry.sources) source.id: ?source.publisher},
      {
        'fda_oncology_approvals': 'US Food and Drug Administration',
        'fda_press_releases': 'US Food and Drug Administration',
        'fda_medwatch': 'US Food and Drug Administration',
        'ema_news': 'European Medicines Agency',
        'mhra_cancer': 'Medicines and Healthcare products Regulatory Agency',
        'clinicaltrials_phase3_results': 'ClinicalTrials.gov',
        'nci_news_releases': 'National Cancer Institute',
        'nci_cancer_currents': 'National Cancer Institute',
      },
    );
  });

  test('knows which publishers are medicines regulators', () {
    expect(
      {for (final source in registry.sources) source.id: ?source.regulator},
      {
        'fda_oncology_approvals': Jurisdiction.us,
        'fda_press_releases': Jurisdiction.us,
        'fda_medwatch': Jurisdiction.us,
        'ema_news': Jurisdiction.eu,
        'mhra_cancer': Jurisdiction.uk,
      },
    );
  });

  test('matches whole words about cancer', () {
    expect(registry.oncologyTerms.hasMatch('A new Leukaemia medicine'), isTrue);
    expect(registry.oncologyTerms.hasMatch('A cancerous growth'), isFalse);
    expect(registry.oncologyTerms.hasMatch('A flu vaccine'), isFalse);
  });

  test('blocks the same press wires as the rules', () {
    expect(registry.blockedHosts.toSet(), blockedPressWireHosts.toSet());
  });

  test('refuses a source without its reuse terms', () {
    for (final field in ['terms_url', 'terms_summary', 'terms_checked_on']) {
      expect(
        () =>
            SourceRegistry.parse(_withFirst((source) => source.remove(field))),
        throwsA(
          isA<EditionFormatException>().having(
            (error) => error.path,
            'path',
            'sources[0].$field',
          ),
        ),
        reason: field,
      );
    }
  });

  test('refuses to open the pages of an abstract-only source', () {
    expect(
      () => SourceRegistry.parse(
        _withFirst((source) => source['license_tier'] = 'abstract_only'),
      ),
      throwsA(
        isA<EditionFormatException>().having(
          (error) => error.path,
          'path',
          'sources[0].fetch_item_pages',
        ),
      ),
    );
  });

  test('refuses a value that no adapter could use safely', () {
    for (final (field, value) in <(String, Object?)>[
      ('id', 'ema_news'),
      ('id', 'Not An Id'),
      ('adapter', 'scraper'),
      ('authority', 'blog'),
      ('license_tier', 'paywalled'),
      ('jurisdiction', 'mars'),
      ('endpoint', 'http://www.fda.gov/'),
      ('endpoint', 'https://user@www.fda.gov/'),
      ('terms_url', 'http://www.fda.gov/'),
      ('max_items', 0),
      ('max_items', 101),
      ('window_days', 0),
      ('max_text_chars', 12001),
      ('min_spacing_ms', 99),
      ('enabled', 'yes'),
      ('parameters', {'email': 1}),
    ]) {
      expect(
        () =>
            SourceRegistry.parse(_withFirst((source) => source[field] = value)),
        throwsA(isA<EditionFormatException>()),
        reason: '$field: $value',
      );
    }
  });

  test('refuses a file that is not a registry', () {
    for (final text in ['', '[]', '{}', '{"format":"chairside.sources"}']) {
      expect(
        () => SourceRegistry.parse(text),
        throwsA(isA<EditionFormatException>()),
        reason: text,
      );
    }
  });
}
