import '../crypto/encoding.dart';
import '../design/app_copy.dart';
import '../enums/wire_enums.dart';
import '../model/calendar_date.dart';
import '../model/edition.dart';
import '../model/story.dart';
import '../reader/comparison.dart';
import '../reader/dates.dart';
import '../reader/edition_deck.dart';
import '../reader/model_names.dart';
import '../reader/notices.dart';
import '../reader/reader_state.dart';
import '../reader/reader_state_machine.dart';
import '../reader/visit_prep.dart';
import '../rules/limits.dart';
import 'number_text.dart';
import 'reader_script.dart';
import 'sample_edition.dart';

/// What a reader does, and what the app then shows, stores, and prints.
Future<Map<String, Object?>> readerVectors() async {
  final trustedKeysJson = await sampleTrustedKeys();
  final trustedKeys = {
    for (final MapEntry(key: id, value: key) in trustedKeysJson.entries)
      id: decodeStrictBase64(key)!,
  };
  final envelopes = {'sample': await signedSampleEdition()};

  // Verify the sample envelope once through ReaderStateMachine so default
  // scenarios start from the same immutable post-open state.
  final openedScript = ReaderScript(
    envelopes: envelopes,
    trustedKeys: trustedKeys,
  );
  await openedScript.edition('sample');
  final openedState = openedScript.state;
  final openedSteps = List<Map<String, Object?>>.unmodifiable(
    openedScript.steps,
  );

  final scenarios = <Map<String, Object?>>[];

  Future<void> scenario(
    String name,
    void Function(ReaderScript script) play, {
    Map<String, Object?>? start,
    bool opensEdition = true,
    String? today,
    bool withState = true,
  }) async {
    final ReaderScript script;
    if (start == null && opensEdition) {
      script = ReaderScript(
        envelopes: envelopes,
        trustedKeys: trustedKeys,
        state: openedState,
        initialSteps: openedSteps,
      );
    } else {
      script = ReaderScript(
        envelopes: envelopes,
        trustedKeys: trustedKeys,
        state: ReaderState.fromJson(start ?? const {}),
      );
      if (opensEdition) await script.edition('sample');
    }
    play(script);
    scenarios.add({
      'name': name,
      'start': ?start,
      'steps': script.steps,
      'expected': script.expected(today: today, withState: withState),
    });
  }

  await scenario('a first edition shows every story', (_) {});
  await scenario('one topic', (script) => script.topic(CancerTag.lung));
  await scenario(
    'supportive care also shows stories that are marked as such',
    (script) => script.topic(CancerTag.supportiveCare),
  );
  await scenario('two topics, and then one of them taken away', (script) {
    script
      ..topic(CancerTag.lung)
      ..topic(CancerTag.colorectalGi)
      ..topic(CancerTag.lung);
  });
  await scenario(
    'a topic that no story has',
    (script) => script.topic(CancerTag.sarcoma),
  );
  await scenario('every story again', (script) {
    script
      ..topic(CancerTag.lung)
      ..everything();
  });
  await scenario('saved stories with a question, ready to print', (script) {
    script
      ..save(exerciseColonStory.id, on: _day)
      ..question(exerciseColonStory.id, 'Is a walking plan safe for me <now>?')
      ..save(lungApprovalStory.id, on: _day)
      ..visitNote('Bring the pill list.\r\nAsk about "chemo" & Friday\'s scan.')
      ..savedOnly();
  }, today: _day);
  await scenario('visit prep with nothing in it', (_) {}, today: '2027-02-01');
  await scenario(
    'visit prep with only retracted stories and no note is empty for export',
    (_) {},
    start: {
      'saved': [
        {
          'story': exerciseColonStory.toJson(),
          'saved_on': _day,
          'question': 'Keep my private question until I remove it.',
          'is_retracted': true,
        },
      ],
    },
    today: _day,
  );
  await scenario('a second press on save also removes the question', (script) {
    script
      ..save(scalpCoolingStory.id, on: _day)
      ..question(scalpCoolingStory.id, 'Does my center have this?')
      ..save(scalpCoolingStory.id, on: _day)
      ..save(scalpCoolingStory.id, on: '2027-01-16');
  });
  await scenario(
    'undo restores a removed story and its question at its original place',
    (script) {
      script
        ..save(exerciseColonStory.id, on: _day)
        ..save(scalpCoolingStory.id, on: _day)
        ..question(scalpCoolingStory.id, 'Does our center offer scalp cooling?')
        ..save(lungApprovalStory.id, on: _day)
        ..save(scalpCoolingStory.id, on: _day)
        ..undoRemove();
    },
  );
  await scenario('closing visit prep preserves a story-page removal for undo', (
    script,
  ) {
    script
      ..save(scalpCoolingStory.id, on: _day)
      ..question(scalpCoolingStory.id, 'Does our center offer scalp cooling?')
      ..save(scalpCoolingStory.id, on: _day, origin: RemovalOrigin.story)
      ..clearLastRemoved(origin: RemovalOrigin.visitPrep)
      ..undoRemove();
  });
  await scenario('closing visit prep clears a visit-prep removal', (script) {
    script
      ..save(scalpCoolingStory.id, on: _day)
      ..save(scalpCoolingStory.id, on: _day, origin: RemovalOrigin.visitPrep)
      ..clearLastRemoved(origin: RemovalOrigin.visitPrep)
      ..undoRemove();
  });
  await scenario(
    'undo restores a prior-edition story that is no longer in the edition',
    (script) {
      script
        ..save('7d3f6f0e-0000-4000-8000-0000000000aa', on: _day)
        ..undoRemove();
    },
    start: {
      'watermark': {
        'edition_date': '2027-01-14',
        'published_at': '2027-01-14T08:20:00Z',
      },
      'saved': [
        {
          'story': mouthCoolingStory.toJson()
            ..['id'] = '7d3f6f0e-0000-4000-8000-0000000000aa',
          'saved_on': '2026-12-30',
          'question': 'Can I try ice chips?',
          'is_retracted': true,
        },
      ],
    },
  );
  await scenario('a question keeps its first 280 characters', (script) {
    script
      ..save(dpdTestingStory.id, on: _day)
      ..question(dpdTestingStory.id, 'Naïve 👩🏽‍⚕️ question? ' * 20);
  });
  await scenario('a question about a story that is not saved', (script) {
    script.question(dpdTestingStory.id, 'Will this be kept?');
  });
  await scenario('quiet nods, and one taken back', (script) {
    script
      ..nod(exerciseColonStory.id)
      ..nod(mouthCoolingStory.id)
      ..nod(exerciseColonStory.id);
  });
  await scenario(
    'the oldest nod goes when there are more than 500',
    (script) => script.nodNumbered(1, maxNods + 1),
    withState: false,
  );
  await scenario('comfort choices, one at a time', (script) {
    script
      ..comfort(look: 'evening')
      ..comfort(textSize: 'largest')
      ..comfort(thumbSide: 'left')
      ..comfort(look: 'daylight');
  });
  await scenario(
    'a saved story stays after its edition is gone',
    (_) {},
    start: {
      'watermark': {
        'edition_date': '2027-01-14',
        'published_at': '2027-01-14T08:20:00Z',
      },
      'saved_only': true,
      'saved': [
        {
          'story': mouthCoolingStory.toJson()
            ..['id'] = '7d3f6f0e-0000-4000-8000-0000000000aa',
          'saved_on': '2026-12-30',
          'question': 'Can I try ice chips?',
          'is_retracted': false,
        },
      ],
    },
  );
  await scenario(
    'damaged stored values are dropped one by one',
    (_) {},
    opensEdition: false,
    start: {
      'watermark': {'edition_date': '2027-02-30', 'published_at': 'soon'},
      'topics': ['Lung', 'Lifestyle', 7],
      'saved_only': 'yes',
      'saved': [
        {'story': 'gone', 'saved_on': _day, 'is_retracted': false},
        {
          'story': dpdTestingStory.toJson(),
          'saved_on': _day,
          'question': null,
          'is_retracted': false,
        },
      ],
      'nods': ['not-an-id', mouthCoolingStory.id, null],
      'visit_note': 12,
      'comfort': {'look': 'neon', 'text_size': 'larger', 'thumb_side': null},
      'open_story_id': 'not-a-story-id',
    },
  );

  return {
    'about': generatedNotice,
    'now': formatUtcTimestamp(sampleNow),
    'trusted_keys': trustedKeysJson,
    'envelopes': envelopes,
    'scenarios': scenarios,
    'removal_confirmation': _removalConfirmationVectors(),
    'typed_text': [
      for (final (input, limit) in [
        ('One line', 280),
        ('First\r\nsecond\rthird\nfourth', 280),
        ('Tab\tstays, bell\u0007 and escape\u001b go', 280),
        ('Exactly five', 5),
        ('👍🏽👍🏽', 3),
        ('e\u0301 is two characters', 1),
        ('', 280),
        ('x' * (maxQuestionLength + 1), maxQuestionLength),
      ])
        {
          'input': input,
          'limit': limit,
          'expected': cleanReaderText(input, limit: limit),
        },
    ],
    'model_names': [
      for (final id in [...modelNames.keys, '@cf/maker/some-model-9', 'other'])
        {'id': id, 'name': modelName(id)},
    ],
    'comparisons': [
      for (final text in _comparisonTexts)
        {'text': text, 'expected': comparisonJson(findComparison(text))},
    ],
    'dates': [
      for (final text in _dates)
        if (CalendarDate.parse(text) case final date)
          {
            'date': text,
            'day_number': date.differenceInDays(
              CalendarDate.parse('1970-01-01'),
            ),
            'weekday': date.weekday,
            'edition': formatEditionDate(date),
            'long': formatLongDate(date),
          },
    ],
    'not_dates': [
      '2027-02-29',
      '2100-02-29',
      '2027-04-31',
      '2027-13-01',
      '2027-00-10',
      '2027-01-00',
      '2027-1-05',
      '2027-01-5',
      ' 2027-01-05',
      '2027-01-05 ',
      '2027-01-05\n',
      '2027/01/05',
      '+027-01-05',
      '२०२७-01-05',
      '2027-01-05T00:00:00Z',
      '',
    ],
    'timestamps': [
      for (final text in [
        '1970-01-01T00:00:00Z',
        '1969-12-31T23:59:59Z',
        '2000-02-29T12:30:15Z',
        '2027-01-15T08:21:04Z',
        '9999-12-31T23:59:59Z',
      ])
        {
          'text': text,
          'seconds': parseUtcTimestamp(text)!.millisecondsSinceEpoch ~/ 1000,
        },
    ],
    'not_timestamps': [
      '2027-01-15T24:00:00Z',
      '2027-01-15T08:60:00Z',
      '2027-01-15T08:21:60Z',
      '2027-02-29T08:21:04Z',
      '2027-01-15t08:21:04z',
      '2027-01-15 08:21:04Z',
      '2027-01-15T08:21:04',
      '2027-01-15T08:21:04.5Z',
      '2027-01-15T08:21:04+00:00',
      '2027-01-15T08:21:04Z\n',
      '',
    ],
    'deck': [
      _deck(6, const []),
      _deck(6, const ['previous']),
      _deck(6, const ['next', 'next', 'previous']),
      _deck(3, const ['next', 'next', 'next']),
      _deck(3, const ['next', 'next', 'next', 'next']),
      _deck(3, const ['next', 'next', 'next', 'top']),
      _deck(0, const ['next']),
      _deck(6, const ['next', 'next', 'next', 'next', 'next'], thenStories: 2),
      _deck(2, const ['next'], thenStories: 6),
    ],
    'deck_follows': [
      _follow(0, const [], const ['a', 'b']),
      _follow(2, const ['a', 'b', 'c'], const ['a', 'b', 'c']),
      _follow(1, const ['a', 'b', 'c'], const ['d', 'b']),
      _follow(2, const ['a', 'b', 'c'], const ['d', 'e', 'f']),
      _follow(3, const ['a', 'b', 'c'], const ['d', 'e', 'f']),
      _follow(1, const ['a', 'b', 'c'], const ['a', 'c']),
      _follow(2, const ['a', 'b', 'c'], const ['a', 'b']),
      _follow(3, const ['a', 'b', 'c'], const ['a', 'c']),
      _follow(1, const ['a', 'b'], const []),
    ],
    'deck_restore': [
      for (final (stories, openStoryId) in [
        (const <String>[], null),
        (const <String>[], endOfEditionMarker),
        (const ['a', 'b', 'c'], null),
        (const ['a', 'b', 'c'], 'b'),
        (const ['a', 'b', 'c'], endOfEditionMarker),
        (const ['a', 'b', 'c'], 'missing'),
      ])
        {
          'stories': stories,
          'open_story_id': openStoryId,
          'expected': EditionDeck.restore(
            stories,
            openStoryId: openStoryId,
          ).index,
        },
    ],
    'deck_jumps': [
      _jump(0, const ['a', 'b', 'c'], 'c'),
      _jump(2, const ['a', 'b', 'c'], 'a'),
      _jump(3, const ['a', 'b', 'c'], 'b'),
      _jump(1, const ['a', 'b', 'c'], 'missing'),
      _jump(0, const [], 'a'),
    ],
    'refetch': [
      for (final (cachedAt, now) in [
        (null, '2027-01-15T09:00:00Z'),
        ('2027-01-15T09:00:00Z', '2027-01-15T09:00:00Z'),
        ('2027-01-15T06:00:00Z', '2027-01-15T09:00:00Z'),
        ('2027-01-15T05:59:59Z', '2027-01-15T09:00:00Z'),
        ('2027-01-15T09:00:01Z', '2027-01-15T09:00:00Z'),
      ])
        {
          'cached_at': cachedAt,
          'now': now,
          'expected': shouldRefetchEdition(
            cachedAt: cachedAt == null ? null : parseUtcTimestamp(cachedAt),
            now: parseUtcTimestamp(now)!,
          ),
        },
    ],
    'edition_notices': [
      for (final request in EditionRequest.values)
        for (final edition in [null, sampleEdition])
          for (final now in ['2027-01-15T09:00:00Z', '2027-01-17T09:00:00Z'])
            for (final manual in [false, true])
              {
                'request': request.name,
                'has_edition': edition != null,
                'now': now,
                'is_manual_refresh': manual,
                'expected': editionNotice(
                  request: request,
                  edition: edition,
                  now: parseUtcTimestamp(now)!,
                  isManualRefresh: manual,
                )?.name,
              },
    ],
    'empty_edition': {
      'edition': _emptyEdition.toJson(),
      'envelope': await signedSample(_emptyEdition.toJson()),
      'notices': [
        for (final request in EditionRequest.values)
          for (final now in ['2027-01-15T09:00:00Z', '2027-01-17T09:00:00Z'])
            {
              'request': request.name,
              'now': now,
              'expected': emptyNotice(
                ReaderState(edition: _emptyEdition),
                request: request,
                now: parseUtcTimestamp(now)!,
              )?.name,
            },
      ],
    },
    'stale': [
      for (final now in [
        '2027-01-15T09:00:00Z',
        '2027-01-16T20:21:04Z',
        '2027-01-16T20:21:05Z',
      ])
        {
          'published_at': formatUtcTimestamp(samplePublishedAt),
          'now': now,
          'expected': isEditionStale(
            _emptyEdition,
            now: parseUtcTimestamp(now)!,
          ),
        },
    ],
    'next_day_edition': {
      'edition': _nextDayEdition.toJson(),
      'envelope': await signedSample(_nextDayEdition.toJson()),
    },
    'filter_counts': [
      _filterCountsCase('sample edition with none saved', sampleEdition),
      _filterCountsCase(
        'sample edition with two saved',
        sampleEdition,
        saved: [
          SavedStory(
            story: exerciseColonStory,
            savedOn: sampleEdition.editionDate,
          ),
          SavedStory(
            story: scalpCoolingStory,
            savedOn: sampleEdition.editionDate,
          ),
        ],
      ),
      _filterCountsCase(
        'empty edition with one saved',
        _emptyEdition,
        saved: [
          SavedStory(
            story: lungApprovalStory,
            savedOn: sampleEdition.editionDate,
          ),
        ],
      ),
    ],
    'filter_copy': [
      for (final count in [0, 1, 2, 6])
        {
          'label': CancerTag.breast.wire,
          'count': count,
          'saved_only': false,
          'toggle': AppCopy.filterCount(CancerTag.breast.wire, count),
          'accessible': AppCopy.filterCountAccessible(
            CancerTag.breast.wire,
            count,
          ),
          'done': AppCopy.filterDone(count),
        },
      for (final count in [0, 1])
        {
          'label': AppCopy.filterSaved,
          'count': count,
          'saved_only': true,
          'toggle': AppCopy.filterCount(AppCopy.filterSaved, count),
          'accessible': AppCopy.filterCountAccessible(
            AppCopy.filterSaved,
            count,
          ),
          'done': AppCopy.filterDone(count, savedOnly: true),
        },
    ],
    'source_citations': _sourceCitationVectors(),
  };
}

