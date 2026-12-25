import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import 'support/story_fixtures.dart';

Matcher throwsAt(String path) =>
    throwsA(isA<EditionFormatException>().having((e) => e.path, 'path', path));

void main() {
  test('the specification example decodes and encodes without any change', () {
    final json = specificationEdition();
    final edition = Edition.fromJson(json);
    expect(edition.editionDate.toString(), '2027-01-15');
    expect(edition.publishedAt, DateTime.utc(2027, 1, 15, 8, 21, 4));
    final story = edition.stories.single;
    expect(story.cancerTag, CancerTag.supportiveCare);
    expect(story.evidenceStage, EvidenceStage.phase3Trial);
    expect(story.isSupportiveCare, isTrue);
    expect(story.keyTakeaways, hasLength(3));
    expect(story.keyTakeaways.first.label, 'By the numbers');
    expect(story.primarySource.identifiers.nct, 'NCT02116530');
    expect(story.audit.auditorModels, hasLength(2));
    expect(story.correctionNote, isNull);
    expect(jsonEncode(edition.toJson()), jsonEncode(json));
  });

  test('no line on a screen can start with the dot of a badge', () {
    final story = Edition.fromJson(specificationEdition()).stories.single;
    expect(story.badge, 'Phase 3 trial · Nausea prevention');
    expect(story.badgeLine, 'Phase 3 trial\u00A0· Nausea prevention');
  });

  test('a spoken badge reads middle dots as natural pauses', () {
    final story = Edition.fromJson(specificationEdition()).stories.single;
    expect(story.spokenBadge, 'Phase 3 trial, Nausea prevention');

    final nbspBadge = Story.fromJson(
      specificationStory()..['badge'] = 'FDA accelerated approval\u00A0· Lung',
    );
    expect(nbspBadge.spokenBadge, 'FDA accelerated approval, Lung');

    final plainBadge = Story.fromJson(
      specificationStory()..['badge'] = 'Phase 3 trial',
    );
    expect(plainBadge.spokenBadge, 'Phase 3 trial');
  });

  test('equal content means equal values', () {
    final a = Edition.fromJson(specificationEdition());
    final b = Edition.fromJson(specificationEdition());
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.stories.single, b.stories.single);
    final changed = specificationStory()..['headline'] = 'Something else.';
    expect(Story.fromJson(changed), isNot(a.stories.single));
  });

  test('unknown optional fields are ignored at every level', () {
    final json = specificationEdition();
    json['added_later'] = {'anything': true};
    final story =
        (json['stories']! as List<Object?>).single! as Map<String, Object?>;
    story['added_later'] = 1;
    (story['primary_source']! as Map<String, Object?>)['added_later'] = [1];
    (story['audit']! as Map<String, Object?>)['added_later'] = 'x';
    expect(Edition.fromJson(json), Edition.fromJson(specificationEdition()));
  });

  test('every required edition field must be present', () {
    for (final key in specificationEdition().keys.toList()) {
      final json = specificationEdition()..remove(key);
      expect(() => Edition.fromJson(json), throwsAt(key), reason: key);
    }
  });

  test('every required story field must be present', () {
    for (final key in specificationStory().keys.toList()) {
      if (key == 'correction_note') continue;
      final json = specificationStory()..remove(key);
      expect(() => Story.fromJson(json), throwsAt(key), reason: key);
    }
  });

  test('a missing correction note reads the same as null', () {
    final json = specificationStory()..remove('correction_note');
    expect(Story.fromJson(json).correctionNote, isNull);
  });

  test('nested required fields report their full path', () {
    final takeaway = specificationStory();
    ((takeaway['key_takeaways']! as List<Object?>)[1]! as Map<String, Object?>)
        .remove('text');
    expect(() => Story.fromJson(takeaway), throwsAt('key_takeaways[1].text'));

    final source = specificationStory();
    (source['primary_source']! as Map<String, Object?>).remove('publisher');
    expect(() => Story.fromJson(source), throwsAt('primary_source.publisher'));

    final audit = specificationStory();
    (audit['audit']! as Map<String, Object?>).remove('drafter_model');
    expect(() => Story.fromJson(audit), throwsAt('audit.drafter_model'));
  });

  test('wrong types are rejected instead of converted', () {
    void rejects(String key, Object? value) {
      final json = specificationStory()..[key] = value;
      expect(() => Story.fromJson(json), throwsAt(key), reason: '$key=$value');
    }

    rejects('headline', 12);
    rejects('headline', '');
    rejects('headline', null);
    rejects('is_supportive_care', 'true');
    rejects('is_supportive_care', 1);
    rejects('key_takeaways', 'none');
    rejects('glossary', null);
    rejects('primary_source', <Object?>[]);
    rejects('correction_note', 7);

    final audit = specificationStory();
    (audit['audit']! as Map<String, Object?>)['rules_passed'] = 57.5;
    expect(() => Story.fromJson(audit), throwsAt('audit.rules_passed'));
  });

  test('unknown enum values are rejected', () {
    for (final key in [
      'cancer_tag',
      'evidence_stage',
      'jurisdiction',
      'approval_pathway',
    ]) {
      final json = specificationStory()..[key] = 'something_new';
      expect(() => Story.fromJson(json), throwsAt(key), reason: key);
    }
  });

  test('story ids must be lowercase UUIDs', () {
    for (final id in [
      '6F1C0A52-8E2B-4C47-9A53-0D6F3A1C2B7E',
      '6f1c0a528e2b4c479a530d6f3a1c2b7e',
      '6f1c0a52-8e2b-4c47-9a53-0d6f3a1c2b7',
      '6f1c0a52-8e2b-4c47-9a53-0d6f3a1c2b7g',
      '{6f1c0a52-8e2b-4c47-9a53-0d6f3a1c2b7e}',
      ' 6f1c0a52-8e2b-4c47-9a53-0d6f3a1c2b7e',
      '',
    ]) {
      final json = specificationStory()..['id'] = id;
      expect(() => Story.fromJson(json), throwsAt('id'), reason: id);
    }
  });

  test('source links must be plain https URLs', () {
    for (final url in [
      'http://doi.org/10.1056/NEJMoa1515725',
      'HTTPS//doi.org/x',
      'javascript:alert(1)',
      'https://',
      'https://localhost/x',
      'https://user@doi.org/x',
      'https://doi.org:8443/x',
      'https://doi .org/x',
      'https://doi.org/a b',
      'https://doi.org/\u0000',
      'ftp://doi.org/x',
      '//doi.org/x',
    ]) {
      final json = specificationStory();
      (json['primary_source']! as Map<String, Object?>)['url'] = url;
      expect(
        () => Story.fromJson(json),
        throwsAt('primary_source.url'),
        reason: url,
      );
    }
    expect(isPlainHttpsUrl('https://doi.org/10.1056/NEJMoa1515725'), isTrue);
    expect(isPlainHttpsUrl('https://www.fda.gov/drugs/a?b=c#d'), isTrue);
    expect(isPlainHttpsUrl('https://doi.org:443/x'), isTrue);
  });

  test('duplicate stories and retracted live stories are rejected', () {
    final duplicate = editionWithStories(2);
    final stories = duplicate['stories']! as List<Object?>;
    (stories[1]! as Map<String, Object?>)['id'] = storyId(0);
    expect(() => Edition.fromJson(duplicate), throwsAt('stories[1].id'));

    final retracted = editionWithStories(2)..['retracted_ids'] = [storyId(1)];
    expect(() => Edition.fromJson(retracted), throwsAt('retracted_ids[0]'));

    final elsewhere = editionWithStories(2)..['retracted_ids'] = [storyId(9)];
    expect(Edition.fromJson(elsewhere).retractedIds, [storyId(9)]);

    final badId = editionWithStories(1)..['retracted_ids'] = ['nope'];
    expect(() => Edition.fromJson(badId), throwsAt('retracted_ids[0]'));

    final twice = editionWithStories(1)
      ..['retracted_ids'] = [storyId(9), storyId(9)];
    expect(() => Edition.fromJson(twice), throwsAt('retracted_ids[1]'));
  });

  test('dates and timestamps are strict', () {
    void rejects(String key, String value) {
      final json = specificationEdition()..[key] = value;
      expect(() => Edition.fromJson(json), throwsAt(key), reason: value);
    }

    rejects('edition_date', '2027-02-30');
    rejects('published_at', '2027-01-15T08:21:04+00:00');
    final story = specificationStory()..['updated_at'] = '2027-01-15';
    expect(() => Story.fromJson(story), throwsAt('updated_at'));
  });

  test('format and version are checked first', () {
    final format = specificationEdition()..['format'] = 'chairside.other';
    expect(() => Edition.fromJson(format), throwsAt('format'));
    final version = specificationEdition()..['version'] = 2;
    expect(() => Edition.fromJson(version), throwsAt('version'));
  });

  test('an edition may be empty after a retraction', () {
    final json = editionWithStories(0)..['retracted_ids'] = [storyId(0)];
    expect(Edition.fromJson(json).stories, isEmpty);
  });

  test('identifiers may be absent', () {
    final json = specificationStory();
    (json['primary_source']! as Map<String, Object?>)['identifiers'] =
        <String, Object?>{'doi': null, 'nct': null, 'pmid': null};
    final ids = Story.fromJson(json).primarySource.identifiers;
    expect([ids.doi, ids.nct, ids.pmid], [null, null, null]);
  });

  group('signed envelope', () {
    Map<String, Object?> envelope() => {
      'format': 'chairside.signed-edition',
      'version': 1,
      'key_id': '2027-01',
      'payload': 'AAEC',
      'signature': encodeStandardBase64(List.filled(64, 7)),
    };

    test('decodes and encodes without change', () {
      final parsed = SignedEditionEnvelope.fromJson(envelope());
      expect(parsed.keyId, '2027-01');
      expect(jsonEncode(parsed.toJson()), jsonEncode(envelope()));
    });

    test('rejects missing fields, wrong formats, and odd key ids', () {
      for (final key in envelope().keys.toList()) {
        final json = envelope()..remove(key);
        expect(
          () => SignedEditionEnvelope.fromJson(json),
          throwsAt(key),
          reason: key,
        );
      }
      for (final id in [
        '',
        '2027',
        '2027-13',
        '2027-1',
        'latest',
        '2027-01 ',
      ]) {
        final json = envelope()..['key_id'] = id;
        expect(
          () => SignedEditionEnvelope.fromJson(json),
          throwsAt('key_id'),
          reason: id,
        );
      }
    });
  });

  group('value equality and hashCode', () {
    test('PrimarySource checks identity and every field', () {
      final base = Story.fromJson(specificationStory()).primarySource;
      final copy = PrimarySource(
        title: base.title,
        publisher: base.publisher,
        url: base.url,
        publishedOn: base.publishedOn,
        credit: base.credit,
        identifiers: base.identifiers,
      );
      expect(base == base, isTrue);
      expect(base, copy);
      expect(base.hashCode, copy.hashCode);

      expect(
        PrimarySource(
          title: 'Different title',
          publisher: base.publisher,
          url: base.url,
          publishedOn: base.publishedOn,
          credit: base.credit,
          identifiers: base.identifiers,
        ),
        isNot(base),
      );
      expect(
        PrimarySource(
          title: base.title,
          publisher: 'Different publisher',
          url: base.url,
          publishedOn: base.publishedOn,
          credit: base.credit,
          identifiers: base.identifiers,
        ),
        isNot(base),
      );
      expect(
        PrimarySource(
          title: base.title,
          publisher: base.publisher,
          url: 'https://doi.org/10.1056/other',
          publishedOn: base.publishedOn,
          credit: base.credit,
          identifiers: base.identifiers,
        ),
        isNot(base),
      );
      expect(
        PrimarySource(
          title: base.title,
          publisher: base.publisher,
          url: base.url,
          publishedOn: CalendarDate.parse('2027-01-11'),
          credit: base.credit,
          identifiers: base.identifiers,
        ),
        isNot(base),
      );
      expect(
        PrimarySource(
          title: base.title,
          publisher: base.publisher,
          url: base.url,
          publishedOn: base.publishedOn,
          credit: null,
          identifiers: base.identifiers,
        ),
        isNot(base),
      );
      expect(
        PrimarySource(
          title: base.title,
          publisher: base.publisher,
          url: base.url,
          publishedOn: base.publishedOn,
          credit: base.credit,
          identifiers: const SourceIdentifiers(),
        ),
        isNot(base),
      );
    });

    test('AuditStamp checks identity, fields, and auditorModels order', () {
      final base = Story.fromJson(specificationStory()).audit;
      final copy = AuditStamp(
        rulesPassed: base.rulesPassed,
        compositeScore: base.compositeScore,
        verifiedClaims: base.verifiedClaims,
        drafterModel: base.drafterModel,
        auditorModels: [...base.auditorModels],
      );
      expect(base == base, isTrue);
      expect(base, copy);
      expect(base.hashCode, copy.hashCode);

      expect(
        AuditStamp(
          rulesPassed: base.rulesPassed - 1,
          compositeScore: base.compositeScore,
          verifiedClaims: base.verifiedClaims,
          drafterModel: base.drafterModel,
          auditorModels: base.auditorModels,
        ),
        isNot(base),
      );
      expect(
        AuditStamp(
          rulesPassed: base.rulesPassed,
          compositeScore: base.compositeScore - 1,
          verifiedClaims: base.verifiedClaims,
          drafterModel: base.drafterModel,
          auditorModels: base.auditorModels,
        ),
        isNot(base),
      );
      expect(
        AuditStamp(
          rulesPassed: base.rulesPassed,
          compositeScore: base.compositeScore,
          verifiedClaims: base.verifiedClaims - 1,
          drafterModel: base.drafterModel,
          auditorModels: base.auditorModels,
        ),
        isNot(base),
      );
      expect(
        AuditStamp(
          rulesPassed: base.rulesPassed,
          compositeScore: base.compositeScore,
          verifiedClaims: base.verifiedClaims,
          drafterModel: 'other-model',
          auditorModels: base.auditorModels,
        ),
        isNot(base),
      );
      expect(
        AuditStamp(
          rulesPassed: base.rulesPassed,
          compositeScore: base.compositeScore,
          verifiedClaims: base.verifiedClaims,
          drafterModel: base.drafterModel,
          auditorModels: base.auditorModels.reversed.toList(),
        ),
        isNot(base),
      );
    });

    test('Story checks identity, fields, list order, and UTC second time', () {
      final base = Story.fromJson(specificationStory());
      final copy = Story.fromJson(specificationStory());
      expect(base == base, isTrue);
      expect(base, copy);
      expect(base.hashCode, copy.hashCode);

      Story copyWith({
        String? id,
        CancerTag? cancerTag,
        EvidenceStage? evidenceStage,
        Jurisdiction? jurisdiction,
        ApprovalPathway? approvalPathway,
        bool? isSupportiveCare,
        String? badge,
        String? headline,
        String? whyItMatters,
        List<Takeaway>? keyTakeaways,
        String? howItWorks,
        String? whatsMissing,
        List<GlossaryItem>? glossary,
        PrimarySource? primarySource,
        AuditStamp? audit,
        String? correctionNote,
        DateTime? updatedAt,
      }) => Story(
        id: id ?? base.id,
        cancerTag: cancerTag ?? base.cancerTag,
        evidenceStage: evidenceStage ?? base.evidenceStage,
        jurisdiction: jurisdiction ?? base.jurisdiction,
        approvalPathway: approvalPathway ?? base.approvalPathway,
        isSupportiveCare: isSupportiveCare ?? base.isSupportiveCare,
        badge: badge ?? base.badge,
        headline: headline ?? base.headline,
        whyItMatters: whyItMatters ?? base.whyItMatters,
        keyTakeaways: keyTakeaways ?? base.keyTakeaways,
        howItWorks: howItWorks ?? base.howItWorks,
        whatsMissing: whatsMissing ?? base.whatsMissing,
        glossary: glossary ?? base.glossary,
        primarySource: primarySource ?? base.primarySource,
        audit: audit ?? base.audit,
        correctionNote: correctionNote ?? base.correctionNote,
        updatedAt: updatedAt ?? base.updatedAt,
      );

      expect(copyWith(id: storyId(1)), isNot(base));
      expect(copyWith(cancerTag: CancerTag.lung), isNot(base));
      expect(copyWith(evidenceStage: EvidenceStage.phase2Trial), isNot(base));
      expect(copyWith(jurisdiction: Jurisdiction.us), isNot(base));
      expect(
        copyWith(approvalPathway: ApprovalPathway.accelerated),
        isNot(base),
      );
      expect(copyWith(isSupportiveCare: false), isNot(base));
      expect(copyWith(badge: 'Phase 2 trial · Other'), isNot(base));
      expect(copyWith(headline: 'Different headline.'), isNot(base));
      expect(copyWith(whyItMatters: 'Different reason.'), isNot(base));
      expect(
        copyWith(keyTakeaways: base.keyTakeaways.reversed.toList()),
        isNot(base),
      );
      expect(copyWith(howItWorks: 'Different mechanism.'), isNot(base));
      expect(copyWith(whatsMissing: 'Different caveat.'), isNot(base));
      expect(
        copyWith(
          glossary: [
            ...base.glossary,
            const GlossaryItem(
              term: 'Placebo',
              definition: 'An inactive pill.',
            ),
          ],
        ),
        isNot(base),
      );
      final twoGlossary = copyWith(
        glossary: const [
          GlossaryItem(term: 'A', definition: 'First'),
          GlossaryItem(term: 'B', definition: 'Second'),
        ],
      );
      final swappedGlossary = copyWith(
        glossary: const [
          GlossaryItem(term: 'B', definition: 'Second'),
          GlossaryItem(term: 'A', definition: 'First'),
        ],
      );
      expect(swappedGlossary, isNot(twoGlossary));
      expect(
        copyWith(
          primarySource: PrimarySource(
            title: 'Other',
            publisher: base.primarySource.publisher,
            url: base.primarySource.url,
            publishedOn: base.primarySource.publishedOn,
            credit: base.primarySource.credit,
            identifiers: base.primarySource.identifiers,
          ),
        ),
        isNot(base),
      );
      expect(
        copyWith(
          audit: AuditStamp(
            rulesPassed: base.audit.rulesPassed,
            compositeScore: base.audit.compositeScore - 1,
            verifiedClaims: base.audit.verifiedClaims,
            drafterModel: base.audit.drafterModel,
            auditorModels: base.audit.auditorModels,
          ),
        ),
        isNot(base),
      );
      expect(copyWith(correctionNote: 'Corrected dosage.'), isNot(base));

      // Same UTC second with sub-second offset and local DateTime flag.
      final subSecondUtc = copyWith(
        updatedAt: base.updatedAt.add(
          const Duration(milliseconds: 987, microseconds: 654),
        ),
      );
      final localSameSecond = copyWith(
        updatedAt: base.updatedAt
            .add(const Duration(milliseconds: 420))
            .toLocal(),
      );
      expect(subSecondUtc, base);
      expect(subSecondUtc.hashCode, base.hashCode);
      expect(localSameSecond, base);
      expect(localSameSecond.hashCode, base.hashCode);

      // Next UTC second is not equal.
      expect(
        copyWith(updatedAt: base.updatedAt.add(const Duration(seconds: 1))),
        isNot(base),
      );
    });

    test(
      'Edition checks identity, fields, list order, and UTC second time',
      () {
        final base = Edition.fromJson(
          editionWithStories(2)..['retracted_ids'] = [storyId(8), storyId(9)],
        );
        final copy = Edition(
          editionDate: base.editionDate,
          publishedAt: base.publishedAt,
          stories: [...base.stories],
          retractedIds: [...base.retractedIds],
        );
        expect(base == base, isTrue);
        expect(base, copy);
        expect(base.hashCode, copy.hashCode);

        expect(
          Edition(
            editionDate: CalendarDate.parse('2027-01-16'),
            publishedAt: base.publishedAt,
            stories: base.stories,
            retractedIds: base.retractedIds,
          ),
          isNot(base),
        );
        expect(
          Edition(
            editionDate: base.editionDate,
            publishedAt: base.publishedAt.add(const Duration(seconds: 1)),
            stories: base.stories,
            retractedIds: base.retractedIds,
          ),
          isNot(base),
        );
        expect(
          Edition(
            editionDate: base.editionDate,
            publishedAt: base.publishedAt,
            stories: base.stories.reversed.toList(),
            retractedIds: base.retractedIds,
          ),
          isNot(base),
        );
        expect(
          Edition(
            editionDate: base.editionDate,
            publishedAt: base.publishedAt,
            stories: base.stories,
            retractedIds: base.retractedIds.reversed.toList(),
          ),
          isNot(base),
        );

        final subSecondLocal = Edition(
          editionDate: base.editionDate,
          publishedAt: base.publishedAt
              .add(const Duration(milliseconds: 750, microseconds: 321))
              .toLocal(),
          stories: base.stories,
          retractedIds: base.retractedIds,
        );
        expect(subSecondLocal, base);
        expect(subSecondLocal.hashCode, base.hashCode);

        // Pre-1970 sub-second timestamps floor toward negative infinity.
        final preEpochWhole = Edition(
          editionDate: base.editionDate,
          publishedAt: DateTime.utc(1969, 12, 31, 23, 59, 59),
          stories: base.stories,
          retractedIds: base.retractedIds,
        );
        final preEpochSubSecond = Edition(
          editionDate: base.editionDate,
          publishedAt: DateTime.utc(1969, 12, 31, 23, 59, 59, 500),
          stories: base.stories,
          retractedIds: base.retractedIds,
        );
        final epochZero = Edition(
          editionDate: base.editionDate,
          publishedAt: DateTime.utc(1970),
          stories: base.stories,
          retractedIds: base.retractedIds,
        );
        expect(preEpochSubSecond, preEpochWhole);
        expect(preEpochSubSecond.hashCode, preEpochWhole.hashCode);
        expect(preEpochSubSecond, isNot(epochZero));
      },
    );

    test('SavedStory checks identity and every field', () {
      final story = Story.fromJson(specificationStory());
      final base = SavedStory(
        story: story,
        savedOn: CalendarDate.parse('2027-01-15'),
        question: 'Ask about sleepiness?',
        isRetracted: false,
      );
      final copy = SavedStory(
        story: Story.fromJson(specificationStory()),
        savedOn: CalendarDate.parse('2027-01-15'),
        question: 'Ask about sleepiness?',
        isRetracted: false,
      );
      expect(base == base, isTrue);
      expect(base, copy);
      expect(base.hashCode, copy.hashCode);

      expect(
        base.copyWith(
          story: Story.fromJson(specificationStory()..['id'] = storyId(1)),
        ),
        isNot(base),
      );
      expect(
        SavedStory(
          story: story,
          savedOn: CalendarDate.parse('2027-01-16'),
          question: base.question,
          isRetracted: base.isRetracted,
        ),
        isNot(base),
      );
      expect(base.copyWith(question: ''), isNot(base));
      expect(base.copyWith(isRetracted: true), isNot(base));
    });
  });
}
