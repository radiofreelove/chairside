import 'package:chairside_core/chairside_core.dart';

/// Forty-plus words of invented trial text with no surprises in it.
const plainTrialText =
    'In this randomized trial, adults with cancer received a study medicine or '
    'a placebo after standard treatment. The medicine eased symptoms for many '
    'patients. Side effects were mostly mild, and few people stopped early. '
    'Researchers said that longer studies are still needed to learn how long '
    'the benefit lasts.';

/// Builds an invented source record for a test.
SourceRecord record({
  String title = 'A study medicine for symptoms in adults with cancer',
  String text = plainTrialText,
  String url = 'https://doi.org/10.5555/example.plain.1',
  String sourceId = 'pubmed_major_journals',
  SourceAuthority authority = SourceAuthority.peerReviewedJournal,
  Jurisdiction? regulator,
  List<String> publicationTypes = const [],
  String publishedOn = '2027-01-10',
  SourceIdentifiers identifiers = const SourceIdentifiers(),
  TrialRegistryRecord? registry,
  LicenseTier licenseTier = LicenseTier.abstractOnly,
}) => SourceRecord(
  sourceId: sourceId,
  authority: authority,
  title: title,
  text: text,
  url: url,
  publishedOn: CalendarDate.parse(publishedOn),
  identifiers: identifiers,
  regulator: regulator,
  publicationTypes: publicationTypes,
  registry: registry,
  licenseTier: licenseTier,
);

/// Builds an invented FDA record for a test.
SourceRecord fdaRecord({required String title, required String text}) => record(
  title: title,
  text: text,
  url: 'https://www.fda.gov/drugs/example-approval',
  sourceId: 'fda_oncology_approvals',
  authority: SourceAuthority.usFda,
  regulator: Jurisdiction.us,
);

/// A story that makes no factual claim, so one field can be tested alone.
StoryDraft quietStory({
  String badge = 'Research · Symptoms',
  String headline = 'A study looked at symptoms.',
  String whyItMatters = 'Symptoms can wear people down.',
  List<Takeaway> keyTakeaways = const [
    Takeaway(label: 'The catch', text: 'Side effects were not described.'),
    Takeaway(label: 'Who it fits', text: 'Adults in treatment.'),
  ],
  String howItWorks = 'People described how they felt.',
  String whatsMissing = 'It is not yet known how long this lasts.',
  List<GlossaryItem> glossary = const [],
  String sourceUrl = 'https://doi.org/10.5555/example.plain.1',
}) => StoryDraft(
  badge: badge,
  headline: headline,
  whyItMatters: whyItMatters,
  keyTakeaways: keyTakeaways,
  howItWorks: howItWorks,
  whatsMissing: whatsMissing,
  glossary: glossary,
  sourceUrl: sourceUrl,
);
