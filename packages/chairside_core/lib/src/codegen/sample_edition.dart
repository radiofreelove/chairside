import 'dart:convert';

import '../crypto/ed25519.dart';
import '../crypto/edition_keyring.dart';
import '../crypto/edition_verifier.dart';
import '../crypto/encoding.dart';
import '../enums/wire_enums.dart';
import '../model/calendar_date.dart';
import '../model/edition.dart';
import '../model/story.dart';
import '../rules/findings.dart';

/// When the sample edition was signed. Tests use a clock a little later.
final samplePublishedAt = DateTime.utc(2027, 1, 15, 8, 21, 4);

/// The clock that tests use with the sample edition.
final sampleNow = DateTime.utc(2027, 1, 15, 9);

/// The id of the key that signs sample editions.
const sampleKeyId = testEditionKeyId;

Ed25519Signer? _cachedSampleEditionSigner;
Map<String, Object?>? _cachedSignedSampleEdition;

/// Signs sample editions with the public test key.
///
/// The seed is printed here on purpose. Code generation refuses to list this
/// key as trusted, so an edition signed with it works only in tests.
Future<Ed25519Signer> sampleEditionSigner() async =>
    _cachedSampleEditionSigner ??= await Ed25519Signer.fromSeed(
      utf8.encode('CHAIRSIDE PUBLIC TEST KEY 200001'),
    );

/// The test key by its id, as the shared vectors carry it.
Future<Map<String, String>> sampleTrustedKeys() async => {
  sampleKeyId: encodeStandardBase64((await sampleEditionSigner()).publicKey),
};

/// The JSON value [edition] as a signed file, sealed with the test key.
Future<Map<String, Object?>> signedSample(Object? edition) async =>
    (await signEditionPayload(
      payload: utf8.encode(jsonEncode(edition)),
      keyId: sampleKeyId,
      signer: await sampleEditionSigner(),
    )).toJson();

/// [sampleEdition] as a signed file, sealed once with the test key.
Future<Map<String, Object?>> signedSampleEdition() async => {
  ..._cachedSignedSampleEdition ??= await signedSample(sampleEdition.toJson()),
};

/// Six sample stories in reading order.
final sampleEdition = Edition(
  editionDate: CalendarDate.parse('2027-01-15'),
  publishedAt: samplePublishedAt,
  stories: List.unmodifiable([
    exerciseColonStory,
    lungApprovalStory,
    scalpCoolingStory,
    dpdTestingStory,
    mouthCoolingStory,
    exerciseGuidelineStory,
  ]),
  retractedIds: const [],
);

/// The CHALLENGE trial of exercise after colon cancer treatment.
final exerciseColonStory = _story(
  id: '5b0e6c52-7a1f-4d0e-9c1b-2f6a8d3e4b01',
  cancerTag: CancerTag.colorectalGi,
  evidenceStage: EvidenceStage.phase3Trial,
  badge: 'Phase 3 trial · Colon',
  headline:
      'A three-year exercise program helped more people stay cancer-free '
      'after colon cancer treatment.',
  whyItMatters:
      'Everyone in this trial had finished surgery and chemotherapy for colon '
      'cancer. After 5 years, 80.3% of people in an exercise program were '
      'alive and cancer-free, compared with 73.9% of people who got only '
      'health information.',
  keyTakeaways: const [
    Takeaway(
      label: 'By the numbers',
      text:
          'The trial followed 889 people at 55 centers for a median of 7.9 '
          'years.',
    ),
    Takeaway(
      label: 'Side effects',
      text:
          'Muscle and joint problems were more common with exercise: 18.5% of '
          'people, compared with 11.5%.',
    ),
    Takeaway(
      label: 'Who took part',
      text:
          'Everyone had colon cancer removed by surgery and had finished '
          'chemotherapy.',
    ),
  ],
  howItWorks:
      'Researchers split 889 people at random into two groups. One group '
      'joined a structured exercise program for 3 years, and the other got '
      'health-education materials alone. The main question was how long '
      'people stayed free of cancer.',
  whatsMissing:
      'It is not yet certain whether exercise helps people live longer, '
      'because that was not the main question. The study summary does not say '
      'how much exercise people did each week. The Canadian Cancer Society '
      'and others paid for the study.',
  glossary: const [
    GlossaryItem(
      term: 'Disease-free survival',
      definition:
          'How long people live without the cancer coming back or a new '
          'cancer.',
    ),
    GlossaryItem(
      term: 'Median',
      definition: 'The middle value: half are higher and half are lower.',
    ),
  ],
  title: 'Structured Exercise after Adjuvant Chemotherapy for Colon Cancer.',
  publisher: 'The New England Journal of Medicine',
  url: 'https://doi.org/10.1056/NEJMoa2502760',
  publishedOn: '2025-06-01',
  identifiers: const SourceIdentifiers(
    doi: '10.1056/NEJMoa2502760',
    nct: 'NCT00819208',
    pmid: '40450658',
  ),
  compositeScore: 91,
  verifiedClaims: 12,
);

