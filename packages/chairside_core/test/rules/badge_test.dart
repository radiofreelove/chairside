import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

SourceRecord _source(
  String text, {
  String title = 'An invented study',
  List<String> publicationTypes = const [],
  TrialRegistryRecord? registry,
}) => SourceRecord(
  sourceId: 'pubmed_major_journals',
  authority: SourceAuthority.peerReviewedJournal,
  title: title,
  text: text,
  url: 'https://doi.org/10.5555/example.badge',
  publishedOn: CalendarDate.parse('2027-01-10'),
  identifiers: const SourceIdentifiers(doi: '10.5555/example.badge'),
  publicationTypes: publicationTypes,
  registry: registry,
);

String _badge(
  SourceRecord source, {
  EvidenceStage stage = EvidenceStage.phase3Trial,
  Jurisdiction jurisdiction = Jurisdiction.international,
  ApprovalPathway pathway = ApprovalPathway.none,
}) => badgeFor(
  source,
  stage: stage,
  jurisdiction: jurisdiction,
  pathway: pathway,
  topic: 'Colon',
);

void main() {
  test('names a phase only when the source or the registry states it', () {
    expect(_badge(_source('In this phase 3 trial.')), 'Phase 3 trial · Colon');
    expect(
      _badge(_source('In this phase\u00a0III trial.')),
      'Phase 3 trial · Colon',
    );
    expect(
      _badge(_source('A trial.', title: 'Exercise: a phase 3b study')),
      'Phase 3 trial · Colon',
    );
    const registry = TrialRegistryRecord(
      nct: 'NCT05550001',
      status: 'COMPLETED',
      phases: ['PHASE3'],
    );
    expect(
      _badge(_source('We compared two groups.', registry: registry)),
      'Phase 3 trial · Colon',
    );
  });

  test('says randomized trial when no phase is stated', () {
    expect(
      _badge(_source('Women were randomly assigned to cooling or no cooling.')),
      'Randomized trial · Colon',
    );
    expect(
      _badge(
        _source(
          'We compared two groups.',
          publicationTypes: const ['Randomized Controlled Trial'],
        ),
      ),
      'Randomized trial · Colon',
    );
  });

  test('says only clinical trial when neither fact is stated', () {
    expect(
      _badge(_source('We compared two groups.')),
      'Clinical trial · Colon',
    );
    expect(
      _badge(_source('This was a nonrandomized comparison of two groups.')),
      'Clinical trial · Colon',
    );
  });

  test('keeps a combined phase as the source states it', () {
    expect(
      _badge(_source('This phase 2/3 trial was randomized.')),
      'Phase 2/3 trial · Colon',
    );
    expect(
      _badge(_source('This phase II-III trial was randomized.')),
      'Phase 2/3 trial · Colon',
    );
  });

  test('never lifts an earlier study to a later phase', () {
    const stage = EvidenceStage.phase2Trial;
    expect(
      _badge(_source('This phase 2 study had one group.'), stage: stage),
      'Phase 2 trial · Colon',
    );
    expect(
      _badge(
        _source('A phase 3 trial is planned after this pilot.'),
        stage: stage,
      ),
      'Early trial · Colon',
    );
  });

  test('never takes the phase of another trial', () {
    expect(
      _badge(
        _source(
          'Women were randomly assigned to cooling or no cooling. A phase 3 '
          'trial of a newer cap is under way.',
        ),
      ),
      'Randomized trial · Colon',
    );
  });

  test('uses the regulator wording for decisions', () {
    expect(
      _badge(
        _source('FDA approved the drug after a phase 3 trial.'),
        stage: EvidenceStage.regulatoryDecision,
        jurisdiction: Jurisdiction.us,
        pathway: ApprovalPathway.regular,
      ),
      'FDA approval · Colon',
    );
  });

  test('labels prespecified interim analyses distinctly', () {
    expect(
      _badge(
        _source(
          'At this prespecified interim analysis of the randomized phase 3 '
          'KESTREL trial, 402 adults were assigned by chance.',
        ),
      ),
      'Phase 3 interim analysis · Colon',
    );
    expect(
      _badge(
        _source(
          'In this prespecified interim analysis of a randomized phase 2/3 '
          'trial, 300 adults took part.',
        ),
      ),
      'Phase 2/3 interim analysis · Colon',
    );
    expect(
      _badge(
        _source(
          'At the interim analysis, survival data were immature. At the final '
          'analysis of this randomized phase 3 trial, 402 adults were studied.',
        ),
      ),
      'Phase 3 trial · Colon',
    );
  });
}
