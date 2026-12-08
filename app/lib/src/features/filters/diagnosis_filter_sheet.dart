import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/adaptive_controls.dart';
import '../feed/feed_notifier.dart';
import 'comfort_preferences.dart';

/// Diagnosis & clinic bookmark filter sheet, anchored in the bottom thumb zone.
///
/// Uses an inset-grouped Cupertino list on iOS and Material 3 tonal rows on
/// Android, with a pinned top grabber/drag handle and explicit `Done` button.
class DiagnosisFilterSheet extends ConsumerWidget {
  const DiagnosisFilterSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(comfortPreferencesProvider).cancerTag;
    final feed = ref.watch(feedProvider);
    final savedCount = feed.stories.isEmpty
        ? feed.savedIds.length
        : feed.stories.where((s) => feed.savedIds.contains(s.id)).length;

    final options = <AdaptiveOption<String>>[
      const AdaptiveOption<String>(
        value: ComfortPreferences.allCancerAdvancesTag,
        label: ComfortPreferences.allCancerAdvancesTag,
      ),
      AdaptiveOption<String>(
        value: ComfortPreferences.savedFilterTag,
        label: 'Saved ($savedCount)',
      ),
      for (final tag in ComfortPreferences.diagnosisTags)
        AdaptiveOption<String>(value: tag, label: tag),
    ];
    final screenHeight = MediaQuery.sizeOf(context).height;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final header = AdaptiveSheetHeader(
      title: 'Diagnosis filter',
      onDone: () => Navigator.of(context).pop(),
    );
    final optionList = AdaptiveOptionList<String>(
      options: options,
      selectedValue: selected,
      onSelected: (String tag) {
        ref.read(comfortPreferencesProvider.notifier).setCancerTag(tag);
        Navigator.of(context).pop();
      },
    );

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: screenHeight > 0 ? screenHeight * 0.78 : double.infinity,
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
                        const SizedBox(height: 12),
                        optionList,
                      ],
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    header,
                    const SizedBox(height: 12),
                    Flexible(
                      child: AdaptiveScrollConfiguration(
                        child: SingleChildScrollView(
                          physics: adaptiveScrollPhysics(context),
                          child: optionList,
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
