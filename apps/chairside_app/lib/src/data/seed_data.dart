import 'package:chairside_core/chairside_core.dart';

/// Built-in offline palette and seed content bundle for cold launch and tests.
final class ChairsideSeedBundle {
  /// Creates a seed bundle.
  const ChairsideSeedBundle({
    required this.palettes,
    required this.stories,
    required this.drops,
    required this.lifelines,
    required this.resets,
    required this.scripts,
    required this.stillUsPrompts,
  });

  /// Returns the verified offline Chairside seed bundle.
  factory ChairsideSeedBundle.builtIn() => const ChairsideSeedBundle(
    palettes: _palettes,
    stories: _stories,
    drops: _drops,
    lifelines: _lifelines,
    resets: _resets,
    scripts: _scripts,
    stillUsPrompts: _stillUs,
  );

  /// All four WCAG 2.2 AAA palettes matching `config/design_tokens.json`.
  final Map<String, ChairsidePalette> palettes;

  /// Initial sample research stories.
  final List<ResearchStory> stories;

  /// Initial sample practical drops.
  final List<PracticalDrop> drops;

  /// Seeded US lifeline entries across all 7 categories.
  final List<LifelineProgram> lifelines;

  /// Seeded grounded resets across clinic and evening situations.
  final List<GroundedReset> resets;

  /// Seeded boundary text scripts.
  final List<BoundaryScript> scripts;

  /// Seeded Still Us partner prompts.
  final List<StillUsPrompt> stillUsPrompts;

  static const Map<String, ChairsidePalette> _palettes = {
    'daylight': ChairsidePalette(
      id: 'daylight',
      label: 'Daylight',
      isDark: false,
      isHighContrast: false,
      canvas: '#F6F1E7',
      card: '#FBF8F1',
      inset: '#EFE8DA',
      dock: '#F3ECE0',
      sheet: '#FAF6EE',
      primaryText: '#1C1915',
      secondaryText: '#463F36',
      controlBorder: '#7A7062',
      accentPrimary: '#7C3F00',
      accentSecondary: '#1F573A',
      primaryCtaText: '#FBF8F1',
      statusOpen: '#1D5B3B',
      statusWaitlist: '#7A4300',
      statusPaused: '#822727',
      statusVerify: '#3E4A3D',
    ),
    'evening': ChairsidePalette(
      id: 'evening',
      label: 'Evening',
      isDark: true,
      isHighContrast: false,
      canvas: '#171614',
      card: '#201E1B',
      inset: '#282521',
      dock: '#1B1917',
      sheet: '#23201D',
      primaryText: '#F2ECE1',
      secondaryText: '#CFC6B6',
      controlBorder: '#948A7B',
      accentPrimary: '#F0B26A',
      accentSecondary: '#8CC9A3',
      primaryCtaText: '#171614',
      statusOpen: '#8AD0A5',
      statusWaitlist: '#F2B872',
      statusPaused: '#F49B96',
      statusVerify: '#C5CEBE',
    ),
    'daylight_high_contrast': ChairsidePalette(
      id: 'daylight_high_contrast',
      label: 'Daylight High Contrast',
      isDark: false,
      isHighContrast: true,
      canvas: '#FAF7F0',
      card: '#FDFBF6',
      inset: '#F3EDE1',
      dock: '#F7F2E8',
      sheet: '#FCF9F2',
      primaryText: '#12100E',
      secondaryText: '#2D2822',
      controlBorder: '#595045',
      accentPrimary: '#5E2E00',
      accentSecondary: '#124229',
      primaryCtaText: '#FDFBF6',
      statusOpen: '#12442A',
      statusWaitlist: '#5E3100',
      statusPaused: '#661717',
      statusVerify: '#283227',
    ),
    'evening_high_contrast': ChairsidePalette(
      id: 'evening_high_contrast',
      label: 'Evening High Contrast',
      isDark: true,
      isHighContrast: true,
      canvas: '#100F0D',
      card: '#171513',
      inset: '#1E1C18',
      dock: '#131210',
      sheet: '#1A1815',
      primaryText: '#FAF5EC',
      secondaryText: '#E3DACB',
      controlBorder: '#A59B8C',
      accentPrimary: '#F7C383',
      accentSecondary: '#A2DFB8',
      primaryCtaText: '#100F0D',
      statusOpen: '#A2E2BA',
      statusWaitlist: '#F8C88A',
      statusPaused: '#F9B1AD',
      statusVerify: '#DCE4D5',
    ),
  };

