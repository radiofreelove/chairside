// Invented sources and drafts for tests. No real study is described.

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';

/// An invented abstract for a lung cancer radiation trial.
const lungSource =
    'Radiation added to drug treatment for lung cancer with limited spread. '
    'Methods: In this randomized phase 3 trial at 60 hospitals in 9 '
    'countries, we assigned 420 adults with non-small cell lung cancer that '
    'had spread to no more than five sites, half to standard systemic '
    'therapy plus stereotactic radiation to each site and half to systemic '
    'therapy alone. The primary end point was progression-free survival. '
    'Results: Median progression-free survival was 14.2 months with '
    'radiation versus 9.8 months with systemic therapy alone (hazard ratio '
    'for progression or death, 0.62; 95% CI, 0.48 to 0.80; P<0.001). '
    'Radiation plus systemic therapy was superior to systemic therapy alone '
    'for progression-free survival. Overall survival data are immature; '
    'final results are expected in 2028. Grade 3 or higher adverse events '
    'were similar in the two groups (21% and 19%).';

/// A draft of the lung story that passes every grounding rule.
const DraftText lungDraft = {
  DraftField.badge: 'Phase 3 trial, lung cancer',
  DraftField.headline:
      'Adding radiation to drug treatment slowed lung cancer growth in a '
      'phase 3 trial.',
  DraftField.whyItMatters:
      'People with lung cancer that had spread to a few places lived a '
      'median of 14.2 months without their cancer growing when radiation was '
      'added, compared with 9.8 months with drug treatment alone. The trial '
      'has not yet shown whether people live longer.',
  DraftField.layerTwoBody:
      'The trial enrolled 420 adults with non-small cell lung cancer that had '
      'spread to no more than five places. All received standard drug '
      'treatment. Half also received focused radiation to each site. Serious '
      'side effects were similar in the two groups.',
  DraftField.studyContext:
      'This was a randomized phase 3 trial at 60 hospitals in 9 countries. '
      'Overall survival results are expected in 2028.',
};

/// [lungDraft] with one field replaced.
DraftText lungWith(DraftField field, String text) => {
  ...lungDraft,
  field: text,
};

/// An invented abstract with a significant, mature overall survival result.
const survivalSource =
    'In this phase 3 trial, 812 patients were randomly assigned to the added '
    'drug or placebo. Overall survival was significantly longer with the '
    'added drug (median, 30.1 vs. 25.4 months; hazard ratio for death, 0.80; '
    'P=0.01).';

/// The URL of the invented lung source.
const lungUrl = 'https://example.org/journals/clinical/2026/limited-spread';

const lungRecord = SourceRecord(
  url: lungUrl,
  title: 'Radiation added to drug treatment for lung cancer',
  text: lungSource,
);

/// A whole lung draft that passes every rule.
final lungFullDraft = Draft(
  badge: lungDraft[DraftField.badge]!,
  headline: lungDraft[DraftField.headline]!,
  whyItMatters: lungDraft[DraftField.whyItMatters]!,
  layerTwoBody: lungDraft[DraftField.layerTwoBody]!,
  studyContext: lungDraft[DraftField.studyContext]!,
  primarySourceUrl: lungUrl,
  glossary: [
    GlossaryEntry(
      term: 'Median',
      definition: 'The middle value: half of people had a result above it.',
    ),
  ],
);
