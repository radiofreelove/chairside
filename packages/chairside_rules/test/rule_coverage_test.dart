// Every rule in RuleId has a passing and a failing case here, run through
// the same entry points the pipeline, the Editor and the publish job use.
// A new rule without cases fails the first test.

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

typedef Run = List<Finding> Function();

List<Finding> _draft(Draft draft) => validateDraft(draft, lungRecord);

List<Finding> _withBody(String extra) => _draft(
  lungFullDraft.copyWith(layerTwoBody: 'The trial enrolled 420 adults. $extra'),
);

List<Finding> _withLayerOne(String text) =>
    _draft(lungFullDraft.copyWith(whyItMatters: text));

EditionEntry _entry(String id, [RetractionStatus r = RetractionStatus.clear]) =>
    EditionEntry(id: id, isSupportiveCare: false, retraction: r);

EditionEntry _supportive(String id) => EditionEntry(
  id: id,
  isSupportiveCare: true,
  retraction: RetractionStatus.clear,
);

final _dash = String.fromCharCode(0x2014);
final _curly = String.fromCharCode(0x2019);

List<Finding> _clean() => _draft(lungFullDraft);

final Map<RuleId, (Run pass, Run fail)> cases = {
  RuleId.requiredField: (
    _clean,
    () => _draft(lungFullDraft.copyWith(badge: ' ')),
  ),
  RuleId.wordLimit: (
    _clean,
    () => _draft(
      lungFullDraft.copyWith(
        badge:
            'Phase 3 trial, lung cancer, radiation added to drug treatment '
            'for limited spread',
      ),
    ),
  ),
  RuleId.sentenceLimit: (
    _clean,
    () => _draft(
      lungFullDraft.copyWith(
        headline: 'Radiation slowed lung cancer growth. The trial was phase 3.',
      ),
    ),
  ),
  RuleId.questionLength: (
    () => checkReaderQuestion('a' * 280),
    () => checkReaderQuestion('a' * 281),
  ),
  RuleId.sourceUrlHttps: (
    _clean,
    () => _draft(
      lungFullDraft.copyWith(
        primarySourceUrl: lungUrl.replaceFirst('https', 'http'),
      ),
    ),
  ),
  RuleId.sourceUrlMatches: (
    _clean,
    () => _draft(lungFullDraft.copyWith(primarySourceUrl: '$lungUrl?ref=x')),
  ),
  RuleId.cure: (_clean, () => _withBody('It may cure some people.')),
  RuleId.miracle: (_clean, () => _withBody('Some call it a miracle.')),
  RuleId.breakthrough: (
    () => _withBody('It eased breakthrough pain.'),
    () => _withBody('It is a breakthrough.'),
  ),
  RuleId.gameChanger: (_clean, () => _withBody('It is a game changer.')),
  RuleId.magicBullet: (_clean, () => _withBody('It is no magic bullet.')),
  RuleId.silverBullet: (_clean, () => _withBody('It is no silver bullet.')),
  RuleId.warOnCancer: (_clean, () => _withBody('It joins the war on cancer.')),
  RuleId.fighting: (
    () => _withBody('It protects infection-fighting white blood cells.'),
    () => _withBody('It helps people fighting cancer.'),
  ),
  RuleId.battling: (
    _clean,
    () => _withBody('It helps people battling cancer.'),
  ),
  RuleId.warrior: (_clean, () => _withBody('Patients are warriors.')),
  RuleId.loseTheBattle: (_clean, () => _withBody('Fewer lost the battle.')),
  RuleId.revolutionary: (_clean, () => _withBody('It is revolutionary.')),
  RuleId.exclamationMark: (_clean, () => _withBody('It helped!')),
  RuleId.longDash: (_clean, () => _withBody('It helped $_dash a lot.')),
  RuleId.curlyQuote: (_clean, () => _withBody('It${_curly}s helpful.')),
  RuleId.placeholder: (_clean, () => _withBody('It helped [[number]] people.')),
  RuleId.omnibusHeadline: (
    _clean,
    () => _draft(
      lungFullDraft.copyWith(
        headline: 'Three new treatments slowed lung cancer growth in trials.',
      ),
    ),
  ),
  RuleId.numberNotInSource: (
    _clean,
    () => _withBody('It ran at 61 hospitals.'),
  ),
  RuleId.hrComplementFraming: (
    () => _withBody(
      'Radiation lowered the risk of the cancer growing by 38 '
      'percent.',
    ),
    () => _withBody('Radiation helped 38 percent more people.'),
  ),
  RuleId.absoluteMeasureMissing: (
    _clean,
    () => _draft(
      lungFullDraft.copyWith(
        whyItMatters:
            'Radiation lowered the risk of the cancer growing by 38 '
            'percent. The trial has not yet shown whether people live longer.',
        layerTwoBody: 'The trial enrolled 420 adults.',
      ),
    ),
  ),
  RuleId.layerOneSelfContained: (
    () => _withLayerOne(
      'Radiation lowered the risk of the cancer growing by 38 percent: a '
      'median of 14.2 months against 9.8 months without it.',
    ),
    () => _withLayerOne(
      'Radiation lowered the risk of the cancer growing by 38 percent.',
    ),
  ),
  RuleId.endpointMismatch: (
    _clean,
    () => _withLayerOne(
      'People lived a median of 14.2 months overall with radiation, and '
      'overall survival was 14.2 months.',
    ),
  ),
  RuleId.comparatorNotInSource: (
    () => _withBody('It tested radiation versus systemic therapy alone.'),
    () => _withBody('It tested radiation versus surgery.'),
  ),
  RuleId.superiorityDirection: (
    () => _withBody(
      'Radiation plus drug treatment was better than systemic '
      'therapy alone.',
    ),
    () => _withBody(
      'Systemic therapy alone was better than radiation plus '
      'systemic therapy.',
    ),
  ),
  RuleId.survivalClaimUnsupported: (
    _clean,
    () => _withBody('People lived longer with radiation.'),
  ),
  RuleId.editionStoryCap: (
    () => checkEdition([for (var i = 0; i < 6; i++) _entry('$i')]),
    () => checkEdition([for (var i = 0; i < 7; i++) _entry('$i')]),
  ),
  RuleId.editionRetraction: (
    () => checkEdition([_entry('a')]),
    () => checkEdition([_entry('a', RetractionStatus.flagged)]),
  ),
  RuleId.editionDuplicate: (
    () => checkEdition([_entry('a'), _entry('b')]),
    () => checkEdition([_entry('a'), _entry('a')]),
  ),
  RuleId.editionSupportiveReserve: (
    () => checkEdition(
      [for (var i = 0; i < 4; i++) _entry('$i')],
      waiting: [_supportive('s1'), _supportive('s2')],
    ),
    () => checkEdition(
      [for (var i = 0; i < 5; i++) _entry('$i')],
      waiting: [_supportive('s1'), _supportive('s2')],
    ),
  ),
};

void main() {
  test('every rule has a passing and a failing case', () {
    expect(cases.keys.toSet(), RuleId.values.toSet());
  });

  test('every rule is blocking and has a unique ID', () {
    expect(RuleId.values.every((r) => r.blocking), isTrue);
    expect({
      for (final r in RuleId.values) r.id,
    }, hasLength(RuleId.values.length));
    for (final rule in RuleId.values) {
      expect(RuleId.fromId(rule.id), rule);
    }
    expect(RuleId.fromId('nope'), isNull);
  });

  for (final MapEntry(key: rule, value: (pass, fail)) in cases.entries) {
    group(rule.id, () {
      test('passing case', () {
        expect([for (final f in pass()) f.rule], isNot(contains(rule)));
      });
      test('failing case', () {
        final findings = fail();
        expect([for (final f in findings) f.rule], contains(rule));
        expect(findings.every((f) => f.message.isNotEmpty), isTrue);
      });
    });
  }

  test('a finding describes itself', () {
    const finding = Finding(
      RuleId.cure,
      'headline',
      'uses a banned word',
      excerpt: 'cure',
    );
    expect(finding.toString(), 'cure in headline: uses a banned word ("cure")');
  });
}
