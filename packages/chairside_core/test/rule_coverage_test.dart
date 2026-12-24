import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import 'rules/edition_rules_test.dart' show edition, story;
import 'rules/quotes_test.dart' show claim;
import 'rules/request_contract_test.dart' show body, endpoint;
import 'rules/scoring_test.dart' show passingVerdict, scores;
import 'support/records.dart';
import 'support/rule_sources.dart';
import 'support/story_fixtures.dart';

typedef Check = List<Finding> Function();

/// One example that must pass a rule and one that must break it.
typedef RuleFixture = ({Check passes, Check fails});

final _today = CalendarDate.parse('2027-01-31');

RuleFixture _prefilter(SourceRecord passes, SourceRecord fails) =>
    (passes: () => checkPrefilter(passes), fails: () => checkPrefilter(fails));

RuleFixture _limits(StoryDraft fails) => (
  passes: () => checkLimits(lungStory(), lungTrial),
  fails: () => checkLimits(fails, lungTrial),
);

RuleFixture _language(String passes, String fails) => (
  passes: () => checkLanguage(passes, field: 'headline'),
  fails: () => checkLanguage(fails, field: 'headline'),
);

RuleFixture _grounding(String fails, {String? source}) {
  final trial = source == null ? lungTrial : record(text: source);
  return (
    passes: () => checkGrounding(lungStory(), lungTrial),
    fails: () => checkGrounding(quietStory(whyItMatters: fails), trial),
  );
}

List<Finding> _request({bool store = false}) => checkGeminiRequest(
  url: endpoint,
  headers: const {'x-goog-api-key': 'test-key-never-real'},
  body: body()..['store'] = store,
  decision: SpendDecision.allowed,
);

