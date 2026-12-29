import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Pure-Dart PDF generator producing printable 1-page clinic visit prep sheets.
final class VisitPrepPdfBuilder {
  /// Builds an offline PDF handout from saved stories, questions, and notes.
  ///
  /// When [fontData] is supplied (for example from bundled
  /// `assets/fonts/PlusJakartaSans-Variable.ttf`), full Unicode characters
  /// render cleanly without Helvetica fallback warnings. When omitted outside
  /// Flutter asset loading, text is normalized to printable ASCII.
  Future<Uint8List> buildPdf({
    required List<ResearchStory> savedStories,
    required List<String> questions,
    required String visitNotes,
    required TwoThingsTriage triage,
    String medsAndLogistics = '',
    ByteData? fontData,
    ByteData? boldFontData,
    Set<int> checkedQuestionIndices = const {},
    DateTime? generatedAt,
    bool compress = true,
  }) async {
    final theme = fontData != null
        ? _buildUnicodeTheme(fontData, boldFontData: boldFontData)
        : pw.ThemeData.base();
    String fmt(String raw) => fontData != null ? raw : _toSafeAscii(raw);
    final printed = (generatedAt ?? DateTime.now()).toLocal();
    final printedDate =
        '${printed.year.toString().padLeft(4, '0')}-'
        '${printed.month.toString().padLeft(2, '0')}-'
        '${printed.day.toString().padLeft(2, '0')}';

    final urgentItems = triage.urgentItems
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    final delegateItem = triage.delegateItem.trim();
    final leaveUndoneItem = triage.leaveUndoneItem.trim();
    final hasTriage =
        urgentItems.isNotEmpty ||
        delegateItem.isNotEmpty ||
        leaveUndoneItem.isNotEmpty;

    pw.Widget sectionHeader(String title) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 12, bottom: 6),
      padding: const pw.EdgeInsets.only(bottom: 3),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.75),
        ),
      ),
      child: pw.Text(
        fmt(title),
        style: pw.TextStyle(
          fontSize: 12.5,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: 0.3,
        ),
      ),
    );

    final doc = pw.Document(theme: theme, compress: compress);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 40),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                fmt('Printed $printedDate'),
                style: const pw.TextStyle(
                  fontSize: 8.5,
                  color: PdfColors.grey700,
                ),
              ),
              pw.Text(
                fmt('Page ${context.pageNumber} of ${context.pagesCount}'),
                style: const pw.TextStyle(
                  fontSize: 8.5,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 6),
            margin: const pw.EdgeInsets.only(bottom: 8),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
              ),
            ),
            child: pw.Text(
              fmt('Chairside Clinic Visit Prep'),
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Paragraph(
            text: fmt(AppCopy.nonMedicalDisclaimer),
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.Paragraph(
            text: fmt(AppCopy.urgentMedicalGuidance),
            style: const pw.TextStyle(fontSize: 9),
          ),
          sectionHeader('Questions for the care team'),
          if (questions.isEmpty)
            pw.Paragraph(text: fmt('No saved questions yet.'))
          else
            for (var i = 0; i < questions.length; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(
                  fmt(
                    '${checkedQuestionIndices.contains(i) ? "[x]" : "[ ]"} ${questions[i]}',
                  ),
                ),
              ),
          sectionHeader('Symptoms and dates since last visit'),
          pw.Paragraph(
            text: fmt(visitNotes.isEmpty ? 'None recorded.' : visitNotes),
          ),
          sectionHeader('Meds and logistics to ask about'),
          pw.Paragraph(
            text: fmt(
              medsAndLogistics.isEmpty ? 'None recorded.' : medsAndLogistics,
            ),
          ),
          sectionHeader('Saved research stories'),
          if (savedStories.isEmpty)
            pw.Paragraph(text: fmt('No saved stories yet.'))
          else
            for (final s in savedStories)
              pw.Paragraph(
                text: s.retracted
                    ? fmt(
                        'RETRACTED: ${s.headline} - '
                        '${s.correctionNote ?? "Removed from active reading."}',
                      )
                    : fmt(_formatSavedStoryLine(s)),
              ),
          if (hasTriage) ...[
            sectionHeader('Two things today'),
            for (final item in urgentItems)
              pw.Bullet(text: fmt('Urgent: $item')),
            if (delegateItem.isNotEmpty)
              pw.Paragraph(text: fmt('Delegate: $delegateItem')),
            if (leaveUndoneItem.isNotEmpty)
              pw.Paragraph(
                text: fmt('${AppCopy.leaveUndoneLabel}: $leaveUndoneItem'),
              ),
          ],
          pw.SizedBox(height: 12),
          pw.Paragraph(
            text: fmt(
              '${AppCopy.crisis988Label}: ${AppCopy.crisis988Number} (24/7) | '
              '${AppCopy.cancerHelplineLabel}: ${AppCopy.cancerHelplineNumber} '
              '(${AppCopy.cancerHelplineHours})',
            ),
            style: const pw.TextStyle(fontSize: 8.5),
          ),
        ],
      ),
    );
    return doc.save();
  }

  String _formatSavedStoryLine(ResearchStory story) {
    final date = story.publishedDate?.trim() ?? '';
    final meta = date.isNotEmpty
        ? '$date | ${story.evidenceStage.label}'
        : story.evidenceStage.label;
    return '${story.headline} [$meta] (${story.sourceUrl})';
  }

  pw.ThemeData _buildUnicodeTheme(ByteData fontData, {ByteData? boldFontData}) {
    final regular = pw.Font.ttf(fontData);
    final bold = boldFontData != null ? pw.Font.ttf(boldFontData) : regular;
    return pw.ThemeData.withFont(base: regular, bold: bold);
  }

  String _toSafeAscii(String raw) {
    final buf = StringBuffer();
    for (final rune in raw.runes) {
      if (rune >= 0x20 && rune <= 0x7E) {
        buf.writeCharCode(rune);
      } else if (rune == 0x0A || rune == 0x0D || rune == 0x09) {
        buf.writeCharCode(0x20);
      } else {
        buf.write(' ');
      }
    }
    return buf.toString();
  }
}
