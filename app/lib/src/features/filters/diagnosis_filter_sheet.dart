import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/adaptive_controls.dart';
import 'comfort_preferences.dart';

/// Diagnosis filter sheet, anchored in the bottom thumb zone.
///
/// Uses an inset-grouped Cupertino list on iOS and Material 3 tonal rows on
/// Android, with a pinned top grabber/drag handle and explicit `Done` button.
class DiagnosisFilterSheet extends ConsumerWidget {
  const DiagnosisFilterSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(comfortPreferencesProvider).cancerTag;
    final options = ComfortPreferences.cancerTags
        .map((tag) => AdaptiveOption<String>(value: tag, label: tag))
        .toList(growable: false);
    final screenHeight = MediaQuery.sizeOf(context).height;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: screenHeight > 0 ? screenHeight * 0.78 : double.infinity,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              AdaptiveSheetHeader(
                title: 'Diagnosis filter',
                onDone: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: AdaptiveScrollConfiguration(
                  child: SingleChildScrollView(
                    physics: adaptiveScrollPhysics(context),
                    child: AdaptiveOptionList<String>(
                      options: options,
                      selectedValue: selected,
                      onSelected: (String tag) {
                        ref
                            .read(comfortPreferencesProvider.notifier)
                            .setCancerTag(tag);
                        Navigator.of(context).pop();
                      },
                    ),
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