final Map<RuleId, RuleFixture> _fixtures = {
  RuleId.prefilterErratumOrCorrection: _prefilter(
    record(),
    record(title: 'Erratum: a study'),
  ),
  RuleId.prefilterCommentaryOrOpinion: _prefilter(
    record(),
    record(publicationTypes: ['Editorial']),
  ),
  RuleId.prefilterPressRelease: _prefilter(
    record(),
    record(text: '/PRNewswire/ $plainTrialText'),
  ),
  RuleId.prefilterHubOrRoundup: _prefilter(
    record(),
    record(title: 'FDA Roundup: January 8, 2027'),
  ),
  RuleId.prefilterAdministrative: _prefilter(
    record(),
    record(title: 'NCI names new deputy director'),
  ),
  RuleId.prefilterHospitalPromotion: _prefilter(
    record(),
    record(title: 'Example Health opens new cancer center'),
  ),
  RuleId.prefilterEpidemiologyScare: _prefilter(
    record(),
    record(title: 'Popular snack causes cancer'),
  ),
  RuleId.prefilterProtocolWithoutResults: _prefilter(
    record(),
    record(title: 'A walking program: study protocol'),
  ),
  RuleId.prefilterAnimalOrCellLineOnly: _prefilter(
    record(),
    record(
      title: 'Zelvorafine in mice',
      text: 'Mice received a compound. ${'Tumors shrank in the animals. ' * 9}',
    ),
  ),
  RuleId.prefilterPaywallTeaser: _prefilter(
    record(),
    record(text: 'Subscribe to read the full story.'),
  ),
  RuleId.freshnessStale: (
    passes: () => checkFreshness(record(), today: _today),
    fails: () =>
        checkFreshness(record(publishedOn: '2026-01-01'), today: _today),
  ),
  RuleId.freshnessFutureDate: (
    passes: () => checkFreshness(record(), today: _today),
    fails: () =>
        checkFreshness(record(publishedOn: '2027-03-01'), today: _today),
  ),
  RuleId.dedupeUrlSeen: (
    passes: () => checkDuplicates(
      record(),
      seenUrlHashes: const {},
      seenStudyKeys: const {},
    ),
    fails: () => checkDuplicates(
      record(),
      seenUrlHashes: {urlFingerprint(record().url)},
      seenStudyKeys: const {},
    ),
  ),
  RuleId.dedupeStudySeen: (
    passes: () => checkDuplicates(
      lungTrial,
      seenUrlHashes: const {},
      seenStudyKeys: const {'nct:NCT00000000'},
    ),
    fails: () => checkDuplicates(
      lungTrial,
      seenUrlHashes: const {},
      seenStudyKeys: const {'nct:NCT05550604'},
    ),
  ),
  RuleId.integrityRetractedOrTerminated: (
    passes: () => checkIntegrity(const {}),
    fails: () => checkIntegrity({IntegritySignal.retraction}),
  ),
  RuleId.requiredField: _limits(lungStory(headline: '')),
  RuleId.sourceUrlHttps: _limits(
    lungStory(sourceUrl: 'http://doi.org/10.5555/example.lung.604'),
  ),
  RuleId.sourceUrlMatches: _limits(
    lungStory(sourceUrl: 'https://doi.org/10.5555/other'),
  ),
  RuleId.wordLimit: _limits(lungStory(headline: 'word ' * 21)),
  RuleId.sentenceLimit: _limits(lungStory(headline: 'One. Two.')),
  RuleId.takeawayCount: _limits(lungStory(keyTakeaways: const [])),
  RuleId.readabilityCeiling: _limits(
    lungStory(
      whyItMatters:
          'Investigators demonstrated statistically significant amelioration '
          'of physiological deterioration following administration.',
    ),
  ),
  RuleId.unexplainedJargonInLayerOne: _limits(
    lungStory(headline: 'A new pill improved PFS.'),
  ),
  RuleId.questionLength: (
    passes: () => checkQuestionLength('a' * 280),
    fails: () => checkQuestionLength('a' * 281),
  ),
  RuleId.directMedicalAdvice: _language(
    'Ask your care team whether this applies to you.',
    'If the rash spreads, stop the pill until it settles.',
  ),
  RuleId.hypeCure: _language('A plan that is secure.', 'It may cure cancer.'),
  RuleId.hypeMiracle: _language('A good result.', 'A miracle.'),
  RuleId.hypeBreakthrough: _language(
    'It eased breakthrough pain.',
    'A breakthrough.',
  ),
  RuleId.hypeGameChanger: _language('A new option.', 'A game changer.'),
  RuleId.hypeMagicBullet: _language('A new option.', 'A magic bullet.'),
  RuleId.hypeSilverBullet: _language('A new option.', 'A silver bullet.'),
  RuleId.hypeWarOnCancer: _language('A new option.', 'The war on cancer.'),
  RuleId.hypeFighting: _language(
    'It lowered infection-fighting white blood cells.',
    'People fighting cancer.',
  ),
  RuleId.hypeBattling: _language('Living with cancer.', 'Battling cancer.'),
  RuleId.hypeWarrior: _language('A person with cancer.', 'A cancer warrior.'),
  RuleId.hypeLoseTheBattle: _language('He died.', 'He lost his battle.'),
  RuleId.hypeRevolutionary: _language('A new option.', 'A revolutionary drug.'),
  RuleId.formExclamationMark: _language('Good news.', 'Good news!'),
  RuleId.formLongDash: _language('A well-known drug.', 'It worked \u2014 so.'),
  RuleId.formCurlyQuote: _language("It isn't new.", 'It isn\u2019t new.'),
  RuleId.formPlaceholder: _language('It helped people.', 'It helped [n].'),
  RuleId.formOmnibusHeadline: (
    passes: () => checkHeadlineShape('A pill helped people sleep.'),
    fails: () => checkHeadlineShape('Three new treatments arrive.'),
  ),
  RuleId.numberNotInSource: (
    passes: () => checkNumbers(lungStory(), lungTrial),
    fails: () => checkNumbers(
      lungStory(headline: 'It helped 88 percent of people.'),
      lungTrial,
    ),
  ),
  RuleId.hrComplementFraming: _grounding('It helped 38 percent of people.'),
  RuleId.absoluteMeasureMissing: _grounding(
    'It lowered the risk of the cancer growing by 38 percent.',
  ),
  RuleId.endpointMismatch: (
    passes: () => checkEndpoints(lungStory(), lungTrial),
    fails: () => checkEndpoints(
      lungStory(headline: 'People lived 9.6 months.'),
      lungTrial,
    ),
  ),
  RuleId.comparatorNotInSource: _grounding('It was compared with a placebo.'),
  RuleId.superiorityDirection: _grounding(
    'Drug A worked better than drug B.',
    source: 'Drug A was noninferior to drug B.',
  ),
  RuleId.survivalClaimUnsupported: _grounding(
    'People lived longer with drug A.',
    source: 'Overall survival data were immature.',
  ),
  RuleId.verbatimQuoteUnmatched: (
    passes: () => checkVerbatimQuotes([
      claim('604 adults received zelvorafine'),
    ], lungTrial),
    fails: () => checkVerbatimQuotes([
      claim('605 adults received zelvorafine'),
    ], lungTrial),
  ),
  RuleId.spendOrPrivacyContractViolated: (
    passes: _request,
    fails: () => _request(store: true),
  ),
  RuleId.missingHarmsOrLimits: (
    passes: () => checkBalance(lungStory(), lungTrial),
    fails: () => checkBalance(
      lungStory(
        keyTakeaways: const [
          Takeaway(label: 'By the numbers', text: 'It lasted 9.6 months.'),
          Takeaway(label: 'Who it fits', text: 'Adults with lung cancer.'),
        ],
      ),
      lungTrial,
    ),
  ),
  RuleId.auditorConsensusFailed: (
    passes: () => checkAuditorConsensus(
      claims: [claim('604 adults received zelvorafine')],
      verdict: passingVerdict,
    ),
    fails: () => checkAuditorConsensus(
      claims: [claim('604 adults received zelvorafine', supported: false)],
      verdict: passingVerdict,
    ),
  ),
  RuleId.surrogateHopeCap: (
    passes: () => checkSurrogateHope(
      lungStory(),
      lungTrial,
      stage: EvidenceStage.phase3Trial,
      isSupportiveCare: false,
    ),
    fails: () => checkSurrogateHope(
      quietStory(headline: 'A new pill kept cancer in check longer.'),
      record(text: 'Progression-free survival was longer.'),
      stage: EvidenceStage.phase3Trial,
      isSupportiveCare: false,
    ),
  ),
  RuleId.autonomousScoreGate: (
    passes: () => checkScoreGate(scores(22, 22, 22, 20)),
    fails: () => checkScoreGate(scores(16, 25, 25, 25)),
  ),
  RuleId.editionStoryCap: (
    passes: () => checkEdition(edition([story(1)])),
    fails: () => checkEdition(edition([for (var i = 0; i < 7; i++) story(i)])),
  ),
  RuleId.editionDuplicateOrRetraction: (
    passes: () => checkEdition(edition([story(1)], retracted: [storyId(2)])),
    fails: () => checkEdition(edition([story(1)], retracted: [storyId(1)])),
  ),
  RuleId.editionSupportiveReserve: (
    passes: () => checkEdition(edition([story(1)])),
    fails: () => checkEdition(
      edition([for (var i = 0; i < 6; i++) story(i)]),
      waiting: [story(20, supportive: true)],
    ),
  ),
};

