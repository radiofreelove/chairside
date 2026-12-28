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
  }) async {
    final theme = fontData != null
        ? _buildUnicodeTheme(fontData)
        : pw.ThemeData.base();
    String fmt(String raw) => fontData != null ? raw : _toSafeAscii(raw);

    final doc = pw.Document(theme: theme);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Header(
            level: 0,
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
          pw.Header(
            level: 1,
            child: pw.Text(
              fmt('Questions for the care team'),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
          ),
          if (questions.isEmpty)
            pw.Paragraph(text: fmt('No saved questions yet.'))
          else
            for (final q in questions) pw.Bullet(text: fmt(q)),
          pw.Header(
            level: 1,
            child: pw.Text(
              fmt('Symptoms and dates since last visit'),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Paragraph(
            text: fmt(visitNotes.isEmpty ? 'None recorded.' : visitNotes),
          ),
          pw.Header(
            level: 1,
            child: pw.Text(
              fmt('Meds and logistics to ask about'),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Paragraph(
            text: fmt(
              medsAndLogistics.isEmpty ? 'None recorded.' : medsAndLogistics,
            ),
          ),
          pw.Header(
            level: 1,
            child: pw.Text(
              fmt('Saved research stories'),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
          ),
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
                    : fmt('${s.headline} (${s.sourceUrl})'),
              ),
          pw.Header(
            level: 1,
            child: pw.Text(
              fmt('Two things today'),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
          ),
          for (final item in triage.urgentItems)
            pw.Bullet(text: fmt('Urgent: $item')),
          if (triage.delegateItem.isNotEmpty)
            pw.Paragraph(text: fmt('Delegate: ${triage.delegateItem}')),
          if (triage.leaveUndoneItem.isNotEmpty)
            pw.Paragraph(
              text: fmt(
                '${AppCopy.leaveUndoneLabel}: ${triage.leaveUndoneItem}',
              ),
            ),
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

  pw.ThemeData _buildUnicodeTheme(ByteData fontData) {
    final ttf = pw.Font.ttf(fontData);
    return pw.ThemeData.withFont(base: ttf, bold: ttf);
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