List<Map<String, Object?>> _sourceCitationVectors() {
  PrimarySource makeSource(SourceIdentifiers identifiers) => PrimarySource(
    title: exerciseColonStory.primarySource.title,
    publisher: exerciseColonStory.primarySource.publisher,
    url: exerciseColonStory.primarySource.url,
    publishedOn: exerciseColonStory.primarySource.publishedOn,
    credit: null,
    identifiers: identifiers,
  );
  final cases = <(String name, PrimarySource source)>[
    ('all identifiers in display order', exerciseColonStory.primarySource),
    (
      'only NCT identifier',
      makeSource(const SourceIdentifiers(nct: 'NCT02116530')),
    ),
    (
      'only PMID identifier',
      makeSource(const SourceIdentifiers(pmid: '40450658')),
    ),
    (
      'NCT and DOI without PMID',
      makeSource(
        const SourceIdentifiers(
          nct: 'NCT00819208',
          doi: '10.1056/NEJMoa2502760',
        ),
      ),
    ),
    (
      'only long DOI identifier',
      makeSource(
        const SourceIdentifiers(
          doi: '10.1056/NEJMoa2502760-supplementary-protocol-update-2027',
        ),
      ),
    ),
    ('no identifiers', makeSource(const SourceIdentifiers())),
  ];
  return [
    for (final (name, source) in cases)
      {
        'name': name,
        'source': source.toJson(),
        'identifiers': formatSourceIdentifiers(source.identifiers),
        'citation': formatSourceCitation(source),
        'citation_non_breaking': formatSourceCitation(
          source,
          nonBreakingDots: true,
        ),
      },
  ];
}

