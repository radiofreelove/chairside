import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../reader_controller.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'chairside_twin.dart';
import 'panes.dart';
import 'pressable.dart';
import 'question_field.dart';
import 'sheets.dart';
import 'study_notes.dart';

/// One story: what happened, what it means, and what to do with it.
class StorySheet extends StatefulWidget {
  /// Creates the sheet for [story].
  const StorySheet({
    required this.story,
    required this.controller,
    required this.onOpenWord,
    super.key,
  });

  /// Finds the headline.
  static const headlineKey = Key('headline');

  /// The story.
  final Story story;

  /// What the reader has done with it.
  final ReaderController controller;

  /// Opens the meaning of a word.
  final ValueChanged<GlossaryItem> onOpenWord;

  @override
  State<StorySheet> createState() => _StorySheetState();
}

class _StorySheetState extends State<StorySheet> {
  final _saveFocusNode = FocusNode(debugLabel: 'storySave');

  @override
  void dispose() {
    _saveFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final StorySheet(:story, :controller, :onOpenWord) = widget;
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    final certainty = evidenceCertainty(
      story.evidenceStage,
      pathway: story.approvalPathway,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Inside(
          top: ChairsideTokens.spaceXxl,
          child: WholeWords(
            story.badgeLine,
            style: ChairsideType.badge,
            color: palette.secondaryText,
          ),
        ),
        Inside(
          top: ChairsideTokens.spaceM,
          child: Semantics(
            header: true,
            headingLevel: 2,
            child: WholeWords(
              story.headline,
              key: StorySheet.headlineKey,
              style: ChairsideType.headline,
            ),
          ),
        ),
        Inside(
          top: ChairsideTokens.spaceL,
          child: Wrap(
            spacing: ChairsideTokens.spaceM,
            runSpacing: ChairsideTokens.spaceXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              EvidenceSteps(certainty),
              Text(
                AppCopy.evidenceStep(
                  certainty.label,
                  certainty.steps,
                  EvidenceCertainty.maxSteps,
                ),
                style: theme.text(
                  ChairsideType.note,
                  color: palette.secondaryText,
                ),
              ),
            ],
          ),
        ),
        _RetractionBanner(storyId: story.id),
        if (story.correctionNote case final note?)
          Inside(
            top: ChairsideTokens.spaceL,
            child: BoldLead(
              AppCopy.correctionLabel,
              note,
              leadColor: palette.accentAttention,
            ),
          ),
        Inside(
          top: ChairsideTokens.spaceL,
          child: Text(
            story.whyItMatters,
            style: theme.text(ChairsideType.lead),
          ),
        ),
        if (findComparison(story.whyItMatters) case final numbers?)
          Padding(
            padding: const EdgeInsets.only(top: ChairsideTokens.spaceXl),
            child: ShadedPart(child: ComparisonBars(numbers)),
          ),
        for (final (index, item) in story.keyTakeaways.indexed)
          Inside(
            top: index == 0 ? ChairsideTokens.spaceXl : ChairsideTokens.spaceM,
            child: BoldLead(item.label, item.text),
          ),
        if (story.glossary.isNotEmpty) ...[
          Inside(
            top: ChairsideTokens.spaceXxl,
            child: Semantics(
              header: true,
              headingLevel: 3,
              child: const WholeWords(
                AppCopy.glossaryHeading,
                style: ChairsideType.bodyStrong,
              ),
            ),
          ),
          Inside(
            top: ChairsideTokens.spaceM,
            child: CapsuleGroup(
              children: [
                for (final item in story.glossary)
                  Capsule(
                    label: item.term,
                    hint: AppCopy.glossaryHint,
                    onPressed: () => onOpenWord(item),
                  ),
              ],
            ),
          ),
        ],
        Inside(
          top: ChairsideTokens.spaceXxl,
          child: _StoryActions(story: story, saveFocusNode: _saveFocusNode),
        ),
        _StoryQuestion(storyId: story.id),
        Padding(
          padding: const EdgeInsets.only(top: ChairsideTokens.spaceXxl),
          child: ShadedPart(
            child: StudyNotes(story: story, controller: controller),
          ),
        ),
        Inside(
          top: ChairsideTokens.spaceXl,
          child: Text(
            AppCopy.verificationFooter,
            style: theme.text(
              ChairsideType.caption,
              color: palette.secondaryText,
            ),
          ),
        ),
      ],
    );
  }
}

class _RetractionBanner extends StatelessWidget {
  const _RetractionBanner({required this.storyId});

  final String storyId;

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(
      context,
      aspect: ReaderAspect.storyControls(storyId),
    );
    if (!(controller.state.savedStory(storyId)?.isRetracted ?? false)) {
      return const SizedBox.shrink();
    }
    final theme = ReaderTheme.of(context);
    return Inside(
      top: ChairsideTokens.spaceL,
      child: Text(
        AppCopy.retractedSaved,
        style: theme.text(
          ChairsideType.bodyStrong,
          color: theme.palette.accentAttention,
        ),
      ),
    );
  }
}

class _StoryActions extends StatefulWidget {
  const _StoryActions({required this.story, required this.saveFocusNode});

  final Story story;
  final FocusNode saveFocusNode;

  @override
  State<_StoryActions> createState() => _StoryActionsState();
}

class _StoryActionsState extends State<_StoryActions> {
  final _keepFocusNode = FocusNode(debugLabel: 'storyKeepSaved');
  var _confirmingRemoval = false;
  var _focusHandoff = 0;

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

