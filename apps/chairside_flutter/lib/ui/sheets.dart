import 'dart:async';

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../reader_controller.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'chairside_twin.dart';
import 'focus_ring.dart';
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

class _FocusAnchor extends StatelessWidget {
  const _FocusAnchor({required this.focusNode, required this.child});

  final FocusNode focusNode;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    skipTraversal: true,
    child: ListenableBuilder(
      listenable: focusNode,
      builder: (context, child) => FocusRing(
        isFocused: focusNode.hasFocus,
        radius: ChairsideTokens.radiusPaper,
        child: child!,
      ),
      child: child,
    ),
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
    final counts = controller.filterCounts;
    return ReaderSheet(
      title: AppCopy.filterTitle,
      closeLabel: AppCopy.filterDone(
        controller.stories.length,
        savedOnly: filter.savedOnly,
      ),
      children: [
        const _Paragraph(AppCopy.filterIntro, style: ChairsideType.note),
        CapsuleGroup(
          children: [
            Capsule(
              label: AppCopy.filterCount(AppCopy.filterAll, counts.all),
              semanticsLabel: AppCopy.filterCountAccessible(
                AppCopy.filterAll,
                counts.all,
              ),
              kind: ControlKind.toggle,
              isOn: filter.isEverything,
              onPressed: controller.showEverything,
            ),
            Capsule(
              label: AppCopy.filterCount(AppCopy.filterSaved, counts.saved),
              semanticsLabel: AppCopy.filterCountAccessible(
                AppCopy.filterSaved,
                counts.saved,
              ),
              kind: ControlKind.toggle,
              isOn: filter.savedOnly,
              onPressed: filter.savedOnly
                  ? controller.showEverything
                  : controller.showSavedOnly,
            ),
            for (final topic in CancerTag.values)
              Capsule(
                label: AppCopy.filterCount(topic.wire, counts.forTopic(topic)),
                semanticsLabel: AppCopy.filterCountAccessible(
                  topic.wire,
                  counts.forTopic(topic),
                ),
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

/// Inline confirmation shown before removing a saved story with a question
/// or from an earlier edition.
class RemovalConfirmation extends StatelessWidget {
  /// Creates an inline confirmation prompt.
  const RemovalConfirmation({
    required this.hasQuestion,
    required this.onKeep,
    required this.onConfirm,
    this.keepFocusNode,
    super.key,
  });

  /// Whether the saved story has a written private question.
  final bool hasQuestion;

  /// Keeps the story saved and closes the prompt.
  final VoidCallback onKeep;

  /// Confirms removing the story.
  final VoidCallback onConfirm;

  /// Optional focus node placed on the `Keep saved` button for focus handoff.
  final FocusNode? keepFocusNode;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderTheme.of(context).palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceM,
      children: [
        Semantics(
          liveRegion: true,
          child: _Paragraph(
            hasQuestion
                ? AppCopy.visitRemoveConfirmQuestion
                : AppCopy.visitRemoveConfirmPrior,
            style: ChairsideType.bodyStrong,
            color: palette.accentAttention,
          ),
        ),
        CapsuleGroup(
          children: [
            Capsule(
              label: AppCopy.visitKeepSaved,
              focusNode: keepFocusNode,
              onPressed: onKeep,
            ),
            Capsule(
              label: AppCopy.visitConfirmRemove,
              isAttention: true,
              onPressed: onConfirm,
            ),
          ],
        ),
      ],
    );
  }
}

/// Non-expiring inline undo bar shown after a saved story is removed.
class UndoRemovalBar extends StatelessWidget {
  /// Creates an inline undo bar.
  const UndoRemovalBar({
    required this.headline,
    required this.onUndo,
    super.key,
  });

  /// Headline of the removed story, used for the live-region announcement.
  final String headline;

  /// Restores the most recently removed saved story.
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    final label = Semantics(
      liveRegion: true,
      label: AppCopy.visitRemoved(headline),
      excludeSemantics: true,
      child: const _Paragraph(
        AppCopy.visitUndoNotice,
        style: ChairsideType.note,
      ),
    );
    final undoButton = Capsule(
      label: AppCopy.visitUndo,
      onPressed: () {
        final view = View.of(context);
        final direction = Directionality.of(context);
        onUndo();
        unawaited(
          SemanticsService.sendAnnouncement(
            view,
            AppCopy.visitRestored(headline),
            direction,
          ),
        );
      },
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.inset,
        borderRadius: BorderRadius.circular(ChairsideTokens.radiusPaper),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ChairsideTokens.spaceL,
          vertical: ChairsideTokens.spaceM,
        ),
        child: theme.stacksRows
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: ChairsideTokens.spaceS,
                children: [label, undoButton],
              )
            : Row(
                spacing: ChairsideTokens.spaceM,
                children: [
                  Expanded(child: label),
                  undoButton,
                ],
              ),
      ),
    );
  }
}

