import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/story_fixtures.dart';

final _signer = Ed25519Signer.fromSeed(
  Uint8List.fromList(List.generate(32, (index) => index + 1)),
);
final _now = DateTime.utc(2027, 1, 15, 9);

Future<Uint8List> _sign(Map<String, Object?> edition) async {
  final envelope = await signEditionPayload(
    payload: utf8.encode(jsonEncode(edition)),
    keyId: '2027-01',
    signer: await _signer,
  );
  return utf8.encode(jsonEncode(envelope.toJson()));
}

Future<ReaderStateMachine> _machine([
  ReaderState state = const ReaderState(),
]) async => ReaderStateMachine(
  trustedKeys: {'2027-01': (await _signer).publicKey},
  state: state,
);

/// Six stories, each with its own topic.
Map<String, Object?> _sixTopics() {
  final edition = editionWithStories(6);
  final stories = (edition['stories']! as List<Object?>)
      .cast<Map<String, Object?>>();
  const tags = [
    CancerTag.breast,
    CancerTag.lung,
    CancerTag.colorectalGi,
    CancerTag.breast,
    CancerTag.supportiveCare,
    CancerTag.otherMultiCancer,
  ];
  for (final (index, story) in stories.indexed) {
    story['cancer_tag'] = tags[index].wire;
    story['is_supportive_care'] = index == 3 || index == 4;
  }
  return edition;
}

