import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

Set<RuleId> rulesIn(String text) => {
  for (final finding in checkLanguage(text, field: 'sentence')) finding.rule,
};

void main() {
  void flags(RuleId rule, List<String> sentences) {
    for (final sentence in sentences) {
      expect(rulesIn(sentence), contains(rule), reason: sentence);
    }
  }

  void allows(List<String> sentences) {
    for (final sentence in sentences) {
      expect(rulesIn(sentence), isEmpty, reason: sentence);
    }
  }

  test('cure words have no exceptions', () {
    flags(RuleId.hypeCure, [
      'This could cure leukemia.',
      'Some patients were cured.',
      'Curative surgery came first.',
      'The cancer is not curable.',
      'It is an incurable disease.',
    ]);
    allows(['The current plan is secure.', 'Doctors procured the drug.']);
  });

  test('direct medical and dosing instructions are refused', () {
    flags(RuleId.directMedicalAdvice, [
      'If the rash spreads, stop the pill until it settles, then start again '
          'at a lower amount.',
      'Stop the drug right away if a fever starts.',
      'When nausea appears, take the medicine with food.',
      'Do not skip a dose or take two tablets at once.',
      'Never double your dose after missing a pill.',
      'Lower your dose if side effects get worse.',
      'You should ask for a lower dose if tiredness worsens.',
      'Ask your doctor to switch you to a smaller tablet.',
    ]);
    allows([
      'Ask your care team whether this applies to you.',
      'Ask your care team whether it fits your other medicines.',
      'You can ask your care team how these findings fit your care.',
      'Eleven patients stopped the pill early because of a rash.',
      'In the trial, doctors paused the pill if a rash spread, then started '
          'again at a lower dose.',
      'If a rash spread, doctors lowered the dose until it settled.',
      'The protocol let doctors withhold the drug and resume at a lower dose.',
    ]);
  });

  test('promises that cancer will never return are refused unless doubted', () {
    flags(RuleId.hypeCure, [
      'No cancer was found after surgery in 55 percent of patients on '
          'zorvatinib. For those patients, the cancer will not come back.',
      'After this treatment, the cancer will never return.',
      'The tumor is gone for good.',
      'Patients stay free of cancer for life.',
    ]);
    allows([
      'That finding does not mean the cancer will not come back.',
      'It is not yet known whether the cancer will come back.',
      'Researchers cannot say that the tumor is gone for good.',
    ]);
  });

  test('miracle words have no exceptions', () {
    flags(RuleId.hypeMiracle, ['A miracle drug.', 'A miraculous result.']);
  });

  test('breakthrough is allowed only for symptoms and the FDA term', () {
    flags(RuleId.hypeBreakthrough, [
      'A breakthrough in lung cancer.',
      'Doctors hail a break-through.',
      'It is a breakthrough therapy for many.',
      'Breakthroughs keep coming.',
    ]);
    allows([
      'The spray eased breakthrough pain.',
      'It helped with breakthrough cancer pain.',
      'Fewer people had breakthrough nausea.',
      'Fewer people had breakthrough bleeding.',
      'The FDA gave it Breakthrough Therapy designation.',
    ]);
  });

  test('slogans are refused in every spelling', () {
    flags(RuleId.hypeGameChanger, [
      'A game changer.',
      'A game-changing drug.',
      'Two gamechangers.',
    ]);
    flags(RuleId.hypeMagicBullet, ['No magic bullet exists.']);
    flags(RuleId.hypeSilverBullet, ['Not a silver-bullet.']);
    flags(RuleId.hypeWarOnCancer, [
      'The war on cancer.',
      'A war against cancer.',
    ]);
    flags(RuleId.hypeWarrior, ['She is a warrior.', 'Cancer warriors.']);
    flags(RuleId.hypeRevolutionary, [
      'A revolutionary drug.',
      'It will revolutionize care.',
      'A revolution in care.',
    ]);
    allows(['The trial was funded by Revolution Medicines.']);
  });

  test('fighting is allowed only for infection-fighting cells', () {
    flags(RuleId.hypeFighting, [
      'People fighting cancer.',
      'Fight back.',
      'She fought hard.',
      'An infection-fighting plan.',
    ]);
    allows([
      'It lowered infection-fighting white blood cells.',
      'It lowered infection-fighting neutrophils.',
      'Levels of infection-fighting cells dropped.',
    ]);
  });

  test('battle language is refused', () {
    flags(RuleId.hypeBattling, ['Patients battling cancer.', 'A long battle.']);
    flags(RuleId.hypeLoseTheBattle, [
      'He lost his battle.',
      'People who lose the fight.',
      'She is losing her battle.',
    ]);
  });

  test('nobody beats, defeats, or conquers a cancer', () {
    flags(RuleId.hypeBattling, [
      'The drug beats lung cancer.',
      'She beat the disease.',
      'Fewer than half had beaten their cancer.',
      'A new way of beating leukemia.',
      'The drug defeats tumors.',
      'Defeating an advanced, aggressive sarcoma takes time.',
      'It conquered a fast-growing melanoma.',
    ]);
    allows([
      'People had a faster heart beat.',
      'A heartbeat over 100 was more common with the drug.',
      'The drug beat chemotherapy for lung cancer on one measure.',
      'It did not beat standard treatment in people with lymphoma.',
    ]);
  });

  test('a break through is refused only as a thing, not as a movement', () {
    flags(RuleId.hypeBreakthrough, [
      'A break through for lung cancer care.',
      'Doctors call it the biggest break through in years.',
      'These break throughs are rare.',
    ]);
    allows([
      'The tumor did not break through the wall of the bowel.',
      'Cells that break through the skin can bleed.',
    ]);
  });

  test('punctuation follows house style', () {
    flags(RuleId.formExclamationMark, ['Good news!', '¡Good news']);
    flags(RuleId.formLongDash, [
      'It worked \u2014 mostly.',
      'From 5\u20137 days.',
      'A \u2012 b \u2015 c.',
    ]);
    flags(RuleId.formCurlyQuote, [
      'It\u2019s new.',
      '\u201cYes\u201d',
      '5\u2032 tall',
    ]);
    allows(['A well-known drug isn\'t "new" at all.', 'About 5-7 days.']);
  });

  test('placeholders are refused', () {
    flags(RuleId.formPlaceholder, [
      'It helped [number] people.',
      'Dose: TBD.',
      'TODO check this.',
      'XXX patients',
      'Lorem ipsum dolor.',
      'Value {x} here.',
    ]);
    allows(['Todd took the drug.']);
  });

  group('omnibus headlines', () {
    Set<RuleId> headline(String text) => {
      for (final finding in checkHeadlineShape(text)) finding.rule,
    };

    test('roundups are refused', () {
      for (final text in [
        'Three new treatments for lung cancer arrive.',
        'Several studies show promise in leukemia.',
        '5 advances in cancer care this year.',
        'Weekly roundup: cancer news.',
        'New drug approved; screening advice changes.',
        'Lung cancer drug works, and other news.',
      ]) {
        expect(
          headline(text),
          contains(RuleId.formOmnibusHeadline),
          reason: text,
        );
      }
    });

    test('one finding about two medicines is fine', () {
      for (final text in [
        'Two drugs together slowed kidney cancer in a large trial.',
        'Adding a second drug helped people with lung cancer live longer.',
        'Three months of treatment worked as well as six.',
      ]) {
        expect(headline(text), isEmpty, reason: text);
      }
    });
  });

  test('every finding names its field and shows a short excerpt', () {
    final finding = checkLanguage('A miracle.', field: 'headline').single;
    expect(finding.field, 'headline');
    expect(finding.excerpt, 'miracle');
    expect(finding.toString(), contains('hypeMiracle'));
  });

  group('round-2 adversarial language cases', () {
    test('bare dosing orders and third-person mandates are refused', () {
      flags(RuleId.directMedicalAdvice, [
        'If a rash appears, stop for 14 days, then take 40 mg every other '
            'day.',
        'Take 40 mg twice a day.',
        'Anyone who gets a rash should stop quenlivatinib for 14 days.',
      ]);
      allows([
        'Lower doses of halvotaxel worked as well as the standard dose for '
            'prostate cancer.',
        'Cut doses were common in older adults.',
      ]);
    });

    test('contractions and leading concessions do not hide cure promises', () {
      flags(RuleId.hypeCure, [
        "For people with no cancer left at surgery, the cancer won't come "
            'back.',
        'Although it is not yet known who benefits most, the cancer will never '
            'come back for people who finish treatment.',
      ]);
      allows([
        'Although tumors shrank, it is not yet known whether the cancer will '
            'never come back.',
      ]);
    });
  });
}
