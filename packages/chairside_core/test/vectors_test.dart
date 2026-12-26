import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:collection/collection.dart';
import 'package:test/test.dart';

import 'support/repository.dart';

/// Runs every case in `test_vectors/`, exactly as `ChairsideCoreParityTests`
/// does in Swift. These tests read only the committed files, so a change in
/// either language that breaks the shared contract fails here or there.
void main() {
  test('every vector file is known to this test', () {
    final names = [
      for (final file in Directory(
        '${repositoryRoot()}/test_vectors',
      ).listSync())
        file.uri.pathSegments.last,
    ]..sort();
    expect(names, [
      'design_wcag_vectors.json',
      'ed25519_rfc8032.json',
      'edition_invalid_cases.json',
      'edition_retracted.json',
      'edition_valid_full.json',
      'reader_filter_visit_prep.json',
    ]);
  });

  group('ed25519_rfc8032.json', () {
    final cases = _objects(_read('ed25519_rfc8032.json')['cases']);

    test('has all five published vectors and tampered copies', () {
      expect(
        cases
            .where((item) => item['valid'] == true)
            .map((item) => item['name']),
        containsAll([
          for (final name in ['TEST 1', 'TEST 2', 'TEST 3', 'TEST 1024'])
            contains(name),
        ]),
      );
      expect(
        cases.where((item) => item['valid'] == false).length,
        greaterThan(9),
      );
    });

    for (final item in cases) {
      test(item['name'], () async {
        expect(
          await verifyEd25519(
            publicKey: decodeHex(item['public_key']! as String),
            message: decodeHex(item['message']! as String),
            signature: decodeHex(item['signature']! as String),
          ),
          item['valid'],
        );
      });
    }
  });

  group('edition_valid_full.json', () {
    final file = _read('edition_valid_full.json');
    final display = file['display']! as Map<String, Object?>;

    test('verifies and reads back field for field', () async {
      final verified = await verifyAndParseEdition(
        utf8.encode(jsonEncode(file['envelope'])),
        _keys(file),
        now: DateTime.parse(file['now']! as String),
      );
      expect(verified.edition.toJson(), file['edition']);
      expect(verified.edition.stories, hasLength(Edition.maxStories));
    });

    test('shows the same words on both platforms', () {
      final edition = Edition.fromJson(file['edition']);
      expect(formatEditionDate(edition.editionDate), display['date']);
      final stories = _objects(display['stories']);
      expect(stories, hasLength(edition.stories.length));
      for (final (index, expected) in stories.indexed) {
        final story = edition.stories[index];
        final certainty = evidenceCertainty(
          story.evidenceStage,
          pathway: story.approvalPathway,
        );
        final source = story.primarySource;
        expect({
          'position': AppCopy.storyPosition(index + 1, edition.stories.length),
          'certainty': AppCopy.evidenceStep(
            certainty.label,
            certainty.steps,
            EvidenceCertainty.maxSteps,
          ),
          'published': AppCopy.published(formatLongDate(source.publishedOn)),
          'citation': formatSourceCitation(source),
          'citation_non_breaking': formatSourceCitation(
            source,
            nonBreakingDots: true,
          ),
          'audit': auditLine(story.audit),
          'comparison': _comparison(story.whyItMatters),
          'listen': listenScript(story, withNotes: false, isRetracted: false),
          'listen_with_notes': listenScript(
            story,
            withNotes: true,
            isRetracted: false,
          ),
          'listen_retracted': listenScript(
            story,
            withNotes: false,
            isRetracted: true,
          ),
        }, expected);
      }
    });
  });

  test('edition_retracted.json flags saved copies', () async {
    final file = _read('edition_retracted.json');
    final machine = ReaderStateMachine(trustedKeys: _keys(file));
    await _run(machine, file, _objects(file['steps']));
    _expectState(machine, file['expected']! as Map<String, Object?>);
    expect(machine.state.saved.any((item) => item.isRetracted), isTrue);
    expect(
      machine.state.saved.any((item) => item.story.correctionNote != null),
      isTrue,
    );
  });

  group('edition_invalid_cases.json', () {
    final file = _read('edition_invalid_cases.json');
    final cases = _objects(file['cases']);

    test('covers every reason to refuse an edition', () {
      expect(cases.map((item) => item['expected']).toSet(), {
        'accepted',
        for (final reason in EditionRejection.values) reason.wire,
      });
    });

    for (final item in cases) {
      test(item['name'], () async {
        final machine = ReaderStateMachine(
          trustedKeys: _keys(file),
          state: ReaderState.fromJson({'watermark': item['watermark']}),
        );
        String outcome;
        try {
          await machine.verifyAndIngestEdition(
            _fileBytes(item),
            now: DateTime.parse((item['now'] ?? file['now'])! as String),
          );
          outcome = 'accepted';
        } on EditionVerificationException catch (error) {
          outcome = error.reason.wire;
        }
        expect(outcome, item['expected']);
        expect(machine.state.edition == null, outcome != 'accepted');
      });
    }
  });

  group('reader_filter_visit_prep.json', () {
    final file = _read('reader_filter_visit_prep.json');

    for (final scenario in _objects(file['scenarios'])) {
      test(scenario['name'], () async {
        final start = scenario['start'] as Map<String, Object?>?;
        final machine = ReaderStateMachine(
          trustedKeys: _keys(file),
          state: ReaderState.fromJson(start ?? const {}),
        );
        await _run(machine, file, _objects(scenario['steps']));
        _expectState(machine, scenario['expected']! as Map<String, Object?>);
      });
    }

    test('asks for removal confirmation on the same stories', () {
      final cases = _objects(file['removal_confirmation']);
      expect(cases, isNotEmpty);
      expect(cases.map((item) => item['expected']).toSet(), {true, false});
      for (final item in cases) {
        final start = ReaderState.fromJson(
          item['start']! as Map<String, Object?>,
        );
        final state = item['has_edition']! as bool
            ? start.copyWith(edition: sampleEdition)
            : start;
        expect(
          state.needsRemovalConfirmation(item['story']! as String),
          item['expected'],
          reason: item['name']! as String,
        );
      }
    });

    test('cleans typed text', () {
      final cases = _objects(file['typed_text']);
      expect(cases, isNotEmpty);
      for (final item in cases) {
        expect(
          cleanReaderText(
            item['input']! as String,
            limit: item['limit']! as int,
          ),
          item['expected'],
        );
      }
    });

    test('calls every model by the same name', () {
      final cases = _objects(file['model_names']);
      expect(cases.map((item) => item['id']), containsAll(modelNames.keys));
      for (final item in cases) {
        expect(modelName(item['id']! as String), item['name']);
      }
    });

    test('finds the same comparisons', () {
      final cases = _objects(file['comparisons']);
      expect(cases.where((item) => item['expected'] == null), isNotEmpty);
      expect(cases.where((item) => item['expected'] != null), isNotEmpty);
      for (final item in cases) {
        expect(
          _comparison(item['text']! as String),
          item['expected'],
          reason: item['text']! as String,
        );
      }
    });

    test('reads and writes the same dates', () {
      final cases = _objects(file['dates']);
      expect(cases, isNotEmpty);
      for (final item in cases) {
        final date = CalendarDate.parse(item['date']! as String);
        expect({
          'date': '$date',
          'day_number': date.differenceInDays(CalendarDate.parse('1970-01-01')),
          'weekday': date.weekday,
          'edition': formatEditionDate(date),
          'long': formatLongDate(date),
        }, item);
      }
      for (final text in _texts(file['not_dates'])) {
        expect(CalendarDate.tryParse(text), isNull, reason: text);
      }
    });

    test('reads the same timestamps', () {
      for (final item in _objects(file['timestamps'])) {
        final instant = parseUtcTimestamp(item['text']! as String)!;
        expect(
          instant.millisecondsSinceEpoch,
          (item['seconds']! as int) * 1000,
        );
        expect(formatUtcTimestamp(instant), item['text']);
      }
      for (final text in _texts(file['not_timestamps'])) {
        expect(parseUtcTimestamp(text), isNull, reason: text);
      }
    });

    test('moves through the edition the same way', () {
      for (final item in _objects(file['deck'])) {
        var deck = EditionDeck(storyCount: item['stories']! as int);
        for (final press in _texts(item['presses'])) {
          deck = switch (press) {
            'next' => deck.next(),
            'previous' => deck.previous(),
            'top' => deck.toTop(),
            _ => fail('Unknown press: $press'),
          };
        }
        if (item['then_stories'] case final int count) {
          deck = deck.withStoryCount(count);
        }
        expect({
          'page': deck.index,
          'is_at_end': deck.isAtEnd,
          'can_go_back': deck.canGoBack,
        }, item['expected']);
      }
    });

    test('finds the same place in another edition', () {
      final cases = _objects(file['deck_follows']);
      expect(cases, hasLength(greaterThan(5)));
      for (final item in cases) {
        final before = _texts(item['before']);
        final deck = EditionDeck(
          storyCount: before.length,
          index: item['page']! as int,
        ).follow(before, _texts(item['after']));
        expect(deck.storyCount, _texts(item['after']).length);
        expect(deck.index, item['expected'], reason: '$item');
      }
    });

    test('restores the same saved place in an edition', () {
      final cases = _objects(file['deck_restore']);
      expect(cases, hasLength(greaterThan(4)));
      for (final item in cases) {
        final stories = _texts(item['stories']);
        final deck = EditionDeck.restore(
          stories,
          openStoryId: item['open_story_id'] as String?,
        );
        expect(deck.storyCount, stories.length);
        expect(deck.index, item['expected'], reason: '$item');
      }
    });

    test('jumps to a story in the deck the same way', () {
      final cases = _objects(file['deck_jumps']);
      expect(cases, hasLength(greaterThan(3)));
      for (final item in cases) {
        final stories = _texts(item['stories']);
        final deck = EditionDeck(
          storyCount: stories.length,
          index: item['page']! as int,
        ).jumpTo(item['target']! as String, stories);
        expect(
          {
            'story_count': deck.storyCount,
            'page': deck.index,
            'is_at_end': deck.isAtEnd,
            'can_go_back': deck.canGoBack,
          },
          item['expected'],
          reason: '$item',
        );
      }
    });

    test('asks for a new edition at the same times', () {
      for (final item in _objects(file['refetch'])) {
        final cachedAt = item['cached_at'] as String?;
        expect(
          shouldRefetchEdition(
            cachedAt: cachedAt == null ? null : DateTime.parse(cachedAt),
            now: DateTime.parse(item['now']! as String),
          ),
          item['expected'],
          reason: '$item',
        );
      }
      for (final item in _objects(file['stale'])) {
        final edition = Edition(
          editionDate: CalendarDate.parse('2027-01-15'),
          publishedAt: DateTime.parse(item['published_at']! as String),
          stories: const [],
          retractedIds: const [],
        );
        expect(
          isEditionStale(edition, now: DateTime.parse(item['now']! as String)),
          item['expected'],
          reason: '$item',
        );
      }
    });

    test('counts filter choices the same way', () {
      final cases = _objects(file['filter_counts']);
      expect(cases, isNotEmpty);
      for (final item in cases) {
        final stories = item['is_empty_edition']! as bool
            ? const <Story>[]
            : sampleEdition.stories;
        final savedCount = item['saved_count']! as int;
        final saved = [
          for (var i = 0; i < savedCount; i++)
            SavedStory(
              story: sampleEdition.stories[i],
              savedOn: sampleEdition.editionDate,
            ),
        ];
        final counts = countFilterStories(stories, saved: saved);
        expect(
          {
            'all': counts.all,
            'saved': counts.saved,
            'topics': {
              for (final tag in CancerTag.values)
                tag.wire: counts.forTopic(tag),
            },
          },
          item['expected'],
          reason: item['name']! as String,
        );
      }
    });

    test('formats filter counts and match totals the same way', () {
      final cases = _objects(file['filter_copy']);
      expect(cases, isNotEmpty);
      for (final item in cases) {
        final label = item['label']! as String;
        final count = item['count']! as int;
        final savedOnly = item['saved_only']! as bool;
        expect(AppCopy.filterCount(label, count), item['toggle']);
        expect(AppCopy.filterCountAccessible(label, count), item['accessible']);
        expect(AppCopy.filterDone(count, savedOnly: savedOnly), item['done']);
      }
    });

    test('formats source identifiers and citation lines the same way', () {
      final cases = _objects(file['source_citations']);
      expect(cases, isNotEmpty);
      for (final item in cases) {
        final name = item['name']! as String;
        final source = Story.fromJson({
          ...sampleEdition.stories.first.toJson(),
          'primary_source': item['source'],
        }).primarySource;
        expect(
          formatSourceIdentifiers(source.identifiers),
          item['identifiers'],
          reason: name,
        );
        expect(formatSourceCitation(source), item['citation'], reason: name);
        expect(
          formatSourceCitation(source, nonBreakingDots: true),
          item['citation_non_breaking'],
          reason: name,
        );
      }
    });
  });

  test('says the same calm things about an edition without stories', () {
    final file =
        _read('reader_filter_visit_prep.json')['empty_edition']!
            as Map<String, Object?>;
    final state = ReaderState(edition: Edition.fromJson(file['edition']));
    final cases = _objects(file['notices']);
    expect(
      {for (final item in cases) item['request']},
      {for (final request in EditionRequest.values) request.name},
    );
    for (final item in cases) {
      expect(
        emptyNotice(
          state,
          request: EditionRequest.values.byName(item['request']! as String),
          now: DateTime.parse(item['now']! as String),
        )?.name,
        item['expected'],
        reason: '$item',
      );
    }
  });

  test('says the same calm things about an edition', () {
    final cases = _objects(
      _read('reader_filter_visit_prep.json')['edition_notices'],
    );
    expect(
      {for (final item in cases) item['request']},
      {for (final request in EditionRequest.values) request.name},
    );
    for (final item in cases) {
      expect(
        editionNotice(
          request: EditionRequest.values.byName(item['request']! as String),
          edition: item['has_edition']! as bool ? sampleEdition : null,
          now: DateTime.parse(item['now']! as String),
          isManualRefresh: item['is_manual_refresh']! as bool,
        )?.name,
        item['expected'],
        reason: '$item',
      );
    }
  });

  group('design_wcag_vectors.json', () {
    final file = _read('design_wcag_vectors.json');
    final tokens = DesignTokens.parse(
      File('${repositoryRoot()}/config/design_tokens.json').readAsStringSync(),
    );

    test('measures the same light and contrast', () {
      final luminance = _objects(file['luminance']);
      expect(luminance, hasLength(greaterThan(20)));
      for (final item in luminance) {
        final color = RgbColor.parse(item['color']! as String);
        expect(
          relativeLuminance(color),
          closeTo(item['luminance']! as double, 1e-12),
        );
        expect(passesBlueCeiling(color), item['passes_blue_ceiling']);
      }
      final contrast = _objects(file['contrast']);
      expect(contrast, hasLength(greaterThan(40)));
      for (final item in contrast) {
        final ratio = contrastRatio(
          RgbColor.parse(item['over']! as String),
          RgbColor.parse(item['under']! as String),
        );
        expect(ratio, closeTo(item['ratio']! as double, 1e-12));
        expect(
          ratio,
          greaterThanOrEqualTo(item['least']! as num),
          reason: '$item',
        );
      }
    });

    test('lists the committed palettes', () {
      expect(file['palettes'], {
        for (final palette in tokens.palettes.values)
          palette.id.wire: {
            for (final role in PaletteColor.values)
              role.name: palette[role].hex,
          },
      });
    });

    test('puts the same numbers above their bars', () {
      final cases = _objects(file['stacked_comparisons']);
      expect(cases.map((item) => item['expected']).toSet(), {true, false});
      for (final item in cases) {
        double number(String key) => (item[key]! as num).toDouble();
        expect(
          tokens.textScale.stacksComparison(
            scale: number('scale'),
            width: number('width'),
            value: number('value'),
            room: number('room'),
            gap: number('gap'),
          ),
          item['expected'],
          reason: '$item',
        );
      }
    });

    test('grows text the same way', () {
      final cases = _objects(file['text_scale']);
      expect(cases.map((item) => item['expected']), contains(3.1));
      for (final item in cases) {
        final scale = tokens.textScale.effective(
          (item['device']! as num).toDouble(),
          ComfortSize.values.byName(item['comfort']! as String),
        );
        expect(scale, closeTo((item['expected']! as num).toDouble(), 1e-12));
        final width = (item['width']! as num).toDouble();
        expect(
          tokens.textScale.stacksRows(scale: scale, width: width),
          item['stacks_rows'],
        );
        expect(
          tokens.dock
              .layoutFor(width: width, scale: scale, target: tokens.target)
              .name,
          item['dock'],
        );
        expect(tokens.layout.gutterFor(width), item['gutter']);
        final sizes = item['sizes']! as Map<String, Object?>;
        expect(sizes.keys, unorderedEquals(tokens.type.keys));
        for (final MapEntry(key: style, value: size) in sizes.entries) {
          expect(
            tokens.textScale.pointSize(tokens.type[style]!.size, scale: scale),
            closeTo((size! as num).toDouble(), 1e-9),
            reason: style,
          );
        }
      }
    });

    test('fits long words the same way', () {
      final cases = _objects(file['fitted_text']);
      expect(cases, hasLength(greaterThan(4)));
      double number(Map<String, Object?> item, String key) =>
          (item[key]! as num).toDouble();
      for (final item in cases) {
        expect(
          tokens.textScale.fittedSize(
            number(item, 'size'),
            scale: number(item, 'scale'),
            word: number(item, 'word'),
            room: number(item, 'room'),
          ),
          closeTo(number(item, 'expected'), 1e-9),
          reason: '$item',
        );
      }
    });

    test('rates evidence the same way', () {
      final cases = _objects(file['certainty']);
      expect(
        cases,
        hasLength(EvidenceStage.values.length * ApprovalPathway.values.length),
      );
      for (final item in cases) {
        final certainty = evidenceCertainty(
          EvidenceStage.tryParse(item['stage']! as String)!,
          pathway: ApprovalPathway.tryParse(item['pathway']! as String)!,
        );
        expect(certainty.steps, item['steps']);
        expect(certainty.label, item['label']);
      }
    });

    test('draws the same panes', () {
      final drawings = file['drawings']! as Map<String, Object?>;
      double number(Map<String, Object?> item, String key) =>
          (item[key]! as num).toDouble();

      final rails = _objects(drawings['rails']);
      expect(rails.map((rail) => rail['total']), containsAll([1, 6]));
      for (final item in rails) {
        final rail = RailDrawing(tokens.panes, total: item['total']! as int);
        expect(rail.width, closeTo(number(item, 'width'), 1e-9));
        expect(rail.height, number(item, 'height'));
        expect(rail.wordShift, number(item, 'word_shift'));
        _expectPoints(rail.panes.expand((pane) => pane), item['panes']);
        final (from, to) = rail.mark(item['current']! as int);
        _expectPoints([from, to], item['mark']);
      }

      final steps = drawings['steps']! as Map<String, Object?>;
      final expected = StepsDrawing(tokens.panes);
      expect(expected.width, closeTo(number(steps, 'width'), 1e-9));
      expect(expected.height, number(steps, 'height'));
      _expectPoints(expected.panes.expand((pane) => pane), steps['panes']);

      final bars = _objects(drawings['bars']);
      expect(bars.map((bar) => bar['share']), containsAll([0, 1]));
      for (final item in bars) {
        final bar = BarDrawing(
          length: number(item, 'length'),
          share: number(item, 'share'),
        );
        _expectPoints(bar.outline, item['outline']);
        _expectPoints(bar.fill, item['fill']);
        _expectPoints(
          bar.lines.expand((line) => [line.$1, line.$2]),
          item['lines'],
        );
      }
    });
  });
}

