import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_theme.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../feed/feed_notifier.dart';
import 'about_safety_sheet.dart';
import 'comfort_preferences.dart';

/// Comfort settings sheet: palette, text size, thumb bar side, refresh, and safety info.
///
/// Uses Cupertino sliding segmented controls on iOS and Material 3
/// SegmentedButtons on Android with compact labels, automatically switching to
/// a stacked vertical list when text scale exceeds 1.5x (Guardrail #2).
class ComfortSettingsSheet extends ConsumerWidget {
  const ComfortSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final prefs = ref.watch(comfortPreferencesProvider);
    final notifier = ref.read(comfortPreferencesProvider.notifier);
    final isLoading = ref.watch(feedProvider.select((s) => s.loading));
    final screenHeight = MediaQuery.sizeOf(context).height;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final header = AdaptiveSheetHeader(
      title: 'Comfort settings',
      onDone: () => Navigator.of(context).pop(),
    );

    final bodyContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          container: true,
          header: true,
          child: Text('Palette', style: TypographyScale.uiLabel(tokens)),
        ),
        const SizedBox(height: 8),
        AdaptiveSegmentedControl<bool>(
          segments: const <bool, String>{
            false: 'Dark',
            true: 'Paper',
          },
          value: prefs.paperMode,
          onChanged: notifier.setPaperMode,
        ),
        const SizedBox(height: 18),
        Semantics(
          container: true,
          header: true,
          child: Text('Text size', style: TypographyScale.uiLabel(tokens)),
        ),
        const SizedBox(height: 8),
        AdaptiveSegmentedControl<double>(
          segments: <double, String>{
            1.0: '1.0x',
            1.2: '1.2x',
            1.4: '1.4x',
          },
          segmentSemanticsLabels: <double, String>{
            1.0: '100 percent',
            1.2: '120 percent',
            1.4: '140 percent',
          },
          value: prefs.textScale,
          onChanged: notifier.setTextScale,
        ),
        const SizedBox(height: 18),
        Semantics(
          container: true,
          header: true,
          child: Text('Thumb bar side', style: TypographyScale.uiLabel(tokens)),
        ),
        const SizedBox(height: 8),
        AdaptiveSegmentedControl<ThumbAlignment>(
          segments: const <ThumbAlignment, String>{
            ThumbAlignment.left: 'Left',
            ThumbAlignment.right: 'Right',
          },
          value: prefs.thumbAlignment,
          onChanged: notifier.setThumbAlignment,
        ),
        const SizedBox(height: 20),
        Divider(height: 1, thickness: 1, color: tokens.border),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
          child: OutlinedButton(
            key: const ValueKey<String>('comfort-refresh-edition-button'),
            onPressed: isLoading
                ? null
                : () {
                    AdaptiveHaptics.selection(context);
                    ref.read(feedProvider.notifier).refresh();
                    Navigator.of(context).pop();
                  },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(56, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: BorderSide(color: tokens.controlBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ).copyWith(
              side: CompanionTheme.focusAwareSide(tokens, tokens.controlBorder),
              animationDuration: reduceMotion ? Duration.zero : null,
            ),
            child: Text(
              isLoading ? 'Checking for updates...' : 'Check for updated edition',
              softWrap: true,
              textAlign: TextAlign.center,
              style: TypographyScale.uiLabel(tokens).copyWith(
                color: isLoading ? tokens.secondaryText : tokens.sage,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
          child: OutlinedButton(
            onPressed: () {
              final navigator = Navigator.of(context);
              final rootContext = navigator.context;
              navigator.pop();
              showAdaptiveSheet<void>(
                context: rootContext,
                builder: (_) => const AboutSafetySheet(),
              );
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(56, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: BorderSide(color: tokens.controlBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ).copyWith(
              side: CompanionTheme.focusAwareSide(tokens, tokens.controlBorder),
              animationDuration: reduceMotion ? Duration.zero : null,
            ),
            child: Text(
              'About, safety & editorial standards',
              softWrap: true,
              textAlign: TextAlign.center,
              style:
                  TypographyScale.uiLabel(tokens).copyWith(color: tokens.sage),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: screenHeight > 0 ? screenHeight * 0.85 : double.infinity,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: effectiveScale > 1.5
              ? AdaptiveScrollConfiguration(
                  child: SingleChildScrollView(
                    physics: adaptiveScrollPhysics(context),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        header,
                        const SizedBox(height: 16),
                        bodyContent,
                      ],
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    header,
                    const SizedBox(height: 16),
                    Flexible(
                      child: AdaptiveScrollConfiguration(
                        child: SingleChildScrollView(
                          physics: adaptiveScrollPhysics(context),
                          child: bodyContent,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