  @override
  void didUpdateWidget(_StoryActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.story.id != widget.story.id) {
      _confirmingRemoval = false;
    }
  }

  void _onSavePressed(ReaderController controller) {
    final storyId = widget.story.id;
    if (controller.state.needsRemovalConfirmation(storyId)) {
      setState(() => _confirmingRemoval = true);
      _handoffFocus(() => _confirmingRemoval ? _keepFocusNode : null);
      return;
    }
    setState(() => _confirmingRemoval = false);
    controller.toggleSave(storyId, origin: RemovalOrigin.story);
  }

  void _onKeepSaved() {
    setState(() => _confirmingRemoval = false);
    _handoffFocus(() => widget.saveFocusNode);
  }

  void _onConfirmRemove(ReaderController controller) {
    setState(() => _confirmingRemoval = false);
    controller.toggleSave(widget.story.id, origin: RemovalOrigin.story);
    _handoffFocus(() => widget.saveFocusNode);
  }

  @override
  void dispose() {
    _keepFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final story = widget.story;
    final controller = ReaderScope.of(
      context,
      aspect: ReaderAspect.storyControls(story.id),
    );
    final saved = controller.state.savedStory(story.id);
    final isSaved = saved != null;
    final isSpeaking = controller.isSpeaking(story.id);
    final isPaused = controller.isPaused(story.id);
    final hasNod = controller.state.hasNod(story.id);
    final showConfirm = _confirmingRemoval && isSaved;
    final accessibleNavigation = MediaQuery.accessibleNavigationOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceM,
      children: [
        CapsuleGroup(
          children: [
            // Screen readers read the page themselves. A second voice would
            // talk over them.
            if (!accessibleNavigation)
              if (isSpeaking) ...[
                Capsule(
                  label: AppCopy.listenPause,
                  isOn: true,
                  hasCheckMark: false,
                  onPressed: controller.pauseListening,
                ),
                Capsule(
                  label: AppCopy.listenOn,
                  hasCheckMark: false,
                  onPressed: controller.stopListening,
                ),
              ] else if (isPaused) ...[
                Capsule(
                  label: AppCopy.listenResume,
                  isOn: true,
                  hasCheckMark: false,
                  onPressed: controller.resumeListening,
                ),
                Capsule(
                  label: AppCopy.listenOn,
                  hasCheckMark: false,
                  onPressed: controller.stopListening,
                ),
              ] else
                Capsule(
                  label: AppCopy.listenOff,
                  hasCheckMark: false,
                  onPressed: () => controller.toggleListening(story),
                ),
            Capsule(
              label: isSaved ? AppCopy.saveOn : AppCopy.saveOff,
              isOn: isSaved,
              focusNode: widget.saveFocusNode,
              onPressed: () => _onSavePressed(controller),
            ),
            Capsule(
              label: hasNod ? AppCopy.nodOn : AppCopy.nodOff,
              isOn: hasNod,
              onPressed: () => controller.toggleNod(story.id),
            ),
          ],
        ),
        if (showConfirm)
          RemovalConfirmation(
            hasQuestion: saved.question.isNotEmpty,
            keepFocusNode: _keepFocusNode,
            onKeep: _onKeepSaved,
            onConfirm: () => _onConfirmRemove(controller),
          ),
      ],
    );
  }
}

class _StoryQuestion extends StatelessWidget {
  const _StoryQuestion({required this.storyId});

  final String storyId;

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(
      context,
      aspect: ReaderAspect.storyQuestion(storyId),
    );
    final saved = controller.state.savedStory(storyId);
    if (saved == null) return const SizedBox.shrink();
    if (saved.isRetracted) {
      if (saved.question.isEmpty) return const SizedBox.shrink();
      return Inside(
        top: ChairsideTokens.spaceXl,
        child: RetractedQuestionBlock(question: saved.question),
      );
    }
    return Inside(
      top: ChairsideTokens.spaceXl,
      child: PrivateField(
        label: AppCopy.privateNoteLabel,
        text: saved.question,
        limit: maxQuestionLength,
        showsCount: true,
        onChanged: (text) => controller.updateQuestion(storyId, text),
      ),
    );
  }
}

/// Keeps [child] inside the margins of the sheet.
class Inside extends StatelessWidget {
  /// Creates a part of the sheet with [top] points above it.
  const Inside({required this.child, this.top = 0, super.key});

  /// The space above.
  final double top;

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gutter = ReaderTheme.of(context).gutter;
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, top, gutter, 0),
      child: child,
    );
  }
}

/// A part of the sheet on the shaded side of the crease, from edge to edge.
class ShadedPart extends StatelessWidget {
  /// Shades [child].
  const ShadedPart({required this.child, super.key});

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    return ColoredBox(
      color: theme.palette.inset,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: theme.gutter,
          vertical: ChairsideTokens.spaceXl,
        ),
        child: child,
      ),
    );
  }
}

/// A paragraph that starts with a bold label.
class BoldLead extends StatelessWidget {
  /// Creates a paragraph from a [label] and its [text].
  const BoldLead(this.label, this.text, {this.leadColor, super.key});

  /// The bold words.
  final String label;

  /// The words after them.
  final String text;

  /// The color of the bold words, or null for the primary text color.
  final Color? leadColor;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: label,
            style: theme.text(ChairsideType.bodyStrong, color: leadColor),
          ),
          TextSpan(text: ' $text'),
        ],
      ),
      style: theme.text(ChairsideType.body),
    );
  }
}