  static const List<ResearchStory> _stories = [
    ResearchStory(
      id: 'sample-phase3-lung',
      badge: 'Phase 3 trial',
      headline:
          'Combination regimen slowed scan growth compared with standard care.',
      whyItMatters: 'People got extra months before scans showed growth. Overall survival follow-up stays open.',
      evidenceStage: EvidenceStage.phase3Rct,
      takeaways: [
        StoryTakeaway(
          label: 'Main result',
          text: 'Median time before scan growth rose from 6.1 to 9.4 months.',
        ),
        StoryTakeaway(
          label: 'Side effects',
          text: 'Serious events happened more often in the add-on group.',
        ),
      ],
      howItWorks: 'The trial placed 420 adults into two groups by chance.',
      whatsMissing: 'Long-term overall survival data is not mature yet.',
      sourceUrl: 'https://www.cancer.gov/news-events/cancer-currents-blog',
      sourceCredit: 'Based on material from the National Cancer Institute.',
      glossary: [
        GlossaryEntry(
          term: 'Progression-free survival',
          definition: 'Time before cancer grows on scans or worsens.',
        ),
      ],
      topicTags: ['thoracic'],
    ),
    ResearchStory(
      id: 'sample-caregiver-act',
      badge: 'Supportive review',
      headline: 'Brief ACT skills lowered caregiver distress in pooled trials.',
      whyItMatters: 'Short values-based check-ins helped partners step back from scan-week dread without fake optimism.',
      evidenceStage: EvidenceStage.guidelineReview,
      takeaways: [
        StoryTakeaway(
          label: 'Who joined',
          text: 'Eight cancer caregiver trials tested brief remote sessions.',
        ),
        StoryTakeaway(
          label: 'Key limit',
          text: 'Follow-up windows were short across most studies.',
        ),
      ],
      howItWorks:
          'Reviewers pooled randomized trials measuring distress and anxiety.',
      whatsMissing:
          'Long-term durability past six months needs larger studies.',
      sourceUrl: 'https://doi.org/10.1038/s41598-025-07280-3',
      sourceCredit: 'Source: Peer-reviewed systematic review.',
      glossary: [
        GlossaryEntry(
          term: 'ACT',
          definition: 'Acceptance and Commitment Therapy skills for stepping back from spiraling thoughts.',
        ),
      ],
      topicTags: ['supportive'],
      supportiveCare: true,
      caregiverRelevant: true,
    ),
  ];

  static const List<PracticalDrop> _drops = [
    PracticalDrop(
      id: 'drop-fmla-intermittent',
      badge: 'Work and leave',
      headline: 'Intermittent FMLA can cover recurring infusion mornings.',
      body: 'Eligible workers at covered firms can take unpaid leave in short blocks for appointments.',
      skepticNote:
          'Employer size, tenure, and state paid-leave rules still apply.',
      sourceUrl: 'https://triagecancer.org/',
    ),
  ];

