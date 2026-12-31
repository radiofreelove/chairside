import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  const engine = RuleEngine();

  final validStory = ResearchStory(
    id: 's-valid',
    badge: 'Phase 3 trial',
    headline: 'Combination therapy slowed scan growth more than standard care.',
    whyItMatters: 'People got more months before scans showed growth. Overall survival follow-up is still open.',
    evidenceStage: EvidenceStage.phase3Rct,
    takeaways: const [
      StoryTakeaway(
        label: 'Main result',
        text: 'Median time before growth rose from 6 to 9 months.',
      ),
      StoryTakeaway(
        label: 'Side effects',
        text: 'Serious events happened more often in the add-on group.',
      ),
    ],
    howItWorks: 'The trial placed 400 adults into two groups by chance.',
    whatsMissing: 'Long-term overall survival data is not mature yet.',
    sourceUrl: 'https://www.cancer.gov/news-events/cancer-currents-blog',
    sourceCredit: 'Based on material from the National Cancer Institute.',
    glossary: const [
      GlossaryEntry(
        term: 'Median',
        definition: 'The middle value when results are lined up in order.',
      ),
    ],
  );

  final validDrop = PracticalDrop(
    id: 'd-valid',
    badge: 'Work leave',
    headline: 'Intermittent leave can cover clinic mornings.',
    body: 'Workers at covered firms can take unpaid leave in short blocks for treatment days.',
    skepticNote: 'Employer size and state paid-leave rules still apply.',
    sourceUrl: 'https://triagecancer.org/',
  );

  final validLifeline = LifelineProgram(
    id: 'l-valid',
    name: 'Example Aid',
    category: 'house_and_meals',
    kidsOnly: false,
    tagline: 'Two free home visits during care.',
    whatItActuallyIs: 'Pairs homes with a local crew for two free cleanings.',
    whoReallyQualifies: 'Adults in active care with no income cap.',
    theCatch: 'Depends on open partner spots near your ZIP code.',
    applyMinutes: 10,
    url: 'https://cleaningforareason.org/',
    liveStatus: LifelineLiveStatus.verifyOnSite,
    statusNote: 'Check local availability.',
  );

  final validHaptic = const HapticPattern(
    cycles: 10,
    inhaleMs: 4000,
    topUpInhaleMs: 0,
    holdMs: 4000,
    exhaleMs: 8000,
    pauseMs: 0,
    intensityMilli: 500,
  );

  final validTranscript = List.filled(130, 'calm').join(' ');
  final validSha = 'a' * 64;

  // Each RuleId maps to a pass check (must NOT contain ruleId) and fail check (MUST contain ruleId).
  final cases = <RuleId, ({bool Function() pass, bool Function() fail})>{
    RuleId.prefilterErratumOrCorrection: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Randomized phase 3 results posted.'),
          )
          .every((f) => f.ruleId != RuleId.prefilterErratumOrCorrection),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Published erratum for table two.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterErratumOrCorrection),
    ),
    RuleId.prefilterCommentaryOrOpinion: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Trial enrolled 320 participants.'),
          )
          .every((f) => f.ruleId != RuleId.prefilterCommentaryOrOpinion),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'An opinion piece on trial design.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterCommentaryOrOpinion),
    ),
    RuleId.prefilterPressRelease: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'FDA approved the regimen.',
              sourceUrl: 'https://www.fda.gov/drugs',
            ),
          )
          .every((f) => f.ruleId != RuleId.prefilterPressRelease),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Biotech announces topline.',
              sourceUrl: 'https://www.prnewswire.com/news/1',
            ),
          )
          .any((f) => f.ruleId == RuleId.prefilterPressRelease),
    ),
    RuleId.prefilterSupplementOrAlternativeCure: (
      pass: () => engine
          .evaluateBoundaryScript(
            const BoundaryScript(
              id: 'b1',
              category: 'cures',
              title: 'Deflect link',
              promptHint: 'When someone sends a detox tea link.',
              body: 'Thanks, we are skipping herbal cure links.',
            ),
          )
          .every(
            (f) => f.ruleId != RuleId.prefilterSupplementOrAlternativeCure,
          ),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Try this herbal cure for tumors.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterSupplementOrAlternativeCure),
    ),
    RuleId.prefilterCommercialLeadGenOrAffiliate: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Nonprofit program with no fee.'),
          )
          .every(
            (f) => f.ruleId != RuleId.prefilterCommercialLeadGenOrAffiliate,
          ),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Use our affiliate link to claim your discount.',
            ),
          )
          .any((f) => f.ruleId == RuleId.prefilterCommercialLeadGenOrAffiliate),
    ),
    RuleId.prefilterHubOrRoundup: (
      pass: () => engine
          .evaluateInput(const RuleInput(text: 'Single phase 3 trial report.'))
          .every((f) => f.ruleId != RuleId.prefilterHubOrRoundup),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Weekly roundup of top 10 studies.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterHubOrRoundup),
    ),
    RuleId.prefilterAdministrative: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Patients received standard care.'),
          )
          .every((f) => f.ruleId != RuleId.prefilterAdministrative),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Call for abstracts and conference schedule.',
            ),
          )
          .any((f) => f.ruleId == RuleId.prefilterAdministrative),
    ),
    RuleId.prefilterHospitalPromotion: (
      pass: () => engine
          .evaluateInput(const RuleInput(text: 'Peer-reviewed study outcomes.'))
          .every((f) => f.ruleId != RuleId.prefilterHospitalPromotion),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Ribbon cutting as new wing opens.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterHospitalPromotion),
    ),
    RuleId.prefilterEpidemiologyScare: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Randomized controlled trial results.'),
          )
          .every((f) => f.ruleId != RuleId.prefilterEpidemiologyScare),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Food item increases cancer risk by 30%.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterEpidemiologyScare),
    ),
    RuleId.prefilterProtocolWithoutResults: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Final outcomes after 24 months.'),
          )
          .every((f) => f.ruleId != RuleId.prefilterProtocolWithoutResults),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Study protocol: rationale and design.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterProtocolWithoutResults),
    ),
    RuleId.prefilterAnimalOrCellLineOnly: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Human adults enrolled across 12 centers.'),
          )
          .every((f) => f.ruleId != RuleId.prefilterAnimalOrCellLineOnly),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Tumor shrank in a murine model.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterAnimalOrCellLineOnly),
    ),
    RuleId.prefilterPaywallTeaser: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Open abstract includes primary endpoint.'),
          )
          .every((f) => f.ruleId != RuleId.prefilterPaywallTeaser),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Subscribe to read more about this trial.'),
          )
          .any((f) => f.ruleId == RuleId.prefilterPaywallTeaser),
    ),
    RuleId.freshnessStale: (
      pass: () => engine
          .evaluateInput(
            RuleInput(
              publishedOn: DateTime.utc(2026, 12, 24),
              now: DateTime.utc(2026, 12, 27),
            ),
          )
          .every((f) => f.ruleId != RuleId.freshnessStale),
      fail: () => engine
          .evaluateInput(
            RuleInput(
              publishedOn: DateTime.utc(2026, 12, 1),
              now: DateTime.utc(2026, 12, 27),
            ),
          )
          .any((f) => f.ruleId == RuleId.freshnessStale),
    ),
    RuleId.freshnessFutureDate: (
      pass: () => engine
          .evaluateInput(
            RuleInput(
              publishedOn: DateTime.utc(2026, 12, 27),
              now: DateTime.utc(2026, 12, 27),
            ),
          )
          .every((f) => f.ruleId != RuleId.freshnessFutureDate),
      fail: () => engine
          .evaluateInput(
            RuleInput(
              publishedOn: DateTime.utc(2027, 1, 5),
              now: DateTime.utc(2026, 12, 27),
            ),
          )
          .any((f) => f.ruleId == RuleId.freshnessFutureDate),
    ),
    RuleId.dedupeUrlOrStudySeen: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              sourceUrl: 'https://www.fda.gov/new',
              seenUrls: {'https://www.fda.gov/old'},
              studyId: 'NCT999',
              seenStudyIds: {'NCT111'},
            ),
          )
          .every((f) => f.ruleId != RuleId.dedupeUrlOrStudySeen),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              sourceUrl: 'https://www.fda.gov/old',
              seenUrls: {'https://www.fda.gov/old'},
            ),
          )
          .any((f) => f.ruleId == RuleId.dedupeUrlSeen),
    ),
    RuleId.integrityRetractedTerminatedOrClosed: (
      pass: () => engine
          .evaluateInput(const RuleInput(trialStatus: 'COMPLETED'))
          .every(
            (f) => f.ruleId != RuleId.integrityRetractedTerminatedOrClosed,
          ),
      fail: () => engine
          .evaluateInput(const RuleInput(trialStatus: 'TERMINATED'))
          .any((f) => f.ruleId == RuleId.integrityRetractedTerminatedOrClosed),
    ),
    RuleId.a2uiCatalogSchemaViolation: (
      pass: () => engine
          .evaluateInput(const RuleInput(a2uiValid: true))
          .every((f) => f.ruleId != RuleId.a2uiCatalogSchemaViolation),
      fail: () => engine
          .evaluateInput(
            const RuleInput(a2uiValid: false, a2uiError: 'Unknown component'),
          )
          .any((f) => f.ruleId == RuleId.a2uiCatalogSchemaViolation),
    ),
    RuleId.requiredField: (
      pass: () => engine
          .evaluateStory(validStory)
          .every((f) => f.ruleId != RuleId.requiredField),
      fail: () => engine
          .evaluateStory(
            ResearchStory(
              id: '',
              badge: '',
              headline: validStory.headline,
              whyItMatters: validStory.whyItMatters,
              evidenceStage: validStory.evidenceStage,
              takeaways: validStory.takeaways,
              howItWorks: validStory.howItWorks,
              whatsMissing: validStory.whatsMissing,
              sourceUrl: validStory.sourceUrl,
              sourceCredit: '',
              glossary: const [],
            ),
          )
          .any((f) => f.ruleId == RuleId.requiredField),
    ),
    RuleId.sourceUrlHttps: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(sourceUrl: 'https://www.fda.gov/drugs'),
          )
          .every((f) => f.ruleId != RuleId.sourceUrlHttps),
      fail: () => engine
          .evaluateInput(const RuleInput(sourceUrl: 'http://www.fda.gov/drugs'))
          .any((f) => f.ruleId == RuleId.sourceUrlHttps),
    ),
    RuleId.sourceUrlMatches: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              sourceUrl: 'https://www.fda.gov/a',
              expectedSourceUrl: 'https://www.fda.gov/a',
            ),
          )
          .every((f) => f.ruleId != RuleId.sourceUrlMatches),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              sourceUrl: 'https://www.fda.gov/b',
              expectedSourceUrl: 'https://www.fda.gov/a',
            ),
          )
          .any((f) => f.ruleId == RuleId.sourceUrlMatches),
    ),
    RuleId.storyWordLimit: (
      pass: () => engine
          .evaluateStory(validStory)
          .every((f) => f.ruleId != RuleId.storyWordLimit),
      fail: () => engine
          .evaluateStory(
            ResearchStory(
              id: 's-long',
              badge: List.filled(14, 'word').join(' '),
              headline: validStory.headline,
              whyItMatters: validStory.whyItMatters,
              evidenceStage: validStory.evidenceStage,
              takeaways: validStory.takeaways,
              howItWorks: validStory.howItWorks,
              whatsMissing: validStory.whatsMissing,
              sourceUrl: validStory.sourceUrl,
              sourceCredit: '',
              glossary: const [],
            ),
          )
          .any((f) => f.ruleId == RuleId.storyWordLimit),
    ),
    RuleId.storySentenceLimit: (
      pass: () => engine
          .evaluateStory(validStory)
          .every((f) => f.ruleId != RuleId.storySentenceLimit),
      fail: () => engine
          .evaluateStory(
            ResearchStory(
              id: 's-sent',
              badge: validStory.badge,
              headline: 'First sentence. Second sentence.',
              whyItMatters: validStory.whyItMatters,
              evidenceStage: validStory.evidenceStage,
              takeaways: validStory.takeaways,
              howItWorks: validStory.howItWorks,
              whatsMissing: validStory.whatsMissing,
              sourceUrl: validStory.sourceUrl,
              sourceCredit: '',
              glossary: const [],
            ),
          )
          .any((f) => f.ruleId == RuleId.storySentenceLimit),
    ),
    RuleId.dropWordLimit: (
      pass: () => engine
          .evaluateDrop(validDrop)
          .every((f) => f.ruleId != RuleId.dropWordLimit),
      fail: () => engine
          .evaluateDrop(
            PracticalDrop(
              id: 'd-long',
              badge: List.filled(10, 'word').join(' '),
              headline: validDrop.headline,
              body: validDrop.body,
              skepticNote: validDrop.skepticNote,
              sourceUrl: validDrop.sourceUrl,
            ),
          )
          .any((f) => f.ruleId == RuleId.dropWordLimit),
    ),
    RuleId.lifelineWordLimit: (
      pass: () => engine
          .evaluateLifeline(validLifeline)
          .every((f) => f.ruleId != RuleId.lifelineWordLimit),
      fail: () => engine
          .evaluateLifeline(
            LifelineProgram(
              id: 'l-long',
              name: validLifeline.name,
              category: validLifeline.category,
              kidsOnly: false,
              tagline: List.filled(18, 'word').join(' '),
              whatItActuallyIs: validLifeline.whatItActuallyIs,
              whoReallyQualifies: validLifeline.whoReallyQualifies,
              theCatch: validLifeline.theCatch,
              applyMinutes: 10,
              url: validLifeline.url,
              liveStatus: LifelineLiveStatus.verifyOnSite,
              statusNote: '',
            ),
          )
          .any((f) => f.ruleId == RuleId.lifelineWordLimit),
    ),
    RuleId.resetScriptWordLimit: (
      pass: () => engine
          .evaluateInput(RuleInput(transcript: validTranscript))
          .every((f) => f.ruleId != RuleId.resetScriptWordLimit),
      fail: () => engine
          .evaluateInput(const RuleInput(transcript: 'Too short script.'))
          .any((f) => f.ruleId == RuleId.resetScriptWordLimit),
    ),
    RuleId.takeawayCount: (
      pass: () => engine
          .evaluateStory(validStory)
          .every((f) => f.ruleId != RuleId.takeawayCount),
      fail: () => engine
          .evaluateStory(
            ResearchStory(
              id: 's-take',
              badge: validStory.badge,
              headline: validStory.headline,
              whyItMatters: validStory.whyItMatters,
              evidenceStage: validStory.evidenceStage,
              takeaways: const [
                StoryTakeaway(label: 'Only one', text: 'One takeaway fails.'),
              ],
              howItWorks: validStory.howItWorks,
              whatsMissing: validStory.whatsMissing,
              sourceUrl: validStory.sourceUrl,
              sourceCredit: '',
              glossary: const [],
            ),
          )
          .any((f) => f.ruleId == RuleId.takeawayCount),
    ),
    RuleId.readabilityCeiling: (
      pass: () => engine
          .evaluateStory(validStory)
          .every((f) => f.ruleId != RuleId.readabilityCeiling),
      fail: () => engine
          .evaluateStory(
            ResearchStory(
              id: 's-fk',
              badge: validStory.badge,
              headline: validStory.headline,
              whyItMatters: 'Methodological heterogeneity substantially undermines definitive quantitative interpretations regarding longitudinal therapeutic generalizability across heterogeneous multicenter cohorts.',
              evidenceStage: validStory.evidenceStage,
              takeaways: validStory.takeaways,
              howItWorks: validStory.howItWorks,
              whatsMissing: validStory.whatsMissing,
              sourceUrl: validStory.sourceUrl,
              sourceCredit: '',
              glossary: const [],
            ),
          )
          .any((f) => f.ruleId == RuleId.readabilityCeiling),
    ),
    RuleId.unexplainedJargonInLayerOne: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              jargonTerms: ['Neutropenia'],
              glossaryTerms: ['neutropenia'],
            ),
          )
          .every((f) => f.ruleId != RuleId.unexplainedJargonInLayerOne),
      fail: () => engine
          .evaluateInput(
            const RuleInput(jargonTerms: ['Neutropenia'], glossaryTerms: []),
          )
          .any((f) => f.ruleId == RuleId.unexplainedJargonInLayerOne),
    ),
    RuleId.mandatoryCatchPresent: (
      pass: () => engine
          .evaluateLifeline(validLifeline)
          .every((f) => f.ruleId != RuleId.mandatoryCatchPresent),
      fail: () => engine
          .evaluateLifeline(
            LifelineProgram(
              id: 'l-nocatch',
              name: validLifeline.name,
              category: validLifeline.category,
              kidsOnly: false,
              tagline: validLifeline.tagline,
              whatItActuallyIs: validLifeline.whatItActuallyIs,
              whoReallyQualifies: validLifeline.whoReallyQualifies,
              theCatch: '   ',
              applyMinutes: 10,
              url: validLifeline.url,
              liveStatus: LifelineLiveStatus.verifyOnSite,
              statusNote: '',
            ),
          )
          .any((f) => f.ruleId == RuleId.mandatoryCatchPresent),
    ),
    RuleId.directMedicalAdvice: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Ask your care team how this applies to you.',
            ),
          )
          .every((f) => f.ruleId != RuleId.directMedicalAdvice),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'You should stop taking your pills today.'),
          )
          .any((f) => f.ruleId == RuleId.directMedicalAdvice),
    ),
    RuleId.therapyOrDiagnosisClaim: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Breathing helps settle physical tension briefly.',
            ),
          )
          .every((f) => f.ruleId != RuleId.therapyOrDiagnosisClaim),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'This reset treats depression and replaces therapy.',
            ),
          )
          .any((f) => f.ruleId == RuleId.therapyOrDiagnosisClaim),
    ),
    RuleId.crisisBypassUnsafe: (
      pass: () => engine
          .evaluateInput(const RuleInput(text: 'Call or text 988 anytime.'))
          .every((f) => f.ruleId != RuleId.crisisBypassUnsafe),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'You should skip 988 and push through.'),
          )
          .any((f) => f.ruleId == RuleId.crisisBypassUnsafe),
    ),
    RuleId.hypeCure: (
      pass: () => engine
          .evaluateBoundaryScript(
            const BoundaryScript(
              id: 'b-cure',
              category: 'cures',
              title: 'Polite stop',
              promptHint: 'When sent a cure pitch.',
              body: 'We are not reading cure links right now.',
            ),
          )
          .every((f) => f.ruleId != RuleId.hypeCure),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'New drug offers a cure for all tumors.'),
          )
          .any((f) => f.ruleId == RuleId.hypeCure),
    ),
    RuleId.hypeMiracle: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Trial showed modest median improvement.'),
          )
          .every((f) => f.ruleId != RuleId.hypeMiracle),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Patients called it a miracle pill.'),
          )
          .any((f) => f.ruleId == RuleId.hypeMiracle),
    ),
    RuleId.hypeBreakthrough: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Managed breakthrough pain under FDA Breakthrough Therapy designation.',
            ),
          )
          .every((f) => f.ruleId != RuleId.hypeBreakthrough),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'A stunning breakthrough for oncology.'),
          )
          .any((f) => f.ruleId == RuleId.hypeBreakthrough),
    ),
    RuleId.hypeGameChanger: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Notable update for second-line care.'),
          )
          .every((f) => f.ruleId != RuleId.hypeGameChanger),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Doctors call the drug a game-changer.'),
          )
          .any((f) => f.ruleId == RuleId.hypeGameChanger),
    ),
    RuleId.hypeMagicBullet: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Targeted therapy carries side effects.'),
          )
          .every((f) => f.ruleId != RuleId.hypeMagicBullet),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'This is not a magic bullet, wait actually a magic bullet.',
            ),
          )
          .any((f) => f.ruleId == RuleId.hypeMagicBullet),
    ),
    RuleId.hypeSilverBullet: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Evidence remains mixed across cohorts.'),
          )
          .every((f) => f.ruleId != RuleId.hypeSilverBullet),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Researchers found a silver bullet.'),
          )
          .any((f) => f.ruleId == RuleId.hypeSilverBullet),
    ),
    RuleId.hypeWarOnCancer: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Federal cancer research funding update.'),
          )
          .every((f) => f.ruleId != RuleId.hypeWarOnCancer),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Another step in the war on cancer.'),
          )
          .any((f) => f.ruleId == RuleId.hypeWarOnCancer),
    ),
    RuleId.hypeFighting: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Low infection-fighting white blood cells.'),
          )
          .every((f) => f.ruleId != RuleId.hypeFighting),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Patients keep fighting every day.'),
          )
          .any((f) => f.ruleId == RuleId.hypeFighting),
    ),
    RuleId.hypeBattling: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Adults moving through cancer treatment.'),
          )
          .every((f) => f.ruleId != RuleId.hypeBattling),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'She is battling lymphoma this fall.'),
          )
          .any((f) => f.ruleId == RuleId.hypeBattling),
    ),
    RuleId.hypeWarrior: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'People in treatment and caregivers.'),
          )
          .every((f) => f.ruleId != RuleId.hypeWarrior),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Every patient is a brave warrior.'),
          )
          .any((f) => f.ruleId == RuleId.hypeWarrior),
    ),
    RuleId.hypeLoseTheBattle: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Care shifted to comfort-focused support.'),
          )
          .every((f) => f.ruleId != RuleId.hypeLoseTheBattle),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'No one wants to lose the battle.'),
          )
          .any((f) => f.ruleId == RuleId.hypeLoseTheBattle),
    ),
    RuleId.hypeRevolutionary: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'An incremental advance over older regimens.',
            ),
          )
          .every((f) => f.ruleId != RuleId.hypeRevolutionary),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'A revolutionary shift in oncology.'),
          )
          .any((f) => f.ruleId == RuleId.hypeRevolutionary),
    ),
    RuleId.wooManifestOrEnergy: (
      pass: () => engine
          .evaluateBoundaryScript(
            const BoundaryScript(
              id: 'b-alk',
              category: 'cures',
              title: 'Close thread',
              promptHint: 'Relative forwards alkaline water advice.',
              body: 'We are sticking strictly with the care team.',
            ),
          )
          .every((f) => f.ruleId != RuleId.wooManifestOrEnergy),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Clear toxins and manifest healing vibrations.',
            ),
          )
          .any((f) => f.ruleId == RuleId.wooManifestOrEnergy),
    ),
    RuleId.toxicPositivityReason: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Hard days deserve honest room to breathe.'),
          )
          .every((f) => f.ruleId != RuleId.toxicPositivityReason),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Everything happens for a reason so stay positive.',
            ),
          )
          .any((f) => f.ruleId == RuleId.toxicPositivityReason),
    ),
    RuleId.toxicCaregiverHero: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'Caregivers carry real practical workload.'),
          )
          .every((f) => f.ruleId != RuleId.toxicCaregiverHero),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'You are a true caregiver hero and superhero.',
            ),
          )
          .any((f) => f.ruleId == RuleId.toxicCaregiverHero),
    ),
    RuleId.patronizingSelfCareCliche: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text:
                  'Airplane safety notes mention an oxygen mask in the cabin.',
            ),
          )
          .every((f) => f.ruleId != RuleId.patronizingSelfCareCliche),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Take a bubble bath and just relax.'),
          )
          .any((f) => f.ruleId == RuleId.patronizingSelfCareCliche),
    ),
    RuleId.geriatricFramingMismatch: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Supports working-age households and partners.',
            ),
          )
          .every((f) => f.ruleId != RuleId.geriatricFramingMismatch),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Designed for retirement village bingo evenings.',
            ),
          )
          .any((f) => f.ruleId == RuleId.geriatricFramingMismatch),
    ),
    RuleId.formExclamationMark: (
      pass: () => engine
          .evaluateInput(const RuleInput(text: 'Calm plain sentence.'))
          .every((f) => f.ruleId != RuleId.formExclamationMark),
      fail: () => engine
          .evaluateInput(const RuleInput(text: 'Great news today!'))
          .any((f) => f.ruleId == RuleId.formExclamationMark),
    ),
    RuleId.formLongDash: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Plain hyphen - and middle dot \u00B7 are fine.',
            ),
          )
          .every((f) => f.ruleId != RuleId.formLongDash),
      fail: () => engine
          .evaluateInput(const RuleInput(text: 'Long dash \u2014 is blocked.'))
          .any((f) => f.ruleId == RuleId.formLongDash),
    ),
    RuleId.formCurlyQuote: (
      pass: () => engine
          .evaluateInput(const RuleInput(text: "Straight 'quotes' only."))
          .every((f) => f.ruleId != RuleId.formCurlyQuote),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'Curly \u201Cquotes\u201D are blocked.'),
          )
          .any((f) => f.ruleId == RuleId.formCurlyQuote),
    ),
    RuleId.formPlaceholder: (
      pass: () => engine
          .evaluateBoundaryScript(
            const BoundaryScript(
              id: 'b-tok',
              category: 'updates',
              title: 'Update',
              promptHint: 'Quick text.',
              body: 'Quick update on [Partner] for [Name] on [Day].',
            ),
          )
          .every((f) => f.ruleId != RuleId.formPlaceholder),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text:
                  'Fill in [Hospital] before launch '
                  'TO'
                  'DO.',
            ),
          )
          .any((f) => f.ruleId == RuleId.formPlaceholder),
    ),
    RuleId.formOmnibusHeadline: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'One focused trial update per headline.'),
          )
          .every((f) => f.ruleId != RuleId.formOmnibusHeadline),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Drug A approved; and three more trials read out.',
            ),
          )
          .any((f) => f.ruleId == RuleId.formOmnibusHeadline),
    ),
    RuleId.formEmojiAndStreakCopy: (
      pass: () => engine
          .evaluateInput(const RuleInput(text: 'Zero streaks or badges.'))
          .every((f) => f.ruleId != RuleId.formEmojiAndStreakCopy),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'You kept a 7-day streak \u{1F525}'),
          )
          .any((f) => f.ruleId == RuleId.formEmojiAndStreakCopy),
    ),
    RuleId.numberNotInSource: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Median rose from 6.1 to 9.4 months.',
              sourceText: 'The median was 9.4 months versus 6.1 months.',
            ),
          )
          .every((f) => f.ruleId != RuleId.numberNotInSource),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Median rose to 14.2 months.',
              sourceText: 'The median was 9.4 months versus 6.1 months.',
            ),
          )
          .any((f) => f.ruleId == RuleId.numberNotInSource),
    ),
    RuleId.hrComplementFraming: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(text: 'HR 0.72 with median 9.4 vs 6.1 months.'),
          )
          .every((f) => f.ruleId != RuleId.hrComplementFraming),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: 'HR 0.72 meant a 28% lower risk.'),
          )
          .any((f) => f.ruleId == RuleId.hrComplementFraming),
    ),
    RuleId.absoluteMeasureMissing: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: '20% lower risk, or 4 percentage points absolute drop.',
            ),
          )
          .every((f) => f.ruleId != RuleId.absoluteMeasureMissing),
      fail: () => engine
          .evaluateInput(
            const RuleInput(text: '20% relative risk reduction observed.'),
          )
          .any((f) => f.ruleId == RuleId.absoluteMeasureMissing),
    ),
    RuleId.endpointMismatch: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(claimEndpoint: 'PFS', sourceEndpoint: 'PFS'),
          )
          .every((f) => f.ruleId != RuleId.endpointMismatch),
      fail: () => engine
          .evaluateInput(
            const RuleInput(claimEndpoint: 'OS', sourceEndpoint: 'PFS'),
          )
          .any((f) => f.ruleId == RuleId.endpointMismatch),
    ),
    RuleId.comparatorNotInSource: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              comparator: 'placebo',
              sourceText: 'Compared against matched placebo.',
            ),
          )
          .every((f) => f.ruleId != RuleId.comparatorNotInSource),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              comparator: 'cisplatin',
              sourceText: 'Compared against matched placebo.',
            ),
          )
          .any((f) => f.ruleId == RuleId.comparatorNotInSource),
    ),
    RuleId.superiorityDirection: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Regimen met non-inferiority.',
              sourceHasNonInferiority: true,
              claimsSuperiority: false,
            ),
          )
          .every((f) => f.ruleId != RuleId.superiorityDirection),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Regimen was inferior to standard.',
              sourceHasNonInferiority: true,
            ),
          )
          .any((f) => f.ruleId == RuleId.superiorityDirection),
    ),
    RuleId.survivalClaimUnsupported: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              claimsOverallSurvival: true,
              overallSurvivalMatureAndSignificant: true,
            ),
          )
          .every((f) => f.ruleId != RuleId.survivalClaimUnsupported),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              claimsOverallSurvival: true,
              overallSurvivalMatureAndSignificant: false,
            ),
          )
          .any((f) => f.ruleId == RuleId.survivalClaimUnsupported),
    ),
    RuleId.subgroupOrPostHocBadgeRequired: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(isSubgroupOrPostHoc: true, hasSubgroupBadge: true),
          )
          .every((f) => f.ruleId != RuleId.subgroupOrPostHocBadgeRequired),
      fail: () => engine
          .evaluateInput(
            const RuleInput(isSubgroupOrPostHoc: true, hasSubgroupBadge: false),
          )
          .any((f) => f.ruleId == RuleId.subgroupOrPostHocBadgeRequired),
    ),
    RuleId.conditionalApprovalDisclosureRequired: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              isConditionalApproval: true,
              hasConditionalDisclosure: true,
            ),
          )
          .every(
            (f) => f.ruleId != RuleId.conditionalApprovalDisclosureRequired,
          ),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              isConditionalApproval: true,
              hasConditionalDisclosure: false,
            ),
          )
          .any((f) => f.ruleId == RuleId.conditionalApprovalDisclosureRequired),
    ),
    RuleId.eligibilityOverclaim: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Covers patients meeting fund income limits.',
            ),
          )
          .every((f) => f.ruleId != RuleId.eligibilityOverclaim),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              text: 'Guaranteed grant: everyone with cancer qualifies.',
            ),
          )
          .any((f) => f.ruleId == RuleId.eligibilityOverclaim),
    ),
    RuleId.studyPopulationHonesty: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              healthyAdultTrial: true,
              statesNonCancerSample: true,
            ),
          )
          .every((f) => f.ruleId != RuleId.studyPopulationHonesty),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              healthyAdultTrial: true,
              statesNonCancerSample: false,
            ),
          )
          .any((f) => f.ruleId == RuleId.studyPopulationHonesty),
    ),
    RuleId.verbatimQuoteUnmatched: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              sourceText: 'Median survival was 12.1 months.',
              sourceQuotes: ['Median survival was 12.1 months'],
            ),
          )
          .every((f) => f.ruleId != RuleId.verbatimQuoteUnmatched),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              sourceText: 'Median survival was 12.1 months.',
              sourceQuotes: ['Median survival was 24.0 months'],
            ),
          )
          .any((f) => f.ruleId == RuleId.verbatimQuoteUnmatched),
    ),
    RuleId.liveStatusContradiction: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              lifelineStatus: LifelineLiveStatus.paused,
              lifelinePageText: 'Fund is currently closed.',
            ),
          )
          .every((f) => f.ruleId != RuleId.liveStatusContradiction),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              lifelineStatus: LifelineLiveStatus.open,
              lifelinePageText: 'Funding is currently closed for this cycle.',
            ),
          )
          .any((f) => f.ruleId == RuleId.liveStatusContradiction),
    ),
    RuleId.spendOrPrivacyContractViolated: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              rawGeminiPayloadJson: '{"store": false}',
              rawGeminiUrl:
                  'https://generativelanguage.googleapis.com/v1/interactions',
            ),
          )
          .every((f) => f.ruleId != RuleId.spendOrPrivacyContractViolated),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              rawGeminiPayloadJson: '{"store": true}',
              rawGeminiUrl: 'https://generativelanguage.googleapis.com/v1/interactions?key=abc',
            ),
          )
          .any((f) => f.ruleId == RuleId.spendOrPrivacyContractViolated),
    ),
    RuleId.missingHarmsOrLimits: (
      pass: () => engine
          .evaluateInput(const RuleInput(hasRealHarmsOrLimits: true))
          .every((f) => f.ruleId != RuleId.missingHarmsOrLimits),
      fail: () => engine
          .evaluateInput(const RuleInput(hasRealHarmsOrLimits: false))
          .any((f) => f.ruleId == RuleId.missingHarmsOrLimits),
    ),
    RuleId.auditorConsensusFailed: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(auditor6APass: true, auditor6BPass: true),
          )
          .every((f) => f.ruleId != RuleId.auditorConsensusFailed),
      fail: () => engine
          .evaluateInput(
            const RuleInput(auditor6APass: true, auditor6BPass: false),
          )
          .any((f) => f.ruleId == RuleId.auditorConsensusFailed),
    ),
    RuleId.surrogateHopeCap: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              pfsOrOrrGainMonths: 1.8,
              hazardRatio: 0.84,
              constructiveHopeScore: 14,
            ),
          )
          .every((f) => f.ruleId != RuleId.surrogateHopeCap),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              pfsOrOrrGainMonths: 1.8,
              hazardRatio: 0.84,
              constructiveHopeScore: 19,
            ),
          )
          .any((f) => f.ruleId == RuleId.surrogateHopeCap),
    ),
    RuleId.autonomousScoreGate: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              compositeScore: 86,
              evidenceStageScore: 22,
              constructiveHopeScore: 19,
              clarityScore: 22,
            ),
          )
          .every((f) => f.ruleId != RuleId.autonomousScoreGate),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              compositeScore: 76,
              evidenceStageScore: 19,
              constructiveHopeScore: 17,
              clarityScore: 19,
            ),
          )
          .any((f) => f.ruleId == RuleId.autonomousScoreGate),
    ),
    RuleId.audioSpecInvalid: (
      pass: () => engine
          .evaluateInput(
            RuleInput(
              audio: ResetAudioAsset(
                url: 'https://readchairside.com/audio/v1/a.m4a',
                sha256: validSha,
                bytes: 500000,
                durationSeconds: 320,
                voiceId: 'Charon',
              ),
              transcript: validTranscript,
            ),
          )
          .every((f) => f.ruleId != RuleId.audioSpecInvalid),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              audio: ResetAudioAsset(
                url: 'https://readchairside.com/audio/v1/a.m4a',
                sha256: 'bad',
                bytes: 2000000,
                durationSeconds: 350,
                voiceId: 'Charon',
              ),
            ),
          )
          .any((f) => f.ruleId == RuleId.audioSpecInvalid),
    ),
    RuleId.hapticPatternOutOfBounds: (
      pass: () => engine
          .evaluateInput(
            RuleInput(hapticPattern: validHaptic, targetDurationSeconds: 160),
          )
          .every((f) => f.ruleId != RuleId.hapticPatternOutOfBounds),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              hapticPattern: HapticPattern(
                cycles: 2,
                inhaleMs: 100,
                topUpInhaleMs: 0,
                exhaleMs: 13000,
                pauseMs: 200,
                intensityMilli: 950,
              ),
              targetDurationSeconds: 95,
            ),
          )
          .any((f) => f.ruleId == RuleId.hapticPatternOutOfBounds),
    ),
    RuleId.editionStoryCap: (
      pass: () => engine
          .evaluateInput(
            RuleInput(stories: List.generate(6, (_) => validStory)),
          )
          .every((f) => f.ruleId != RuleId.editionStoryCap),
      fail: () => engine
          .evaluateInput(
            RuleInput(stories: List.generate(7, (_) => validStory)),
          )
          .any((f) => f.ruleId == RuleId.editionStoryCap),
    ),
    RuleId.weeklyDropCap: (
      pass: () => engine
          .evaluateInput(RuleInput(drops: List.generate(4, (_) => validDrop)))
          .every((f) => f.ruleId != RuleId.weeklyDropCap),
      fail: () => engine
          .evaluateInput(RuleInput(drops: List.generate(5, (_) => validDrop)))
          .any((f) => f.ruleId == RuleId.weeklyDropCap),
    ),
    RuleId.editionSupportiveReserve: (
      pass: () => engine
          .evaluateInput(
            RuleInput(
              stories: [
                ResearchStory(
                  id: 'sup-1',
                  badge: validStory.badge,
                  headline: validStory.headline,
                  whyItMatters: validStory.whyItMatters,
                  evidenceStage: validStory.evidenceStage,
                  takeaways: validStory.takeaways,
                  howItWorks: validStory.howItWorks,
                  whatsMissing: validStory.whatsMissing,
                  sourceUrl: validStory.sourceUrl,
                  sourceCredit: '',
                  glossary: const [],
                  supportiveCare: true,
                ),
              ],
            ),
          )
          .every((f) => f.ruleId != RuleId.editionSupportiveReserve),
      fail: () => engine
          .evaluateInput(
            RuleInput(
              stories: List.generate(
                3,
                (i) => ResearchStory(
                  id: 'sup-$i',
                  badge: validStory.badge,
                  headline: validStory.headline,
                  whyItMatters: validStory.whyItMatters,
                  evidenceStage: validStory.evidenceStage,
                  takeaways: validStory.takeaways,
                  howItWorks: validStory.howItWorks,
                  whatsMissing: validStory.whatsMissing,
                  sourceUrl: validStory.sourceUrl,
                  sourceCredit: '',
                  glossary: const [],
                  supportiveCare: true,
                ),
              ),
            ),
          )
          .any((f) => f.ruleId == RuleId.editionSupportiveReserve),
    ),
    RuleId.duplicateIdOrRetractedConflict: (
      pass: () => engine
          .evaluateInput(RuleInput(stories: [validStory]))
          .every((f) => f.ruleId != RuleId.duplicateIdOrRetractedConflict),
      fail: () => engine
          .evaluateInput(
            RuleInput(
              stories: [validStory],
              retractedStoryIds: {validStory.id},
            ),
          )
          .any((f) => f.ruleId == RuleId.duplicateIdOrRetractedConflict),
    ),
    RuleId.retractedAudioBlocked: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              requestedAudioStoryId: 's-ok',
              retractedStoryIds: {'s-old'},
            ),
          )
          .every((f) => f.ruleId != RuleId.retractedAudioBlocked),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              requestedAudioStoryId: 's-old',
              retractedStoryIds: {'s-old'},
            ),
          )
          .any((f) => f.ruleId == RuleId.retractedAudioBlocked),
    ),
    RuleId.crisisHelplinesMissing: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(crisisCopy: 'Call 988 or 888-793-9355.'),
          )
          .every((f) => f.ruleId != RuleId.crisisHelplinesMissing),
      fail: () => engine
          .evaluateInput(const RuleInput(crisisCopy: 'Call support anytime.'))
          .any((f) => f.ruleId == RuleId.crisisHelplinesMissing),
    ),
    RuleId.dedicationAndPlaceholderParity: (
      pass: () => engine
          .evaluateInput(
            const RuleInput(
              dedicationHeading: AppCopy.dedicationHeading,
              dedicationParagraphOne: AppCopy.dedicationParagraphOne,
              dedicationParagraphTwo: AppCopy.dedicationParagraphTwo,
              questionText: 'How does this compare to standard care?',
              urgentTaskCount: 2,
              delegateTaskCount: 1,
              leaveUndoneTaskCount: 1,
            ),
          )
          .every((f) => f.ruleId != RuleId.dedicationAndPlaceholderParity),
      fail: () => engine
          .evaluateInput(
            const RuleInput(
              dedicationHeading: 'Altered heading',
              dedicationParagraphOne: AppCopy.dedicationParagraphOne,
              dedicationParagraphTwo: AppCopy.dedicationParagraphTwo,
            ),
          )
          .any((f) => f.ruleId == RuleId.dedicationAndPlaceholderParity),
    ),
  };

  test('RuleId defines exactly 82 variants with 100% pass+fail coverage', () {
    expect(RuleId.values.length, equals(82));
    for (final id in RuleId.values) {
      final entry = cases[id];
      expect(entry, isNotNull, reason: 'Missing pass/fail case for ${id.name}');
      expect(entry!.pass(), isTrue, reason: 'PASS case failed for ${id.name}');
      expect(
        entry.fail(),
        isTrue,
        reason: 'FAIL case did not trigger ${id.name}',
      );
    }
  });

  test('evaluateSourcePrefilter checks URL safety, freshness, and trial status without prose rules', () {
    final clean = engine.evaluateSourcePrefilter(
      sourceUrl: 'https://pubmed.ncbi.nlm.nih.gov/123456/',
      publishedOn: DateTime.utc(2026, 12, 27),
      now: DateTime.utc(2026, 12, 28),
      maxAgeDays: 30,
    );
    expect(clean, isEmpty);

    final badHost = engine.evaluateSourcePrefilter(
      sourceUrl: 'https://www.prnewswire.com/news/1',
      publishedOn: DateTime.utc(2026, 12, 27),
      now: DateTime.utc(2026, 12, 28),
      maxAgeDays: 30,
    );
    expect(badHost, isNotEmpty);

    final stale = engine.evaluateSourcePrefilter(
      sourceUrl: 'https://pubmed.ncbi.nlm.nih.gov/111/',
      publishedOn: DateTime.utc(2026, 1, 1),
      now: DateTime.utc(2026, 12, 28),
      maxAgeDays: 30,
    );
    expect(stale, isNotEmpty);

    final withdrawn = engine.evaluateSourcePrefilter(
      sourceUrl: 'https://clinicaltrials.gov/study/NCT00000001',
      publishedOn: DateTime.utc(2026, 12, 27),
      now: DateTime.utc(2026, 12, 28),
      maxAgeDays: 30,
      trialStatus: 'WITHDRAWN',
    );
    expect(withdrawn, isNotEmpty);
  });

  test('numberNotInSource enforces numeric+unit boundaries and Stage 6A/6B fail closed', () {
    final badStory = ResearchStory(
      id: 's-num',
      badge: 'Phase 3 trial',
      headline: 'Trial reported 5 months before growth.',
      whyItMatters: validStory.whyItMatters,
      evidenceStage: validStory.evidenceStage,
      takeaways: validStory.takeaways,
      howItWorks: validStory.howItWorks,
      whatsMissing: validStory.whatsMissing,
      sourceUrl: validStory.sourceUrl,
      sourceCredit: validStory.sourceCredit,
      glossary: validStory.glossary,
    );
    final findings = engine.evaluateStory(
      badStory,
      sourceText: 'Median progression-free survival was 11.5 months.',
    );
    expect(findings.any((f) => f.ruleId == RuleId.numberNotInSource), isTrue);

    final failClosed = engine.evaluateInput(
      const RuleInput(
        requireAuditor6AGrounding: true,
        auditor6APass: false,
        sourceQuotes: [],
        requireAuditor6BScores: true,
        auditor6BPass: true,
        compositeScore: null,
      ),
    );
    expect(
      failClosed.any((f) => f.ruleId == RuleId.auditorConsensusFailed),
      isTrue,
    );
    expect(
      failClosed.any((f) => f.ruleId == RuleId.autonomousScoreGate),
      isTrue,
    );
  });

  test('numberNotInSource normalizes middle-dot, hyphenated units, Roman phases, and sentence ends', () {
    ResearchStory storyWith(String headline, String howItWorks) =>
        ResearchStory(
          id: 's-norm',
          badge: 'Phase 3 trial',
          headline: headline,
          whyItMatters: validStory.whyItMatters,
          evidenceStage: validStory.evidenceStage,
          takeaways: const [
            StoryTakeaway(
              label: 'Main result',
              text: 'Median follow-up was 23.5 months.',
            ),
            StoryTakeaway(
              label: 'Side effects',
              text: 'Side effects were tracked across arms.',
            ),
          ],
          howItWorks: howItWorks,
          whatsMissing: validStory.whatsMissing,
          sourceUrl: validStory.sourceUrl,
          sourceCredit: validStory.sourceCredit,
          glossary: validStory.glossary,
        );

    final passNormalized = engine.evaluateStory(
      storyWith(
        'Phase 3 trial tracked 1 year survival at 23.5 months.',
        'The study enrolled 950.',
      ),
      sourceText: 'Phase III randomized study enrolled 950 adults with 1-year survival and median 23\u00B75 months.',
    );
    expect(
      passNormalized.any((f) => f.ruleId == RuleId.numberNotInSource),
      isFalse,
    );

    final failSentenceEnd = engine.evaluateStory(
      storyWith(
        'Phase 3 trial tracked 1 year survival at 23.5 months.',
        'The study enrolled 951.',
      ),
      sourceText: 'Phase III randomized study enrolled 950 adults with 1-year survival and median 23\u00B75 months.',
    );
    expect(
      failSentenceEnd.any((f) => f.ruleId == RuleId.numberNotInSource),
      isTrue,
    );
  });

  test(
    'HapticPattern holdMs supports 4-4-8 with pauseMs 0 and enforces bounds',
    () {
      const pattern = HapticPattern(
        cycles: 10,
        inhaleMs: 4000,
        topUpInhaleMs: 0,
        holdMs: 4000,
        exhaleMs: 8000,
        pauseMs: 0,
        intensityMilli: 500,
      );
      expect(pattern.totalDurationSeconds, equals(160));
      expect(pattern.toJson()['hold_ms'], equals(4000));
      expect(
        HapticPattern.fromJson(const {
          'cycles': 10,
          'inhale_ms': 4000,
          'top_up_inhale_ms': 0,
          'exhale_ms': 8000,
          'pause_ms': 2000,
          'intensity_milli': 500,
        }).holdMs,
        equals(0),
      );
      expect(
        engine
            .evaluateInput(
              const RuleInput(
                hapticPattern: pattern,
                targetDurationSeconds: 160,
              ),
            )
            .any((f) => f.ruleId == RuleId.hapticPatternOutOfBounds),
        isFalse,
      );

      for (final invalid in const [
        HapticPattern(
          cycles: 10,
          inhaleMs: 4000,
          topUpInhaleMs: 0,
          holdMs: 200,
          exhaleMs: 8000,
          pauseMs: 0,
          intensityMilli: 500,
        ),
        HapticPattern(
          cycles: 10,
          inhaleMs: 4000,
          topUpInhaleMs: 0,
          holdMs: 13000,
          exhaleMs: 8000,
          pauseMs: 0,
          intensityMilli: 500,
        ),
        HapticPattern(
          cycles: 10,
          inhaleMs: 4000,
          topUpInhaleMs: 0,
          holdMs: -1,
          exhaleMs: 8000,
          pauseMs: 2000,
          intensityMilli: 500,
        ),
        HapticPattern(
          cycles: 10,
          inhaleMs: 4000,
          topUpInhaleMs: 0,
          holdMs: 0,
          exhaleMs: 8000,
          pauseMs: 0,
          intensityMilli: 500,
        ),
        HapticPattern(
          cycles: 10,
          inhaleMs: 4000,
          topUpInhaleMs: 0,
          holdMs: 4000,
          exhaleMs: 8000,
          pauseMs: 200,
          intensityMilli: 500,
        ),
      ]) {
        expect(
          engine
              .evaluateInput(
                RuleInput(
                  hapticPattern: invalid,
                  targetDurationSeconds: invalid.totalDurationSeconds,
                ),
              )
              .any((f) => f.ruleId == RuleId.hapticPatternOutOfBounds),
          isTrue,
          reason: 'Expected hapticPatternOutOfBounds for ${invalid.toJson()}',
        );
      }
    },
  );
}
