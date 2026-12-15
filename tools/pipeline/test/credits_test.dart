import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

void main() {
  final list = SourceList.parse(
    File('../../config/sources.json').readAsStringSync(),
  );
  SourceConfig source(String id) => list.byId(id)!;
  final readAt = DateTime.utc(2026, 12, 14, 23, 30);

  group('storyCredit', () {
    test('names NCI for NCI stories', () {
      expect(
        storyCredit(source: source('nci_cancer_currents')),
        'Based on material from the National Cancer Institute.',
      );
    });

    test('names EMA for EMA stories', () {
      expect(
        storyCredit(source: source('ema_news')),
        'Source: European Medicines Agency.',
      );
    });

    test('names MHRA and the Open Government Licence for MHRA stories', () {
      expect(
        storyCredit(source: source('mhra_cancer')),
        'Source: Medicines and Healthcare products Regulatory Agency. '
        'Contains public sector information licensed under the Open '
        'Government Licence v3.0.',
      );
    });

    test(
      'gives none for public-domain FDA and abstract-only PubMed stories',
      () {
        expect(storyCredit(source: source('fda_oncology_approvals')), isNull);
        expect(storyCredit(source: source('pubmed_major_journals')), isNull);
      },
    );

    test('names the trial record and the UTC date it was read', () {
      expect(
        storyCredit(
          source: source('clinicaltrials_phase3_results'),
          nct: 'NCT01234567',
          registryReadAt: readAt,
        ),
        'Trial details from ClinicalTrials.gov record NCT01234567, read on '
        '14 December 2026, summarized by Chairside.',
      );
      // 23:30 in Chicago on 14 December is already 15 December in UTC.
      expect(
        storyCredit(
          source: source('clinicaltrials_phase3_results'),
          nct: 'NCT01234567',
          registryReadAt: DateTime.utc(2026, 12, 15, 5, 30),
        ),
        contains('read on 15 December 2026'),
      );
    });

    test('falls back to the registry credit when the read date is unknown', () {
      expect(
        storyCredit(source: source('clinicaltrials_phase3_results')),
        'Based on a ClinicalTrials.gov record, summarized by Chairside.',
      );
    });

    test('adds the trial record to a journal or agency story that used it', () {
      expect(
        storyCredit(
          source: source('pubmed_major_journals'),
          nct: 'NCT07654321',
          registryReadAt: readAt,
        ),
        'Trial details from ClinicalTrials.gov record NCT07654321, read on '
        '14 December 2026, summarized by Chairside.',
      );
      expect(
        storyCredit(
          source: source('ema_news'),
          nct: 'NCT07654321',
          registryReadAt: readAt,
        ),
        startsWith('Source: European Medicines Agency. Trial details from'),
      );
    });

    test('every possible credit fits the edition format', () {
      for (final s in list.sources) {
        final credit = storyCredit(
          source: s,
          nct: 'NCT01234567',
          registryReadAt: DateTime.utc(2026, 9, 30),
        );
        if (credit != null) {
          expect(credit.length, lessThanOrEqualTo(maxCreditLength));
          expect(
            () => PrimarySource(
              title: 'T',
              publisher: 'P',
              url: 'https://example.org/x',
              publishedOn: CalendarDate(2026, 12, 1),
              credit: credit,
            ),
            returnsNormally,
          );
        }
      }
    });
  });

  test('readableDate writes the day, month name and year', () {
    expect(readableDate(CalendarDate(2027, 1, 5)), '5 January 2027');
  });
}