void main() {
  test('the catalog holds exactly 58 rules', () {
    expect(RuleId.values, hasLength(58));
  });

  group('every_rule_id_has_pass_and_fail_tests', () {
    for (final rule in RuleId.values) {
      test(rule.name, () {
        final fixture = _fixtures[rule];
        expect(fixture, isNotNull, reason: 'no fixtures for ${rule.name}');
        expect(
          fixture!.passes().map((finding) => finding.rule),
          isNot(contains(rule)),
        );
        expect(fixture.fails().map((finding) => finding.rule), contains(rule));
      });
    }
  });

  test('the full draft check runs every rule a draft can break', () {
    expect(checkDraft(lungStory(), lungTrial), isEmpty);
    final rules = {
      for (final finding in checkDraft(
        lungStory(
          headline:
              'Three new miracle treatments helped 88 percent of people live '
              'longer versus placebo!',
          keyTakeaways: const [],
        ),
        lungTrial,
      ))
        finding.rule,
    };
    expect(
      rules,
      containsAll([
        RuleId.hypeMiracle,
        RuleId.formExclamationMark,
        RuleId.formOmnibusHeadline,
        RuleId.takeawayCount,
        RuleId.numberNotInSource,
        RuleId.comparatorNotInSource,
        RuleId.missingHarmsOrLimits,
      ]),
    );
  });
}
