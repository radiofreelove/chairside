import 'dart:convert';

import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

import 'support/files.dart';

typedef Mutation = void Function(Map<String, Object?> edition);

Map<String, Object?> _full() =>
    copyJson(decodeGolden('edition_full.json'))! as Map<String, Object?>;

Map<String, Object?> _story(Map<String, Object?> edition, int index) =>
    (edition['stories']! as List<Object?>)[index]! as Map<String, Object?>;

Map<String, Object?> _source(Map<String, Object?> edition) =>
    _story(edition, 0)['primary_source']! as Map<String, Object?>;

Map<String, Object?> _identifiers(Map<String, Object?> edition) =>
    _source(edition)['identifiers']! as Map<String, Object?>;

void main() {
  group('golden files', () {
    for (final name in [
      'edition_full.json',
      'edition_empty.json',
      'edition_credits.json',
    ]) {
      test('$name follows the schema', () {
        expect(editionSchema.validate(decodeGolden(name)), isEmpty);
      });

      test('$name reads and writes back byte for byte', () {
        final text = readGolden(name);
        expect(Edition.fromJsonText(text).toPrettyJson(), text);
      });
    }

    test('the full golden uses every optional shape', () {
      final edition = Edition.fromJsonText(readGolden('edition_full.json'));
      expect(edition.stories, hasLength(maxStoriesPerEdition));
      expect(edition.editionDate, CalendarDate(2026, 12, 15));
      expect(edition.retractedIds, hasLength(1));
      final stories = edition.stories;
      expect(stories.where((s) => s.isSupportiveCare), hasLength(2));
      expect(stories.where((s) => s.correctionNote != null), hasLength(1));
      expect(stories.where((s) => s.glossary.isEmpty), isNotEmpty);
      expect(
        stories.where((s) => s.primarySource.identifiers.isEmpty),
        isNotEmpty,
      );
      final first = stories.first.primarySource.identifiers;
      expect(first.doi, isNotNull);
      expect(first.nct, isNotNull);
      expect(first.pmid, isNotNull);
    });

    test('the credits golden adds only credits to the full golden', () {
      final credits = Edition.fromJsonText(readGolden('edition_credits.json'));
      final credited = [
        for (final story in credits.stories)
          if (story.primarySource.credit != null) story.id,
      ];
      expect(credited, hasLength(2));
      final full = _full();
      for (final story in full['stories']! as List<Object?>) {
        final map = story! as Map<String, Object?>;
        if (credited.contains(map['id'])) {
          final source = map['primary_source']! as Map<String, Object?>;
          source['credit'] = credits.stories
              .firstWhere((s) => s.id == map['id'])
              .primarySource
              .credit;
        }
      }
      expect(Edition.fromJson(full).toPrettyJson(), credits.toPrettyJson());
    });

    test('editions from before credits read with no credit', () {
      final edition = Edition.fromJsonText(readGolden('edition_full.json'));
      expect(
        edition.stories.map((s) => s.primarySource.credit),
        everyElement(isNull),
      );
      expect(
        edition.toPrettyJson(),
        isNot(contains('"credit"')),
        reason: 'a story without a credit writes no credit field',
      );
    });

    test('the empty golden has no stories', () {
      final edition = Edition.fromJsonText(readGolden('edition_empty.json'));
      expect(edition.stories, isEmpty);
      expect(edition.retractedIds, isEmpty);
    });
  });

  group('payload bytes', () {
    final edition = Edition.fromJsonText(readGolden('edition_full.json'));

    test('are compact UTF-8 JSON that reads back to the same edition', () {
      final bytes = edition.toPayloadBytes();
      expect(utf8.decode(bytes), isNot(contains('\n')));
      expect(Edition.fromBytes(bytes).toPrettyJson(), edition.toPrettyJson());
    });

    test('keep characters outside ASCII as UTF-8', () {
      final source = _full();
      _story(source, 0)['badge'] = 'Caf\u00E9 study';
      final bytes = Edition.fromJson(source).toPayloadBytes();
      expect(utf8.decode(bytes), contains('Caf\u00E9 study'));
    });

    test('reject bytes that are not UTF-8', () {
      expect(
        () => Edition.fromBytes([0xFF, 0xFE]),
        throwsA(
          isA<EditionFormatException>().having((e) => e.path, 'path', r'$'),
        ),
      );
    });

    test('reject text that is not JSON', () {
      expect(
        () => Edition.fromJsonText('{"format": '),
        throwsA(isA<EditionFormatException>()),
      );
    });
  });

  group('accepts', () {
    final accepted = <String, Mutation>{
      'unknown fields at every level': (e) {
        e['future_field'] = 1;
        _story(e, 0)['future_field'] = 'x';
        _source(e)['future_field'] = <Object?>[];
        _identifiers(e)['future_id'] = 'abc';
      },
      'a story with no identifiers': (e) => _identifiers(e).clear(),
      'an empty glossary': (e) => _story(e, 0)['glossary'] = <Object?>[],
      'a correction note': (e) => _story(e, 0)['correction_note'] = 'Fixed.',
      'no stories': (e) => e['stories'] = <Object?>[],
      'a credit': (e) => _source(e)['credit'] = 'Source: Example Agency.',
      'a credit of 400 characters': (e) => _source(e)['credit'] = 'a' * 400,
    };
    for (final MapEntry(key: name, value: mutate) in accepted.entries) {
      test(name, () {
        final json = _full();
        mutate(json);
        expect(editionSchema.validate(json), isEmpty);
        expect(() => Edition.fromJson(json), returnsNormally);
      });
    }

    test('unknown fields are dropped when written back', () {
      final json = _full();
      json['future_field'] = 1;
      expect(Edition.fromJson(json).toJson(), isNot(contains('future_field')));
    });
  });

  group('rejects', () {
    // Each case: the change, the path the parser must name, and whether the
    // schema can see the problem too. Some rules (real calendar dates,
    // unique IDs across stories) are beyond JSON Schema.
    final rejected = <String, (Mutation, String, {bool schema})>{
      'a different format': (
        (e) => e['format'] = 'chairside.other',
        r'$.format',
        schema: true,
      ),
      'a different version': (
        (e) => e['version'] = 2,
        r'$.version',
        schema: true,
      ),
      'a missing edition date': (
        (e) => e.remove('edition_date'),
        r'$.edition_date',
        schema: true,
      ),
      'an edition date without zero padding': (
        (e) => e['edition_date'] = '2026-12-5',
        r'$.edition_date',
        schema: true,
      ),
      'an edition date that does not exist': (
        (e) => e['edition_date'] = '2026-02-30',
        r'$.edition_date',
        schema: false,
      ),
      'a published time with fractions of a second': (
        (e) => e['published_at'] = '2026-12-15T14:02:11.000Z',
        r'$.published_at',
        schema: true,
      ),
      'a published time with an offset': (
        (e) => e['published_at'] = '2026-12-15T14:02:11+00:00',
        r'$.published_at',
        schema: true,
      ),
      'seven stories': (
        (e) {
          final stories = e['stories']! as List<Object?>;
          stories.add(copyJson(stories.first));
        },
        r'$.stories',
        schema: true,
      ),
      'stories that are not a list': (
        (e) => e['stories'] = <String, Object?>{},
        r'$.stories',
        schema: true,
      ),
      'a story ID in capitals': (
        (e) => _story(e, 0)['id'] = 'F0C88600-CC13-43F4-ABF1-E728A6125607',
        r'$.stories[0].id',
        schema: true,
      ),
      'two stories with the same ID': (
        (e) => _story(e, 1)['id'] = _story(e, 0)['id'],
        r'$.stories[1].id',
        schema: false,
      ),
      'an unknown cancer tag': (
        (e) => _story(e, 0)['cancer_tag'] = 'GI',
        r'$.stories[0].cancer_tag',
        schema: true,
      ),
      'a cancer tag in the wrong case': (
        (e) => _story(e, 0)['cancer_tag'] = 'supportive care',
        r'$.stories[0].cancer_tag',
        schema: true,
      ),
      'an unknown evidence stage': (
        (e) => _story(e, 0)['evidence_stage'] = 'phase1_trial',
        r'$.stories[0].evidence_stage',
        schema: true,
      ),
      'a jurisdiction in capitals': (
        (e) => _story(e, 0)['jurisdiction'] = 'US',
        r'$.stories[0].jurisdiction',
        schema: true,
      ),
      'a null approval pathway': (
        (e) => _story(e, 0)['approval_pathway'] = null,
        r'$.stories[0].approval_pathway',
        schema: true,
      ),
      'a supportive care flag written as text': (
        (e) => _story(e, 0)['is_supportive_care'] = 'true',
        r'$.stories[0].is_supportive_care',
        schema: true,
      ),
      'an empty headline': (
        (e) => _story(e, 0)['headline'] = '',
        r'$.stories[0].headline',
        schema: true,
      ),
      'a headline of spaces': (
        (e) => _story(e, 0)['headline'] = '   ',
        r'$.stories[0].headline',
        schema: true,
      ),
      'a missing badge': (
        (e) => _story(e, 2).remove('badge'),
        r'$.stories[2].badge',
        schema: true,
      ),
      'a glossary entry with no definition': (
        (e) => (_story(e, 0)['glossary']! as List<Object?>)[0] = {
          'term': 'Placebo',
        },
        r'$.stories[0].glossary[0].definition',
        schema: true,
      ),
      'an http source URL': (
        (e) => _source(e)['url'] = 'http://example.org/a',
        r'$.stories[0].primary_source.url',
        schema: true,
      ),
      'a source URL with a space': (
        (e) => _source(e)['url'] = 'https://example.org/a b',
        r'$.stories[0].primary_source.url',
        schema: true,
      ),
      'a source URL with no host': (
        (e) => _source(e)['url'] = 'https:///a',
        r'$.stories[0].primary_source.url',
        schema: true,
      ),
      'a source date that does not exist': (
        (e) => _source(e)['published_on'] = '2026-11-31',
        r'$.stories[0].primary_source.published_on',
        schema: false,
      ),
      'a null DOI': (
        (e) => _identifiers(e)['doi'] = null,
        r'$.stories[0].primary_source.identifiers.doi',
        schema: true,
      ),
      'a DOI written as a link': (
        (e) => _identifiers(e)['doi'] = 'https://doi.org/10.5555/x',
        r'$.stories[0].primary_source.identifiers.doi',
        schema: true,
      ),
      'a short NCT number': (
        (e) => _identifiers(e)['nct'] = 'NCT123',
        r'$.stories[0].primary_source.identifiers.nct',
        schema: true,
      ),
      'a PubMed ID with a leading zero': (
        (e) => _identifiers(e)['pmid'] = '0123',
        r'$.stories[0].primary_source.identifiers.pmid',
        schema: true,
      ),
      'a missing correction note field': (
        (e) => _story(e, 0).remove('correction_note'),
        r'$.stories[0].correction_note',
        schema: true,
      ),
      'a null credit (omitted when absent)': (
        (e) => _source(e)['credit'] = null,
        r'$.stories[0].primary_source.credit',
        schema: true,
      ),
      'a blank credit': (
        (e) => _source(e)['credit'] = '  ',
        r'$.stories[0].primary_source.credit',
        schema: true,
      ),
      'a credit of 401 characters': (
        (e) => _source(e)['credit'] = 'a' * 401,
        r'$.stories[0].primary_source.credit',
        schema: true,
      ),
      'an empty correction note': (
        (e) => _story(e, 0)['correction_note'] = '',
        r'$.stories[0].correction_note',
        schema: true,
      ),
      'an updated time without seconds': (
        (e) => _story(e, 0)['updated_at'] = '2026-12-15T14:02Z',
        r'$.stories[0].updated_at',
        schema: true,
      ),
      'a retracted ID listed twice': (
        (e) {
          final ids = e['retracted_ids']! as List<Object?>;
          ids.add(ids.first);
        },
        r'$.retracted_ids[1]',
        schema: true,
      ),
      'a retracted ID that is still in the edition': (
        (e) => e['retracted_ids'] = [_story(e, 3)['id']],
        r'$.retracted_ids[0]',
        schema: false,
      ),
      'a retracted ID that is not a UUID': (
        (e) => e['retracted_ids'] = ['story-1'],
        r'$.retracted_ids[0]',
        schema: true,
      ),
    };
    for (final MapEntry(key: name, value: (mutate, path, :schema))
        in rejected.entries) {
      test(name, () {
        final json = _full();
        mutate(json);
        expect(
          () => Edition.fromJson(json),
          throwsA(
            isA<EditionFormatException>().having((e) => e.path, 'path', path),
          ),
        );
        final schemaErrors = editionSchema.validate(json);
        if (schema) {
          expect(schemaErrors, isNotEmpty, reason: 'the schema should fail');
        } else {
          expect(schemaErrors, isEmpty, reason: 'beyond JSON Schema');
        }
      });
    }

    test('a document that is not an object', () {
      expect(
        () => Edition.fromJson(<Object?>[]),
        throwsA(
          isA<EditionFormatException>().having((e) => e.path, 'path', r'$'),
        ),
      );
      expect(editionSchema.validate(<Object?>[]), isNotEmpty);
    });
  });

  group('constructors', () {
    final golden = Edition.fromJsonText(readGolden('edition_full.json'));
    final story = golden.stories.first;

    Story copy({String? id, String? headline, String? correctionNote}) => Story(
      id: id ?? story.id,
      cancerTag: story.cancerTag,
      evidenceStage: story.evidenceStage,
      jurisdiction: story.jurisdiction,
      approvalPathway: story.approvalPathway,
      isSupportiveCare: story.isSupportiveCare,
      badge: story.badge,
      headline: headline ?? story.headline,
      whyItMatters: story.whyItMatters,
      layerTwoBody: story.layerTwoBody,
      studyContext: story.studyContext,
      glossary: story.glossary,
      primarySource: story.primarySource,
      correctionNote: correctionNote,
      updatedAt: story.updatedAt,
    );

    test('a story needs a lowercase UUID and real text', () {
      expect(() => copy(id: 'abc'), throwsArgumentError);
      expect(() => copy(headline: ' '), throwsArgumentError);
      expect(() => copy(correctionNote: ''), throwsArgumentError);
      expect(copy().toJson(), story.toJson());
    });

    test('an edition holds at most six stories with unique IDs', () {
      expect(
        () => Edition(
          editionDate: golden.editionDate,
          publishedAt: golden.publishedAt,
          stories: [
            ...golden.stories,
            copy(id: _freshId),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => Edition(
          editionDate: golden.editionDate,
          publishedAt: golden.publishedAt,
          stories: [story, story],
        ),
        throwsArgumentError,
      );
    });

    test('a primary source must be https', () {
      expect(
        () => PrimarySource(
          title: 'T',
          publisher: 'P',
          url: 'http://example.org',
          publishedOn: CalendarDate(2026, 1, 1),
        ),
        throwsArgumentError,
      );
    });

    test('times are stored in UTC', () {
      final local = DateTime.utc(2026, 12, 15, 14, 2, 11).toLocal();
      final edition = Edition(
        editionDate: golden.editionDate,
        publishedAt: local,
        stories: const [],
      );
      expect(edition.publishedAt.isUtc, isTrue);
      expect(edition.toJson()['published_at'], '2026-12-15T14:02:11Z');
    });

    test('identifiers that are absent are omitted, not null', () {
      const identifiers = StudyIdentifiers(nct: 'NCT09999902');
      expect(identifiers.toJson(), {'nct': 'NCT09999902'});
      expect(const StudyIdentifiers().isEmpty, isTrue);
    });

    test('the lists cannot be changed after construction', () {
      expect(() => golden.stories.add(story), throwsUnsupportedError);
      expect(() => golden.retractedIds.add(_freshId), throwsUnsupportedError);
    });
  });

  test('EditionFormatException names its path', () {
    expect(
      const EditionFormatException(r'$.x', 'is wrong').toString(),
      r'EditionFormatException at $.x: is wrong',
    );
  });
}

const _freshId = '00000000-0000-4000-8000-000000000001';
