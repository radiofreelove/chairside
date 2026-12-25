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