  static const List<LifelineProgram> _lifelines = [
    LifelineProgram(
      id: 'cleaning-for-a-reason',
      name: 'Cleaning for a Reason',
      category: 'house_and_meals',
      kidsOnly: false,
      tagline: 'Two free home cleanings during active cancer care.',
      whatItActuallyIs:
          'Pairs households with a local crew for two free visits.',
      whoReallyQualifies: 'Anyone in active treatment with no income cap.',
      theCatch: 'General cleaning only; local partner slots vary by ZIP code.',
      applyMinutes: 10,
      url: 'https://cleaningforareason.org/patients/learn-more-apply-now/',
      liveStatus: LifelineLiveStatus.open,
      statusNote: 'Partner slots vary by ZIP code.',
    ),
    LifelineProgram(
      id: 'dollar-for',
      name: 'Dollar For',
      category: 'money_and_bills',
      kidsOnly: false,
      tagline: 'Free help enforcing hospital charity-care rules.',
      whatItActuallyIs: 'Prepares IRS charity-care applications for eligible nonprofit hospital bills.',
      whoReallyQualifies:
          'Households inside a nonprofit hospital financial-aid tier.',
      theCatch:
          'Applies only to nonprofit hospitals within the lookback window.',
      applyMinutes: 15,
      url: 'https://dollarfor.org/',
      liveStatus: LifelineLiveStatus.open,
      statusNote: 'Verify hospital status online.',
    ),
    LifelineProgram(
      id: 'triage-cancer',
      name: 'Triage Cancer',
      category: 'work_and_legal',
      kidsOnly: false,
      tagline: 'Plain guides on FMLA, ADA, COBRA, and leave.',
      whatItActuallyIs:
          'Free legal guides and state charts for work and coverage.',
      whoReallyQualifies: 'US patients, survivors, and caregivers.',
      theCatch: 'Legal navigation only, not courtroom representation.',
      applyMinutes: 10,
      url: 'https://triagecancer.org/',
      liveStatus: LifelineLiveStatus.open,
      statusNote: 'Guides open year-round.',
    ),
    LifelineProgram(
      id: 'corporate-angel-network',
      name: 'Corporate Angel Network',
      category: 'travel_and_flights',
      kidsOnly: false,
      tagline: 'Empty seats on business jets to specialty cancer centers.',
      whatItActuallyIs: 'Matches patients and one companion to donated seats on corporate flights.',
      whoReallyQualifies: 'Ambulatory patients traveling to recognized cancer care with no income test.',
      theCatch: 'Schedules are not firm until 24 to 48 hours before departure; keep a backup.',
      applyMinutes: 10,
      url: 'https://www.corpangelnetwork.org/',
      liveStatus: LifelineLiveStatus.verifyOnSite,
      statusNote: 'Confirm aircraft availability.',
    ),
    LifelineProgram(
      id: 'first-descents',
      name: 'First Descents',
      category: 'resets_and_retreats',
      kidsOnly: false,
      tagline: 'Free outdoor adventure weeks for young adults.',
      whatItActuallyIs: 'Fully covered kayaking, climbing, or surfing programs with peer crews.',
      whoReallyQualifies:
          'Young adults diagnosed with cancer between ages 18 and 39.',
      theCatch: 'Seasonal lotteries fill quickly; waitlist timing varies.',
      applyMinutes: 15,
      url: 'https://firstdescents.org/',
      liveStatus: LifelineLiveStatus.waitlistSeasonal,
      statusNote: 'Check seasonal trip dates.',
    ),
    LifelineProgram(
      id: 'imerman-angels',
      name: 'Imerman Angels',
      category: 'peer_low_pressure',
      kidsOnly: false,
      tagline: 'Free one-on-one mentor matched to your exact situation.',
      whatItActuallyIs: 'Pairs patients or caregivers with a peer mentor who faced a similar diagnosis.',
      whoReallyQualifies: 'Any adult patient, survivor, or caregiver seeking private peer talk.',
      theCatch: 'Not medical advice or crisis care; matching rare diagnoses can take extra days.',
      applyMinutes: 8,
      url: 'https://imermanangels.org/',
      liveStatus: LifelineLiveStatus.open,
      statusNote: 'Open for mentor requests.',
    ),
    LifelineProgram(
      id: 'kesem',
      name: 'Kesem',
      category: 'kids_at_home',
      kidsOnly: true,
      tagline: 'Free summer camp for kids of parents with cancer.',
      whatItActuallyIs: 'Week-long free camps and year-round peer events.',
      whoReallyQualifies:
          'Kids and teens ages 6 to 18 with a parent in cancer care.',
      theCatch: 'Popular university chapters fill quickly during spring registration.',
      applyMinutes: 15,
      url: 'https://www.kesem.org/',
      liveStatus: LifelineLiveStatus.verifyOnSite,
      statusNote: 'Check chapter dates online.',
    ),
  ];