/// An FDA accelerated approval in ALK-positive lung cancer.
final lungApprovalStory = _story(
  id: '8d2f41c7-0b3a-4e6d-8a57-91c4e2b7f602',
  cancerTag: CancerTag.lung,
  evidenceStage: EvidenceStage.regulatoryDecision,
  jurisdiction: Jurisdiction.us,
  approvalPathway: ApprovalPathway.accelerated,
  badge: 'FDA accelerated approval · Lung',
  headline:
      'The FDA granted accelerated approval to neladalkib for some adults '
      'with ALK-positive lung cancer.',
  whyItMatters:
      'Neladalkib is for adults whose ALK-positive lung cancer has spread and '
      'was already treated with similar drugs. Tumors shrank in 49% of 67 '
      'people who had taken one of them, alectinib. The trial did not have a '
      'comparison group.',
  keyTakeaways: const [
    Takeaway(
      label: 'By the numbers',
      text:
          'Tumors shrank in 32% of 155 people who had taken two or more '
          'similar drugs and platinum chemotherapy.',
    ),
    Takeaway(
      label: 'The catch',
      text: 'The FDA notice does not say how long people lived.',
    ),
    Takeaway(
      label: 'Side effects',
      text:
          'The label warns of liver, kidney, and eye damage, and of harm to '
          'an unborn baby.',
    ),
  ],
  howItWorks:
      'Neladalkib is taken by mouth. It blocks ALK, a protein that helps some '
      'lung cancers grow. Everyone in the trial took the drug, and reviewers '
      'who did not run the trial judged whether tumors shrank. Among people '
      'whose tumors shrank after alectinib, 52% had a response that lasted at '
      'least 12 months.',
  whatsMissing:
      'An accelerated approval rests on early signs of benefit, so more proof '
      'is still needed. Nobody took a different treatment, so the trial '
      'cannot show whether this drug works better than others. The most '
      'common side effects included liver problems, muscle and bone pain, '
      'constipation, changes in taste, and tiredness.',
  glossary: const [
    GlossaryItem(
      term: 'Accelerated approval',
      definition:
          'An FDA approval based on an early sign of benefit. More studies '
          'must confirm it.',
    ),
    GlossaryItem(
      term: 'ALK-positive',
      definition:
          'A cancer with a change in a gene called ALK that helps it grow.',
    ),
  ],
  title:
      'FDA grants accelerated approval to neladalkib for previously treated '
      'locally advanced or metastatic ALK-positive non-small cell lung cancer',
  publisher: 'US Food and Drug Administration',
  url:
      'https://www.fda.gov/drugs/cancer-approvals/'
      'fda-grants-accelerated-approval-neladalkib-previously-treated-locally-'
      'advanced-or-metastatic-alk',
  publishedOn: '2026-11-17',
  identifiers: const SourceIdentifiers(nct: 'NCT05384626'),
  compositeScore: 86,
  verifiedClaims: 13,
);

