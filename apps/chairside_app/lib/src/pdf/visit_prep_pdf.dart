import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:pdf/widgets.dart' as pw;

/// Pure-Dart PDF generator producing printable clinic visit prep sheets.
final class VisitPrepPdfBuilder {
  /// Builds an offline PDF handout from saved stories, questions, and notes.
  Future<Uint8List> buildPdf({
    required List<ResearchStory> savedStories,
    required List<String> questions,
    required String visitNotes,
    required TwoThingsTriage triage,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Header(level: 0, child: pw.Text('Chairside Clinic Visit Prep')),
          pw.Paragraph(text: AppCopy.nonMedicalDisclaimer),
          pw.Header(level: 1, child: pw.Text('Questions for the care team')),
          if (questions.isEmpty)
            pw.Paragraph(text: 'No saved questions yet.')
          else
            for (final q in questions) pw.Bullet(text: q),
          pw.Header(level: 1, child: pw.Text('Saved research stories')),
          if (savedStories.isEmpty)
            pw.Paragraph(text: 'No saved stories yet.')
          else
            for (final s in savedStories)
              pw.Paragraph(text: '${s.headline} (${s.sourceUrl})'),
          pw.Header(level: 1, child: pw.Text('Visit notes')),
          pw.Paragraph(
            text: visitNotes.isEmpty ? 'None recorded.' : visitNotes,
          ),
          pw.Header(level: 1, child: pw.Text('Two things today')),
          for (final item in triage.urgentItems)
            pw.Bullet(text: 'Urgent: $item'),
          if (triage.delegateItem.isNotEmpty)
            pw.Paragraph(text: 'Delegate: ${triage.delegateItem}'),
          if (triage.leaveUndoneItem.isNotEmpty)
            pw.Paragraph(
              text: '${AppCopy.leaveUndoneLabel}: ${triage.leaveUndoneItem}',
            ),
        ],
      ),
    );
    return doc.save();
  }
}
