import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

import 'support/files.dart';

void main() {
  final golden = Edition.fromJsonText(readGolden('edition_full.json'));

  Story storyCopy(
    Story source, {
    DateTime? updatedAt,
    String? correctionNote,
  }) => Story(
    id: source.id,
    cancerTag: source.cancerTag,
    evidenceStage: source.evidenceStage,
    jurisdiction: source.jurisdiction,
    approvalPathway: source.approvalPathway,
    isSupportiveCare: source.isSupportiveCare,
    badge: source.badge,
    headline: source.headline,
    whyItMatters: source.whyItMatters,
    layerTwoBody: source.layerTwoBody,
    studyContext: source.studyContext,
    glossary: source.glossary,
    primarySource: source.primarySource,
    correctionNote: correctionNote ?? source.correctionNote,
    updatedAt: updatedAt ?? source.updatedAt,
  );

  group('storage constants', () {
    test('match the canonical architecture values', () {
      expect(
        editionEndpointUrl,
        'https://readchairside.com/edition/v1/latest.json',
      );
      expect(editionCacheFileName, 'edition_cache_v1.json');
      expect(editionForegroundRefreshAge, const Duration(hours: 3));
      expect(editionStaleAge, const Duration(hours: 36));
      expect(nodsStorageKey, 'chairside.nods.v1');
      expect(maxStoredNods, 500);
      expect(savedStoriesStorageKey, 'chairside.saved.v1');
      expect(visitNoteStorageKey, 'chairside.visit_note.v1');
      expect(editionWatermarkStorageKey, 'chairside.edition_watermark.v1');
    });
  });

  group('EditionWatermark and shouldAcceptEdition', () {
    test('round-trips JSON and accepts initial or newer editions', () {
      final watermark = EditionWatermark.fromEdition(golden);
      expect(EditionWatermark.fromJson(watermark.toJson()), watermark);
      expect(shouldAcceptEdition(golden), isTrue);
      expect(shouldAcceptEdition(golden, watermark: watermark), isTrue);

      final newerSameDay = Edition(
        editionDate: golden.editionDate,
        publishedAt: golden.publishedAt.add(const Duration(minutes: 5)),
        stories: golden.stories,
        retractedIds: golden.retractedIds,
      );
      expect(shouldAcceptEdition(newerSameDay, watermark: watermark), isTrue);

      final newerDay = Edition(
        editionDate: golden.editionDate.addDays(1),
        publishedAt: golden.publishedAt.subtract(const Duration(hours: 1)),
        stories: golden.stories,
      );
      expect(shouldAcceptEdition(newerDay, watermark: watermark), isTrue);
    });

    test('rejects older edition_date and earlier same-day publishedAt', () {
      final watermark = EditionWatermark.fromEdition(golden);
      final olderDay = Edition(
        editionDate: golden.editionDate.addDays(-1),
        publishedAt: golden.publishedAt.add(const Duration(hours: 2)),
        stories: golden.stories,
      );
      expect(shouldAcceptEdition(olderDay, watermark: watermark), isFalse);

      final earlierSameDay = Edition(
        editionDate: golden.editionDate,
        publishedAt: golden.publishedAt.subtract(const Duration(seconds: 1)),
        stories: golden.stories,
      );
      expect(
        shouldAcceptEdition(earlierSameDay, watermark: watermark),
        isFalse,
      );
    });
  });

  group('isEditionStale', () {
    test('uses the 36-hour threshold against publishedAt', () {
      final base = golden.publishedAt;
      expect(
        isEditionStale(golden, now: base.add(const Duration(hours: 36))),
        isFalse,
      );
      expect(
        isEditionStale(
          golden,
          now: base.add(const Duration(hours: 36, seconds: 1)),
        ),
        isTrue,
      );
    });
  });

  group('parseTrustedHttpsUrl', () {
    test(
      'accepts clean https URLs and rejects unsafe or credentialed ones',
      () {
        expect(
          parseTrustedHttpsUrl(' https://doi.org/10.1056/NEJMoa2502760 ')
              .toString(),
          'https://doi.org/10.1056/NEJMoa2502760',
        );
        expect(parseTrustedHttpsUrl('http://doi.org/10.1056/a'), isNull);
        expect(parseTrustedHttpsUrl('javascript:alert(1)'), isNull);
        expect(
          parseTrustedHttpsUrl('https://user:pw@doi.org/10.1056/a'),
          isNull,
        );
        expect(parseTrustedHttpsUrl('https:///path'), isNull);
        expect(parseTrustedHttpsUrl('https://doi.org/a b'), isNull);
      },
    );
  });

  group('toggleNod', () {
    test('adds, removes and caps at maxStoredNods dropping the oldest', () {
      var list = toggleNod(const [], 'story-1');
      expect(list, ['story-1']);
      list = toggleNod(list, 'story-2');
      expect(list, ['story-1', 'story-2']);
      list = toggleNod(list, 'story-1');
      expect(list, ['story-2']);

      final full = [for (var i = 0; i < maxStoredNods; i++) 's-$i'];
      final capped = toggleNod(full, 's-new');
      expect(capped, hasLength(maxStoredNods));
      expect(capped.first, 's-1');
      expect(capped.last, 's-new');
    });
  });

  group('SavedStory and reconcileSavedStories', () {
    test('round-trips JSON and validates question length', () {
      final s0 = golden.stories.first;
      final saved = SavedStory(
        story: s0,
        savedAt: DateTime.utc(2026, 12, 15, 10),
        question: 'Does this fit my treatment plan?',
      );
      final roundTripped = SavedStory.fromJson(saved.toJson());
      expect(roundTripped.story.id, s0.id);
      expect(roundTripped.question, saved.question);
      expect(roundTripped.isRetracted, isFalse);

      expect(
        () => SavedStory(
          story: s0,
          savedAt: DateTime.utc(2026, 12, 15, 10),
          question: 'a' * (AppCopy.questionMaxCharacters + 1),
        ),
        throwsArgumentError,
      );
    });

    test(
      'keeps retracted stories flagged and updates non-retracted corrections',
      () {
        final s0 = golden.stories[0];
        final s1 = golden.stories[1];
        final saved = [
          SavedStory(
            story: s0,
            savedAt: DateTime.utc(2026, 12, 15, 9),
            question: 'Question to keep',
          ),
          SavedStory(
            story: s1,
            savedAt: DateTime.utc(2026, 12, 15, 9),
            question: 'Second question',
          ),
        ];

        final correctedS0 = storyCopy(
          s0,
          updatedAt: s0.updatedAt.add(const Duration(hours: 2)),
          correctionNote: 'Corrected dosage unit.',
        );
        final nextEdition = Edition(
          editionDate: golden.editionDate.addDays(1),
          publishedAt: golden.publishedAt.add(const Duration(days: 1)),
          stories: [correctedS0],
          retractedIds: [s1.id],
        );

        final reconciled = reconcileSavedStories(saved, nextEdition);
        expect(reconciled, hasLength(2));
        expect(reconciled[0].isRetracted, isFalse);
        expect(reconciled[0].story.correctionNote, 'Corrected dosage unit.');
        expect(reconciled[0].question, 'Question to keep');

        expect(reconciled[1].isRetracted, isTrue);
        expect(reconciled[1].story.id, s1.id);
        expect(reconciled[1].question, 'Second question');
      },
    );
  });
}
