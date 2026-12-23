import 'package:meta/meta.dart';

import '../model/story.dart';

/// The words of a story before it is approved.
@immutable
final class StoryDraft {
  /// Creates a draft.
  const StoryDraft({
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.keyTakeaways,
    required this.howItWorks,
    required this.whatsMissing,
    required this.glossary,
    required this.sourceUrl,
    this.correctionNote,
  });

  /// The words of a published [story], so it can be checked again.
  factory StoryDraft.fromStory(Story story) => StoryDraft(
    badge: story.badge,
    headline: story.headline,
    whyItMatters: story.whyItMatters,
    keyTakeaways: story.keyTakeaways,
    howItWorks: story.howItWorks,
    whatsMissing: story.whatsMissing,
    glossary: story.glossary,
    sourceUrl: story.primarySource.url,
    correctionNote: story.correctionNote,
  );

  /// The evidence label and topic.
  final String badge;

  /// One sentence that states the finding.
  final String headline;

  /// The first-layer paragraph.
  final String whyItMatters;

  /// The bold-lead bullets.
  final List<Takeaway> keyTakeaways;

  /// The second-layer explanation.
  final String howItWorks;

  /// Study size, side effects, and what is not yet known.
  final String whatsMissing;

  /// Plain meanings for clinical words.
  final List<GlossaryItem> glossary;

  /// The link shown to readers.
  final String sourceUrl;

  /// A correction, once one has been made.
  final String? correctionNote;

  /// Every field that makes claims about the study, by wire name.
  Map<String, String> get claimFields => {
    'badge': badge,
    'headline': headline,
    'why_it_matters': whyItMatters,
    for (final (index, item) in keyTakeaways.indexed)
      'key_takeaways[$index].text': item.text,
    'how_it_works': howItWorks,
    'whats_missing': whatsMissing,
    for (final (index, item) in glossary.indexed)
      'glossary[$index].definition': item.definition,
  };

  /// Every field with words that readers see, by wire name.
  Map<String, String> get allFields => {
    ...claimFields,
    for (final (index, item) in keyTakeaways.indexed)
      'key_takeaways[$index].label': item.label,
    for (final (index, item) in glossary.indexed)
      'glossary[$index].term': item.term,
    'correction_note': ?correctionNote,
  };
}