const _day = '2027-01-15';

List<Map<String, Object?>> _removalConfirmationVectors() {
  final priorStoryId = '7d3f6f0e-0000-4000-8000-0000000000aa';
  final priorStory = mouthCoolingStory.toJson()..['id'] = priorStoryId;
  final cases =
      <(String name, bool hasEdition, Map<String, Object?> start, String id)>[
        ('not saved returns false', true, const {}, scalpCoolingStory.id),
        (
          'current-edition story without question returns false',
          true,
          {
            'saved': [
              {
                'story': scalpCoolingStory.toJson(),
                'saved_on': _day,
                'question': null,
                'is_retracted': false,
              },
            ],
          },
          scalpCoolingStory.id,
        ),
        (
          'current-edition story with question returns true',
          true,
          {
            'saved': [
              {
                'story': scalpCoolingStory.toJson(),
                'saved_on': _day,
                'question': 'Does our center offer scalp cooling?',
                'is_retracted': false,
              },
            ],
          },
          scalpCoolingStory.id,
        ),
        (
          'prior-edition story without question returns true',
          true,
          {
            'saved': [
              {
                'story': priorStory,
                'saved_on': '2026-12-30',
                'question': null,
                'is_retracted': false,
              },
            ],
          },
          priorStoryId,
        ),
        (
          'prior-edition story with question returns true',
          true,
          {
            'saved': [
              {
                'story': priorStory,
                'saved_on': '2026-12-30',
                'question': 'Can I try ice chips?',
                'is_retracted': false,
              },
            ],
          },
          priorStoryId,
        ),
        (
          'saved story with no edition loaded returns true',
          false,
          {
            'saved': [
              {
                'story': scalpCoolingStory.toJson(),
                'saved_on': _day,
                'question': null,
                'is_retracted': false,
              },
            ],
          },
          scalpCoolingStory.id,
        ),
      ];
  return [
    for (final (name, hasEdition, start, id) in cases)
      {
        'name': name,
        'has_edition': hasEdition,
        'start': start,
        'story': id,
        'expected': ReaderState.fromJson(start)
            .copyWith(edition: hasEdition ? sampleEdition : null)
            .needsRemovalConfirmation(id),
      },
  ];
}

