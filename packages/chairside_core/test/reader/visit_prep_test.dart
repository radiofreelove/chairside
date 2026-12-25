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

  test('plain text lists stories, findings, citations, questions, notes, and the reminder', () {
    expect(formatVisitPrepPlainText(ready, today: today), '''
Visit prep
Made with Chairside on 15 January 2027

Saved stories

1. Adding olanzapine lowered severe nausea after chemotherapy in a randomized trial.
Phase 3 trial · Nausea prevention
${story.whyItMatters}
- ${story.keyTakeaways[0].label}: ${story.keyTakeaways[0].text}
- ${story.keyTakeaways[1].label}: ${story.keyTakeaways[1].text}
- ${story.keyTakeaways[2].label}: ${story.keyTakeaways[2].text}
Source: The New England Journal of Medicine · Published 10 January 2027 · NCT02116530 · PMID 27411234 · DOI 10.1056/NEJMoa1515725, https://doi.org/10.1056/NEJMoa1515725
My question: Could this help me?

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

  test('a retracted story carries its warning in both forms', () {
    final state = ReaderState(
      saved: [SavedStory(story: story, savedOn: today, isRetracted: true)],
    );
    expect(
      formatVisitPrepPlainText(state, today: today),
      contains(AppCopy.retractedSaved),
    );
    expect(
      formatVisitPrepPrintHtml(state, today: today),
      contains('This story was retracted'),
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

  group('reading aloud', () {
    test('says the headline, why it matters, then the takeaways', () {
      expect(listenScript(story, withNotes: false, isRetracted: false), [
        story.headline,
        'Why it matters. ${story.whyItMatters}',
        for (final item in story.keyTakeaways) '${item.label}. ${item.text}',
      ]);
    });

    test('adds the study notes when they are open', () {
      final script = listenScript(story, withNotes: true, isRetracted: false);
      expect(script.skip(5), [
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

    test('says a correction right after the headline', () {
      final corrected = story.withCorrection(
        note: 'We fixed the number of adults.',
        updatedAt: DateTime.utc(2027, 1, 16),
      );
      expect(
        listenScript(corrected, withNotes: false, isRetracted: false)[1],
        'Correction. We fixed the number of adults.',
      );
    });
  });
}
