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
import 'story_sheet.dart';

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
    final controller = ReaderScope.of(context, aspect: ReaderAspect.filter);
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
    final controller = ReaderScope.of(context, aspect: ReaderAspect.comfort);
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
class VisitPrepSheet extends StatefulWidget {
  /// Creates the sheet.
  const VisitPrepSheet({this.onJumpToStory, super.key});

  /// Dismisses the sheet and opens the saved story with this id in the deck.
  final ValueChanged<String>? onJumpToStory;

  @override
  State<VisitPrepSheet> createState() => _VisitPrepSheetState();
}

class _VisitPrepSheetState extends State<VisitPrepSheet> {
  final _emptyFocusNode = FocusNode(debugLabel: 'visitEmpty');
  final _storyFocusNodes = <String, FocusNode>{};
  String? _removalNotice;
  var _removalCount = 0;

  FocusNode _focusNodeFor(String storyId) => _storyFocusNodes.putIfAbsent(
    storyId,
    () => FocusNode(debugLabel: 'story:$storyId'),
  );

  void _removeStory(
    ReaderController controller,
    List<SavedStory> savedStories,
    int index,
  ) {
    final story = savedStories[index].story;
    final remaining = [
      for (final item in savedStories)
        if (item.story.id != story.id) item,
    ];
    final nextStoryId = remaining.isEmpty
        ? null
        : remaining[index < remaining.length ? index : remaining.length - 1]
              .story
              .id;
    setState(() {
      _removalCount++;
      _removalNotice = AppCopy.visitRemoved(story.headline);
    });
    controller.toggleSave(story.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = nextStoryId == null
          ? _emptyFocusNode
          : _storyFocusNodes[nextStoryId];
      if (target != null && target.canRequestFocus) {
        target.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _emptyFocusNode.dispose();
    for (final node in _storyFocusNodes.values) {
      node.dispose();
    }
    _storyFocusNodes.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context, aspect: ReaderAspect.savedList);
    final savedStories = controller.state.saved;
    return ReaderSheet(
      title: AppCopy.visitTitle,
      children: [
        const _Paragraph(AppCopy.visitIntro, style: ChairsideType.note),
        if (_removalNotice case final notice?)
          Semantics(
            key: ValueKey(_removalCount),
            liveRegion: true,
            child: _Paragraph(notice, style: ChairsideType.note),
          ),
        if (savedStories.isEmpty)
          Focus(
            focusNode: _emptyFocusNode,
            child: const _Paragraph(AppCopy.visitEmpty),
          ),
        for (final (index, saved) in savedStories.indexed)
          _SavedStory(
            key: ValueKey(saved.story.id),
            story: saved.story,
            savedOn: saved.savedOn,
            isRetracted: saved.isRetracted,
            controller: controller,
            headingFocusNode: _focusNodeFor(saved.story.id),
            onReadStory: () {
              if (widget.onJumpToStory case final jump?) {
                jump(saved.story.id);
              } else {
                controller.jumpToStory(saved.story.id);
                Navigator.of(context).maybePop();
              }
            },
            onRemove: () => _removeStory(controller, savedStories, index),
          ),
        const _VisitNoteField(),
        const _VisitPrepActions(),
      ],
    );
  }
}

class _VisitNoteField extends StatelessWidget {
  const _VisitNoteField();

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context, aspect: ReaderAspect.visitNote);
    return PrivateField(
      label: AppCopy.visitNoteLabel,
      text: controller.state.visitNote,
      limit: maxVisitNoteLength,
      onChanged: controller.updateVisitNote,
    );
  }
}

class _VisitPrepActions extends StatelessWidget {
  const _VisitPrepActions();

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(
      context,
      aspect: ReaderAspect.visitPrepActions,
    );
    final state = controller.state;
    if (state.saved.isEmpty && state.visitNote.isEmpty) {
      return const SizedBox.shrink();
    }
    return CapsuleGroup(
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
    );
  }
}

class _SavedStory extends StatelessWidget {
  const _SavedStory({
    required this.story,
    required this.savedOn,
    required this.isRetracted,
    required this.controller,
    required this.headingFocusNode,
    required this.onReadStory,
    required this.onRemove,
    super.key,
  });

  final Story story;
  final CalendarDate savedOn;
  final bool isRetracted;
  final ReaderController controller;
  final FocusNode headingFocusNode;
  final VoidCallback onReadStory;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderTheme.of(context).palette;
    final metaLine =
        '${story.badgeLine}\u00A0· '
        '${AppCopy.visitSaved(formatLongDate(savedOn))}';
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: ChairsideTokens.spaceXs,
              children: [
                Focus(
                  focusNode: headingFocusNode,
                  child: _Heading(story.headline),
                ),
                _Paragraph(
                  metaLine,
                  style: ChairsideType.badge,
                  color: palette.secondaryText,
                ),
                _Paragraph(
                  formatSourceCitation(
                    story.primarySource,
                    nonBreakingDots: true,
                  ),
                  style: ChairsideType.caption,
                  color: palette.secondaryText,
                ),
              ],
            ),
            if (isRetracted)
              _Paragraph(
                AppCopy.retractedSaved,
                style: ChairsideType.bodyStrong,
                color: palette.accentAttention,
              ),
            if (story.correctionNote case final note? when note.isNotEmpty)
              BoldLead(
                AppCopy.correctionLabel,
                note,
                leadColor: palette.accentAttention,
              ),
            _SavedStoryQuestion(storyId: story.id, headline: story.headline),
            CapsuleGroup(
              children: [
                Capsule(
                  label: AppCopy.visitReadStory,
                  semanticsLabel: AppCopy.visitReadStoryLabel(story.headline),
                  onPressed: onReadStory,
                ),
                Capsule(
                  label: AppCopy.sourceLink,
                  kind: ControlKind.link,
                  hint: AppCopy.sourceLinkHint,
                  onPressed: () =>
                      controller.device.openLink(story.primarySource.url),
                ),
                Capsule(
                  label: AppCopy.visitRemove,
                  semanticsLabel: AppCopy.visitRemoveStory(story.headline),
                  onPressed: onRemove,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedStoryQuestion extends StatelessWidget {
  const _SavedStoryQuestion({required this.storyId, required this.headline});

  final String storyId;
  final String headline;

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(
      context,
      aspect: ReaderAspect.storyQuestion(storyId),
    );
    final question = controller.state.savedStory(storyId)?.question ?? '';
    return PrivateField(
      label: AppCopy.privateNoteLabel,
      semanticsLabel: AppCopy.visitQuestionLabel(headline),
      text: question,
      limit: maxQuestionLength,
      showsCount: true,
      onChanged: (text) => controller.updateQuestion(storyId, text),
    );
  }
}

/// What Chairside is, how a story is made, and where to read more.
class AboutSheet extends StatelessWidget {
  /// Creates the sheet.
  const AboutSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final device = ReaderScope.read(context).device;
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
