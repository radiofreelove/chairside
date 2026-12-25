import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';

void main() {
  group('kinds of reviews', () {
    test('a guideline and a review of trials are told apart', () {
      final guideline = record(
        title: 'Exercise during treatment: ASCO Guideline',
      );
      final review = record(
        title: 'Oral cooling: a systematic review and meta-analysis',
      );
      final trial = record(title: 'Zelvorafine after surgery');
      expect(isGuideline(guideline), isTrue);
      expect(isSystematicReview(guideline), isFalse);
      expect(isSystematicReview(review), isTrue);
      expect(isGuideline(review), isFalse);
      expect(isGuidelineOrReview(trial), isFalse);
      expect(
        isGuideline(
          record(
            title:
                'Guideline-concordant chemotherapy and quality of life in '
                'older adults with colon cancer: a retrospective cohort study',
          ),
        ),
        isFalse,
      );
    });

    test('the index labels count too', () {
      expect(
        isGuideline(record(publicationTypes: ['Practice Guideline'])),
        isTrue,
      );
      expect(
        isSystematicReview(record(publicationTypes: ['Meta-Analysis'])),
        isTrue,
      );
      expect(isSystematicReview(record(sourceId: 'pubmed_cochrane')), isTrue);
    });

    test('a waiting story is held to the same age limits', () {
      List<RuleId> on(String date, {required bool isReview}) => [
        for (final finding in checkAge(
          CalendarDate.parse(date),
          isReview: isReview,
          today: CalendarDate.parse('2027-03-01'),
        ))
          finding.rule,
      ];
      expect(on('2027-01-30', isReview: false), isEmpty);
      expect(on('2027-01-29', isReview: false), [RuleId.freshnessStale]);
      expect(on('2027-01-29', isReview: true), isEmpty);
      expect(on('2027-03-03', isReview: true), [RuleId.freshnessFutureDate]);
    });
  });

  group('freshness', () {
    final today = CalendarDate.parse('2027-01-31');
    Set<RuleId> on(
      String date, {
      List<String> types = const [],
      String sourceId = 'pubmed_major_journals',
      String title = 'A study medicine for symptoms',
    }) => {
      for (final finding in checkFreshness(
        record(
          publishedOn: date,
          publicationTypes: types,
          sourceId: sourceId,
          title: title,
        ),
        today: today,
      ))
        finding.rule,
    };

    test('news is fresh for 30 days', () {
      expect(on('2027-01-31'), isEmpty);
      expect(on('2027-01-01'), isEmpty);
      expect(on('2026-12-31'), {RuleId.freshnessStale});
    });

    test('guidelines and reviews are fresh for 90 days', () {
      expect(on('2026-11-02', types: ['Practice Guideline']), isEmpty);
      expect(on('2026-11-02', types: ['Systematic Review']), isEmpty);
      expect(on('2026-11-02', types: ['Meta-Analysis']), isEmpty);
      expect(on('2026-11-02', sourceId: 'pubmed_cochrane'), isEmpty);
      expect(
        on('2026-11-02', title: 'Symptom care in adults: clinical guideline'),
        isEmpty,
      );
      expect(on('2026-11-01', sourceId: 'pubmed_cochrane'), {
        RuleId.freshnessStale,
      });
    });

    test('a date one day ahead is a time zone, two days is a mistake', () {
      expect(on('2027-02-01'), isEmpty);
      expect(on('2027-02-02'), {RuleId.freshnessFutureDate});
    });

    test('round-3 review detection and empty review checks', () {
      for (final title in [
        'Pooled analysis of four randomized trials',
        'A systematic literature review of exercise during chemotherapy',
        'Zorvatinib for nausea: a meta analysis',
      ]) {
        expect(
          isSystematicReview(
            record(title: title, publicationTypes: const ['Journal Article']),
          ),
          isTrue,
          reason: title,
        );
      }

      final trialWithReview = record(
        title:
            'Zorvatinib after surgery: a randomized trial, with a systematic '
            'review of earlier evidence',
        publicationTypes: const ['Randomized Controlled Trial'],
        publishedOn: '2026-12-03',
      );
      expect(isSystematicReview(trialWithReview), isFalse);
      expect(
        checkFreshness(trialWithReview, today: today).map((it) => it.rule),
        contains(RuleId.freshnessStale),
      );

      expect(
        isEmptyReview(
          record(
            sourceId: 'pubmed_cochrane',
            text:
                'We searched three databases and found no eligible randomized '
                'trials.',
          ),
        ),
        isTrue,
      );
      expect(
        isEmptyReview(
          record(
            sourceId: 'pubmed_cochrane',
            text: 'No studies met the inclusion criteria.',
          ),
        ),
        isTrue,
      );
      expect(
        isEmptyReview(
          record(
            sourceId: 'pubmed_cochrane',
            text: 'We included 14 randomized trials with 1,280 adults.',
          ),
        ),
        isFalse,
      );
    });
  });

  group('canonicalUrl', () {
    test('treats spellings of one address as the same', () {
      for (final url in [
        'https://www.example.org/news/item',
        'https://WWW.Example.org/news/item',
        'https://www.example.org:443/news/item',
        'https://www.example.org/news/item/',
        'https://www.example.org/news/item#section',
        'https://www.example.org/news/item?utm_source=rss&utm_medium=feed',
        'http://www.example.org/news/item',
      ]) {
        expect(
          canonicalUrl(url),
          'https://www.example.org/news/item',
          reason: url,
        );
      }
    });

    test('keeps what names a different page', () {
      expect(
        canonicalUrl('https://example.org/view?id=2&a=1&utm_campaign=x'),
        'https://example.org/view?a=1&id=2',
      );
      expect(
        canonicalUrl('https://example.org/News/Item'),
        'https://example.org/News/Item',
      );
      expect(canonicalUrl('https://example.org/'), 'https://example.org/');
    });

    test('hashes with SHA-256', () {
      expect(
        urlFingerprint('https://example.org/#top'),
        urlFingerprint('https://example.org/'),
      );
      expect(urlFingerprint('https://example.org/'), hasLength(64));
    });
  });

  group('studies', () {
    const ids = SourceIdentifiers(
      doi: 'https://doi.org/10.5555/ABC.1',
      nct: 'nct05550604',
      pmid: '27411234',
    );

    test('keys are normalized', () {
      expect(studyKeys(ids), {
        'doi:10.5555/abc.1',
        'nct:NCT05550604',
        'pmid:27411234',
      });
      expect(studyKeys(const SourceIdentifiers()), isEmpty);
    });

    test('the cluster key prefers the DOI, then PubMed, then the page', () {
      String key(SourceIdentifiers identifiers) =>
          clusterKey(record(identifiers: identifiers));
      expect(key(ids), 'doi:10.5555/abc.1');
      expect(
        key(const SourceIdentifiers(nct: 'NCT05550604', pmid: '1')),
        'pmid:1',
      );
      expect(
        key(const SourceIdentifiers(nct: 'NCT05550604')),
        startsWith('url:'),
        reason: 'one trial can make news more than once',
      );
    });

    test('a regulator decision is keyed by its own page', () {
      final approval = record(
        identifiers: ids,
        authority: SourceAuthority.usFda,
        regulator: Jurisdiction.us,
        url: 'https://www.fda.gov/drugs/example',
      );
      expect(
        clusterKey(approval),
        'url:${urlFingerprint('https://www.fda.gov/drugs/example')}',
      );
    });

    Set<RuleId> duplicates(
      SourceRecord source, {
      Set<String> urls = const {},
      Set<String> studies = const {},
    }) => {
      for (final finding in checkDuplicates(
        source,
        seenUrlHashes: urls,
        seenStudyKeys: studies,
      ))
        finding.rule,
    };

    test('a page that was already read is a duplicate', () {
      final source = record();
      expect(duplicates(source), isEmpty);
      expect(duplicates(source, urls: {urlFingerprint('${source.url}#x')}), {
        RuleId.dedupeUrlSeen,
      });
    });

    test('a study that was already covered is a duplicate', () {
      final source = record(identifiers: ids);
      expect(duplicates(source, studies: {'nct:NCT05550604'}), {
        RuleId.dedupeStudySeen,
      });
      expect(duplicates(source, studies: {'nct:NCT00000000'}), isEmpty);
    });

    test('an approval is news even when its trial was already covered', () {
      final approval = record(
        identifiers: ids,
        authority: SourceAuthority.usFda,
        regulator: Jurisdiction.us,
      );
      expect(duplicates(approval, studies: {'nct:NCT05550604'}), isEmpty);
    });

    test('records about one study join, and the best authority leads', () {
      final journal = record(
        title: 'Journal',
        url: 'https://doi.org/10.5555/abc.1',
        identifiers: const SourceIdentifiers(
          doi: '10.5555/abc.1',
          nct: 'NCT05550604',
        ),
      );
      final registry = record(
        title: 'Registry',
        url: 'https://clinicaltrials.gov/study/NCT05550604',
        authority: SourceAuthority.secondary,
        identifiers: const SourceIdentifiers(nct: 'NCT05550604'),
      );
      final pubmedOnly = record(
        title: 'Second index',
        url: 'https://europepmc.org/article/MED/27411234',
        identifiers: const SourceIdentifiers(
          doi: '10.5555/ABC.1',
          pmid: '27411234',
        ),
      );
      final approval = record(
        title: 'Approval',
        url: 'https://www.fda.gov/drugs/example',
        authority: SourceAuthority.usFda,
        regulator: Jurisdiction.us,
        identifiers: const SourceIdentifiers(nct: 'NCT05550604'),
      );
      final other = record(
        title: 'Other',
        url: 'https://doi.org/10.5555/zzz.9',
        identifiers: const SourceIdentifiers(doi: '10.5555/zzz.9'),
      );

      final withoutApproval = clusterStudies([
        registry,
        other,
        journal,
        pubmedOnly,
      ]);
      expect(withoutApproval.map((cluster) => cluster.primary.title), [
        'Journal',
        'Other',
      ]);
      expect(withoutApproval.first.others, hasLength(2));
      expect(
        withoutApproval.first.identifiers,
        const SourceIdentifiers(
          doi: '10.5555/abc.1',
          nct: 'NCT05550604',
          pmid: '27411234',
        ),
      );

      final withApproval = clusterStudies([journal, approval]);
      expect(withApproval.single.primary.title, 'Approval');
    });

    test('two papers about one trial stay two studies', () {
      SourceRecord paper(String title, String doi) => record(
        title: title,
        url: 'https://doi.org/$doi',
        identifiers: SourceIdentifiers(doi: doi, nct: 'NCT05550604'),
      );
      final first = paper('First', '10.5555/abc.1');
      final second = paper('Second', '10.5555/abc.2');
      final registry = record(
        title: 'Registry',
        url: 'https://clinicaltrials.gov/study/NCT05550604',
        authority: SourceAuthority.secondary,
        identifiers: const SourceIdentifiers(nct: 'NCT05550604'),
      );
      List<List<String>> joined(List<SourceRecord> records) => [
        for (final cluster in clusterStudies(records))
          [
            for (final source in [cluster.primary, ...cluster.others])
              source.title,
          ],
      ];
      expect(joined([first, second]), [
        ['First'],
        ['Second'],
      ]);
      expect(joined([first, second, registry]), [
        ['First', 'Registry'],
        ['Second'],
      ]);
      expect(joined([registry, first, second]), [
        ['First', 'Registry'],
        ['Second'],
      ]);
    });

    test('a paper brings its trial along when an index names it later', () {
      SourceRecord from(String host, {String? nct}) => record(
        title: host,
        url: 'https://$host/1',
        identifiers: SourceIdentifiers(doi: '10.5555/abc.1', nct: nct),
      );
      final clusters = clusterStudies([
        record(
          title: 'Registry',
          url: 'https://clinicaltrials.gov/study/NCT05550604',
          authority: SourceAuthority.secondary,
          identifiers: const SourceIdentifiers(nct: 'NCT05550604'),
        ),
        from('one.example'),
        from('two.example', nct: 'NCT05550604'),
      ]);
      expect(clusters.single.primary.title, 'one.example');
      expect(clusters.single.others, hasLength(2));
    });

    test('normalizeDoi strips link and scheme prefixes consistently', () {
      for (final raw in [
        '10.5555/ABC.1',
        '  https://doi.org/10.5555/ABC.1  ',
        'http://dx.doi.org/10.5555/abc.1',
        'DOI: 10.5555/Abc.1',
      ]) {
        expect(normalizeDoi(raw), '10.5555/abc.1', reason: raw);
      }
    });

    test(
      'a bridging record merges multiple paper groups and paperless trials',
      () {
        final byDoi = record(
          title: 'By DOI',
          url: 'https://journal.example/paper-1',
          identifiers: const SourceIdentifiers(
            doi: 'https://doi.org/10.5555/bridge.1',
            nct: 'NCT05551111',
          ),
        );
        final byPmid = record(
          title: 'By PMID',
          url: 'https://pubmed.example/999111',
          identifiers: const SourceIdentifiers(
            pmid: '999111',
            nct: 'NCT05552222',
          ),
        );
        final trialOne = record(
          title: 'Trial 1',
          url: 'https://clinicaltrials.gov/study/NCT05551111',
          authority: SourceAuthority.secondary,
          identifiers: const SourceIdentifiers(nct: 'NCT05551111'),
        );
        final trialTwo = record(
          title: 'Trial 2',
          url: 'https://clinicaltrials.gov/study/NCT05552222',
          authority: SourceAuthority.secondary,
          identifiers: const SourceIdentifiers(nct: 'NCT05552222'),
        );
        final bridge = record(
          title: 'Bridge',
          url: 'https://europepmc.example/bridge',
          identifiers: const SourceIdentifiers(
            doi: 'doi: 10.5555/BRIDGE.1',
            pmid: '999111',
          ),
        );
        final followUp = record(
          title: 'Follow-up on canonical URL',
          url: 'https://journal.example/paper-1/?utm_source=rss',
          authority: SourceAuthority.usFda,
          regulator: Jurisdiction.us,
        );

        final clusters = clusterStudies([
          trialOne,
          trialTwo,
          byDoi,
          byPmid,
          bridge,
          followUp,
        ]);
        expect(clusters, hasLength(1));
        expect(clusters.single.primary.title, 'Follow-up on canonical URL');
        expect(clusters.single.others.map((source) => source.title), [
          'By DOI',
          'By PMID',
          'Bridge',
          'Trial 1',
          'Trial 2',
        ]);
        expect(
          clusters.single.identifiers,
          const SourceIdentifiers(
            doi: 'https://doi.org/10.5555/bridge.1',
            nct: 'NCT05551111',
            pmid: '999111',
          ),
        );
      },
    );

    test('trial-only matching follows least-recently-updated group order', () {
      final paperA = record(
        title: 'Paper A',
        url: 'https://journal.example/a',
        identifiers: const SourceIdentifiers(
          doi: '10.5555/a.1',
          nct: 'NCT05550604',
        ),
      );
      final paperB = record(
        title: 'Paper B',
        url: 'https://journal.example/b',
        identifiers: const SourceIdentifiers(
          doi: '10.5555/b.1',
          nct: 'NCT05550604',
        ),
      );
      final paperAUpdate = record(
        title: 'Paper A Index',
        url: 'https://index.example/a',
        identifiers: const SourceIdentifiers(doi: '10.5555/a.1'),
      );
      final trialOnly = record(
        title: 'Registry',
        url: 'https://clinicaltrials.gov/study/NCT05550604',
        authority: SourceAuthority.secondary,
        identifiers: const SourceIdentifiers(nct: 'NCT05550604'),
      );

      // Updating Paper A moves its active group behind Paper B, so a
      // subsequent trial-only record joins Paper B while clusters remain
      // sorted by earliest member arrival.
      final clusters = clusterStudies([
        paperA,
        paperB,
        paperAUpdate,
        trialOnly,
      ]);
      expect(
        [
          for (final cluster in clusters)
            [
              for (final source in [cluster.primary, ...cluster.others])
                source.title,
            ],
        ],
        [
          ['Paper A', 'Paper A Index'],
          ['Paper B', 'Registry'],
        ],
      );
    });

    test('a paperless record sharing a URL carries its group into the matching trial', () {
      final paperFirst = record(
        title: 'Paper T1',
        url: 'https://journal.example/t1',
        identifiers: const SourceIdentifiers(
          doi: '10.5555/t.1',
          nct: 'NCT05550001',
        ),
      );
      final paperSecond = record(
        title: 'Paper T2',
        url: 'https://journal.example/t2',
        identifiers: const SourceIdentifiers(
          doi: '10.5555/t.2',
          nct: 'NCT05550002',
        ),
      );
      final paperFirstUpdate = record(
        title: 'Paper T1 Update',
        url: 'https://index.example/t1',
        identifiers: const SourceIdentifiers(doi: '10.5555/t.1'),
      );
      final sharedUrlTrial1 = record(
        title: 'Shared URL T1',
        url: 'https://registry.example/shared',
        authority: SourceAuthority.secondary,
        identifiers: const SourceIdentifiers(nct: 'NCT05550003'),
      );
      final sharedUrlTrial2 = record(
        title: 'Shared URL T2',
        url: 'https://registry.example/shared?utm_medium=feed',
        authority: SourceAuthority.secondary,
        identifiers: const SourceIdentifiers(nct: 'NCT05550002'),
      );

      final clusters = clusterStudies([
        paperFirst,
        paperSecond,
        paperFirstUpdate,
        sharedUrlTrial1,
        sharedUrlTrial2,
      ]);
      expect(
        [
          for (final cluster in clusters)
            [
              for (final source in [cluster.primary, ...cluster.others])
                source.title,
            ],
        ],
        [
          ['Paper T1', 'Paper T1 Update'],
          ['Paper T2', 'Shared URL T1', 'Shared URL T2'],
        ],
      );
    });
  });

  group('integrity', () {
    test('a clear record has no findings', () {
      expect(checkIntegrity(const {}), isEmpty);
    });

    test('any signal blocks automatic publication', () {
      for (final signal in IntegritySignal.values) {
        expect(
          checkIntegrity({signal}).single.rule,
          RuleId.integrityRetractedOrTerminated,
          reason: signal.name,
        );
      }
    });

    test('only a confirmed retraction or withdrawal retracts by itself', () {
      RetractionStatus after(Set<IntegritySignal> signals) =>
          retractionStatusFor(signals);
      expect(after(const {}), RetractionStatus.clear);
      expect(after({IntegritySignal.retraction}), RetractionStatus.retracted);
      expect(after({IntegritySignal.withdrawal}), RetractionStatus.withdrawn);
      for (final signal in [
        IntegritySignal.expressionOfConcern,
        IntegritySignal.partialRetraction,
        IntegritySignal.trialSuspended,
        IntegritySignal.trialTerminated,
        IntegritySignal.trialWithdrawn,
        IntegritySignal.correction,
      ]) {
        expect(after({signal}), RetractionStatus.flagged, reason: signal.name);
      }
      expect(
        after({IntegritySignal.correction, IntegritySignal.retraction}),
        RetractionStatus.retracted,
      );
    });

    test('an outage never retracts or flags a published story', () {
      expect(
        retractionStatusFor({IntegritySignal.unreachable}),
        RetractionStatus.clear,
      );
      expect(
        retractionStatusFor({IntegritySignal.trialNotFound}),
        RetractionStatus.flagged,
      );
    });
  });
}
