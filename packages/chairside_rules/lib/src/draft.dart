/// Whole-draft validation: what the pipeline, the Editor and the publish
/// job run on every story.
library;

import 'package:chairside_model/chairside_model.dart';

import 'findings.dart';
import 'grounding.dart';
import 'language.dart';
import 'limits.dart';

/// A story draft as the desk stores it.
final class Draft {
  const Draft({
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.layerTwoBody,
    required this.studyContext,
    required this.primarySourceUrl,
    this.glossary = const [],
    this.correctionNote,
  });

  final String badge;
  final String headline;
  final String whyItMatters;
  final String layerTwoBody;
  final String studyContext;
  final String primarySourceUrl;
  final List<GlossaryEntry> glossary;
  final String? correctionNote;

  Draft copyWith({
    String? badge,
    String? headline,
    String? whyItMatters,
    String? layerTwoBody,
    String? studyContext,
    String? primarySourceUrl,
    List<GlossaryEntry>? glossary,
    String? correctionNote,
  }) => Draft(
    badge: badge ?? this.badge,
    headline: headline ?? this.headline,
    whyItMatters: whyItMatters ?? this.whyItMatters,
    layerTwoBody: layerTwoBody ?? this.layerTwoBody,
    studyContext: studyContext ?? this.studyContext,
    primarySourceUrl: primarySourceUrl ?? this.primarySourceUrl,
    glossary: glossary ?? this.glossary,
    correctionNote: correctionNote ?? this.correctionNote,
  );

  /// The reader-facing text fields that must be grounded.
  DraftText get text => {
    DraftField.badge: badge,
    DraftField.headline: headline,
    DraftField.whyItMatters: whyItMatters,
    DraftField.layerTwoBody: layerTwoBody,
    DraftField.studyContext: studyContext,
  };
}

/// The source record a draft was written from.
final class SourceRecord {
  const SourceRecord({
    required this.url,
    required this.title,
    required this.text,
  });

  /// The URL exactly as fetched.
  final String url;
  final String title;

  /// The public text the draft may rely on, including any labeled registry
  /// metadata.
  final String text;

  /// Everything grounding may match against.
  String get groundingText => '$title\n$text';
}

/// Checks that the draft's source URL is https and is exactly the source
/// record's URL.
List<Finding> checkPrimarySourceUrl(String draftUrl, String sourceUrl) {
  final uri = Uri.tryParse(draftUrl);
  return [
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty)
      Finding(
        RuleId.sourceUrlHttps,
        'primary_source_url',
        'must be an https URL',
        excerpt: draftUrl,
      ),
    if (draftUrl != sourceUrl)
      Finding(
        RuleId.sourceUrlMatches,
        'primary_source_url',
        'must be exactly the source record URL',
        excerpt: draftUrl,
      ),
  ];
}

/// Checks a correction note: present, at most 80 words, and every language
/// rule.
List<Finding> validateCorrectionNote(String note) => [
  ...checkFieldLimits(DraftField.correctionNote, note),
  ...checkLanguage(DraftField.correctionNote.wire, note),
];

/// Runs every draft rule: limits, language, the source URL and grounding.
/// An empty list means the draft may go to the gate.
List<Finding> validateDraft(Draft draft, SourceRecord source) {
  final findings = <Finding>[];
  for (final MapEntry(key: field, value: text) in draft.text.entries) {
    findings
      ..addAll(checkFieldLimits(field, text))
      ..addAll(checkLanguage(field.wire, text));
  }
  findings.addAll(checkOmnibusHeadline(draft.headline));
  for (final entry in draft.glossary) {
    for (final (field, text) in [
      (DraftField.glossaryTerm, entry.term),
      (DraftField.glossaryDefinition, entry.definition),
    ]) {
      findings
        ..addAll(checkFieldLimits(field, text))
        ..addAll(checkLanguage(field.wire, text));
    }
  }
  if (draft.correctionNote case final note?) {
    findings.addAll(validateCorrectionNote(note));
  }
  findings
    ..addAll(checkPrimarySourceUrl(draft.primarySourceUrl, source.url))
    ..addAll(checkGrounding(draft.text, source.groundingText));
  return findings;
}

/// The app's defensive check on a published story: field lengths and
/// sentence counts only. The app drops a story that fails.
List<Finding> readerCheck(Story story) => [
  ...checkFieldLimits(DraftField.badge, story.badge),
  ...checkFieldLimits(DraftField.headline, story.headline),
  ...checkFieldLimits(DraftField.whyItMatters, story.whyItMatters),
  ...checkFieldLimits(DraftField.layerTwoBody, story.layerTwoBody),
  ...checkFieldLimits(DraftField.studyContext, story.studyContext),
  if (story.correctionNote case final note?)
    ...checkFieldLimits(DraftField.correctionNote, note),
];
