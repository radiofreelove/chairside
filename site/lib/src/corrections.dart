/// The public log of corrections and retractions, shown on /corrections.
///
/// The editor adds an entry here whenever a published story is corrected or
/// retracted, newest first, then the site is built and deployed again (see
/// docs/operations.md, "Corrections"). The site tests check every entry
/// against the house style.
library;

/// What happened to a published story.
enum CorrectionKind {
  /// The story was changed and carries a correction note.
  corrected('Corrected'),

  /// The story was removed, for example because its source was retracted.
  retracted('Retracted');

  const CorrectionKind(this.label);

  /// How the log names it.
  final String label;
}

/// One entry in the log.
final class CorrectionEntry {
  const CorrectionEntry({
    required this.date,
    required this.editionDate,
    required this.headline,
    required this.kind,
    required this.note,
  });

  /// When the correction or retraction was published, `YYYY-MM-DD`.
  final String date;

  /// The edition the story first ran in, `YYYY-MM-DD`.
  final String editionDate;

  /// The story's headline as published.
  final String headline;

  final CorrectionKind kind;

  /// What changed and why, in at most 80 words: the same text as the story's
  /// correction note.
  final String note;
}

/// Every correction and retraction, newest first.
const List<CorrectionEntry> corrections = [];
