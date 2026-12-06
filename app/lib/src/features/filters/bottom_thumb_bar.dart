import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import 'comfort_preferences.dart';
import 'comfort_settings_sheet.dart';
import 'diagnosis_filter_sheet.dart';

/// The 72dp bottom thumb bar. Every target measures at least 56 by 56dp.
///
/// State-aware: shows a subtle sage dot next to `Filter` when a diagnosis
/// filter is active, and switches `Next card` to `Back to top` once the
/// reader reaches the terminal "Rest easy." screen.
class BottomThumbBar extends ConsumerWidget {
  const BottomThumbBar({
    super.key,
    required this.onNext,
    this.onBackToTop,
    this.atEnd = false,
  });

  final VoidCallback onNext;
  final VoidCallback? onBackToTop;
  final bool atEnd;

  static const double barHeight = 72;
  static const double minTarget = 56;

  Widget _barButton(
    BuildContext context, {
    required String label,
    required VoidCallback onPressed,
    bool showDot = false,
    bool muted = false,
  }) {
    final tokens = context.tokens;
    final labelColor = muted ? tokens.secondaryText : tokens.sage;
    return ConstrainedBox(
      constraints:
          const BoxConstraints(minWidth: minTarget, minHeight: minTarget),
      child: TextButton(
        onPressed: () {
          AdaptiveHaptics.selection(context);
          onPressed();
        },
        style: TextButton.styleFrom(
          minimumSize: const Size(minTarget, minTarget),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (showDot) ...<Widget>[
              Container(
                key: const ValueKey<String>('filter-active-dot'),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: tokens.sage,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                style: TypographyScale.uiLabel(tokens).copyWith(
                  color: labelColor,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final prefs = ref.watch(comfortPreferencesProvider);
    final leftHanded = prefs.thumbAlignment == ThumbAlignment.left;
    final hasActiveFilter = prefs.cancerTag != 'All Cancer Advances';

    final buttons = <Widget>[
      _barButton(
        context,
        label: 'Filter',
        showDot: hasActiveFilter,
        onPressed: () => showAdaptiveSheet<void>(
          context: context,
          builder: (_) => const DiagnosisFilterSheet(),
        ),
      ),
      _barButton(
        context,
        label: 'Comfort',
        onPressed: () => showAdaptiveSheet<void>(
          context: context,
          builder: (_) => const ComfortSettingsSheet(),
        ),
      ),
      _barButton(
        context,
        label: atEnd ? 'Back to top' : 'Next card',
        muted: atEnd,
        onPressed: atEnd ? (onBackToTop ?? onNext) : onNext,
      ),
    ];

    return Container(
      height: barHeight,
      decoration: BoxDecoration(
        color: tokens.card,
        border: Border(top: BorderSide(color: tokens.border)),
      ),
      child: Row(
        children: <Widget>[
          // Left-hand mode mirrors the bar so the primary scroll action sits
          // under the left thumb.
          for (final button
              in (leftHanded ? buttons.reversed.toList() : buttons))
            Expanded(child: button),
        ],
      ),
    );
  }
}
