import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../reader_controller.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'chairside_twin.dart';
import 'pressable.dart';

/// The second layer of a story, folded away until the reader wants it.
class StudyNotes extends StatelessWidget {
  /// Creates the notes of [story].
  const StudyNotes({
    required this.story,
    required this.controller,
    required this.onOpenWord,
    super.key,
  });

  /// The story.
  final Story story;

  /// Knows whether the notes are open.
  final ReaderController controller;

  /// Opens the meaning of a word.
  final ValueChanged<GlossaryItem> onOpenWord;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final isOpen = ReaderScope.of(
      context,
      aspect: ReaderAspect.storyNotes(story.id),
    ).hasOpenNotes(story.id);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Capsule(
          label: AppCopy.layerTwoToggle,
          kind: ControlKind.disclosure,
          isOn: isOpen,
          onPressed: () => controller.toggleNotes(story.id),
        ),
        if (isOpen) ..._notes(theme),
      ],
    );
    if (theme.reduceMotion) return body;
    return AnimatedSize(
      duration: theme.duration(MotionToken.unfold),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: body,
    );
  }

  List<Widget> _notes(ReaderThemeData theme) {
    final source = story.primarySource;
    Widget body(String text) =>
        Text(text, style: theme.text(ChairsideType.body));
    Widget small(String text) => Text(
      text,
      style: theme.text(
        ChairsideType.caption,
        color: theme.palette.secondaryText,
      ),
    );
    return [
      const _Heading(AppCopy.howItWorks),
      body(story.howItWorks),
      const _Heading(AppCopy.whatsMissing),
      body(story.whatsMissing),
      if (story.glossary.isNotEmpty) ...[
        const _Heading(AppCopy.glossaryHeading),
        const SizedBox(height: ChairsideTokens.spaceS),
        CapsuleGroup(
          children: [
            for (final item in story.glossary)
              Capsule(
                label: item.term,
                hint: AppCopy.glossaryHint,
                onPressed: () => onOpenWord(item),
              ),
          ],
        ),
      ],
      const _Heading(AppCopy.sourceHeading),
      body(source.title),
      const SizedBox(height: ChairsideTokens.spaceXs),
      small(
        '${source.publisher}. '
        '${AppCopy.published(formatLongDate(source.publishedOn))}.',
      ),
      if (source.credit case final credit?) small(credit),
      const SizedBox(height: ChairsideTokens.spaceM),
      CapsuleGroup(
        children: [
          Capsule(
            label: AppCopy.sourceLink,
            kind: ControlKind.link,
            hint: AppCopy.sourceLinkHint,
            onPressed: () => controller.device.openLink(source.url),
          ),
        ],
      ),
      const SizedBox(height: ChairsideTokens.spaceXl),
      small(auditLine(story.audit)),
    ];
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      top: ChairsideTokens.spaceXxl,
      bottom: ChairsideTokens.spaceXs,
    ),
    child: Semantics(
      header: true,
      headingLevel: 3,
      child: WholeWords(text, style: ChairsideType.bodyStrong),
    ),
  );
}
