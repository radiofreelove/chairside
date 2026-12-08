import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/links/safe_url_launcher.dart';
import '../../core/platform/clinic_tools_channel.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../clinic_prep/clinic_visit_prep.dart';
import '../glossary/clinical_glossary.dart';
import 'feed_notifier.dart';
import 'story.dart';
import 'story_card.dart';

/// Two-layer story card with unmerged accessibility nodes.
///
/// Layer 1 expands/collapses Layer 2 inline; Layer 2 glossary and actions,
/// optional Clinic Visit Prep question editor, and the bottom Quiet Nod /
/// Save for my oncologist / Listen / Study notes row remain distinct semantic
/// controls for VoiceOver and TalkBack.
class TwoLayerStoryCard extends ConsumerWidget {
  const TwoLayerStoryCard({
    super.key,
    required this.story,
    required this.expanded,
    required this.nodded,
    this.saved = false,
    this.isInactiveSaved = false,
    this.savedQuestion = '',
    this.index,
    this.total,
    this.headlineFocusNode,
  });

  final Story story;
  final bool expanded;
  final bool nodded;
  final bool saved;
  final bool isInactiveSaved;
  final String savedQuestion;
  final int? index;
  final int? total;
  final FocusNode? headlineFocusNode;

  Future<void> _openSource(BuildContext context) async {
    await SafeUrlLauncher.open(context, story.primarySourceUrl);
  }

  Future<void> _reportIssue(BuildContext context) async {
    final mailtoUri = SafeUrlLauncher.buildIssueReportUri(story);
    await SafeUrlLauncher.open(
      context,
      mailtoUri.toString(),
      fallbackMessage:
          'No mail app found. You can write to ${AppConfig.editorialEmail}.',
    );
  }

  Future<void> _toggleListen(BuildContext context, WidgetRef ref) async {
    final startedOrStopped = await ref
        .read(speechProvider.notifier)
        .toggleStory(story, includeStudyNotes: expanded);
    if (!startedOrStopped && context.mounted) {
      if (MediaQuery.maybeSupportsAnnounceOf(context) ?? false) {
        final view = View.maybeOf(context);
        if (view != null) {
          SemanticsService.sendAnnouncement(
            view,
            'Read-aloud is unavailable on this device.',
            Directionality.of(context),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final verticalActions = effectiveScale > 1.5;

    final glossary = ref.watch(clinicalGlossaryProvider).valueOrNull;
    final matchedTerms = glossary?.matchStory(story) ?? const <GlossaryTerm>[];
    final speech = ref.watch(speechProvider);
    final isSpeaking = speech.isSpeaking(story.id);
    final showListenUnavailable = speech.unavailableStoryId == story.id;

    final nodButton = QuietNodButton(
      nodded: nodded,
      onPressed: () => ref.read(feedProvider.notifier).toggleNod(story.id),
    );
    final saveButton = SaveForOncologistButton(
      saved: saved,
      onPressed: () => ref.read(feedProvider.notifier).toggleSaved(story.id),
    );
    final listenButton = speech.available
        ? ListenQuietlyButton(
            key: ValueKey<String>('listen-button-${story.id}'),
            speaking: isSpeaking,
            onPressed: () => _toggleListen(context, ref),
          )
        : null;
    final toggleNotesButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
      child: TextButton(
        onPressed: () =>
            ref.read(feedProvider.notifier).toggleExpanded(story.id),
        style: TextButton.styleFrom(
          minimumSize: const Size(56, 52),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        ).copyWith(
          animationDuration: reduceMotion ? Duration.zero : null,
        ),
        child: Semantics(
          expanded: expanded,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  expanded ? 'Close' : 'Study notes',
                  semanticsLabel: expanded ? 'Close study notes' : null,
                  softWrap: true,
                  textAlign: TextAlign.center,
                  style: TypographyScale.uiLabel(tokens).copyWith(
                    color: tokens.secondaryText,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ExcludeSemantics(
                child: _ChevronIcon(
                  color: tokens.secondaryText,
                  pointUp: expanded,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              InkWell(
                excludeFromSemantics: true,
                canRequestFocus: false,
                borderRadius: BorderRadius.circular(12),
                onTap: () =>
                    ref.read(feedProvider.notifier).toggleExpanded(story.id),
                child: LayerOne(
                  story: story,
                  index: index,
                  total: total,
                  headlineFocusNode: headlineFocusNode,
                  isInactiveSaved: isInactiveSaved,
                ),
              ),
              AnimatedSize(
                duration: Duration(milliseconds: reduceMotion ? 0 : 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: expanded
                    ? LayerTwo(
                        story: story,
                        matchedTerms: matchedTerms,
                        onOpenSource: () => _openSource(context),
                        onReportIssue: () => _reportIssue(context),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              if (expanded || saved) ...<Widget>[
                const SizedBox(height: 14),
                InlineClinicQuestionEditor(
                  key: ValueKey<String>('inline-question-editor-${story.id}'),
                  addButtonKey: ValueKey<String>('add-question-${story.id}'),
                  inputKey: ValueKey<String>('question-input-${story.id}'),
                  question: savedQuestion,
                  onSave: (q) =>
                      ref.read(feedProvider.notifier).setStoryQuestion(story, q),
                ),
              ],
              if (showListenUnavailable) ...<Widget>[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Read-aloud is unavailable on this device.',
                    style: TypographyScale.secondary(tokens)
                        .copyWith(fontSize: 14),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (verticalActions)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    nodButton,
                    const SizedBox(height: 10),
                    saveButton,
                    if (listenButton != null) ...<Widget>[
                      const SizedBox(height: 10),
                      listenButton,
                    ],
                    const SizedBox(height: 6),
                    toggleNotesButton,
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          nodButton,
                          saveButton,
                          if (listenButton != null) listenButton,
                        ],
                      ),
                      toggleNotesButton,
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChevronIcon extends StatelessWidget {
  const _ChevronIcon({required this.color, required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: CustomPaint(
        painter: _ChevronPainter(color: color, pointUp: pointUp),
      ),
    );
  }
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter({required this.color, required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (pointUp) {
      path
        ..moveTo(size.width * 0.15, size.height * 0.68)
        ..lineTo(size.width * 0.50, size.height * 0.32)
        ..lineTo(size.width * 0.85, size.height * 0.68);
    } else {
      path
        ..moveTo(size.width * 0.15, size.height * 0.34)
        ..lineTo(size.width * 0.50, size.height * 0.70)
        ..lineTo(size.width * 0.85, size.height * 0.34);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ChevronPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointUp != pointUp;
}