/// The SCALP trial of scalp cooling during chemotherapy.
final scalpCoolingStory = _story(
  id: 'c41a9e03-5d68-4b92-b1f7-0a7e5d2c8f03',
  cancerTag: CancerTag.breast,
  evidenceStage: EvidenceStage.phase3Trial,
  isSupportiveCare: true,
  badge: 'Randomized trial · Hair loss',
  headline:
      'Scalp cooling helped about half of women keep most of their hair '
      'during chemotherapy.',
  whyItMatters:
      'Chemotherapy can cause hair loss. In this trial, 48 of 95 women who '
      'used scalp cooling kept most of their hair after 4 cycles, compared '
      'with 0 of 47 women who did not use it.',
  keyTakeaways: const [
    Takeaway(
      label: 'By the numbers',
      text:
          'Hair loss stayed below half for 50.5% of women with cooling and 0% '
          'without it.',
    ),
    Takeaway(
      label: 'The catch',
      text:
          'Quality-of-life scores did not differ between the two groups after '
          '4 cycles.',
    ),
    Takeaway(
      label: 'Side effects',
      text:
          'Women reported 54 side effects from the device, and none were '
          'serious.',
    ),
  ],
  howItWorks:
      'Researchers at 7 sites in the United States split 182 women with breast '
      'cancer at random. In one group, 119 women used a scalp cooling device, '
      'and 63 women in the other group did not. A clinician who did not know '
      'who used the device judged hair loss after 4 cycles of chemotherapy.',
  whatsMissing:
      'The results come from an early check of 142 women, and the trial '
      'stopped after that. Only side effects from the device were counted. '
      'More research is needed on lasting benefits and side effects.',
  glossary: const [
    GlossaryItem(
      term: 'Cycle',
      definition: 'One round of treatment, followed by time to recover.',
    ),
  ],
  title:
      'Effect of a Scalp Cooling Device on Alopecia in Women Undergoing '
      'Chemotherapy for Breast Cancer: The SCALP Randomized Clinical Trial.',
  publisher: 'JAMA',
  url: 'https://doi.org/10.1001/jama.2016.20939',
  publishedOn: '2017-02-14',
  identifiers: const SourceIdentifiers(
    doi: '10.1001/jama.2016.20939',
    nct: 'NCT01986140',
    pmid: '28196254',
  ),
  compositeScore: 88,
  verifiedClaims: 14,
);

/// A UK safety notice about testing before some chemotherapy.
final dpdTestingStory = _story(
  id: '1e7c5a94-3f20-4c8b-a6d9-7b41f0c3e204',
  cancerTag: CancerTag.otherMultiCancer,
  evidenceStage: EvidenceStage.safetyNotice,
  jurisdiction: Jurisdiction.uk,
  badge: 'MHRA safety notice · Chemotherapy',
  headline:
      'The UK medicines regulator advises testing for an enzyme shortage '
      'before some chemotherapy drugs are given.',
  whyItMatters:
      'Some people do not have enough of an enzyme called DPD, which breaks '
      'down fluorouracil, capecitabine, and tegafur. For them, these drugs '
      'can cause severe or fatal side effects. The UK regulator tells doctors '
      'to test every patient before treatment starts.',
  keyTakeaways: const [
    Takeaway(
      label: 'By the numbers',
      text:
          'An estimated 3% to 9% of white people have a partial shortage, and '
          'rates may differ in other groups.',
    ),
    Takeaway(
      label: 'The catch',
      text: 'Severe side effects can still happen after a normal test result.',
    ),
    Takeaway(
      label: 'What it covers',
      text:
          'The advice covers fluorouracil given by vein, capecitabine, and '
          'tegafur, but not fluorouracil creams.',
    ),
  ],
  howItWorks:
      'DPD helps clear these drugs from the body. Most shortages come from '
      'inherited changes in a gene called DPYD. Doctors can look for those '
      'changes or measure uracil in the blood. The notice says people with no '
      'DPD must not get these drugs, and doctors may consider a smaller first '
      'dose for people with a partial shortage.',
  whatsMissing:
      'This is UK advice, and care in the United States may differ. The '
      'notice says the best way to test is still uncertain. The UK had 30 '
      'reports of deaths linked to a known or suspected shortage by 17 June '
      '2020. Most of the data come from white people.',
  glossary: const [
    GlossaryItem(
      term: 'DPD',
      definition:
          'Short for dihydropyrimidine dehydrogenase, an enzyme that breaks '
          'down some chemotherapy drugs.',
    ),
    GlossaryItem(
      term: 'Enzyme',
      definition: 'A protein that helps the body carry out a chemical step.',
    ),
  ],
  title:
      '5-fluorouracil (intravenous), capecitabine, tegafur: DPD testing '
      'recommended before initiation to identify patients at increased risk '
      'of severe and fatal toxicity',
  publisher: 'Medicines and Healthcare products Regulatory Agency',
  url:
      'https://www.gov.uk/drug-safety-update/5-fluorouracil-intravenous-'
      'capecitabine-tegafur-dpd-testing-recommended-before-initiation-to-'
      'identify-patients-at-increased-risk-of-severe-and-fatal-toxicity',
  publishedOn: '2020-10-22',
  credit:
      'Source: Medicines and Healthcare products Regulatory Agency. Contains '
      'public sector information licensed under the Open Government Licence '
      'v3.0.',
  compositeScore: 84,
  verifiedClaims: 11,
);

