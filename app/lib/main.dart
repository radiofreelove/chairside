import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/core/licenses/font_licenses.dart';
import 'src/design_system/companion_theme.dart';
import 'src/design_system/companion_tokens.dart';
import 'src/features/feed/feed_notifier.dart';
import 'src/features/feed/feed_repository.dart';
import 'src/features/feed/feed_screen.dart';
import 'src/features/feed/story.dart';
import 'src/features/filters/comfort_preferences.dart';

export 'src/features/feed/feed_screen.dart';
export 'src/features/feed/story.dart';
export 'src/features/filters/comfort_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledFontLicenses();
  final initialPreferences = await ComfortPreferencesNotifier.loadInitial();
  runApp(ChairsideApp(initialPreferences: initialPreferences));
}

/// Composes the OS [systemScaler] (including Android 14+ non-linear curves)
/// with the reader's Comfort text-scale multiplier while enforcing the 3.1x cap.
@immutable
class ComfortTextScaler extends TextScaler {
  const ComfortTextScaler({
    required this.systemScaler,
    required this.multiplier,
    this.minFactor = 0.85,
    this.maxFactor = 3.1,
  });

  final TextScaler systemScaler;
  final double multiplier;
  final double minFactor;
  final double maxFactor;

  @override
  double scale(double fontSize) {
    assert(fontSize >= 0);
    assert(fontSize.isFinite);
    if (fontSize == 0) return 0;
    final scaled = systemScaler.scale(fontSize) * multiplier;
    return scaled.clamp(fontSize * minFactor, fontSize * maxFactor);
  }

  @override
  @Deprecated('Use scale() instead.')
  double get textScaleFactor => scale(1.0);

  @override
  bool operator ==(Object other) =>
      other is ComfortTextScaler &&
      other.systemScaler == systemScaler &&
      other.multiplier == multiplier &&
      other.minFactor == minFactor &&
      other.maxFactor == maxFactor;

  @override
  int get hashCode =>
      Object.hash(systemScaler, multiplier, minFactor, maxFactor);
}

/// Chairside root widget.
///
/// [initialStories], [initialPreferences], [expandedStoryId],
/// [noddedStoryIds], [savedStoryIds], and [scrollToEnd] allow widget and
/// golden tests to render exact states without network or storage.
class ChairsideApp extends StatelessWidget {
  const ChairsideApp({
    super.key,
    this.initialStories,
    this.initialPreferences,
    this.expandedStoryId,
    this.noddedStoryIds = const <String>{},
    this.savedStoryIds = const <String>{},
    this.scrollToEnd = false,
    this.platform,
  });

  final List<Story>? initialStories;
  final ComfortPreferences? initialPreferences;
  final String? expandedStoryId;
  final Set<String> noddedStoryIds;
  final Set<String> savedStoryIds;
  final bool scrollToEnd;
  final TargetPlatform? platform;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        if (initialStories != null)
          feedProvider.overrideWith((ref) {
            return FeedNotifier(
              _StaticRepository(initialStories!),
              initialStories: initialStories,
              initialExpandedId: expandedStoryId,
              initialNoddedIds: noddedStoryIds,
              initialSavedIds: savedStoryIds,
              restoreLocalMarks: false,
            );
          }),
        if (initialPreferences != null)
          comfortPreferencesProvider.overrideWith(
            (ref) => ComfortPreferencesNotifier(initialPreferences),
          ),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          final prefs = ref.watch(comfortPreferencesProvider);
          final tokens = prefs.paperMode
              ? CompanionTokens.warmPaper
              : CompanionTokens.warmDark;
          return MaterialApp(
            title: 'Chairside',
            debugShowCheckedModeBanner: false,
            theme: CompanionTheme.build(tokens, platform: platform),
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return MediaQuery(
                data: media.copyWith(
                  textScaler: ComfortTextScaler(
                    systemScaler: media.textScaler,
                    multiplier: prefs.textScale,
                  ),
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: FeedScreen(scrollToEnd: scrollToEnd),
          );
        },
      ),
    );
  }
}

class _StaticRepository implements FeedRepository {
  const _StaticRepository(this.stories);

  final List<Story> stories;

  @override
  Future<EditionPayload> loadEdition() async =>
      EditionPayload(editionDate: '2026-12-06', stories: stories);
}
