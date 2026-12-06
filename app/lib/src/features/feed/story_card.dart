import 'package:flutter/material.dart';

import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import 'story.dart';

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
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, minHeight),
          side: BorderSide(color: tokens.border),
          backgroundColor: nodded ? tokens.well : tokens.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: Text(
          nodded ? 'Nod sent - $count' : 'Send a quiet nod - $count',
          style: TypographyScale.badge(tokens).copyWith(
            color: nodded ? tokens.amber : tokens.sage,
          ),
        ),
      ),
    );
  }
}

/// Layer 1 of a story card: badge, headline, and the short takeaway.
class LayerOne extends StatelessWidget {
  const LayerOne({super.key, required this.story});

  final Story story;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: tokens.well,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: tokens.border),
          ),
          child: Text(story.badge, style: TypographyScale.badge(tokens)),
        ),
        const SizedBox(height: 12),
        Text(story.headline, style: TypographyScale.headline(tokens)),
        const SizedBox(height: 10),
        Text(
          story.whyItMatters,
          style: TypographyScale.bodyLayerOne(tokens),
        ),
      ],
    );
  }
}

/// Layer 2 of a story card: plain-English breakdown, study context and
/// limits, and the primary source button.
class LayerTwo extends StatelessWidget {
  const LayerTwo({
    super.key,
    required this.story,
    required this.onOpenSource,
  });

  final Story story;
  final VoidCallback onOpenSource;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(height: 14),
        Text(story.layerTwoBody,
            style: TypographyScale.bodyLayerTwo(tokens)),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.well,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tokens.border),
          ),
          child: Text(story.studyContext,
              style: TypographyScale.bodyLayerTwo(tokens)),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
          child: OutlinedButton(
            onPressed: onOpenSource,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(56, 52),
              side: BorderSide(color: tokens.sage),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              story.primarySourceLabel,
              style: TypographyScale.uiLabel(tokens)
                  .copyWith(color: tokens.sage),
            ),
          ),
        ),
      ],
    );
  }
}