  static const List<GroundedReset> _resets = [
    GroundedReset(
      id: 'parked-car-before-clinic',
      situation: 'parked_car_before_clinic',
      title: 'Level P3, engine off',
      subtitle: '90 seconds before you walk into the building',
      durationSeconds: 95,
      evidenceMechanism: 'cyclic_sighing_rct',
      skepticNote: 'Tested mainly in healthy young adults, not cancer patients or caregivers.',
      citationUrl: 'https://doi.org/10.1016/j.xcrm.2022.100895',
      hapticPattern: HapticPattern(
        cycles: 9,
        inhaleMs: 2000,
        topUpInhaleMs: 1000,
        exhaleMs: 6000,
        pauseMs: 1000,
        intensityMilli: 550,
      ),
      transcript:
          'The engine is off. Leave the key on the seat for ninety seconds. '
          'Breathe in through your nose for two counts, add one small top-up '
          'sip of air, and exhale slowly for six counts. Pause for one beat.',
    ),
    GroundedReset(
      id: 'waiting-on-scan-results',
      situation: 'waiting_on_scan_results',
      title: 'MyChart is open, breath is shallow',
      subtitle: '2.5 minutes to step back from worst-case loops',
      durationSeconds: 144,
      evidenceMechanism: 'act_cognitive_defusion',
      skepticNote: 'Does not pretend the scan is fine; helps step back from rehearsing twelve imagined outcomes.',
      citationUrl: 'https://doi.org/10.1038/s41598-025-07280-3',
      hapticPattern: HapticPattern(
        cycles: 12,
        inhaleMs: 4000,
        topUpInhaleMs: 0,
        exhaleMs: 6000,
        pauseMs: 2000,
        intensityMilli: 480,
      ),
      transcript:
          'Lock the screen for two minutes or lay the phone face down beside you. '
          'Breathe in quietly through your nose for four counts. Let the air out '
          'slowly for six. Rest for two. Label the thought plainly: my mind is '
          'writing a worst-case draft again.',
    ),
    GroundedReset(
      id: 'infusion-bay-restless',
      situation: 'infusion_bay_restless',
      title: 'Two hours left on the pump',
      subtitle: 'Quiet eyes-open exhale pacing in the chair',
      durationSeconds: 150,
      evidenceMechanism: 'cyclic_sighing_rct',
      skepticNote: 'It will not shorten the infusion bag, but steady exhales lower jittery tension.',
      citationUrl: 'https://doi.org/10.1016/j.xcrm.2022.100895',
      hapticPattern: HapticPattern(
        cycles: 12,
        inhaleMs: 3000,
        topUpInhaleMs: 1000,
        exhaleMs: 6000,
        pauseMs: 2500,
        intensityMilli: 420,
      ),
      transcript:
          'Keep your eyes open and let the arm with the line stay supported. '
          'Take one normal breath in through your nose, add a short second sip '
          'at the top, and let the exhale fall out slowly without forcing it.',
    ),
    GroundedReset(
      id: 'before-sleep',
      situation: 'before_sleep',
      title: 'After everyone goes to sleep',
      subtitle: 'Three quiet minutes for late-night racing thoughts',
      durationSeconds: 180,
      evidenceMechanism: 'cbt_i_stimulus_control',
      skepticNote: 'Evidence comes mainly from insomnia trials; useful as a steady off-ramp, not a sedative.',
      citationUrl: 'https://doi.org/10.1001/jamanetworkopen.2024.1650',
      hapticPattern: HapticPattern(
        cycles: 15,
        inhaleMs: 4000,
        topUpInhaleMs: 0,
        exhaleMs: 6000,
        pauseMs: 2000,
        intensityMilli: 360,
      ),
      transcript:
          'Dim the screen and let the clock face away from the bed. In for four, '
          'out for six, rest for two. Tomorrow holds the clinic calendar. Tonight '
          'only asks for one dark, quiet room.',
    ),
  ];

  static const List<BoundaryScript> _scripts = [
    BoundaryScript(
      id: 'update-no-questions',
      category: 'updates_no_interrogation',
      title: 'Share an update without starting a 40-question thread',
      promptHint: "When everyone texts 'Any news?' after a scan or infusion.",
      body:
          'Quick update on [Partner]: we made it through today and [Partner] is resting. '
          'We will share more once we have energy on [Day]. No need to reply with questions.',
    ),
    BoundaryScript(
      id: 'scan-week-quiet',
      category: 'holding_boundaries_rest',
      title: 'Scan week quiet mode',
      promptHint:
          'When waiting on portal results and notifications spike stress.',
      body:
          'It is scan week here, so we are keeping phones quiet until [Day]. '
          'We will send one group update once we have actual news.',
    ),
    BoundaryScript(
      id: 'no-advice-please',
      category: 'shutting_down_unsolicited_cures',
      title: 'No advice please',
      promptHint: 'When relatives forward supplement or diet articles.',
      body:
          'Thank you for checking on us. Our oncology team is handling the protocol '
          'decisions, so we are skipping outside articles and supplements right now.',
    ),
  ];

  static const List<StillUsPrompt> _stillUs = [
    StillUsPrompt(
      id: 'fake-trip-48h',
      title: 'Fake 48-hour getaway',
      body:
          'If we vanished Friday morning with zero medical bags and unlimited coffee, '
          'pick one city we have never visited and talk only about dinner.',
      minutes: 5,
    ),
  ];
}
