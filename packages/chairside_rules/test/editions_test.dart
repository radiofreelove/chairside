import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

final _start = DateTime.utc(2026, 12, 15, 9);

EditionEntry _entry(
  String id, {
  bool supportive = false,
  RetractionStatus retraction = RetractionStatus.clear,
  int minute = 0,
  int composite = 80,
}) => EditionEntry(
  id: id,
  isSupportiveCare: supportive,
  retraction: retraction,
  approvedAt: _start.add(Duration(minutes: minute)),
  composite: composite,
);

List<EditionEntry> _others(int count, {int from = 0}) => [
  for (var i = 0; i < count; i++) _entry('o$i', minute: from + i),
];

void main() {
  test('takes up to 6 stories in approval order', () {
    final plan = assembleEdition(published: const [], approved: _others(8));
    expect(plan.storyIds, ['o0', 'o1', 'o2', 'o3', 'o4', 'o5']);
    expect(plan.waitingIds, ['o6', 'o7']);
    expect(plan.reserved, 0);
  });

  test('holds 2 slots for waiting supportive-care stories', () {
    final plan = assembleEdition(
      published: const [],
      approved: [
        ..._others(8),
        _entry('s0', supportive: true, minute: 50),
        _entry('s1', supportive: true, minute: 51),
        _entry('s2', supportive: true, minute: 52),
      ],
    );
    expect(plan.reserved, 2);
    expect(plan.addedIds, ['o0', 'o1', 'o2', 'o3', 's0', 's1']);
    expect(plan.waitingIds, ['o4', 'o5', 'o6', 'o7', 's2']);
  });

  test('holds only as many slots as supportive stories are waiting', () {
    final plan = assembleEdition(
      published: const [],
      approved: [..._others(8), _entry('s0', supportive: true, minute: 50)],
    );
    expect(plan.reserved, 1);
    expect(plan.addedIds, ['o0', 'o1', 'o2', 'o3', 'o4', 's0']);
  });

  test('opens the slots to other stories when none are waiting', () {
    final plan = assembleEdition(published: const [], approved: _others(6));
    expect(plan.reserved, 0);
    expect(plan.addedIds, hasLength(6));
  });

  test('counts supportive stories already published toward the reserve', () {
    final plan = assembleEdition(
      published: [_entry('p0', supportive: true)],
      approved: [
        ..._others(8),
        _entry('s0', supportive: true, minute: 50),
        _entry('s1', supportive: true, minute: 51),
      ],
    );
    expect(plan.reserved, 1);
    expect(plan.storyIds, ['p0', 'o0', 'o1', 'o2', 'o3', 's0']);
  });

  test('a supportive story approved early takes a regular slot too', () {
    final plan = assembleEdition(
      published: const [],
      approved: [
        _entry('s0', supportive: true),
        _entry('s1', supportive: true, minute: 1),
        _entry('s2', supportive: true, minute: 2),
        ..._others(6, from: 10),
      ],
    );
    expect(plan.addedIds, ['s0', 's1', 's2', 'o0', 'o1', 'o2']);
  });

  test('keeps published stories and fills only what is left', () {
    final plan = assembleEdition(
      published: [_entry('p0'), _entry('p1'), _entry('p2'), _entry('p3')],
      approved: [..._others(3), _entry('p1')],
    );
    expect(plan.storyIds, ['p0', 'p1', 'p2', 'p3', 'o0', 'o1']);
    expect(plan.waitingIds, ['o2']);
  });

  test('a full edition adds nothing, even with supportive stories waiting', () {
    final plan = assembleEdition(
      published: _others(6),
      approved: [_entry('s0', supportive: true, minute: 50)],
    );
    expect(plan.addedIds, isEmpty);
    expect(plan.reserved, 0);
    expect(plan.waitingIds, ['s0']);
  });

  test('drops stories whose retraction status is not clear', () {
    final plan = assembleEdition(
      published: [_entry('p0', retraction: RetractionStatus.retracted)],
      approved: [
        _entry('a0', retraction: RetractionStatus.flagged),
        _entry('a1', minute: 1),
      ],
    );
    expect(plan.storyIds, ['a1']);
    expect(plan.droppedIds, ['p0', 'a0']);
  });

  test('orders ties by composite, then by ID', () {
    final plan = assembleEdition(
      published: const [],
      approved: [
        _entry('b', composite: 80),
        _entry('a', composite: 80),
        _entry('c', composite: 90),
        const EditionEntry(
          id: 'z',
          isSupportiveCare: false,
          retraction: RetractionStatus.clear,
        ),
      ],
    );
    expect(plan.storyIds, ['c', 'a', 'b', 'z']);
  });

  group('checkEdition', () {
    test('passes 6 clear, distinct stories', () {
      expect(checkEdition(_others(6)), isEmpty);
    });

    test('fails 7 stories', () {
      expect(
        [for (final f in checkEdition(_others(7))) f.rule],
        [RuleId.editionStoryCap],
      );
    });

    test('fails a story that is not clear', () {
      expect(
        [
          for (final f in checkEdition([
            _entry('x', retraction: RetractionStatus.withdrawn),
          ]))
            f.rule,
        ],
        [RuleId.editionRetraction],
      );
    });

    test('fails a story listed twice', () {
      expect(
        [
          for (final f in checkEdition([_entry('x'), _entry('x')])) f.rule,
        ],
        [RuleId.editionDuplicate],
      );
    });

    group('supportive-care reservation', () {
      List<RuleId> rules(
        List<EditionEntry> stories, [
        List<EditionEntry> waiting = const [],
      ]) => [for (final f in checkEdition(stories, waiting: waiting)) f.rule];

      final waitingTwo = [
        _entry('s1', supportive: true),
        _entry('s2', supportive: true),
      ];

      test('holds 2 slots while 2 supportive-care stories wait', () {
        expect(rules(_others(4), waitingTwo), isEmpty);
        expect(rules(_others(5), waitingTwo), [
          RuleId.editionSupportiveReserve,
        ]);
        expect(rules(_others(6), waitingTwo), [
          RuleId.editionSupportiveReserve,
        ]);
      });

      test('holds 1 slot while 1 waits', () {
        expect(rules(_others(5), waitingTwo.take(1).toList()), isEmpty);
        expect(rules(_others(6), waitingTwo.take(1).toList()), [
          RuleId.editionSupportiveReserve,
        ]);
      });

      test('counts supportive-care stories already in the edition', () {
        expect(rules([..._others(4), ...waitingTwo]), isEmpty);
        expect(
          rules([..._others(5), waitingTwo.first], waitingTwo.skip(1).toList()),
          [RuleId.editionSupportiveReserve],
        );
        expect(
          rules([..._others(4), waitingTwo.first], waitingTwo.skip(1).toList()),
          isEmpty,
        );
      });

      test('opens the slots when none are approved', () {
        expect(rules(_others(6)), isEmpty);
      });

      test('ignores supportive-care stories that are not clear', () {
        expect(
          rules(_others(6), [
            _entry(
              's1',
              supportive: true,
              retraction: RetractionStatus.flagged,
            ),
          ]),
          isEmpty,
        );
      });

      test('passes an edition with room to spare', () {
        expect(rules(_others(3), waitingTwo), isEmpty);
      });

      test('agrees with assembly', () {
        final waiting = [..._others(6), ...waitingTwo];
        final plan = assembleEdition(published: const [], approved: waiting);
        final chosen = [
          for (final id in plan.storyIds) waiting.firstWhere((e) => e.id == id),
        ];
        final rest = [
          for (final e in waiting)
            if (!plan.storyIds.contains(e.id)) e,
        ];
        expect(checkEdition(chosen, waiting: rest), isEmpty);
      });

      test(
        'agrees with assembly when 5 regular stories are already published',
        () {
          final published = [
            for (var i = 0; i < 5; i++)
              EditionEntry(
                id: 'p$i',
                isSupportiveCare: false,
                retraction: RetractionStatus.clear,
                approvedAt: _start.add(Duration(minutes: i)),
                alreadyPublished: true,
              ),
          ];
          final waiting = [..._others(2, from: 10), ...waitingTwo];
          final plan = assembleEdition(published: published, approved: waiting);
          final allById = {
            for (final e in [...published, ...waiting]) e.id: e,
          };
          final chosen = [for (final id in plan.storyIds) allById[id]!];
          final rest = [
            for (final e in waiting)
              if (!plan.storyIds.contains(e.id)) e,
          ];
          expect(checkEdition(chosen, waiting: rest), isEmpty);
        },
      );
    });
  });
}