/// A Cochrane review of mouth cooling during chemotherapy.
final mouthCoolingStory = _story(
  id: '94b3d6f1-82ce-4a17-9e40-c5d8a1b7e605',
  cancerTag: CancerTag.supportiveCare,
  evidenceStage: EvidenceStage.systematicReview,
  isSupportiveCare: true,
  badge: 'Systematic review · Mouth sores',
  headline:
      'Cooling the mouth during chemotherapy probably prevents mouth sores, a '
      'review of 14 trials found.',
  whyItMatters:
      'Mouth sores can make it painful to eat and drink. In adults getting '
      'fluorouracil, about 444 of 1,000 people would get mouth sores with '
      'cooling, compared with 728 of 1,000 people without it.',
  keyTakeaways: const [
    Takeaway(
      label: 'By the numbers',
      text: 'The review combined 14 trials with 1,280 people.',
    ),
    Takeaway(
      label: 'The catch',
      text: 'All of the trials had a high risk of bias.',
    ),
    Takeaway(
      label: 'Side effects',
      text:
          'Minor problems such as headaches, chills, numbness, and tooth pain '
          'were rare.',
    ),
  ],
  howItWorks:
      'The trials put people into groups at random. Some people cooled their '
      'mouths, and others had standard care or no treatment. The main result '
      'comes from 5 trials with 444 adults who had fluorouracil for solid '
      'cancers.',
  whatsMissing:
      'There was little or no evidence on other chemotherapy, radiation, or '
      'targeted drugs, and none in children. For adults getting high-dose '
      'melphalan before a stem cell transplant, the size of the benefit is '
      'less certain. The search for trials ended in June 2015.',
  glossary: const [
    GlossaryItem(
      term: 'Systematic review',
      definition:
          'A study that finds every trial on a question and weighs them '
          'together.',
    ),
    GlossaryItem(
      term: 'Risk of bias',
      definition:
          'How likely it is that the way a study was run pushed its result one '
          'way.',
    ),
  ],
  title:
      'Interventions for preventing oral mucositis in patients with cancer '
      'receiving treatment: oral cryotherapy.',
  publisher: 'The Cochrane Database of Systematic Reviews',
  url: 'https://doi.org/10.1002/14651858.CD011552.pub2',
  publishedOn: '2015-12-23',
  identifiers: const SourceIdentifiers(
    doi: '10.1002/14651858.CD011552.pub2',
    pmid: '26695736',
  ),
  compositeScore: 87,
  verifiedClaims: 10,
);