final _emptyEdition = Edition(
  editionDate: sampleEdition.editionDate,
  publishedAt: samplePublishedAt,
  stories: const [],
  retractedIds: const [],
);

final _nextDayEdition = Edition(
  editionDate: CalendarDate.parse('2027-01-16'),
  publishedAt: samplePublishedAt.add(const Duration(days: 1)),
  stories: [sampleEdition.stories.last],
  retractedIds: const [],
);

const _dates = [
  '1970-01-01',
  '1969-12-31',
  '1900-03-01',
  '2000-02-29',
  '2026-12-23',
  '2027-01-15',
  '2027-03-01',
  '2028-02-29',
  '2100-03-01',
  '9999-12-31',
];

final _comparisonTexts = [
  for (final story in sampleEdition.stories) story.whyItMatters,
  'After two years, 48 of 95 people kept their hair, compared with 0 of 47 '
      'people without cooling.',
  'Nausea stopped for 74% of people versus 45% on placebo; both groups took '
      'other medicines.',
  'People lived a median of 11.4 months with the drug vs 8.1 months with '
      'chemotherapy.',
  'The wait was at least 3 weeks, compared to about 10 days before.',
  'The wait was 21 days, compared to about 10 days before.',
  'It eased pain in 1,204 of 2,000 people, compared with 900 of 1,980 who '
      'took a placebo.',
  'The number rose by 140%, compared with 20% before.',
  'About 30% of people improved. That is good news, compared with 10% in the '
      'past.',
  'People felt better, compared with a placebo.',
  'It helped 30% of people, compared with 10%.',
  'É80% of people, compared with 73% of others, answered.',
  '80%é of people, compared with 73%é of others.',
  'Nothing is compared here.',
  '',
];

