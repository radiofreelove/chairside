import 'package:chairside_core/chairside_core.dart';

/// Invented trial text with no surprises in it.
const inventedAbstract =
    'In this randomized trial, 400 adults with lung cancer took zelvorafine or '
    'a placebo after surgery. Fewer people had nausea with zelvorafine. Most '
    'side effects were mild, and few people stopped early. Researchers said '
    'that longer studies are still needed to learn how long the benefit lasts.';

/// Builds an invented source record for a test.
SourceRecord studyRecord({
  String title = 'Zelvorafine for nausea after lung cancer surgery',
  String text = inventedAbstract,
  String url = 'https://doi.org/10.5555/example.1',
  String sourceId = 'pubmed_major_journals',
  SourceAuthority authority = SourceAuthority.peerReviewedJournal,
  Jurisdiction? regulator,
  String publisher = 'Example Journal of Oncology',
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
  publisher: publisher,
  regulator: regulator,
  publicationTypes: publicationTypes,
  registry: registry,
  licenseTier: licenseTier,
);

/// Builds an invented FDA record for a test.
SourceRecord fdaRecord({
  String title = 'FDA approves zelvorafine for lung cancer',
  String text = inventedAbstract,
  String url = 'https://www.fda.gov/drugs/example-approval',
  String sourceId = 'fda_oncology_approvals',
  SourceIdentifiers identifiers = const SourceIdentifiers(),
  String publishedOn = '2027-01-10',
}) => studyRecord(
  title: title,
  text: text,
  url: url,
  sourceId: sourceId,
  authority: SourceAuthority.usFda,
  regulator: Jurisdiction.us,
  publisher: 'US Food and Drug Administration',
  identifiers: identifiers,
  publishedOn: publishedOn,
  licenseTier: LicenseTier.publicDomain,
);
