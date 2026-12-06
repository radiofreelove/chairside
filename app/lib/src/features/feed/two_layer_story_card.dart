import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import 'feed_notifier.dart';
import 'story.dart';
import 'story_card.dart';

/// Two-layer story card. The whole card surface is one tap target.
///
/// Layer 2 expands inline between Layer 1 and the bottom Quiet Nod row so
/// reading flows uninterrupted from takeaway -> breakdown -> study limits ->
/// primary source -> quiet nod.
class TwoLayerStoryCard extends ConsumerWidget {
  const TwoLayerStoryCard({
    super.key,
    required this.story,
    required this.expanded,
    required this.nodded,
    this.index,
    this.total,
  });

  final Story story;
  final bool expanded;
  final bool nodded;
  final int? index;
  final int? total;

  Future<void> _openSource() async {
    final uri = Uri.parse(story.primarySourceUrl);
    // Guardrail #1: Use in-app Safari View Controller / Chrome Custom Tabs on
    // native mobile, and fall back to externalApplication on Flutter Web so
    // PWA users never lose their Chairside tab.
    const mode = kIsWeb
        ? LaunchMode.externalApplication
        : LaunchMode.inAppBrowserView;
    await launchUrl(uri, mode: mode);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () =>
              ref.read(feedProvider.notifier).toggleExpanded(story.id),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                LayerOne(story: story, index: index, total: total),
                AnimatedSize(
                  duration:
                      Duration(milliseconds: reduceMotion ? 0 : 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: expanded
                      ? LayerTwo(
                          story: story,
                          onOpenSource: _openSource,
                        )
                      : const SizedBox(width: double.infinity),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: <Widget>[
                      QuietNodButton(
                        count: story.nodCount,
                        nodded: nodded,
                        onPressed: () =>
                            ref.read(feedProvider.notifier).sendNod(story.id),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            expanded ? 'Close' : 'Study notes',
                            style: TypographyScale.badge(tokens).copyWith(
                              color: tokens.secondaryText,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _ChevronIcon(
                            color: tokens.secondaryText,
                            pointUp: expanded,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
