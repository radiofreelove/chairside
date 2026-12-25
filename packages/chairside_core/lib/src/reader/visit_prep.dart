import '../design/app_copy.dart';
import '../enums/evidence_labels.dart';
import '../model/calendar_date.dart';
import '../model/story.dart';
import 'dates.dart';
import 'reader_state.dart';

/// Whether [state] has any active saved stories or visit note text to export.
bool hasExportableVisitPrep(ReaderState state) =>
    state.saved.any((item) => !item.isRetracted) || state.visitNote.isNotEmpty;

/// Non-empty clinical identifiers in display order (`NCT`, `PMID`, `DOI`).
List<String> formatSourceIdentifiers(SourceIdentifiers identifiers) => [
  if (identifiers.nct?.trim() case final nct? when nct.isNotEmpty) nct,
  if (identifiers.pmid?.trim() case final pmid? when pmid.isNotEmpty)
    'PMID $pmid',
  if (identifiers.doi?.trim() case final doi? when doi.isNotEmpty) 'DOI $doi',
];

/// Compact citation line with publisher, publication date, and identifiers.
///
/// With [nonBreakingDots], each separator uses a non-breaking space before the
/// middle dot so no wrapped line starts with a dot.
String formatSourceCitation(
  PrimarySource source, {
  bool nonBreakingDots = false,
}) {
  final separator = nonBreakingDots ? '\u00A0· ' : ' · ';
  return [
    source.publisher,
    AppCopy.published(formatLongDate(source.publishedOn)),
    ...formatSourceIdentifiers(source.identifiers),
  ].join(separator);
}

/// Visit prep as plain text, for the share sheet.
String formatVisitPrepPlainText(
  ReaderState state, {
  required CalendarDate today,
}) {
  final activeSaved = [
    for (final saved in state.saved)
      if (!saved.isRetracted) saved,
  ];
  final out = StringBuffer()
    ..writeln(AppCopy.visitTitle)
    ..writeln(AppCopy.visitMade(formatLongDate(today)))
    ..writeln();
  if (activeSaved.isEmpty && state.visitNote.isEmpty) {
    out
      ..writeln(AppCopy.visitEmpty)
      ..writeln();
  }
  if (activeSaved.isNotEmpty) {
    out
      ..writeln(AppCopy.visitStories)
      ..writeln();
    for (final (index, saved) in activeSaved.indexed) {
      final story = saved.story;
      out
        ..writeln('${index + 1}. ${story.headline}')
        ..writeln(story.badge)
        ..writeln(_evidenceCertaintyLine(story));
      if (story.correctionNote case final note? when note.isNotEmpty) {
        out.writeln('${AppCopy.correctionLabel}: $note');
      }
      out.writeln(story.whyItMatters);
      for (final item in story.keyTakeaways) {
        out.writeln('- ${item.label}: ${item.text}');
      }
      if (saved.question.isNotEmpty) {
        out.writeln('${AppCopy.visitQuestion}: ${saved.question}');
      }
      out.writeln(
        '${AppCopy.sourceHeading}: ${formatSourceCitation(story.primarySource)}, '
        '${story.primarySource.url}',
      );
      out.writeln();
    }
  }
  if (state.visitNote.isNotEmpty) {
    out
      ..writeln(AppCopy.visitNotes)
      ..writeln()
      ..writeln(state.visitNote)
      ..writeln();
  }
  out.writeln(AppCopy.aboutReminder);
  return out.toString();
}

/// The style of the printed page: large type, plain, and all in one column.
const visitPrepPrintStyle =
    'body{margin:0;color:#1C121D;font:16pt/1.5 Georgia,serif}'
    'h1{margin:0;font-size:26pt;line-height:1.2}'
    'h2{margin:24pt 0 8pt;font-size:20pt}'
    'h3{margin:18pt 0 4pt;font-size:17pt;line-height:1.3}'
    'p{margin:0 0 8pt}'
    'ul{margin:0 0 8pt;padding-left:20pt}'
    'li{margin:0 0 4pt}'
    '.question{padding-left:12pt;border-left:3pt solid #58495A}';