Map<String, Object?> _read(String name) => jsonDecode(
  File('${repositoryRoot()}/test_vectors/$name').readAsStringSync(),
) as Map<String, Object?>;

/// Compares [points] with corners that are written one after another as
/// `[x, y, x, y]`.
void _expectPoints(Iterable<DrawingPoint> points, Object? written) {
  final numbers = (written! as List<Object?>).cast<num>();
  final drawn = [
    for (final (x, y) in points) ...[x, y],
  ];
  expect(drawn, hasLength(numbers.length));
  for (var i = 0; i < drawn.length; i++) {
    expect(drawn[i], closeTo(numbers[i], 1e-9));
  }
}

List<Map<String, Object?>> _objects(Object? value) =>
    (value! as List<Object?>).cast<Map<String, Object?>>();

List<String> _texts(Object? value) => (value! as List<Object?>).cast<String>();

Map<String, Uint8List> _keys(Map<String, Object?> file) => {
  for (final MapEntry(key: id, value: key)
      in (file['trusted_keys']! as Map<String, Object?>).entries)
    id: decodeStrictBase64(key! as String)!,
};

/// The downloaded file of an invalid case. A large payload is described by its
/// size, so the vector file itself stays small.
Uint8List _fileBytes(Map<String, Object?> item) {
  if (item['payload_size'] case final int size) {
    return utf8.encode(
      jsonEncode({
        'format': 'chairside.signed-edition',
        'version': 1,
        'key_id': '2000-01',
        'payload': base64.encode(Uint8List(size)),
        'signature': base64.encode(Uint8List(64)),
      }),
    );
  }
  if (item['file_size'] case final int size) return Uint8List(size);
  return utf8.encode(item['file']! as String);
}

