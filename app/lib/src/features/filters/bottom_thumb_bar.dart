import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/ios_safe_frame.dart';
import '../../design_system/typography_scale.dart';
import 'comfort_preferences.dart';
import 'comfort_settings_sheet.dart';
import 'diagnosis_filter_sheet.dart';

/// Bottom thumb bar. Every target measures at least 56 by 56dp.
///
/// State-aware: announces the active filter in semantics, shows a subtle sage
/// dot next to `Filter` when filtered, hides `Next card` when the feed fits
/// inside the viewport (`itemCount <= 1` or `!canScroll`), switches `Next card`
/// to `Back to top` at the end of scrollable feeds, adapts via `Wrap` at `>= 1.35x`
/// text scale (or `>= 1.3x` on narrow widths), and extends `tokens.card`
/// cleanly through the bottom safe inset so no seam appears on edge-to-edge UI.
class BottomThumbBar extends ConsumerWidget {
  const BottomThumbBar({
    super.key,
    required this.onNext,
    this.onBackToTop,
    this.atEnd = false,
    this.itemCount = 2,
    this.savedCount = 0,
    this.canScroll = true,
  });

  final VoidCallback onNext;
  final VoidCallback? onBackToTop;
  final bool atEnd;
  final int itemCount;
  final int savedCount;
  final bool canScroll;

  static const double barHeight = 72;
  static const double minTarget = 56;

  Widget _barButton(
    BuildContext context, {
    required String label,
    required VoidCallback onPressed,
    bool showDot = false,
    bool muted = false,
    bool wrapText = false,
    bool reduceMotion = false,
    String? semanticLabel,
  }) {
    final tokens = context.tokens;
    final labelColor = muted ? tokens.secondaryText : tokens.sage;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (showDot) ...<Widget>[
          ExcludeSemantics(
            child: Container(
              key: const ValueKey<String>('filter-active-dot'),
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: tokens.sage,
                shape: BoxShape.circle,
              ),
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
            softWrap: wrapText,
            maxLines: wrapText ? null : 1,
            overflow: wrapText ? TextOverflow.visible : TextOverflow.ellipsis,
          ),
        ),
      ],
    );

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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ).copyWith(
          animationDuration: reduceMotion ? Duration.zero : null,
        ),
        child: semanticLabel != null
            ? Semantics(
                label: semanticLabel,
                child: ExcludeSemantics(child: content),
              )
            : content,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final prefs = ref.watch(comfortPreferencesProvider);
    final leftHanded = prefs.thumbAlignment == ThumbAlignment.left;
    final hasActiveFilter =
        prefs.cancerTag != ComfortPreferences.allCancerAdvancesTag;
    final activeFilterAnnouncement =
        prefs.cancerTag == ComfortPreferences.savedFilterTag
            ? 'Saved, $savedCount ${savedCount == 1 ? 'story' : 'stories'}'
            : prefs.cancerTag;
    final screenSize = MediaQuery.sizeOf(context);
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;
    final isLandscapeCompact = screenHeight > 0 && screenHeight < 430;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final useWrapLayout = effectiveScale >= 1.35 ||
        (screenWidth > 0 && screenWidth < 390 && effectiveScale >= 1.3);
    final showScrollButton = itemCount > 1 && (canScroll || atEnd);
    final bottomInset = IosSafeFrame.bottomInsetOf(context);
    final viewPadding = MediaQuery.paddingOf(context);
    final minHeight = isLandscapeCompact ? minTarget : barHeight;

    final buttons = <Widget>[
      _barButton(
        context,
        label: 'Filter',
        showDot: hasActiveFilter,
        wrapText: useWrapLayout,
        reduceMotion: reduceMotion,
        semanticLabel: 'Filter, currently $activeFilterAnnouncement',
        onPressed: () => showAdaptiveSheet<void>(
          context: context,
          builder: (_) => const DiagnosisFilterSheet(),
        ),
      ),
      _barButton(
        context,
        label: 'Comfort',
        wrapText: useWrapLayout,
        reduceMotion: reduceMotion,
        onPressed: () => showAdaptiveSheet<void>(
          context: context,
          builder: (_) => const ComfortSettingsSheet(),
        ),
      ),
      if (showScrollButton)
        _barButton(
          context,
          label: atEnd ? 'Back to top' : 'Next card',
          muted: atEnd,
          wrapText: useWrapLayout,
          reduceMotion: reduceMotion,
          onPressed: atEnd ? (onBackToTop ?? onNext) : onNext,
        ),
    ];

    final orderedButtons =
        leftHanded ? buttons.reversed.toList(growable: false) : buttons;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.card,
        border: Border(top: BorderSide(color: tokens.border)),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: viewPadding.left,
          right: viewPadding.right,
          bottom: bottomInset,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: useWrapLayout
                  ? ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: screenHeight > 0
                            ? screenHeight * (isLandscapeCompact ? 0.30 : 0.34)
                            : 220,
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: orderedButtons,
                        ),
                      ),
                    )
                  : Row(
                      children: <Widget>[
                        // Left-hand mode mirrors the bar so the primary scroll
                        // action sits under the left thumb.
                        for (final button in orderedButtons)
                          Expanded(child: button),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