/// Visit prep as one complete HTML page, for printing.
///
/// Every word that a reader typed or a source wrote is escaped.
String formatVisitPrepPrintHtml(
  ReaderState state, {
  required CalendarDate today,
}) {
  final activeSaved = [
    for (final saved in state.saved)
      if (!saved.isRetracted) saved,
  ];
  final body = <String>[
    '<h1>${escapeHtml(AppCopy.visitTitle)}</h1>',
    '<p>${escapeHtml(AppCopy.visitMade(formatLongDate(today)))}</p>',
    if (activeSaved.isEmpty && state.visitNote.isEmpty)
      '<p>${escapeHtml(AppCopy.visitEmpty)}</p>',
    if (activeSaved.isNotEmpty) '<h2>${escapeHtml(AppCopy.visitStories)}</h2>',
    for (final (index, saved) in activeSaved.indexed) ...[
      '<h3>${index + 1}. ${escapeHtml(saved.story.headline)}</h3>',
      '<p>${escapeHtml(saved.story.badge)}</p>',
      '<p>${escapeHtml(_evidenceCertaintyLine(saved.story))}</p>',
      if (saved.story.correctionNote case final note? when note.isNotEmpty)
        '<p><strong>${escapeHtml(AppCopy.correctionLabel)}:</strong> '
            '${escapeHtml(note)}</p>',
      '<p>${escapeHtml(saved.story.whyItMatters)}</p>',
      if (saved.story.keyTakeaways.isNotEmpty) ...[
        '<ul>',
        for (final item in saved.story.keyTakeaways)
          '<li><strong>${escapeHtml(item.label)}:</strong> '
              '${escapeHtml(item.text)}</li>',
        '</ul>',
      ],
      if (saved.question.isNotEmpty)
        '<p class="question"><strong>${escapeHtml(AppCopy.visitQuestion)}:'
            '</strong> ${_lines(saved.question)}</p>',
      '<p>${escapeHtml(AppCopy.sourceHeading)}: '
          '${escapeHtml(formatSourceCitation(saved.story.primarySource))}, '
          '${escapeHtml(saved.story.primarySource.url)}</p>',
    ],
    if (state.visitNote.isNotEmpty) ...[
      '<h2>${escapeHtml(AppCopy.visitNotes)}</h2>',
      '<p>${_lines(state.visitNote)}</p>',
    ],
    '<p>${escapeHtml(AppCopy.aboutReminder)}</p>',
  ];
  return [
    '<!doctype html>',
    '<html lang="en">',
    '<head>',
    '<meta charset="utf-8">',
    '<title>${escapeHtml(AppCopy.visitTitle)}</title>',
    '<style>$visitPrepPrintStyle</style>',
    '</head>',
    '<body>',
    ...body,
    '</body>',
    '</html>',
    '',
  ].join('\n');
}

String _evidenceCertaintyLine(Story story) {
  final certainty = evidenceCertainty(
    story.evidenceStage,
    pathway: story.approvalPathway,
  );
  return AppCopy.evidenceStep(
    certainty.label,
    certainty.steps,
    EvidenceCertainty.maxSteps,
  );
}

String _lines(String text) => escapeHtml(text).replaceAll('\n', '<br>');

/// Makes [text] safe inside HTML text and quoted attributes.
String escapeHtml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

/// What the read-aloud button says, one entry per breath.
///
/// A story that [isRetracted] starts with the warning, so that nobody hears its
/// findings first. The study badge, headline, and evidence certainty come next,
/// followed by any correction note, the summary, and the takeaways. The study
/// notes are read only [withNotes], when the reader has opened them.
List<String> listenScript(
  Story story, {
  required bool withNotes,
  required bool isRetracted,
}) {
  return [
    if (isRetracted) AppCopy.retractedSaved,
    story.spokenBadge,
    story.headline,
    _evidenceCertaintyLine(story),
    if (story.correctionNote case final note?)
      '${AppCopy.correctionLabel}. $note',
    '${AppCopy.whyItMatters}. ${story.whyItMatters}',
    for (final item in story.keyTakeaways) '${item.label}. ${item.text}',
    if (withNotes) ...[
      '${AppCopy.howItWorks}. ${story.howItWorks}',
      '${AppCopy.whatsMissing}. ${story.whatsMissing}',
    ],
  ];
}