Map<String, Object?> _follow(
  int page,
  List<String> before,
  List<String> after,
) => {
  'before': before,
  'page': page,
  'after': after,
  'expected': EditionDeck(
    storyCount: before.length,
    index: page,
  ).follow(before, after).index,
};

Map<String, Object?> _filterCountsCase(
  String name,
  Edition edition, {
  List<SavedStory> saved = const [],
}) {
  final counts = countFilterStories(edition.stories, saved: saved);
  return {
    'name': name,
    'is_empty_edition': edition.stories.isEmpty,
    'saved_count': saved.length,
    'expected': {
      'all': counts.all,
      'saved': counts.saved,
      'topics': {
        for (final tag in CancerTag.values) tag.wire: counts.forTopic(tag),
      },
    },
  };
}

Map<String, Object?> _jump(int page, List<String> stories, String target) {
  final deck = EditionDeck(
    storyCount: stories.length,
    index: page,
  ).jumpTo(target, stories);
  return {
    'stories': stories,
    'page': page,
    'target': target,
    'expected': {
      'story_count': deck.storyCount,
      'page': deck.index,
      'is_at_end': deck.isAtEnd,
      'can_go_back': deck.canGoBack,
    },
  };
}

Map<String, Object?> _deck(
  int stories,
  List<String> presses, {
  int? thenStories,
}) {
  var deck = EditionDeck(storyCount: stories);
  for (final press in presses) {
    deck = switch (press) {
      'next' => deck.next(),
      'previous' => deck.previous(),
      _ => deck.toTop(),
    };
  }
  if (thenStories != null) deck = deck.withStoryCount(thenStories);
  return {
    'stories': stories,
    'presses': presses,
    'then_stories': ?thenStories,
    'expected': {
      'page': deck.index,
      'is_at_end': deck.isAtEnd,
      'can_go_back': deck.canGoBack,
    },
  };
}
