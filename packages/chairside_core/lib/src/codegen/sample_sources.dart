import '../enums/wire_enums.dart';
import '../model/story.dart';
import '../rules/source_record.dart';
import 'sample_edition.dart';

/// What each sample story's public source says, by story id.
///
/// These are notes in our own words, read on 2026-12-23. They stand in for the
/// source text when the sample stories go through the editorial rules, because
/// journal abstracts never belong in this repository.
final sampleSources = <String, SourceRecord>{
  exerciseColonStory.id: _record(
    exerciseColonStory,
    sourceId: 'pubmed_major_journals',
    publicationTypes: const ['Randomized Controlled Trial'],
    text:
        'Phase 3, randomized trial at 55 centers. 889 patients who had colon '
        'cancer removed by surgery and had completed adjuvant chemotherapy '
        'were assigned to a structured exercise program over 3 years (445 '
        'patients) or to health-education materials alone (444 patients), '
        'which is information about health. The primary end point was '
        'disease-free survival. Median follow-up was 7.9 years. Disease-free '
        'survival at 5 years was 80.3% in the exercise group and 73.9% in the '
        'health-education group (hazard ratio for recurrence, new cancer, or '
        'death, 0.72; 95% CI, 0.55 to 0.94; P=0.02). Overall survival at 8 '
        'years was 90.3% and 83.2% (hazard ratio for death, 0.63; 95% CI, '
        '0.43 to 0.94), described with caution. Musculoskeletal adverse '
        'events, meaning muscle and joint problems, occurred in 18.5% of the '
        'exercise group and 11.5% of the health-education group. Funded by '
        'the Canadian Cancer Society and others.',
  ),
  lungApprovalStory.id: _record(
    lungApprovalStory,
    sourceId: 'fda_oncology_approvals',
    authority: SourceAuthority.usFda,
    licenseTier: LicenseTier.publicDomain,
    regulator: Jurisdiction.us,
    text:
        'On November 17, 2026, the FDA granted accelerated approval to '
        'neladalkib (Nelkarmi), a kinase inhibitor taken by mouth, for adults '
        'with ALK-positive non-small cell lung cancer that is locally '
        'advanced or metastatic, meaning it has spread, and that was already '
        'treated with alectinib, or with two or more ALK drugs plus platinum '
        'chemotherapy. The evidence came from ALKOVE-1, a single-arm, '
        'open-label trial with several groups and no comparison group. The '
        'main measures were overall response rate, meaning tumors shrank, and '
        'duration of response, judged by blinded independent reviewers. Among '
        '67 people who had taken alectinib, the overall response rate was 49% '
        '(95% CI, 37 to 62), and 52% of people with a response had one that '
        'lasted at least 12 months. Among 155 people who had two or more ALK '
        'drugs plus platinum chemotherapy, the overall response rate was 32% '
        '(95% CI, 24 to 40). The label warns of liver damage, kidney damage, '
        'eye damage, raised creatine phosphokinase, and harm to an unborn '
        'baby. The most common side effects were liver problems, muscle and '
        'bone pain, constipation, changes in taste, nerve damage, swelling, '
        'and tiredness. The notice does not report how long people lived.',
  ),
  scalpCoolingStory.id: _record(
    scalpCoolingStory,
    sourceId: 'pubmed_supportive_care',
    publicationTypes: const ['Randomized Controlled Trial'],
    text:
        'Randomized trial at 7 sites in the United States. 182 women with '
        'breast cancer who needed chemotherapy were assigned to scalp cooling '
        '(119 women) or to a control group without cooling (63 women). A '
        'clinician unaware of the assignment judged hair preservation, '
        'meaning less than half of the hair was lost, after 4 cycles of '
        'chemotherapy. In the interim analysis of 142 women who could be '
        'evaluated, hair was preserved in 48 of 95 women with cooling (50.5%) '
        'and in 0 of 47 women in the control group (0%). The trial stopped '
        'after this early check. Quality-of-life scores did not differ '
        'between the groups after 4 cycles. There were 54 adverse events '
        'related to the device, all grade 1 or 2, and none were serious. Only '
        'device-related events were collected. Further research is needed on '
        'longer-term effects and side effects.',
  ),
  dpdTestingStory.id: _record(
    dpdTestingStory,
    sourceId: 'mhra_cancer',
    authority: SourceAuthority.nciSociety,
    licenseTier: LicenseTier.openAccess,
    regulator: Jurisdiction.uk,
    text:
        'Advice from the UK medicines regulator, the MHRA. Patients who lack '
        'the enzyme DPD (dihydropyrimidine dehydrogenase), fully or in part, '
        'are at higher risk of severe and fatal side effects during treatment '
        'with fluorouracil given by vein, capecitabine, or tegafur. DPD '
        'breaks these chemotherapy drugs down. The shortage is most often '
        'caused by inherited variants of the DPYD gene. Test all patients '
        'before treatment starts, by looking for the gene changes or by '
        'measuring uracil in the blood. Do not treat people with a complete '
        'shortage with these drugs, and consider a reduced starting dose for '
        'a partial shortage. Severe toxicity may still occur after a negative '
        'test result. Testing is not required for fluorouracil creams. A '
        'partial shortage is estimated to affect 3% to 9% of white people, '
        'and a complete shortage 0.01% to 0.5%. Most data come from white '
        'people, and rates may differ in other ethnic groups. There are '
        'uncertainties about the best testing methods. Up to 17 June 2020 the '
        'UK received 30 reports of deaths with a known or suspected DPD '
        'shortage.',
  ),
  mouthCoolingStory.id: _record(
    mouthCoolingStory,
    sourceId: 'pubmed_cochrane',
    publicationTypes: const ['Systematic Review', 'Meta-Analysis'],
    text:
        'Systematic review of oral cryotherapy, which means cooling the '
        'mouth, to prevent oral mucositis, which means mouth sores. It '
        'included 14 randomized controlled trials with 1280 participants. All '
        'studies were at high risk of bias. The control groups had standard '
        'care or no treatment. In adults receiving fluorouracil chemotherapy '
        'for solid cancers, cooling probably reduces mouth sores of any '
        'severity (risk ratio 0.61; 95% CI, 0.52 to 0.72; 5 studies, 444 '
        'people): 728 per 1000 people would develop them without cooling, and '
        'cooling would reduce this to 444 per 1000 (95% CI, 379 to 524). '
        'Mouth sores can cause severe pain and difficulty eating and '
        'drinking. For adults receiving high-dose melphalan before a stem '
        'cell transplant, the size of the reduction is less certain. Minor '
        'adverse effects such as headaches, chills, numbness, and tooth pain '
        'were rare. There was limited or no evidence on other chemotherapy, '
        'radiotherapy, or targeted therapy, and none in children. The search '
        'ran to 17 June 2015.',
  ),
  exerciseGuidelineStory.id: _record(
    exerciseGuidelineStory,
    sourceId: 'pubmed_major_journals',
    publicationTypes: const ['Practice Guideline'],
    text:
        'Guideline from the American Society of Clinical Oncology (ASCO) on '
        'exercise, diet, and weight during active cancer treatment in adults. '
        'An expert panel searched for studies from January 2000 to May 2021. '
        'The evidence was 52 systematic reviews and an additional 23 '
        'randomized controlled trials. The most common cancers studied were '
        'breast, prostate, lung, and colorectal. Exercise improved heart and '
        'lung fitness, strength, and fatigue. In patients with lung cancer, '
        'exercise before surgery led to shorter hospital stays and fewer '
        'complications. Oncology providers should recommend regular aerobic '
        'and resistance (strength) exercise during active treatment with '
        'curative intent, which means treatment that aims to get rid of the '
        'cancer, and may recommend exercise before lung cancer surgery. '
        'Neutropenic diets, which avoid foods thought to carry germs, did not '
        'lower the risk of infection and are not recommended. Evidence on '
        'other diets and on weight loss was very limited. Exercise in people '
        'with advanced cancer needs special consideration, and more research '
        'is needed, above all on diet and weight loss.',
  ),
};

SourceRecord _record(
  Story story, {
  required String sourceId,
  required String text,
  SourceAuthority authority = SourceAuthority.peerReviewedJournal,
  LicenseTier licenseTier = LicenseTier.abstractOnly,
  List<String> publicationTypes = const [],
  Jurisdiction? regulator,
}) => SourceRecord(
  sourceId: sourceId,
  authority: authority,
  title: story.primarySource.title,
  text: text,
  url: story.primarySource.url,
  publishedOn: story.primarySource.publishedOn,
  identifiers: story.primarySource.identifiers,
  publisher: story.primarySource.publisher,
  licenseTier: licenseTier,
  publicationTypes: publicationTypes,
  regulator: regulator,
);
