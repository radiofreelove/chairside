import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/story_fixtures.dart';

void main() {
  final today = CalendarDate.parse('2027-01-15');
  final story = Story.fromJson(specificationStory());

  final ready = ReaderState(
    saved: [
      SavedStory(story: story, savedOn: today, question: 'Could this help me?'),
    ],
    visitNote: 'Ask about the next scan.\nBring the pill list.',
  );

  test('plain text lists stories, certainty, findings, questions, citations, notes, and the reminder', () {
    expect(formatVisitPrepPlainText(ready, today: today), '''
Visit prep
Made with Chairside on 15 January 2027

Saved stories

1. Adding olanzapine lowered severe nausea after chemotherapy in a randomized trial.
Phase 3 trial · Nausea prevention
Strong evidence, step 3 of 4
${story.whyItMatters}
- ${story.keyTakeaways[0].label}: ${story.keyTakeaways[0].text}
- ${story.keyTakeaways[1].label}: ${story.keyTakeaways[1].text}
- ${story.keyTakeaways[2].label}: ${story.keyTakeaways[2].text}
My question: Could this help me?
Source: The New England Journal of Medicine · Published 10 January 2027 · NCT02116530 · PMID 27411234 · DOI 10.1056/NEJMoa1515725, https://doi.org/10.1056/NEJMoa1515725

Notes for this visit

Ask about the next scan.
Bring the pill list.

Chairside is educational and is not medical advice. Bring any questions to your care team.
''');
  });

  test('plain text says so when nothing is saved', () {
    expect(formatVisitPrepPlainText(const ReaderState(), today: today), '''
Visit prep
Made with Chairside on 15 January 2027

Nothing saved yet. Save a story to bring it to your next visit.

Chairside is educational and is not medical advice. Bring any questions to your care team.
''');
  });

  test('retracted stories are excluded from both export forms and active '
      'stories are renumbered from 1', () {
    final retracted = Story.fromJson(
      specificationStory()
        ..['id'] = '00000000-0000-4000-8000-000000000001'
        ..['headline'] = 'Withdrawn finding headline.',
    );
    final activeTwo = Story.fromJson(
      specificationStory()
        ..['id'] = '00000000-0000-4000-8000-000000000002'
        ..['headline'] = 'Second active finding headline.',
    );
    final mixed = ReaderState(
      saved: [
        SavedStory(
          story: retracted,
          savedOn: today,
          question: 'Private retracted question?',
          isRetracted: true,
        ),
        SavedStory(story: story, savedOn: today),
        SavedStory(story: activeTwo, savedOn: today),
      ],
      visitNote: 'Bring medication list.',
    );
    final plain = formatVisitPrepPlainText(mixed, today: today);
    final html = formatVisitPrepPrintHtml(mixed, today: today);

    expect(plain, isNot(contains(retracted.headline)));
    expect(plain, isNot(contains('Private retracted question?')));
    expect(plain, isNot(contains(AppCopy.retractedSaved)));
    expect(plain, contains('1. ${story.headline}'));
    expect(plain, contains('2. ${activeTwo.headline}'));
    expect(plain, contains('Bring medication list.'));

    expect(html, isNot(contains(retracted.headline)));
    expect(html, isNot(contains('Private retracted question?')));
    expect(html, isNot(contains(AppCopy.retractedSaved)));
    expect(html, contains('<h3>1. ${story.headline}</h3>'));
    expect(html, contains('<h3>2. ${activeTwo.headline}</h3>'));
    expect(html, contains('Bring medication list.'));

    final retractedOnly = ReaderState(
      saved: [SavedStory(story: retracted, savedOn: today, isRetracted: true)],
    );
    expect(hasExportableVisitPrep(retractedOnly), isFalse);
    expect(
      formatVisitPrepPlainText(retractedOnly, today: today),
      contains(AppCopy.visitEmpty),
    );
    expect(
      formatVisitPrepPrintHtml(retractedOnly, today: today),
      contains(AppCopy.visitEmpty),
    );

    final retractedWithNote = retractedOnly.copyWith(visitNote: 'Ask Monday.');
    expect(hasExportableVisitPrep(retractedWithNote), isTrue);
    expect(
      formatVisitPrepPlainText(retractedWithNote, today: today),
      isNot(contains(AppCopy.visitStories)),
    );
    expect(
      formatVisitPrepPlainText(retractedWithNote, today: today),
      contains('Ask Monday.'),
    );
  });

  test('a question that was left empty is not printed', () {
    final state = ReaderState(
      saved: [SavedStory(story: story, savedOn: today)],
    );
    expect(
      formatVisitPrepPlainText(state, today: today),
      isNot(contains(AppCopy.visitQuestion)),
    );
    expect(
      formatVisitPrepPrintHtml(state, today: today),
      isNot(contains(AppCopy.visitQuestion)),
    );
  });

  test('the printed page is a complete large-type document', () {
    final html = formatVisitPrepPrintHtml(ready, today: today);
    expect(html, startsWith('<!doctype html>\n<html lang="en">'));
    expect(html, contains('<title>Visit prep</title>'));
    expect(html, contains('<h1>Visit prep</h1>'));
    expect(html, contains('<h2>Saved stories</h2>'));
    expect(html, contains('<p>Phase 3 trial · Nausea prevention</p>'));
    expect(html, contains('<p>Strong evidence, step 3 of 4</p>'));
    expect(html, contains('<h2>Notes for this visit</h2>'));
    expect(html, contains('Ask about the next scan.<br>Bring the pill list.'));
    final sizes = RegExp(r'(\d+)pt').allMatches(html).map((m) => m[1]!);
    expect(sizes, contains('16'));
    expect(html, isNot(contains('<script')));
    expect(html.trimRight(), endsWith('</html>'));
  });

  test(
    'a correction note and partial clinical identifiers appear in both forms',
    () {
      final json = specificationStory();
      final source = json['primary_source']! as Map<String, Object?>;
      source['identifiers'] = {'doi': null, 'nct': 'NCT02116530', 'pmid': null};
      final corrected = Story.fromJson(json).withCorrection(
        note: 'Updated follow-up window to 36 months.',
        updatedAt: DateTime.utc(2027, 1, 16),
      );
      final state = ReaderState(
        saved: [SavedStory(story: corrected, savedOn: today)],
      );
      final plain = formatVisitPrepPlainText(state, today: today);
      final html = formatVisitPrepPrintHtml(state, today: today);

      expect(
        formatSourceIdentifiers(
          const SourceIdentifiers(nct: 'NCT02116530', pmid: '', doi: '   '),
        ),
        ['NCT02116530'],
      );
      expect(
        plain,
        contains('Correction: Updated follow-up window to 36 months.'),
      );
      expect(plain, contains('Published 10 January 2027 · NCT02116530, '));
      expect(plain, isNot(contains('PMID')));
      expect(plain, isNot(contains('DOI ')));

      expect(
        html,
        contains(
          '<p><strong>Correction:</strong> Updated follow-up window to 36 months.</p>',
        ),
      );
      expect(html, contains('<p>${corrected.whyItMatters}</p>'));
      expect(
        html,
        contains('<li><strong>${corrected.keyTakeaways.first.label}:</strong>'),
      );
      expect(html, contains('Published 10 January 2027 · NCT02116530, '));
      expect(html, isNot(contains('PMID')));
      expect(html, isNot(contains('DOI ')));
    },
  );

  test('escapes everything a reader typed or a source wrote', () {
    const attack = '<script>alert("x")</script> & \'quotes\'';
    final json = specificationStory()
      ..['headline'] = '<img src=x onerror=alert(1)>'
      ..['why_it_matters'] = '<b>Finding</b> & "more"'
      ..['correction_note'] = '<svg onload=alert(2)>';
    final takeaways = (json['key_takeaways']! as List<Object?>)
        .cast<Map<String, Object?>>();
    takeaways.first['label'] = '<label>';
    takeaways.first['text'] = '<text>';
    final source = json['primary_source']! as Map<String, Object?>;
    source['identifiers'] = {'nct': '<NCT>', 'pmid': '<PMID>', 'doi': '<DOI>'};
    final html = formatVisitPrepPrintHtml(
      ReaderState(
        saved: [
          SavedStory(
            story: Story.fromJson(json),
            savedOn: today,
            question: attack,
          ),
        ],
        visitNote: attack,
      ),
      today: today,
    );
    expect(html, isNot(contains('<script>')));
    expect(html, isNot(contains('<img')));
    expect(html, isNot(contains('<svg')));
    expect(html, isNot(contains('<b>')));
    expect(html, isNot(contains('<NCT>')));
    expect(html, isNot(contains('<PMID>')));
    expect(html, isNot(contains('<DOI>')));
    expect(html, contains('&lt;svg onload=alert(2)&gt;'));
    expect(html, contains('&lt;b&gt;Finding&lt;/b&gt; &amp; &quot;more&quot;'));
    expect(html, contains('&lt;NCT&gt; · PMID &lt;PMID&gt; · DOI &lt;DOI&gt;'));
    expect(
      html,
      contains(
        '&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; '
        '&#39;quotes&#39;',
      ),
    );
  });

  test('both formats include evidence certainty and unify section order '
      'across evidence stages', () {
    Story stageStory({
      required String id,
      required String headline,
      required String stage,
      required String pathway,
      required String jurisdiction,
      required String badge,
      String? correctionNote,
    }) {
      final json = specificationStory()
        ..['id'] = id
        ..['headline'] = headline
        ..['evidence_stage'] = stage
        ..['approval_pathway'] = pathway
        ..['jurisdiction'] = jurisdiction
        ..['badge'] = badge
        ..['correction_note'] = correctionNote;
      return Story.fromJson(json);
    }

    final cases = [
      (
        story: stageStory(
          id: '00000000-0000-4000-8000-000000000011',
          headline: 'Phase 2 study headline.',
          stage: 'phase2_trial',
          pathway: 'none',
          jurisdiction: 'international',
          badge: 'Phase 2 trial · Lung cancer',
        ),
        question: 'Is a phase 3 trial underway?',
        certainty: 'Early evidence, step 1 of 4',
      ),
      (
        story: stageStory(
          id: '00000000-0000-4000-8000-000000000012',
          headline: 'Accelerated approval headline.',
          stage: 'regulatory_decision',
          pathway: 'accelerated',
          jurisdiction: 'us',
          badge: 'FDA accelerated approval · Breast cancer',
          correctionNote: 'Clarified confirmatory trial timing.',
        ),
        question: 'What follow-up proof is still needed?',
        certainty: 'Promising, more proof needed, step 2 of 4',
      ),
      (
        story: stageStory(
          id: '00000000-0000-4000-8000-000000000013',
          headline: 'Phase 3 trial headline.',
          stage: 'phase3_trial',
          pathway: 'none',
          jurisdiction: 'international',
          badge: 'Phase 3 trial · Colon cancer',
        ),
        question: 'Does this match my treatment plan?',
        certainty: 'Strong evidence, step 3 of 4',
      ),
      (
        story: stageStory(
          id: '00000000-0000-4000-8000-000000000014',
          headline: 'Regular FDA approval headline.',
          stage: 'regulatory_decision',
          pathway: 'regular',
          jurisdiction: 'us',
          badge: 'FDA approval · Prostate cancer',
        ),
        question: 'Is this already standard care here?',
        certainty: 'Well-established evidence, step 4 of 4',
      ),
    ];

    final state = ReaderState(
      saved: [
        for (final entry in cases)
          SavedStory(
            story: entry.story,
            savedOn: today,
            question: entry.question,
          ),
      ],
    );
    final plain = formatVisitPrepPlainText(state, today: today);
    final html = formatVisitPrepPrintHtml(state, today: today);

    void expectInOrder(String text, List<String> parts) {
      var cursor = 0;
      for (final part in parts) {
        final found = text.indexOf(part, cursor);
        expect(found, isNot(-1), reason: 'Missing "$part" after index $cursor');
        cursor = found + part.length;
      }
    }

    for (final (index, entry) in cases.indexed) {
      final item = entry.story;
      final number = index + 1;
      expectInOrder(plain, [
        '$number. ${item.headline}\n${item.badge}\n${entry.certainty}\n',
        if (item.correctionNote case final note?)
          '${AppCopy.correctionLabel}: $note\n',
        '${item.whyItMatters}\n',
        '- ${item.keyTakeaways.first.label}: ${item.keyTakeaways.first.text}\n',
        '${AppCopy.visitQuestion}: ${entry.question}\n',
        '${AppCopy.sourceHeading}: ${formatSourceCitation(item.primarySource)}, '
            '${item.primarySource.url}\n',
      ]);
      expectInOrder(html, [
        '<h3>$number. ${item.headline}</h3>\n'
            '<p>${item.badge}</p>\n'
            '<p>${entry.certainty}</p>',
        if (item.correctionNote case final note?)
          '<p><strong>${AppCopy.correctionLabel}:</strong> $note</p>',
        '<p>${item.whyItMatters}</p>',
        '<li><strong>${item.keyTakeaways.first.label}:</strong> '
            '${item.keyTakeaways.first.text}</li>',
        '<p class="question"><strong>${AppCopy.visitQuestion}:</strong> '
            '${entry.question}</p>',
        '<p>${AppCopy.sourceHeading}: '
            '${formatSourceCitation(item.primarySource)}, '
            '${item.primarySource.url}</p>',
      ]);
    }
  });

  group('reading aloud', () {
    test(
      'says the badge, headline, certainty, why it matters, then takeaways',
      () {
        expect(listenScript(story, withNotes: false, isRetracted: false), [
          'Phase 3 trial, Nausea prevention',
          story.headline,
          'Strong evidence, step 3 of 4',
          'Why it matters. ${story.whyItMatters}',
          for (final item in story.keyTakeaways) '${item.label}. ${item.text}',
        ]);
      },
    );

    test('adds the study notes when they are open', () {
      final script = listenScript(story, withNotes: true, isRetracted: false);
      expect(script.skip(7), [
        'How it works. ${story.howItWorks}',
        "What we still don't know. ${story.whatsMissing}",
      ]);
    });

    test('warns about a retracted story before anything else', () {
      expect(listenScript(story, withNotes: false, isRetracted: true), [
        AppCopy.retractedSaved,
        ...listenScript(story, withNotes: false, isRetracted: false),
      ]);
    });

    test('says a correction right after the evidence certainty', () {
      final corrected = story.withCorrection(
        note: 'We fixed the number of adults.',
        updatedAt: DateTime.utc(2027, 1, 16),
      );
      expect(
        listenScript(corrected, withNotes: false, isRetracted: false)[3],
        'Correction. We fixed the number of adults.',
      );
    });
  });
}
