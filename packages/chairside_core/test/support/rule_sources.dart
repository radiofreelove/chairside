/// Every source and story in this file is invented for tests.
///
/// None of it is copied from a journal, and the medicine names do not exist.
/// Real abstracts never belong in this repository.
library;

import 'package:chairside_core/chairside_core.dart';

/// An invented phase 3 trial with a mature overall survival benefit.
final lungTrial = SourceRecord(
  sourceId: 'pubmed_major_journals',
  authority: SourceAuthority.peerReviewedJournal,
  title:
      'Zelvorafine plus docetaxel for previously treated lung cancer: '
      'a randomized phase III trial',
  text:
      'Many people with advanced lung cancer need another treatment after '
      'their first one stops working. In this phase III, randomized, '
      'open-label trial at 72 centers, 604 adults received zelvorafine plus '
      'docetaxel or docetaxel alone. The primary end point was '
      'progression-free survival, and overall survival was a key secondary '
      'end point. Median follow-up was 21.4 months. Median progression-free '
      'survival was 9.6 months with zelvorafine plus docetaxel and 5.4 months '
      'with docetaxel alone (hazard ratio for progression or death, 0.62; '
      '95% CI, 0.51 to 0.76; P<0.001). Median overall survival was 19.2 '
      'months with the combination and 14.8 months with docetaxel alone '
      '(hazard ratio for death, 0.78; 95% CI, 0.64 to 0.95; P=0.01), a '
      'statistically significant improvement. An objective response was seen '
      'in 48% and 29% of patients. Adverse events of grade 3 or higher '
      'occurred in 52% and 41%, most often neutropenia and diarrhea. '
      'Treatment stopped because of side effects in 11% and 7%. The trial was '
      'funded by the maker of zelvorafine.',
  url: 'https://doi.org/10.5555/example.lung.604',
  publishedOn: CalendarDate.parse('2027-01-10'),
  identifiers: const SourceIdentifiers(
    doi: '10.5555/example.lung.604',
    nct: 'NCT05550604',
  ),
);

/// The same kind of trial, but the survival result is immature.
final immatureTrial = SourceRecord(
  sourceId: 'pubmed_major_journals',
  authority: SourceAuthority.peerReviewedJournal,
  title: 'Norvatinib for early kidney cancer: a randomized phase 3 trial',
  text:
      'In this phase 3 trial, 410 adults with kidney cancer took norvatinib '
      'or placebo for 12 months after surgery. Disease-free survival at 3 '
      'years was 78.1% with norvatinib and 69.4% with placebo (hazard ratio '
      'for recurrence or death, 0.71; 95% CI, 0.55 to 0.92; P=0.009). Overall '
      'survival data were immature (hazard ratio, 0.85; 95% CI, 0.60 to '
      '1.20). High blood pressure was reported in 34% and 12% of patients.',
  url: 'https://doi.org/10.5555/example.kidney.410',
  publishedOn: CalendarDate.parse('2027-01-09'),
  identifiers: const SourceIdentifiers(doi: '10.5555/example.kidney.410'),
);

/// A story about [lungTrial] that passes every deterministic rule.
StoryDraft lungStory({
  String? badge,
  String? headline,
  String? whyItMatters,
  List<Takeaway>? keyTakeaways,
  String? howItWorks,
  String? whatsMissing,
  List<GlossaryItem>? glossary,
  String? sourceUrl,
  String? correctionNote,
}) => StoryDraft(
  badge: badge ?? 'Phase 3 trial · Advanced lung cancer',
  headline:
      headline ??
      'Adding zelvorafine to docetaxel helped people with advanced lung '
          'cancer live longer.',
  whyItMatters:
      whyItMatters ??
      'Many people with lung cancer need a second treatment when the first '
          'one stops working. In this trial, half of the people who took both '
          'drugs lived at least 19.2 months, compared with 14.8 months for '
          'those who took docetaxel alone.',
  keyTakeaways:
      keyTakeaways ??
      const [
        Takeaway(
          label: 'By the numbers',
          text:
              'The cancer stayed in check for 9.6 months with both drugs and '
              '5.4 months with docetaxel alone.',
        ),
        Takeaway(
          label: 'The catch',
          text:
              'Serious side effects were more common with both drugs, at 52 '
              'percent versus 41 percent.',
        ),
      ],
  howItWorks:
      howItWorks ??
      'Zelvorafine blocks a signal that helps some tumors grow. The trial '
          'enrolled 604 adults at 72 centers. Everyone took docetaxel, and '
          'some also took zelvorafine.',
  whatsMissing:
      whatsMissing ??
      'People and doctors knew which treatment was given, which can affect '
          'some results. The maker of zelvorafine paid for the trial. It is '
          'not yet known who benefits most.',
  glossary:
      glossary ??
      const [
        GlossaryItem(
          term: 'Phase 3 trial',
          definition:
              'A large study that compares a new approach with care '
              'people already get.',
        ),
      ],
  sourceUrl: sourceUrl ?? 'https://doi.org/10.5555/example.lung.604',
  correctionNote: correctionNote,
);
