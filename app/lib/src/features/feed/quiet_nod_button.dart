import 'package:flutter/material.dart';

import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';

/// The "Send a quiet nod" pill. Minimum height 52dp.
class QuietNodButton extends StatelessWidget {
  const QuietNodButton({
    super.key,
    required this.count,
    required this.nodded,
    required this.onPressed,
  });

  final int count;
  final bool nodded;
  final VoidCallback onPressed;

  static const double minHeight = 52;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minHeight, minWidth: 56),
      child: OutlinedButton(
        onPressed: () {
          AdaptiveHaptics.selection(context);
          onPressed();
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: nodded ? tokens.amber : tokens.border),
          backgroundColor: nodded ? tokens.well : tokens.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: Text(
          nodded
              ? 'Nod sent \u00B7 $count'
              : 'Send a quiet nod \u00B7 $count',
          style: TypographyScale.nodLabel(tokens, nodded: nodded),
        ),
      ),
    );
  }
}
