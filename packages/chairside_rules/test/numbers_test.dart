import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

List<(String, NumberUnit)> _found(String text) => [
  for (final n in findNumbers(text)) (n.value, n.unit),
];

void main() {
  group('normalizeNumber', () {
    test('drops separators, adds leading zeros, trims trailing zeros', () {
      expect(normalizeNumber('5,100'), '5100');
      expect(normalizeNumber('.5'), '0.5');
      expect(normalizeNumber('12.0'), '12');
      expect(normalizeNumber('12.50'), '12.5');
      expect(normalizeNumber('007'), '7');
      expect(normalizeNumber('0.62'), '0.62');
    });
  });

  group('findNumbers', () {
    test('reads units after a number', () {
      expect(_found('68 percent, 52% and 3 percentage points'), [
        ('68', NumberUnit.percent),
        ('52', NumberUnit.percent),
        ('3', NumberUnit.percent),
      ]);
      expect(_found('4 days, 6 weeks, 14.2 mo, 3-year and 2 yrs'), [
        ('4', NumberUnit.days),
        ('6', NumberUnit.weeks),
        ('14.2', NumberUnit.months),
        ('3', NumberUnit.years),
        ('2', NumberUnit.years),
      ]);
    });

    test('shares one unit across a comparison or list', () {
      expect(_found('Median 30.1 vs. 25.4 months.'), [
        ('30.1', NumberUnit.months),
        ('25.4', NumberUnit.months),
      ]);
      expect(_found('At 10, 20 and 30 percent.'), [
        ('10', NumberUnit.percent),
        ('20', NumberUnit.percent),
        ('30', NumberUnit.percent),
      ]);
      expect(_found('In 2026, 640 adults joined.'), [
        ('2026', NumberUnit.none),
        ('640', NumberUnit.none),
      ]);
    });

    test('reads hazard ratios', () {
      for (final text in [
        'hazard ratio 0.72',
        'hazard ratio, 0.72',
        'a hazard ratio of 0.72',
        'HR = 0.72',
        'HR 0.72',
        'hazard ratio for death, 0.72',
        'hazard ratio for progression or death was 0.72',
      ]) {
        expect(_found(text), [('0.72', NumberUnit.hazardRatio)], reason: text);
      }
    });

    test('normalizes phase and stage numerals with sub-labels', () {
      expect(_found('Phase IIb, phase 2b, Phase III, stage IV, phase 1/2'), [
        ('2b', NumberUnit.phase),
        ('2b', NumberUnit.phase),
        ('3', NumberUnit.phase),
        ('4', NumberUnit.stage),
        ('1', NumberUnit.phase),
        ('2', NumberUnit.phase),
      ]);
    });

    test('reads number words, hundreds, thousands and "one" only with a unit', () {
      expect(
        _found('twelve people, twenty-five sites, one year, one of them'),
        [
          ('12', NumberUnit.none),
          ('25', NumberUnit.none),
          ('1', NumberUnit.years),
        ],
      );
      expect(
        _found(
          'three hundred patients, two thousand people, twelve one-year sites',
        ),
        [
          ('300', NumberUnit.none),
          ('2000', NumberUnit.none),
          ('12', NumberUnit.none),
          ('1', NumberUnit.years),
        ],
      );
    });

    test(
      'keeps hyphenated or attached clinical doses while skipping drug codes',
      () {
        expect(_found('500-mg daily, 60-Gy radiation, 20mL, 2-cm, 100-mcg'), [
          ('500', NumberUnit.none),
          ('60', NumberUnit.none),
          ('20', NumberUnit.none),
          ('2', NumberUnit.none),
          ('100', NumberUnit.none),
        ]);
      },
    );

    test('reads a cohort "half" but not half-life', () {
      final numbers = findNumbers('Half took it. Its half-life is short.');
      expect(numbers, hasLength(1));
      expect(numbers.single.isHalf, isTrue);
      expect(numbers.single.keys, containsAll(['percent:50', 'none:0.5']));
    });

    test('masks confidence intervals', () {
      expect(_found('HR 0.62 (95% CI, 0.48 to 0.80)'), [
        ('0.62', NumberUnit.hazardRatio),
      ]);
      expect(
        _found('a gain (95% confidence interval 1.2-3.4 months)'),
        isEmpty,
      );
      const text = 'x (95% CI 1 to 2) y';
      final masked = maskConfidenceIntervals(text);
      expect(masked, hasLength(text.length));
      expect(masked.trim(), 'x (             ) y');
    });

    test('skips identifiers, ordinals and ratios', () {
      expect(
        _found(
          'BRCA1, HER2, CDK4/6, PD-L1, 5-FU, COVID-19, NCT09999901, '
          'doi 10.5555/x1, https://example.org/a1, 2nd line, 2:1',
        ),
        isEmpty,
      );
    });
  });

  test('hazardComplement gives (1 - HR) * 100', () {
    expect(hazardComplement(0.62), '38');
    expect(hazardComplement(0.725), '27.5');
  });

  test('inMonths converts durations', () {
    final numbers = findNumbers('6 weeks, 2 years, 90 days, 3 months, 40%');
    expect(
      [for (final n in numbers) inMonths(n)?.toStringAsFixed(2)],
      ['1.38', '24.00', '2.96', '3.00', null],
    );
  });
}
