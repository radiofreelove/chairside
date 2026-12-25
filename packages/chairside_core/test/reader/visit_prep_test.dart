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

  test('plain text lists stories, questions, notes, and the reminder', () {
    expect(formatVisitPrepPlainText(ready, today: today), '''
Visit prep
Made with Chairside on 15 January 2027

Saved stories

1. Adding olanzapine lowered severe nausea after chemotherapy in a randomized trial.
Phase 3 trial · Nausea prevention
Source: The New England Journal of Medicine, https://doi.org/10.1056/NEJMoa1515725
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

  test('escapes everything a reader typed or a source wrote', () {
    const attack = '<script>alert("x")</script> & \'quotes\'';
    final json = specificationStory()
      ..['headline'] = '<img src=x onerror=alert(1)>';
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
    expect(
      html,
      contains(
        '&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; '
        '&#39;quotes&#39;',
      ),
    );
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
