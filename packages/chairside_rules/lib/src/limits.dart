/// Field limits from docs/editorial-rules.md.
library;

import 'package:chairside_model/chairside_model.dart';

import 'findings.dart';
import 'text.dart';

/// The text fields of a draft, with their JSON names.
enum DraftField {
  badge('badge', maxWords: 12),
  headline('headline', maxWords: 24, maxSentences: 1),
  whyItMatters('why_it_matters', maxWords: 100, maxSentences: 4),
  layerTwoBody('layer_two_body', maxWords: 160, maxSentences: 6),
  studyContext('study_context', maxWords: 140, maxSentences: 5),
  correctionNote('correction_note', maxWords: 80),
  glossaryTerm('glossary.term'),
  glossaryDefinition('glossary.definition');

  const DraftField(this.wire, {this.maxWords, this.maxSentences});

  final String wire;
  final int? maxWords;

  /// For the headline, 1 means exactly one sentence: a present field always
  /// has at least one.
  final int? maxSentences;

  /// The fields a reader sees on every story, grounded against the source.
  static const List<DraftField> storyText = [
    badge,
    headline,
    whyItMatters,
    layerTwoBody,
    studyContext,
  ];
}

/// The most characters in a reader's question for their oncologist.
const int readerQuestionMaxCharacters = AppCopy.questionMaxCharacters;

/// Checks that [text] is present and within the limits for [field].
List<Finding> checkFieldLimits(DraftField field, String text) {
  if (text.trim().isEmpty) {
    return [Finding(RuleId.requiredField, field.wire, 'is empty')];
  }
  final findings = <Finding>[];
  final words = countWords(text);
  if (field.maxWords case final max? when words > max) {
    findings.add(
      Finding(
        RuleId.wordLimit,
        field.wire,
        'has $words words; the limit is $max',
      ),
    );
  }
  final sentences = splitSentences(text).length;
  if (field.maxSentences case final max? when sentences > max) {
    findings.add(
      Finding(
        RuleId.sentenceLimit,
        field.wire,
        max == 1
            ? 'must be exactly one sentence; found $sentences'
            : 'has $sentences sentences; the limit is $max',
      ),
    );
  }
  return findings;
}

/// Checks a reader's question (app only).
List<Finding> checkReaderQuestion(String text) {
  final length = countCharacters(text);
  if (length <= readerQuestionMaxCharacters) return const [];
  return [
    Finding(
      RuleId.questionLength,
      'question',
      'has $length characters; the limit is $readerQuestionMaxCharacters',
    ),
  ];
}
