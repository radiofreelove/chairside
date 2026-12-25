import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';

/// Paints a high-contrast focus ring around [child] when [isFocused] is true.
class FocusRing extends StatelessWidget {
  /// Creates a focus indicator around [child].
  const FocusRing({
    required this.isFocused,
    required this.child,
    this.radius = ChairsideTokens.radiusControl,
    super.key,
  });

  /// Whether the focus ring is visible.
  final bool isFocused;

  /// The corner radius of the control inside the ring.
  final double radius;

  /// The control to outline.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = ReaderTheme.of(context).palette.primaryText;
    return CustomPaint(
      foregroundPainter: isFocused
          ? _FocusRingPainter(color, radius: radius)
          : null,
      child: child,
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter(this.color, {required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      (Offset.zero & size).inflate(4.5),
      Radius.circular(radius + 4.5),
    ),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3,
  );

  @override
  bool shouldRepaint(_FocusRingPainter old) =>
      old.color != color || old.radius != radius;
}
