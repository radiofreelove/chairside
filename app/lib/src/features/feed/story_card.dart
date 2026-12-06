import 'package:flutter/material.dart';

import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import 'story.dart';

export 'quiet_nod_button.dart';

/// Layer 1 of a story card: unboxed sage credibility row with edition position,
/// serif headline, short takeaway, and quiet primary source attribution.
class LayerOne extends StatelessWidget {
  const LayerOne({
    super.key,
    required this.story,
    this.index,
    this.total,
  });

  final Story story;
  final int? index;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final showIndex = index != null && total != null && total! > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Expanded(
              child: Text(
                story.formattedBadge,
                style: TypographyScale.badge(tokens),
              ),
            ),
            if (showIndex) ...<Widget>[
              const SizedBox(width: 12),
              Text(
                '${index! + 1} of $total',
                style: TypographyScale.badge(tokens).copyWith(
                  color: tokens.secondaryText,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(story.headline, style: TypographyScale.headline(tokens)),
        const SizedBox(height: 10),
        Text(
          story.whyItMatters,
          style: TypographyScale.bodyLayerOne(tokens),
        ),
        const SizedBox(height: 10),
        Text(
          'Source: ${story.resolvedSourceName}',
          style: TypographyScale.badge(tokens).copyWith(
            color: tokens.secondaryText,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

/// Layer 2 of a story card: soft hairline divider, plain-English breakdown,
/// borderless tinted study context and limits, and primary source link button.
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
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Divider(height: 1, thickness: 1, color: tokens.border),
        ),
        Text(
          story.layerTwoBody,
          style: TypographyScale.bodyLayerTwo(tokens),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.well,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            story.studyContext,
            style: TypographyScale.bodyLayerTwo(tokens),
          ),
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
          child: OutlinedButton(
            onPressed: onOpenSource,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(56, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: BorderSide(color: tokens.sage),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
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
