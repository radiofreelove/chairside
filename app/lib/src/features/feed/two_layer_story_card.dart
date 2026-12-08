import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/links/safe_url_launcher.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import 'feed_notifier.dart';
import 'story.dart';
import 'story_card.dart';

/// Two-layer story card with unmerged accessibility nodes.
///
/// Layer 1 expands/collapses Layer 2 inline; Layer 2 actions and the bottom
/// Quiet Nod / Save for my oncologist / Study notes row remain distinct
/// semantic controls for VoiceOver and TalkBack.
class TwoLayerStoryCard extends ConsumerWidget {
  const TwoLayerStoryCard({
    super.key,
    required this.story,
    required this.expanded,
    required this.nodded,
    this.saved = false,
    this.index,
    this.total,
    this.headlineFocusNode,
  });

  final Story story;
  final bool expanded;
  final bool nodded;
  final bool saved;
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final verticalActions = effectiveScale > 1.5;

    final nodButton = QuietNodButton(
      nodded: nodded,
      onPressed: () => ref.read(feedProvider.notifier).toggleNod(story.id),
    );
    final saveButton = SaveForOncologistButton(
      saved: saved,
      onPressed: () => ref.read(feedProvider.notifier).toggleSaved(story.id),
    );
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
                ),
              ),
              AnimatedSize(
                duration: Duration(milliseconds: reduceMotion ? 0 : 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: expanded
                    ? LayerTwo(
                        story: story,
                        onOpenSource: () => _openSource(context),
                        onReportIssue: () => _reportIssue(context),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              const SizedBox(height: 16),
              if (verticalActions)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    nodButton,
                    const SizedBox(height: 10),
                    saveButton,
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