/// Pinned inline undo bar shared by story, notice, and resting pages.
///
/// Observes only [ReaderAspect.lastRemoved] so unrelated page subtrees do not
/// rebuild when the undo state changes, and hides while typing or while a modal
/// sheet covers the route.
class InlineUndoBar extends StatelessWidget {
  /// Creates a pinned inline undo bar with optional [padding] applied only
  /// when visible.
  const InlineUndoBar({
    this.isVisible = true,
    this.padding = EdgeInsets.zero,
    this.onAfterUndo,
    super.key,
  });

  /// Whether the bar may appear (false while typing or while a sheet is open).
  final bool isVisible;

  /// Outer padding around the bar when visible.
  final EdgeInsetsGeometry padding;

  /// Optional callback run right after undo restores the removed story.
  final VoidCallback? onAfterUndo;

  @override
  Widget build(BuildContext context) {
    if (!isVisible || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return const SizedBox.shrink();
    }
    final controller = ReaderScope.of(
      context,
      aspect: ReaderAspect.lastRemoved,
    );
    final lastRemoved = controller.lastRemoved;
    if (lastRemoved == null) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: UndoRemovalBar(
        key: ValueKey('undo:${lastRemoved.saved.story.id}'),
        headline: lastRemoved.saved.story.headline,
        onUndo: () {
          controller.undoRemove();
          onAfterUndo?.call();
        },
      ),
    );
  }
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
  final _keepFocusNodes = <String, FocusNode>{};
  final _removeFocusNodes = <String, FocusNode>{};
  final _confirmingIds = <String>{};
  var _focusHandoff = 0;

  FocusNode _focusNodeFor(String storyId) => _storyFocusNodes.putIfAbsent(
    storyId,
    () => FocusNode(debugLabel: 'story:$storyId'),
  );

  FocusNode _keepFocusNodeFor(String storyId) => _keepFocusNodes.putIfAbsent(
    storyId,
    () => FocusNode(debugLabel: 'keep:$storyId'),
  );

  FocusNode _removeFocusNodeFor(String storyId) => _removeFocusNodes
      .putIfAbsent(storyId, () => FocusNode(debugLabel: 'remove:$storyId'));

  void _handoffFocus(FocusNode? Function() target) {
    final handoff = ++_focusHandoff;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focusHandoff != handoff) return;
      final node = target();
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
      }
    });
  }

  void _requestRemove(
    ReaderController controller,
    List<SavedStory> savedStories,
    int index,
  ) {
    final storyId = savedStories[index].story.id;
    if (controller.state.needsRemovalConfirmation(storyId)) {
      setState(() => _confirmingIds.add(storyId));
      _handoffFocus(
        () => _confirmingIds.contains(storyId)
            ? _keepFocusNodeFor(storyId)
            : null,
      );
      return;
    }
    _confirmRemove(controller, savedStories, index);
  }

  void _keepSaved(String storyId) {
    setState(() => _confirmingIds.remove(storyId));
    _handoffFocus(
      () => _removeFocusNodes[storyId] ?? _storyFocusNodes[storyId],
    );
  }

  void _confirmRemove(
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
    setState(() => _confirmingIds.remove(story.id));
    controller.toggleSave(story.id, origin: RemovalOrigin.visitPrep);
    _handoffFocus(
      () =>
          nextStoryId == null ? _emptyFocusNode : _storyFocusNodes[nextStoryId],
    );
  }

  void _undoRemove(ReaderController controller) {
    final restoredId = controller.lastRemoved?.saved.story.id;
    controller.undoRemove();
    if (restoredId != null) {
      _handoffFocus(() => _focusNodeFor(restoredId));
    }
  }

  @override
  void dispose() {
    _emptyFocusNode.dispose();
    for (final node in _storyFocusNodes.values) {
      node.dispose();
    }
    _storyFocusNodes.clear();
    for (final node in _keepFocusNodes.values) {
      node.dispose();
    }
    _keepFocusNodes.clear();
    for (final node in _removeFocusNodes.values) {
      node.dispose();
    }
    _removeFocusNodes.clear();
    super.dispose();
  }

  static const _lazyThreshold = 3;

  Widget _buildSavedStory(
    BuildContext context,
    ReaderController controller,
    List<SavedStory> savedStories,
    int index,
    SavedStory saved,
  ) => _SavedStory(
    key: ValueKey(saved.story.id),
    story: saved.story,
    savedOn: saved.savedOn,
    isRetracted: saved.isRetracted,
    isConfirmingRemoval: _confirmingIds.contains(saved.story.id),
    controller: controller,
    headingFocusNode: _focusNodeFor(saved.story.id),
    keepFocusNode: _keepFocusNodeFor(saved.story.id),
    removeFocusNode: _removeFocusNodeFor(saved.story.id),
    onReadStory: () {
      if (widget.onJumpToStory case final jump?) {
        jump(saved.story.id);
      } else {
        controller.jumpToStory(saved.story.id);
        Navigator.of(context).maybePop();
      }
    },
    onRemove: () => _requestRemove(controller, savedStories, index),
    onKeepSaved: () => _keepSaved(saved.story.id),
    onConfirmRemove: () => _confirmRemove(controller, savedStories, index),
  );

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context, aspect: ReaderAspect.savedList);
    final savedStories = controller.state.saved;
    final lastRemoved = controller.lastRemoved;
    final undoBar = lastRemoved == null
        ? null
        : UndoRemovalBar(
            key: ValueKey('undo:${lastRemoved.saved.story.id}'),
            headline: lastRemoved.saved.story.headline,
            onUndo: () => _undoRemove(controller),
          );
    if (savedStories.length > _lazyThreshold) {
      const storiesStart = 1;
      final noteIndex = storiesStart + savedStories.length;
      final actionsIndex = noteIndex + 1;
      return ReaderSheet.builder(
        title: AppCopy.visitTitle,
        footer: undoBar,
        itemCount: actionsIndex + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return const _Paragraph(
              AppCopy.visitIntro,
              style: ChairsideType.note,
            );
          }
          if (index == noteIndex) return const _VisitNoteField();
          if (index == actionsIndex) return const _VisitPrepActions();
          final storyIndex = index - storiesStart;
          return _buildSavedStory(
            context,
            controller,
            savedStories,
            storyIndex,
            savedStories[storyIndex],
          );
        },
      );
    }
    return ReaderSheet(
      title: AppCopy.visitTitle,
      footer: undoBar,
      children: [
        const _Paragraph(AppCopy.visitIntro, style: ChairsideType.note),
        if (savedStories.isEmpty)
          _FocusAnchor(
            focusNode: _emptyFocusNode,
            child: const _Paragraph(AppCopy.visitEmpty),
          ),
        for (final (index, saved) in savedStories.indexed)
          _buildSavedStory(context, controller, savedStories, index, saved),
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
      showsCount: true,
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
    final hasExport = controller.hasVisitPrepExport;
    final hasRetracted = controller.hasRetractedSaved;
    if (!hasExport && !hasRetracted) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceM,
      children: [
        if (hasRetracted)
          _Paragraph(
            hasExport
                ? AppCopy.visitRetractedExcluded
                : AppCopy.visitRetractedOnly,
            style: ChairsideType.note,
          ),
        if (hasExport)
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
  const _SavedStory({
    required this.story,
    required this.savedOn,
    required this.isRetracted,
    required this.isConfirmingRemoval,
    required this.controller,
    required this.headingFocusNode,
    required this.keepFocusNode,
    required this.removeFocusNode,
    required this.onReadStory,
    required this.onRemove,
    required this.onKeepSaved,
    required this.onConfirmRemove,
    super.key,
  });

  final Story story;
  final CalendarDate savedOn;
  final bool isRetracted;
  final bool isConfirmingRemoval;
  final ReaderController controller;
  final FocusNode headingFocusNode;
  final FocusNode keepFocusNode;
  final FocusNode removeFocusNode;
  final VoidCallback onReadStory;
  final VoidCallback onRemove;
  final VoidCallback onKeepSaved;
  final VoidCallback onConfirmRemove;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderTheme.of(context).palette;
    final question = controller.state.savedStory(story.id)?.question ?? '';
    final hasQuestion = question.isNotEmpty;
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
                _FocusAnchor(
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
            if (isRetracted) ...[
              if (hasQuestion) RetractedQuestionBlock(question: question),
            ] else
              _SavedStoryQuestion(storyId: story.id, headline: story.headline),
            if (isConfirmingRemoval)
              RemovalConfirmation(
                hasQuestion: hasQuestion,
                keepFocusNode: keepFocusNode,
                onKeep: onKeepSaved,
                onConfirm: onConfirmRemove,
              )
            else
              CapsuleGroup(
                children: [
                  Capsule(
                    label: AppCopy.visitReadStory,
                    semanticsLabel: AppCopy.visitReadStoryLabel(story.headline),
                    onPressed: onReadStory,
                  ),
                  Capsule(
                    label: AppCopy.sourceLink,
                    semanticsLabel: AppCopy.visitSourceLinkLabel(
                      story.headline,
                    ),
                    kind: ControlKind.link,
                    hint: AppCopy.sourceLinkHint,
                    onPressed: () =>
                        controller.device.openLink(story.primarySource.url),
                  ),
                  Capsule(
                    label: AppCopy.visitRemove,
                    semanticsLabel: AppCopy.visitRemoveStory(story.headline),
                    focusNode: removeFocusNode,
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
