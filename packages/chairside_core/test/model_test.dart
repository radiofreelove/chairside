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
}
