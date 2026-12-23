import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../reader_controller.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'chairside_twin.dart';
import 'pressable.dart';
import 'question_field.dart';
import 'reader_sheet.dart';

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text, {this.style = ChairsideType.body, this.color});

  final String text;
  final TextStyle style;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: ReaderTheme.of(context).text(style, color: color));
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    headingLevel: 2,
    child: WholeWords(text, style: ChairsideType.bodyStrong),
  );
}

/// Chooses which topics to see.
class FilterSheet extends StatelessWidget {
  /// Creates the sheet.
  const FilterSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context);
    final filter = controller.state.filter;
    return ReaderSheet(
      title: AppCopy.filterTitle,
      children: [
        const _Paragraph(AppCopy.filterIntro, style: ChairsideType.note),
        CapsuleGroup(
          children: [
            Capsule(
              label: AppCopy.filterAll,
              kind: ControlKind.toggle,
              isOn: filter.isEverything,
              onPressed: controller.showEverything,
            ),
            Capsule(
              label: AppCopy.filterSaved,
              kind: ControlKind.toggle,
              isOn: filter.savedOnly,
              onPressed: filter.savedOnly
                  ? controller.showEverything
                  : controller.showSavedOnly,
            ),
            for (final topic in CancerTag.values)
              Capsule(
                label: topic.wire,
                kind: ControlKind.toggle,
                isOn: filter.topics.contains(topic),
                onPressed: () => controller.toggleTopic(topic),
              ),
          ],
        ),
      ],
    );
  }
}

/// Changes the look, the text size, and the side of the main button.
class ComfortSheet extends StatelessWidget {
  /// Creates the sheet.
  const ComfortSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context);
    final ComfortPreferences(:look, :textSize, :thumbSide) =
        controller.state.comfort;
    return ReaderSheet(
      title: AppCopy.comfortTitle,
      children: [
        _Choices(
          title: AppCopy.comfortLook,
          chosen: look,
          names: const {
            ReaderLook.match: AppCopy.lookMatch,
            ReaderLook.daylight: AppCopy.lookDaylight,
            ReaderLook.evening: AppCopy.lookEvening,
          },
          onChoose: (look) => controller.updateComfort(look: look),
        ),
        _Choices(
          title: AppCopy.comfortText,
          chosen: textSize,
          names: const {
            ComfortSize.standard: AppCopy.textStandard,
            ComfortSize.larger: AppCopy.textLarger,
            ComfortSize.largest: AppCopy.textLargest,
          },
          onChoose: (size) => controller.updateComfort(textSize: size),
        ),
        _Choices(
          title: AppCopy.comfortHand,
          chosen: thumbSide,
          names: const {
            ThumbSide.right: AppCopy.handRight,
            ThumbSide.left: AppCopy.handLeft,
          },
          onChoose: (side) => controller.updateComfort(thumbSide: side),
        ),
      ],
    );
  }
}

/// One question with one answer.
class _Choices<T extends Object> extends StatelessWidget {
  const _Choices({
    required this.title,
    required this.chosen,
    required this.names,
    required this.onChoose,
  });

  final String title;
  final T chosen;
  final Map<T, String> names;
  final ValueChanged<T> onChoose;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ChairsideTokens.spaceS,
    children: [
      _Heading(title),
      CapsuleGroup(
        children: [
          for (final MapEntry(key: value, value: name) in names.entries)
            Capsule(
              label: name,
              kind: ControlKind.choice,
              isOn: value == chosen,
              onPressed: () => onChoose(value),
            ),
        ],
      ),
    ],
  );
}

/// Saved stories, private questions, and a note for the next visit.
class VisitPrepSheet extends StatelessWidget {
  /// Creates the sheet.
  const VisitPrepSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context);
    final state = controller.state;
    return ReaderSheet(
      title: AppCopy.visitTitle,
      children: [
        const _Paragraph(AppCopy.visitIntro, style: ChairsideType.note),
        if (state.saved.isEmpty) const _Paragraph(AppCopy.visitEmpty),
        for (final saved in state.saved)
          _SavedStory(
            key: ValueKey(saved.story.id),
            saved: saved,
            controller: controller,
          ),
        PrivateField(
          label: AppCopy.visitNoteLabel,
          text: state.visitNote,
          limit: maxVisitNoteLength,
          onChanged: controller.updateVisitNote,
        ),
        if (state.saved.isNotEmpty || state.visitNote.isNotEmpty)
          CapsuleGroup(
            children: [
              Capsule(
                label: AppCopy.visitShare,
                onPressed: controller.shareVisitPrep,
              ),
              Capsule(
                label: AppCopy.visitPrint,
                onPressed: controller.printVisitPrep,
              ),
            ],
          ),
      ],
    );
  }
}

class _SavedStory extends StatelessWidget {
  const _SavedStory({required this.saved, required this.controller, super.key});

  final SavedStory saved;
  final ReaderController controller;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderTheme.of(context).palette;
    final story = saved.story;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.inset,
        borderRadius: BorderRadius.circular(ChairsideTokens.radiusPaper),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ChairsideTokens.spaceL),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ChairsideTokens.spaceM,
          children: [
            _Heading(story.headline),
            _Paragraph(
              story.badgeLine,
              style: ChairsideType.badge,
              color: palette.secondaryText,
            ),
            if (saved.isRetracted)
              _Paragraph(
                AppCopy.retractedSaved,
                style: ChairsideType.bodyStrong,
                color: palette.accentAttention,
              ),
            PrivateField(
              label: AppCopy.privateNoteLabel,
              text: saved.question,
              limit: maxQuestionLength,
              showsCount: true,
              onChanged: (text) => controller.updateQuestion(story.id, text),
            ),
            CapsuleGroup(
              children: [
                Capsule(
                  label: AppCopy.visitRemove,
                  onPressed: () => controller.toggleSave(story.id),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What Chairside is, how a story is made, and where to read more.
class AboutSheet extends StatelessWidget {
  /// Creates the sheet.
  const AboutSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final device = ReaderScope.of(context).device;
    return ReaderSheet(
      title: AppCopy.aboutTitle,
      children: [
        for (final text in const [
          AppCopy.aboutWhat,
          AppCopy.aboutMethod,
          AppCopy.aboutPeople,
          AppCopy.aboutPrivacy,
          AppCopy.aboutReminder,
        ])
          _Paragraph(text),
        CapsuleGroup(
          children: [
            for (final (label, url) in const [
              (AppCopy.aboutMethodLink, AppLinks.methodUrl),
              (AppCopy.aboutCorrectionsLink, AppLinks.correctionsUrl),
              (AppCopy.aboutPrivacyLink, AppLinks.privacyUrl),
              (AppCopy.aboutReport, 'mailto:${AppLinks.reportEmail}'),
            ])
              Capsule(
                label: label,
                kind: ControlKind.link,
                hint: url.startsWith('http') ? AppCopy.sourceLinkHint : null,
                onPressed: () => device.openLink(url),
              ),
          ],
        ),
      ],
    );
  }
}

/// What one word means.
class GlossarySheet extends StatelessWidget {
  /// Creates the sheet for [item].
  const GlossarySheet(this.item, {super.key});

  /// The word and its meaning.
  final GlossaryItem item;

  @override
  Widget build(BuildContext context) =>
      ReaderSheet(title: item.term, children: [_Paragraph(item.definition)]);
}
