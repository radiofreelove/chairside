import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import 'support/repository.dart';
import 'support/story_fixtures.dart';

const _id = '5b0e6c52-7a1f-4d0e-9c1b-2f6a8d3e4b01';

Map<String, Object?> _entry([Map<String, Object?> changes = const {}]) => {
  'kind': 'correction',
  'date': '2027-02-03',
  'story_id': _id,
  'headline': 'A headline.',
  'note': 'The first version gave the wrong year. It is 2025.',
  'source_url': 'https://doi.org/10.1056/NEJMoa2502760',
  ...changes,
};

Map<String, Object?> _log(List<Map<String, Object?>> entries) => {
  'format': 'chairside.corrections',
  'version': 1,
  'entries': entries,
};

void main() {
  test('reads the committed log', () {
    final text = File('${repositoryRoot()}/config/corrections.json')
        .readAsStringSync();
    expect(CorrectionsLog.parse(text).encode(), text);
  });

  test('reads every field', () {
    final entry = CorrectionsLog.fromJson(_log([_entry()])).entries.single;
    expect(entry.kind, CorrectionKind.correction);
    expect(entry.date, CalendarDate.parse('2027-02-03'));
    expect(entry.storyId, _id);
    expect(entry.headline, 'A headline.');
    expect(entry.note, startsWith('The first version'));
    expect(entry.sourceUrl, 'https://doi.org/10.1056/NEJMoa2502760');
  });

  test('writes what it read', () {
    final log = CorrectionsLog.fromJson(
      _log([
        _entry({'kind': 'retraction', 'date': '2027-03-01'}),
        _entry(),
      ]),
    );
    expect(jsonDecode(log.encode()), log.toJson());
    expect(log.encode(), endsWith('}\n'));
    expect(CorrectionsLog.parse(log.encode()).toJson(), log.toJson());
  });

  CorrectionEntry entry(
    String date, [
    Map<String, Object?> changes = const {},
  ]) => CorrectionsLog.fromJson(
    _log([
      _entry({'date': date, ...changes}),
    ]),
  ).entries.single;

  test('puts the newest entry first and never adds one twice', () {
    final log = CorrectionsLog.fromJson(_log([]))
        .withEntry(entry('2027-02-03'))
        .withEntry(entry('2027-03-01'))
        .withEntry(entry('2027-01-09'))
        .withEntry(entry('2027-02-03'));
    expect(log.entries.map((entry) => '${entry.date}'), [
      '2027-03-01',
      '2027-02-03',
      '2027-01-09',
    ]);
  });

  test('knows a change again, whatever its note says', () {
    final log = CorrectionsLog.fromJson(_log([]))
        .withEntry(entry('2027-02-03'))
        .withEntry(entry('2027-02-01'));
    final reworded = entry('2027-02-03', {'note': 'The year was wrong.'});
    expect(log.tellsOf(reworded), isTrue);
    expect(log.tellsOf(entry('2027-02-04')), isFalse);
    expect(log.tellsOf(entry('2027-02-03', {'kind': 'retraction'})), isFalse);
    expect(log.withEntry(reworded).entries.map((entry) => entry.note), [
      'The year was wrong.',
      startsWith('The first version'),
    ]);
  });

  test('refuses a broken entry', () {
    for (final change in <Map<String, Object?>>[
      {'kind': 'update'},
      {'date': '2027-02-30'},
      {'story_id': 'story-1'},
      {'headline': ''},
      {'note': ''},
      {'note': List.filled(81, 'word').join(' ')},
      {'note': 'It works!'},
      {'note': 'One line.\nAnother line.'},
      {'source_url': 'http://example.com/'},
    ]) {
      expect(
        () => CorrectionsLog.fromJson(_log([_entry(change)])),
        throwsA(isA<EditionFormatException>()),
        reason: '$change',
      );
    }
    expect(
      () => CorrectionsLog.parse('not json'),
      throwsA(isA<EditionFormatException>()),
    );
  });

  test('refuses entries that are out of order', () {
    expect(
      () => CorrectionsLog.fromJson(
        _log([
          _entry({'date': '2027-01-09'}),
          _entry({'date': '2027-02-03'}),
        ]),
      ),
      throwsA(isA<EditionFormatException>()),
    );
  });

  test('finds the changes in an edition that it says nothing about', () {
    final corrected = Story.fromJson(specificationStory()..['id'] = storyId(1))
        .withCorrection(
          note: 'The trial had 380 adults.',
          updatedAt: DateTime.utc(2027, 1, 16, 9),
        );
    final edition = Edition(
      editionDate: CalendarDate.parse('2027-01-15'),
      publishedAt: DateTime.utc(2027, 1, 16, 9),
      stories: [Story.fromJson(specificationStory()), corrected],
      retractedIds: [storyId(2)],
    );
    final correction = _entry({'date': '2027-01-16', 'story_id': storyId(1)});
    final retraction = _entry({
      'kind': 'retraction',
      'date': '2027-01-02',
      'story_id': storyId(2),
    });
    List<String> missing(List<Map<String, Object?>> entries) =>
        CorrectionsLog.fromJson(_log(entries)).missingFrom(edition);

    expect(missing([]), [storyId(1), storyId(2)]);
    expect(missing([correction]), [storyId(2)]);
    expect(missing([correction, retraction]), isEmpty);
    expect(
      missing([
        {...correction, 'date': '2027-01-12'},
        {...retraction, 'kind': 'correction'},
      ]),
      [storyId(1), storyId(2)],
      reason: 'an older correction, and a correction of a withdrawn story',
    );
  });

  group('checkCorrectionNote', () {
    test('accepts a plain note', () {
      expect(
        checkCorrectionNote('The trial had 889 people, not 898.'),
        isEmpty,
      );
    });

    test('names each problem', () {
      expect(checkCorrectionNote('').map((finding) => finding.rule), [
        RuleId.requiredField,
      ]);
      expect(
        checkCorrectionNote(List.filled(81, 'word').join(' '))
            .map((finding) => finding.rule),
        [RuleId.wordLimit],
      );
      expect(checkCorrectionNote('A miracle!').map((finding) => finding.rule), [
        RuleId.hypeMiracle,
        RuleId.formExclamationMark,
      ]);
    });
  });
}