void main() {
  final today = CalendarDate.parse('2027-01-15');

  group('taking in an edition', () {
    test('keeps a verified edition and moves the watermark', () async {
      final machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(specificationEdition()),
        now: _now,
      );
      expect(machine.state.edition!.stories, hasLength(1));
      expect(
        machine.state.watermark,
        EditionWatermark.of(machine.state.edition!),
      );
    });

    test('changes nothing when the signature is wrong', () async {
      final machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(specificationEdition()),
        now: _now,
      );
      final before = machine.state;
      final tampered = await _sign(specificationEdition()..['version'] = 1);
      final text = utf8.decode(tampered);
      final json = jsonDecode(text) as Map<String, Object?>;
      json['signature'] = encodeStandardBase64(Uint8List(64));
      await expectLater(
        machine.verifyAndIngestEdition(
          utf8.encode(jsonEncode(json)),
          now: _now,
        ),
        throwsA(
          isA<EditionVerificationException>().having(
            (error) => error.reason,
            'reason',
            EditionRejection.badSignature,
          ),
        ),
      );
      expect(machine.state, same(before));
    });

    test('refuses an edition older than the last one', () async {
      final machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(specificationEdition()),
        now: _now,
      );
      final older = specificationEdition()
        ..['published_at'] = '2027-01-15T08:21:03Z';
      await expectLater(
        machine.verifyAndIngestEdition(await _sign(older), now: _now),
        throwsA(
          isA<EditionVerificationException>().having(
            (error) => error.reason,
            'reason',
            EditionRejection.rolledBack,
          ),
        ),
      );
      expect(
        machine.state.watermark!.publishedAt,
        DateTime.utc(2027, 1, 15, 8, 21, 4),
      );
    });

    test('takes the same edition twice, as a cold start does', () async {
      final machine = await _machine();
      final signed = await _sign(specificationEdition());
      await machine.verifyAndIngestEdition(signed, now: _now);
      await machine.verifyAndIngestEdition(signed, now: _now);
      expect(machine.state.edition!.stories, hasLength(1));
    });

    test('marks a saved story when a later edition retracts it', () async {
      final machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(specificationEdition()),
        now: _now,
      );
      final id = machine.state.edition!.stories.single.id;
      machine
        ..toggleSave(id, on: today)
        ..updateQuestion(id, 'Is this still right?');
      expect(machine.state.saved.single.isRetracted, isFalse);

      final later = specificationEdition()
        ..['published_at'] = '2027-01-15T12:00:00Z'
        ..['stories'] = <Object?>[]
        ..['retracted_ids'] = [id];
      await machine.verifyAndIngestEdition(
        await _sign(later),
        now: _now.add(const Duration(hours: 4)),
      );
      expect(machine.state.saved.single.isRetracted, isTrue);
      expect(machine.state.saved.single.question, 'Is this still right?');
      expect(machine.state.saved.single.story.id, id);
    });

    test('brings a correction into the saved copy', () async {
      final machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(specificationEdition()),
        now: _now,
      );
      final id = machine.state.edition!.stories.single.id;
      machine
        ..toggleSave(id, on: today)
        ..updateQuestion(id, 'Keep me');

      final corrected = specificationEdition()
        ..['published_at'] = '2027-01-15T12:00:00Z';
      ((corrected['stories']! as List<Object?>).single! as Map<String, Object?>)
        ..['correction_note'] = 'We fixed the number of adults.'
        ..['updated_at'] = '2027-01-15T12:00:00Z';
      await machine.verifyAndIngestEdition(
        await _sign(corrected),
        now: _now.add(const Duration(hours: 4)),
      );
      final saved = machine.state.saved.single;
      expect(saved.story.correctionNote, 'We fixed the number of adults.');
      expect(saved.question, 'Keep me');
    });
  });

  group('choosing topics', () {
    late ReaderStateMachine machine;

    setUp(() async {
      machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(_sixTopics()),
        now: _now,
      );
    });

    List<String> visible() => [
      for (final story in machine.visibleStories) story.id,
    ];

    test('shows every story when no topic is chosen', () {
      expect(visible(), [for (var i = 0; i < 6; i++) storyId(i)]);
      expect(machine.state.filter.isEverything, isTrue);
    });

    test('shows the chosen topics in edition order', () {
      machine
        ..toggleTopic(CancerTag.lung)
        ..toggleTopic(CancerTag.breast);
      expect(visible(), [storyId(0), storyId(1), storyId(3)]);
      machine.toggleTopic(CancerTag.breast);
      expect(visible(), [storyId(1)]);
    });

    test('counts any story about comfort as supportive care', () {
      machine.toggleTopic(CancerTag.supportiveCare);
      expect(visible(), [storyId(3), storyId(4)]);
    });

    test('shows nothing when no story matches, and everything again', () {
      machine.toggleTopic(CancerTag.sarcoma);
      expect(visible(), isEmpty);
      machine.showEverything();
      expect(visible(), hasLength(6));
    });

    test('shows saved stories, newest first, even from older editions', () {
      machine
        ..toggleSave(storyId(2), on: today)
        ..toggleSave(storyId(0), on: today)
        ..showSavedOnly();
      expect(visible(), [storyId(0), storyId(2)]);
      machine.toggleTopic(CancerTag.lung);
      expect(machine.state.filter.savedOnly, isFalse);
      expect(visible(), [storyId(1)]);
    });

    test('counts every topic including supportive care overlap and saved', () {
      machine
        ..toggleSave(storyId(0), on: today)
        ..toggleSave(storyId(3), on: today);
      final counts = machine.filterCounts;
      expect(counts.all, 6);
      expect(counts.saved, 2);
      expect(counts.forTopic(CancerTag.breast), 2);
      expect(counts.forTopic(CancerTag.lung), 1);
      expect(counts.forTopic(CancerTag.colorectalGi), 1);
      expect(counts.forTopic(CancerTag.otherMultiCancer), 1);
      expect(counts.forTopic(CancerTag.supportiveCare), 2);
      expect(counts.forTopic(CancerTag.sarcoma), 0);
      expect(counts.topics.keys, unorderedEquals(CancerTag.values));
      expect(
        counts,
        countFilterStories(
          machine.state.edition!.stories,
          saved: machine.state.saved,
        ),
      );
      expect(
        counts.hashCode,
        countFilterStories(
          machine.state.edition!.stories,
          saved: machine.state.saved,
        ).hashCode,
      );

      // Selecting Breast (2) and Supportive Care (2) deduplicates storyId(3).
      machine
        ..toggleTopic(CancerTag.breast)
        ..toggleTopic(CancerTag.supportiveCare);
      expect(visible(), [storyId(0), storyId(3), storyId(4)]);
    });
  });

  group('saving a story', () {
    late ReaderStateMachine machine;

    setUp(() async {
      machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(_sixTopics()),
        now: _now,
      );
    });

    test('keeps a full copy with the day it was saved', () {
      machine.toggleSave(storyId(1), on: today);
      final saved = machine.state.saved.single;
      expect(saved.story, machine.state.edition!.stories[1]);
      expect(saved.savedOn, today);
      expect(saved.question, '');
      expect(machine.state.isSaved(storyId(1)), isTrue);
      expect(machine.state.isSaved(storyId(2)), isFalse);
    });

    test('a second press removes it with its question', () {
      machine
        ..toggleSave(storyId(1), on: today)
        ..updateQuestion(storyId(1), 'What about me?')
        ..toggleSave(storyId(1), on: today)
        ..toggleSave(storyId(1), on: today);
      expect(machine.state.saved.single.question, '');
    });

    test('ignores a story that is not in the edition', () {
      machine.toggleSave(storyId(99), on: today);
      expect(machine.state.saved, isEmpty);
    });

    test('can remove a saved story after its edition is gone', () {
      machine.toggleSave(storyId(1), on: today);
      final restored = ReaderStateMachine(
        trustedKeys: const {},
        state: ReaderState.fromJson(machine.state.toJson()),
      )..toggleSave(storyId(1), on: today);
      expect(restored.state.saved, isEmpty);
    });

    test('asks for removal confirmation when a question exists or the story '
        'is absent from the edition', () {
      expect(machine.state.needsRemovalConfirmation(storyId(1)), isFalse);

      machine.toggleSave(storyId(1), on: today);
      expect(machine.state.needsRemovalConfirmation(storyId(1)), isFalse);

      machine.updateQuestion(storyId(1), 'Does this apply to me?');
      expect(machine.state.needsRemovalConfirmation(storyId(1)), isTrue);

      machine.updateQuestion(storyId(1), '');
      expect(machine.state.needsRemovalConfirmation(storyId(1)), isFalse);

      final withoutEdition = ReaderState.fromJson(machine.state.toJson());
      expect(withoutEdition.needsRemovalConfirmation(storyId(1)), isTrue);
    });

    test('undo restores a removed story and its question at its original '
        'position', () {
      machine
        ..toggleSave(storyId(0), on: today)
        ..toggleSave(storyId(1), on: today)
        ..updateQuestion(storyId(1), 'Ask about dosing?')
        ..toggleSave(storyId(2), on: today);
      // Saved list is newest-first: [2, 1, 0].
      machine.toggleSave(storyId(1), on: today);
      expect(machine.state.saved.map((item) => item.story.id), [
        storyId(2),
        storyId(0),
      ]);
      expect(machine.lastRemoved?.index, 1);
      expect(machine.lastRemoved?.saved.question, 'Ask about dosing?');

      machine.undoRemove();
      expect(machine.lastRemoved, isNull);
      expect(machine.state.saved.map((item) => item.story.id), [
        storyId(2),
        storyId(1),
        storyId(0),
      ]);
      expect(machine.state.saved[1].question, 'Ask about dosing?');
      expect(machine.state.saved[1].savedOn, today);
    });

    test('undo restores a prior-edition story even when absent from the '
        'edition', () {
      machine
        ..toggleSave(storyId(1), on: today)
        ..updateQuestion(storyId(1), 'Keep this question?');
      final persisted = ReaderState.fromJson(machine.state.toJson());
      final later = ReaderStateMachine(trustedKeys: const {}, state: persisted);
      later.toggleSave(storyId(1), on: today);
      expect(later.state.saved, isEmpty);
      expect(later.lastRemoved, isNotNull);

      later.undoRemove();
      expect(later.state.saved, hasLength(1));
      expect(later.state.saved.single.story.id, storyId(1));
      expect(later.state.saved.single.question, 'Keep this question?');
      expect(later.lastRemoved, isNull);

      later.clearLastRemoved();
      expect(later.lastRemoved, isNull);
    });

    test('re-saving the same story or clearing drops the undo record', () {
      machine
        ..toggleSave(storyId(1), on: today)
        ..toggleSave(storyId(1), on: today);
      expect(machine.lastRemoved, isNotNull);
      machine.toggleSave(storyId(1), on: today);
      expect(machine.lastRemoved, isNull);

      machine.toggleSave(storyId(1), on: today);
      expect(machine.lastRemoved, isNotNull);
      machine.clearLastRemoved();
      expect(machine.lastRemoved, isNull);
      machine.undoRemove();
      expect(machine.state.saved, isEmpty);
    });

    test('scoped clearLastRemoved preserves story removals and clears visit '
        'prep removals', () async {
      machine
        ..toggleSave(storyId(1), on: today)
        ..toggleSave(storyId(1), on: today, origin: RemovalOrigin.story);
      expect(machine.lastRemoved?.origin, RemovalOrigin.story);

      machine.clearLastRemoved(origin: RemovalOrigin.visitPrep);
      expect(machine.lastRemoved?.saved.story.id, storyId(1));
      expect(machine.lastRemoved?.origin, RemovalOrigin.story);

      // Ingesting a newer edition preserves the recorded origin.
      final newer = _sixTopics()..['published_at'] = '2027-01-15T09:00:00Z';
      final stories = (newer['stories']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .where((story) => story['id'] != storyId(1))
          .toList();
      newer
        ..['stories'] = stories
        ..['retracted_ids'] = [storyId(1)];
      await machine.verifyAndIngestEdition(await _sign(newer), now: _now);
      expect(machine.lastRemoved?.origin, RemovalOrigin.story);
      expect(machine.lastRemoved?.saved.isRetracted, isTrue);

      machine.clearLastRemoved(origin: RemovalOrigin.story);
      expect(machine.lastRemoved, isNull);

      machine
        ..toggleSave(storyId(2), on: today)
        ..toggleSave(storyId(2), on: today, origin: RemovalOrigin.visitPrep);
      expect(machine.lastRemoved?.origin, RemovalOrigin.visitPrep);

      machine.clearLastRemoved(origin: RemovalOrigin.story);
      expect(machine.lastRemoved?.saved.story.id, storyId(2));

      machine.clearLastRemoved(origin: RemovalOrigin.visitPrep);
      expect(machine.lastRemoved, isNull);
    });
  });

  group('a private question', () {
    late ReaderStateMachine machine;

    setUp(() async {
      machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(specificationEdition()),
        now: _now,
      );
      machine.toggleSave(machine.state.edition!.stories.single.id, on: today);
    });

    String ask(String text) {
      final id = machine.state.edition!.stories.single.id;
      machine.updateQuestion(id, text);
      return machine.state.saved.single.question;
    }

    test('holds up to 280 characters', () {
      expect(ask('a' * 280), 'a' * 280);
      expect(ask('b' * 281), 'b' * 280);
    });

    test('counts Unicode scalar values, not code units', () {
      // Each of these is one scalar value and two UTF-16 code units.
      expect(ask('\u{1D7D8}' * 281).runes, hasLength(280));
      expect(ask('\u{1D7D8}' * 280), '\u{1D7D8}' * 280);
    });

    test('drops control characters and keeps line breaks', () {
      expect(
        ask('one\r\ntwo\rthree\u0000\u0007 four\tfive'),
        'one\ntwo\nthree four\tfive',
      );
    });

    test('does nothing for a story that is not saved', () {
      machine.updateQuestion(storyId(5), 'Hello');
      expect(machine.state.saved.single.question, '');
    });
  });

  group('quiet nods', () {
    test('turn on and off', () async {
      final machine = await _machine()
        ..toggleNod(storyId(1));
      expect(machine.state.hasNod(storyId(1)), isTrue);
      machine.toggleNod(storyId(1));
      expect(machine.state.hasNod(storyId(1)), isFalse);
    });

    test('keep the newest 500', () async {
      final machine = await _machine();
      for (var i = 0; i < 502; i++) {
        machine.toggleNod(storyId(i));
      }
      expect(machine.state.nods, hasLength(maxNods));
      expect(machine.state.hasNod(storyId(0)), isFalse);
      expect(machine.state.hasNod(storyId(1)), isFalse);
      expect(machine.state.hasNod(storyId(2)), isTrue);
      expect(machine.state.hasNod(storyId(501)), isTrue);
    });
  });

  test('a visit note keeps its lines and has a generous limit', () async {
    final machine = await _machine()
      ..updateVisitNote('Scan on Friday.\r\nBring the list.');
    expect(machine.state.visitNote, 'Scan on Friday.\nBring the list.');
    machine.updateVisitNote('n' * (maxVisitNoteLength + 5));
    expect(machine.state.visitNote.length, maxVisitNoteLength);
  });

  test('comfort choices change one at a time', () async {
    final machine = await _machine();
    expect(machine.state.comfort, const ComfortPreferences());
    machine
      ..updateComfort(look: ReaderLook.evening)
      ..updateComfort(textSize: ComfortSize.largest)
      ..updateComfort(thumbSide: ThumbSide.left);
    expect(
      machine.state.comfort,
      const ComfortPreferences(
        look: ReaderLook.evening,
        textSize: ComfortSize.largest,
        thumbSide: ThumbSide.left,
      ),
    );
  });

  test('the look follows the device until the reader chooses', () {
    const follow = ComfortPreferences();
    expect(follow.isDark(deviceIsDark: true), isTrue);
    expect(follow.isDark(deviceIsDark: false), isFalse);
    const evening = ComfortPreferences(look: ReaderLook.evening);
    expect(evening.isDark(deviceIsDark: false), isTrue);
    const daylight = ComfortPreferences(look: ReaderLook.daylight);
    expect(daylight.isDark(deviceIsDark: true), isFalse);
  });

  group('the stored state', () {
    test('comes back the same, without the edition itself', () async {
      final machine = await _machine();
      await machine.verifyAndIngestEdition(
        await _sign(_sixTopics()),
        now: _now,
      );
      machine
        ..toggleTopic(CancerTag.lung)
        ..toggleSave(storyId(1), on: today)
        ..updateQuestion(storyId(1), 'Why "this"?')
        ..toggleNod(storyId(2))
        ..updateVisitNote('Note')
        ..updateComfort(thumbSide: ThumbSide.left)
        ..setOpenStoryId(storyId(2));
      final json = jsonDecode(
        jsonEncode(machine.state.toJson()),
      ) as Map<String, Object?>;
      expect(json.containsKey('edition'), isFalse);
      final back = ReaderState.fromJson(json);
      expect(back.edition, isNull);
      expect(back.toJson(), machine.state.toJson());
      expect(back.saved.single.question, 'Why "this"?');
      expect(back.filter.topics, {CancerTag.lung});
      expect(back.watermark, machine.state.watermark);
      expect(back.openStoryId, storyId(2));

      machine.setOpenStoryId(endOfEditionMarker);
      expect(
        ReaderState.fromJson(machine.state.toJson()).openStoryId,
        endOfEditionMarker,
      );
    });

    test('drops only the parts that are damaged', () {
      final good = Story.fromJson(specificationStory());
      final json = const ReaderState(visitNote: 'Still here').toJson()
        ..['saved'] = [
          {'story': 'broken'},
          SavedStory(story: good, savedOn: today).toJson(),
        ]
        ..['topics'] = ['Lung', 'No such topic']
        ..['nods'] = [storyId(1), 7, 'not an id']
        ..['watermark'] = {'edition_date': 'yesterday'}
        ..['comfort'] = {'look': 'neon', 'text_size': 'larger'}
        ..['open_story_id'] = 'not a story id';
      final state = ReaderState.fromJson(json);
      expect(state.visitNote, 'Still here');
      expect(state.saved.single.story, good);
      expect(state.filter.topics, {CancerTag.lung});
      expect(state.nods, [storyId(1)]);
      expect(state.watermark, isNull);
      expect(state.comfort.look, ReaderLook.match);
      expect(state.comfort.textSize, ComfortSize.larger);
      expect(state.openStoryId, isNull);
    });

    test('starts fresh from anything that is not a state', () {
      expect(ReaderState.fromJson(const {}).toJson(), {
        ...const ReaderState().toJson(),
      });
    });
  });

  group('the deck of pages', () {
    test('ends on a resting card after the last story', () {
      var deck = const EditionDeck(storyCount: 2);
      expect((deck.isAtEnd, deck.canGoBack), (false, false));
      deck = deck.next();
      expect((deck.index, deck.canGoBack), (1, true));
      deck = deck.next();
      expect(deck.isAtEnd, isTrue);
      expect(deck.next(), deck);
      expect(deck.previous().index, 1);
      expect(deck.toTop().index, 0);
      expect(deck.toTop().previous().index, 0);
    });

    test('has only the resting card when there are no stories', () {
      const deck = EditionDeck(storyCount: 0);
      expect(deck.isAtEnd, isTrue);
      expect(deck.canGoBack, isFalse);
    });

    test('stays inside a shorter edition', () {
      const deck = EditionDeck(storyCount: 6, index: 5);
      expect(deck.withStoryCount(2).index, 2);
      expect(deck.withStoryCount(6).index, 5);
    });

    group('when another edition arrives', () {
      EditionDeck follow(int page, List<String> before, List<String> after) =>
          EditionDeck(
            storyCount: before.length,
            index: page,
          ).follow(before, after);

      test('stays with the open story', () {
        final deck = follow(1, ['a', 'b', 'c'], ['b', 'd']);
        expect(deck, const EditionDeck(storyCount: 2));
        expect(follow(2, ['a', 'b', 'c'], ['a', 'b', 'c']).index, 2);
      });

      test('starts from the first story of a new day', () {
        expect(follow(2, ['a', 'b', 'c'], ['d', 'e', 'f']).index, 0);
        expect(follow(3, ['a', 'b', 'c'], ['d', 'e', 'f']).index, 0);
        expect(follow(3, ['a', 'b', 'c'], ['a', 'b', 'd']).index, 0);
        expect(follow(0, [], ['a']), const EditionDeck(storyCount: 1));
      });

      test('keeps its place when stories were only withdrawn', () {
        expect(follow(1, ['a', 'b', 'c'], ['a', 'c']).index, 1);
        expect(follow(2, ['a', 'b', 'c'], ['a', 'b']).isAtEnd, isTrue);
        expect(follow(3, ['a', 'b', 'c'], ['a', 'c']).isAtEnd, isTrue);
      });
    });

    test('restores a saved story or resting card and writes its marker', () {
      const stories = ['a', 'b', 'c'];
      expect(
        EditionDeck.restore(stories, openStoryId: 'b'),
        const EditionDeck(storyCount: 3, index: 1),
      );
      expect(
        EditionDeck.restore(stories, openStoryId: endOfEditionMarker),
        const EditionDeck(storyCount: 3, index: 3),
      );
      expect(
        EditionDeck.restore(stories, openStoryId: 'missing'),
        const EditionDeck(storyCount: 3),
      );
      expect(
        EditionDeck.restore(const [], openStoryId: endOfEditionMarker),
        const EditionDeck(storyCount: 0),
      );
      expect(
        const EditionDeck(storyCount: 3, index: 1).markerFor(stories),
        'b',
      );
      expect(
        const EditionDeck(storyCount: 3, index: 3).markerFor(stories),
        endOfEditionMarker,
      );
      expect(const EditionDeck(storyCount: 0).markerFor(const []), isNull);
    });
  });

  group('time', () {
    test('asks for a new edition only after three hours', () {
      final cached = DateTime.utc(2027, 1, 15, 9);
      bool refetch(Duration later) =>
          shouldRefetchEdition(cachedAt: cached, now: cached.add(later));
      expect(refetch(const Duration(hours: 3)), isFalse);
      expect(refetch(const Duration(hours: 3, seconds: 1)), isTrue);
      expect(refetch(const Duration(hours: -1)), isTrue);
      expect(shouldRefetchEdition(cachedAt: null, now: cached), isTrue);
    });

    test('calls an edition late after 36 hours', () {
      final edition = Edition.fromJson(specificationEdition());
      final at = edition.publishedAt;
      expect(
        isEditionStale(edition, now: at.add(const Duration(hours: 36))),
        isFalse,
      );
      expect(
        isEditionStale(
          edition,
          now: at.add(const Duration(hours: 36, seconds: 1)),
        ),
        isTrue,
      );
    });

    test('writes dates in words', () {
      final date = CalendarDate.parse('2026-12-23');
      expect(formatEditionDate(date), 'Wednesday, 23 December');
      expect(formatLongDate(date), '23 December 2026');
      expect(
        formatEditionDate(CalendarDate.parse('2027-01-03')),
        'Sunday, 3 January',
      );
    });
  });
}