Map<String, Object?>? _comparison(String text) {
  Map<String, Object?> side(ComparedNumber number) => {
    'value': number.value,
    'caption': number.caption,
    'share': number.share,
  };
  return switch (findComparison(text)) {
    null => null,
    final found => {'first': side(found.first), 'second': side(found.second)},
  };
}

Future<void> _run(
  ReaderStateMachine machine,
  Map<String, Object?> file,
  List<Map<String, Object?>> steps,
) async {
  for (final step in steps) {
    String text(String key) => step[key]! as String;
    switch (step['do']) {
      case 'open':
        final envelopes = file['envelopes']! as Map<String, Object?>;
        await machine.verifyAndIngestEdition(
          utf8.encode(jsonEncode(envelopes[text('envelope')])),
          now: DateTime.parse(file['now']! as String),
        );
      case 'topic':
        machine.toggleTopic(CancerTag.tryParse(text('topic'))!);
      case 'everything':
        machine.showEverything();
      case 'saved_only':
        machine.showSavedOnly();
      case 'save':
        final origin = RemovalOrigin.values.firstWhereOrNull(
          (value) => value.wire == step['origin'],
        );
        machine.toggleSave(
          text('story'),
          on: CalendarDate.parse(text('on')),
          origin: origin ?? RemovalOrigin.story,
        );
      case 'undo_remove':
        machine.undoRemove();
      case 'clear_last_removed':
        final origin = RemovalOrigin.values.firstWhereOrNull(
          (value) => value.wire == step['origin'],
        );
        machine.clearLastRemoved(origin: origin);
      case 'question':
        machine.updateQuestion(text('story'), text('text'));
      case 'nod':
        machine.toggleNod(text('story'));
      case 'nod_numbered':
        // Too many ids to list, so both languages build them the same way.
        for (var i = step['from']! as int; i <= (step['to']! as int); i++) {
          machine.toggleNod('00000000-0000-4000-8000-${'$i'.padLeft(12, '0')}');
        }
      case 'visit_note':
        machine.updateVisitNote(text('text'));
      case 'comfort':
        machine.updateComfort(
          look: ReaderLook.values.firstWhereOrNull(
            (look) => look.wire == step['look'],
          ),
          textSize: ComfortSize.values.firstWhereOrNull(
            (size) => size.wire == step['text_size'],
          ),
          thumbSide: ThumbSide.values.firstWhereOrNull(
            (side) => side.wire == step['thumb_side'],
          ),
        );
      default:
        fail('Unknown step: $step');
    }
  }
}

void _expectState(ReaderStateMachine machine, Map<String, Object?> expected) {
  if (expected['state'] case final state?) {
    expect(jsonDecode(jsonEncode(machine.state.toJson())), state);
  }
  expect(machine.visibleStories.map((story) => story.id), expected['visible']);
  final notice = emptyNotice(
    machine.state,
    request: EditionRequest.accepted,
    now: sampleNow,
  );
  expect(notice?.name, expected['notice']);
  expect(
    retractedSavedNotice(machine.state)?.name,
    expected['retracted_saved_notice'],
  );
  if (expected['nod_count'] case final int count) {
    expect(machine.state.nods, hasLength(count));
    expect(machine.state.nods.first, expected['oldest_nod']);
  }
  if (expected['today'] case final String today) {
    final date = CalendarDate.parse(today);
    expect(
      !hasExportableVisitPrep(machine.state),
      expected['visit_prep_is_empty'],
    );
    expect(
      formatVisitPrepPlainText(machine.state, today: date),
      expected['plain_text'],
    );
    expect(
      formatVisitPrepPrintHtml(machine.state, today: date),
      expected['print_html'],
    );
  }
}
