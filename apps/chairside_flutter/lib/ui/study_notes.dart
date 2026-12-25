import 'dart:math' as math;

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
  const StudyNotes({required this.story, required this.controller, super.key});

  /// The story.
  final Story story;

  /// Knows whether the notes are open.
  final ReaderController controller;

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
      const _Heading(AppCopy.sourceHeading),
      body(source.title),
      const SizedBox(height: ChairsideTokens.spaceXs),
      _CitationLine(formatSourceCitation(source, nonBreakingDots: true)),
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

class _CitationLine extends StatelessWidget {
  const _CitationLine(this.text);

  final String text;

  static final _dotToken = RegExp(r'\S+\u00A0·');

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final full = theme.text(
      ChairsideType.caption,
      color: theme.palette.secondaryText,
    );
    if (theme.scale <= ChairsideTokens.textScale.fitFloor) {
      return Text(text, style: full);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.maxWidth.isFinite) return Text(text, style: full);
        final widest = [
          for (final match in _dotToken.allMatches(text))
            measureText(match[0]!, full).width,
        ].fold<double>(0, math.max);
        if (widest <= constraints.maxWidth) return Text(text, style: full);
        final size = ChairsideTokens.textScale.fittedSize(
          ChairsideType.caption.fontSize!,
          scale: theme.scale,
          word: widest,
          room: constraints.maxWidth,
        );
        return Text(
          text,
          style: theme.text(
            ChairsideType.caption,
            color: theme.palette.secondaryText,
            size: size,
          ),
        );
      },
    );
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
