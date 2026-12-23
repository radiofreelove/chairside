import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';

import 'study_records.dart';

/// A lowercase version 4 UUID that ends in [number].
String storyId(int number) =>
    '00000000-0000-4000-8000-${'$number'.padLeft(12, '0')}';

/// The address of the invented study behind story [number].
String studyUrl(int number) => 'https://doi.org/10.5555/example.$number';

/// An invented story for a test.
Story inventedStory(
  int number, {
  int score = 90,
  bool isSupportiveCare = false,
  String updatedAt = '2027-01-15T08:20:00Z',
}) => Story(
  id: storyId(number),
  cancerTag: isSupportiveCare ? CancerTag.supportiveCare : CancerTag.lung,
  evidenceStage: EvidenceStage.phase3Trial,
  jurisdiction: Jurisdiction.international,
  approvalPathway: ApprovalPathway.none,
  isSupportiveCare: isSupportiveCare,
  badge: 'Phase 3 trial · Lung cancer',
  headline: 'Zelvorafine eased nausea after lung cancer surgery.',
  whyItMatters: 'Nausea can make recovery harder.',
  keyTakeaways: const [
    Takeaway(label: 'Who took part', text: '400 adults joined the trial.'),
    Takeaway(label: 'The catch', text: 'The trial was short.'),
  ],
  howItWorks: 'The medicine blocks a signal that starts nausea.',
  whatsMissing: 'It is not known how long the benefit lasts.',
  glossary: const [],
  primarySource: PrimarySource(
    title: 'Zelvorafine for nausea after lung cancer surgery',
    publisher: 'Example Journal of Oncology',
    url: studyUrl(number),
    publishedOn: CalendarDate.parse('2027-01-10'),
    credit: null,
    identifiers: SourceIdentifiers(doi: '10.5555/example.$number'),
  ),
  audit: AuditStamp(
    rulesPassed: RuleId.values.length,
    compositeScore: score,
    verifiedClaims: 9,
    drafterModel: 'gemini-helium',
    auditorModels: const ['@cf/a', '@cf/b'],
  ),
  correctionNote: null,
  updatedAt: parseUtcTimestamp(updatedAt)!,
);

/// The study behind story [number].
Study studyFor(int number, {required DateTime fetchedAt}) => Study.of(
  clusterStudies([
    studyRecord(
      url: studyUrl(number),
      identifiers: SourceIdentifiers(doi: '10.5555/example.$number'),
    ),
  ]).single,
  fetchedAt: fetchedAt,
);