/// The ASCO guideline on exercise during cancer treatment.
final exerciseGuidelineStory = _story(
  id: 'e06f2b8d-4c71-4395-8d2a-6f9b3e1c5a06',
  cancerTag: CancerTag.otherMultiCancer,
  evidenceStage: EvidenceStage.clinicalGuideline,
  isSupportiveCare: true,
  badge: 'Clinical guideline · Exercise',
  headline:
      "A US cancer doctors' group advises regular exercise during active "
      'cancer treatment.',
  whyItMatters:
      'In many studies, people who exercised during cancer treatment were '
      'fitter, stronger, and less tired. The group says care teams should '
      'recommend regular aerobic and strength exercise. The advice is for '
      'people whose treatment aims to get rid of the cancer.',
  keyTakeaways: const [
    Takeaway(
      label: 'By the numbers',
      text:
          'The panel weighed 52 systematic reviews and 23 more randomized '
          'trials.',
    ),
    Takeaway(
      label: 'The catch',
      text: 'Evidence on other diets and on weight loss was very limited.',
    ),
    Takeaway(
      label: 'On diets',
      text:
          'The group does not recommend neutropenic diets to prevent '
          'infection.',
    ),
  ],
  howItWorks:
      'The group is the American Society of Clinical Oncology, or ASCO. Its '
      'expert panel searched for studies from January 2000 to May 2021. The '
      'most common cancers studied were breast, prostate, lung, and '
      'colorectal. In people with lung cancer, exercise before surgery led to '
      'shorter hospital stays and fewer complications.',
  whatsMissing:
      'People with advanced cancer need special consideration, the panel '
      'says. It asks for more research, above all on diet and weight loss. '
      'The summary does not say how much exercise is enough.',
  glossary: const [
    GlossaryItem(
      term: 'Aerobic exercise',
      definition: 'Movement that raises the heart rate, such as walking fast.',
    ),
    GlossaryItem(
      term: 'Neutropenic diet',
      definition: 'A diet that avoids foods thought to carry germs.',
    ),
  ],
  title:
      'Exercise, Diet, and Weight Management During Cancer Treatment: ASCO '
      'Guideline.',
  publisher: 'Journal of Clinical Oncology',
  url: 'https://doi.org/10.1200/JCO.22.00687',
  publishedOn: '2022-05-16',
  identifiers: const SourceIdentifiers(
    doi: '10.1200/JCO.22.00687',
    pmid: '35576506',
  ),
  compositeScore: 90,
  verifiedClaims: 9,
);

Story _story({
  required String id,
  required CancerTag cancerTag,
  required EvidenceStage evidenceStage,
  required String badge,
  required String headline,
  required String whyItMatters,
  required List<Takeaway> keyTakeaways,
  required String howItWorks,
  required String whatsMissing,
  required List<GlossaryItem> glossary,
  required String title,
  required String publisher,
  required String url,
  required String publishedOn,
  required int compositeScore,
  required int verifiedClaims,
  Jurisdiction jurisdiction = Jurisdiction.international,
  ApprovalPathway approvalPathway = ApprovalPathway.none,
  bool isSupportiveCare = false,
  SourceIdentifiers identifiers = const SourceIdentifiers(),
  String? credit,
}) => Story(
  id: id,
  cancerTag: cancerTag,
  evidenceStage: evidenceStage,
  jurisdiction: jurisdiction,
  approvalPathway: approvalPathway,
  isSupportiveCare: isSupportiveCare,
  badge: badge,
  headline: headline,
  whyItMatters: whyItMatters,
  keyTakeaways: keyTakeaways,
  howItWorks: howItWorks,
  whatsMissing: whatsMissing,
  glossary: glossary,
  primarySource: PrimarySource(
    title: title,
    publisher: publisher,
    url: url,
    publishedOn: CalendarDate.parse(publishedOn),
    credit: credit,
    identifiers: identifiers,
  ),
  audit: AuditStamp(
    rulesPassed: RuleId.values.length,
    compositeScore: compositeScore,
    verifiedClaims: verifiedClaims,
    drafterModel: 'gemini-helium',
    auditorModels: const [
      '@cf/meta/llama-4-scout-17b-16e-instruct',
      '@cf/mistralai/mistral-small-3.1-24b-instruct',
    ],
  ),
  correctionNote: null,
  updatedAt: samplePublishedAt,
);
