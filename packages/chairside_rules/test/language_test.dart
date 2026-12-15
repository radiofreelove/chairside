import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

List<RuleId> _rules(String text) => [
  for (final f in checkLanguage('why_it_matters', text)) f.rule,
];

void main() {
  group('banned stems', () {
    // For each rule: text it blocks, and text it allows.
    final cases = <RuleId, (List<String>, List<String>)>{
      RuleId.cure: (
        [
          'A cure is near.',
          'It cures some people.',
          'She was cured.',
          'Curing it took years.',
          'CURE rates rose.',
        ],
        ['Secure your records.', 'They procured supplies.', 'Curated care.'],
      ),
      RuleId.miracle: (
        ['A miracle drug.', 'Miracles happen.', 'A miraculous result.'],
        ['The result was welcome.'],
      ),
      RuleId.breakthrough: (
        [
          'A breakthrough treatment.',
          'Major breakthroughs.',
          'This breakthrough helps.',
        ],
        [
          'It eased breakthrough pain.',
          'Less breakthrough nausea.',
          'Breakthrough emesis fell.',
          'Fewer breakthrough seizures.',
          'Breakthrough bleeding was rare.',
          'Breakthrough infections.',
          'Breakthrough hemolysis.',
          'Breakthrough cancer pain eased.',
          'It received Breakthrough Therapy designation.',
          'Two breakthrough-therapy designations.',
        ],
      ),
      RuleId.gameChanger: (
        ['A game changer.', 'A game-changing result.', 'Real gamechangers.'],
        ['The game ended.'],
      ),
      RuleId.magicBullet: (['No magic bullet here.'], ['Magic tricks.']),
      RuleId.silverBullet: (['Not a silver bullet.'], ['Silver jewelry.']),
      RuleId.warOnCancer: (
        ['The war on cancer.', 'A war against cancer.'],
        ['After the war, cancer care changed.'],
      ),
      RuleId.fighting: (
        [
          'Fighting cancer every day.',
          'She fights on.',
          'He fought hard.',
          'A cancer fighter.',
        ],
        [
          'It boosts infection-fighting white blood cells.',
          'Infection-fighting neutrophils rose.',
          'Infection fighting white cells.',
          'Firefighters attended.',
        ],
      ),
      RuleId.battling: (
        ['Battling cancer.', 'Her battle against lymphoma.', 'He battled on.'],
        ['A battery of tests.'],
      ),
      RuleId.warrior: (['A true warrior.', 'Pink warriors.'], ['War stories.']),
      RuleId.loseTheBattle: (
        ['He lost the battle.', 'Losing the battle.', 'Lost their battle.'],
        ['She lost weight.'],
      ),
      RuleId.revolutionary: (
        [
          'A revolutionary drug.',
          'It will revolutionize care.',
          'Revolutionised treatment.',
        ],
        ['A revolution in printing.'],
      ),
    };

    test('there are 12', () {
      expect(RuleId.bannedStems, hasLength(12));
      expect(cases.keys.toSet(), RuleId.bannedStems.toSet());
    });

    for (final MapEntry(key: rule, value: (blocked, allowed))
        in cases.entries) {
      for (final text in blocked) {
        test('${rule.id} blocks "$text"', () {
          expect(_rules(text), contains(rule));
        });
      }
      for (final text in allowed) {
        test('${rule.id} allows "$text"', () {
          expect(_rules(text), isNot(contains(rule)));
        });
      }
    }

    test('each banned word is reported with its text', () {
      final findings = checkLanguage('headline', 'A cure and a miracle.');
      expect([for (final f in findings) f.excerpt], ['cure', 'miracle']);
      expect(findings.first.field, 'headline');
    });

    test('an allowed phrase does not hide a banned use nearby', () {
      expect(_rules('Breakthrough pain eased in this breakthrough study.'), [
        RuleId.breakthrough,
      ]);
    });
  });

  group('punctuation and form', () {
    test('no exclamation marks', () {
      expect(_rules('Good news!'), [RuleId.exclamationMark]);
      expect(_rules('Good news.'), isEmpty);
    });

    test('no en, em or other long dashes', () {
      expect(_rules('Results \u2014 good.'), [RuleId.longDash]);
      expect(_rules('Pages 3\u20135.'), [RuleId.longDash]);
      expect(_rules('A \u2015 bar.'), [RuleId.longDash]);
      expect(_rules('Non-small cell, 3 to 5.'), isEmpty);
    });

    test('no curly quotes', () {
      expect(_rules('It\u2019s here.'), [RuleId.curlyQuote]);
      expect(_rules('\u201CQuoted\u201D.'), [RuleId.curlyQuote]);
      expect(_rules('It\'s "quoted".'), isEmpty);
    });

    test('no placeholders', () {
      for (final text in [
        'The trial enrolled [[number]] people.',
        'See {source}.',
        'TODO add the date.',
        'Results TBD.',
        'Lorem ipsum dolor.',
        'FIXME later.',
      ]) {
        expect(_rules(text), contains(RuleId.placeholder), reason: text);
      }
      expect(
        _rules('The trial enrolled 640 people (in 9 countries).'),
        isEmpty,
      );
      expect(_rules('Todo lists help.'), isEmpty);
    });
  });

  group('omnibus headlines', () {
    List<RuleId> rules(String headline) => [
      for (final f in checkOmnibusHeadline(headline)) f.rule,
    ];

    test('blocks roundups and bundles', () {
      for (final headline in [
        'Cancer news roundup for December.',
        'Highlights from the winter meeting.',
        'Three new treatments for lung cancer were approved.',
        'Several studies point to better nausea control.',
        'Top 5 advances in breast cancer.',
        '2 trials show benefit in myeloma.',
      ]) {
        expect(rules(headline), [RuleId.omnibusHeadline], reason: headline);
      }
    });

    test('allows one study or decision, including a review of many', () {
      for (final headline in [
        'An added medicine reduced nausea after chemotherapy in a large trial.',
        'A review of 48 studies found that gentle exercise eased tiredness.',
        'An analysis of 12 trials supports shorter treatment.',
        'Across 30 studies, walking eased tiredness.',
        'Two doses a day worked as well as three.',
      ]) {
        expect(rules(headline), isEmpty, reason: headline);
      }
    });
  });
}
