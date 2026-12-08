import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/core/licenses/font_licenses.dart';
import 'src/core/platform/clinic_tools_channel.dart';
import 'src/design_system/companion_theme.dart';
import 'src/design_system/companion_tokens.dart';
import 'src/features/clinic_prep/clinic_visit_prep.dart';
import 'src/features/feed/feed_notifier.dart';
import 'src/features/feed/feed_repository.dart';
import 'src/features/feed/feed_screen.dart';
import 'src/features/feed/story.dart';
import 'src/features/filters/comfort_preferences.dart';

export 'src/features/clinic_prep/clinic_visit_prep.dart';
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
/// [noddedStoryIds], [savedStoryIds], [initialSavedSnapshots],
/// [initialGeneralVisitQuestion], [initialEditionDate], and [scrollToEnd] allow
/// widget and golden tests to render exact states without network or storage.
class ChairsideApp extends StatelessWidget {
  const ChairsideApp({
    super.key,
    this.initialStories,
    this.initialPreferences,
    this.expandedStoryId,
    this.noddedStoryIds = const <String>{},
    this.savedStoryIds = const <String>{},
    this.initialSavedSnapshots = const <String, SavedStoryEntry>{},
    this.initialGeneralVisitQuestion = '',
    this.initialEditionDate,
    this.scrollToEnd = false,
    this.platform,
  });

  final List<Story>? initialStories;
  final ComfortPreferences? initialPreferences;
  final String? expandedStoryId;
  final Set<String> noddedStoryIds;
  final Set<String> savedStoryIds;
  final Map<String, SavedStoryEntry> initialSavedSnapshots;
  final String initialGeneralVisitQuestion;
  final String? initialEditionDate;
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
              initialEditionDate: initialEditionDate,
              initialExpandedId: expandedStoryId,
              initialNoddedIds: noddedStoryIds,
              initialSavedIds: savedStoryIds,
              initialSavedSnapshots: initialSavedSnapshots,
              initialGeneralVisitQuestion: initialGeneralVisitQuestion,
              restoreLocalMarks: false,
            );
          }),
        if (initialPreferences != null)
          comfortPreferencesProvider.overrideWith(
            (ref) => ComfortPreferencesNotifier(initialPreferences),
          ),
      ],
      child: _ChairsideMaterialHost(
        platform: platform,
        scrollToEnd: scrollToEnd,
      ),
    );
  }
}

class _ChairsideMaterialHost extends ConsumerStatefulWidget {
  const _ChairsideMaterialHost({
    required this.platform,
    required this.scrollToEnd,
  });

  final TargetPlatform? platform;
  final bool scrollToEnd;

  @override
  ConsumerState<_ChairsideMaterialHost> createState() =>
      _ChairsideMaterialHostState();
}

class _ChairsideMaterialHostState extends ConsumerState<_ChairsideMaterialHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      ref.read(speechProvider.notifier).stop();
    }
  }

  @override
  void didChangeAccessibilityFeatures() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(comfortPreferencesProvider);
    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ??
        View.maybeOf(context)
            ?.platformDispatcher
            .accessibilityFeatures
            .disableAnimations ??
        false;
    final theme = CompanionTheme.build(
      CompanionTokens.resolve(paperMode: prefs.paperMode, highContrast: false),
      platform: widget.platform,
    );
    final highContrastTheme = CompanionTheme.build(
      CompanionTokens.resolve(paperMode: prefs.paperMode, highContrast: true),
      platform: widget.platform,
    );

    return MaterialApp(
      title: 'Chairside',
      debugShowCheckedModeBanner: false,
      theme: theme,
      highContrastTheme: highContrastTheme,
      themeAnimationDuration:
          disableAnimations ? Duration.zero : kThemeAnimationDuration,
      themeAnimationStyle:
          disableAnimations ? AnimationStyle.noAnimation : null,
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
      home: FeedScreen(scrollToEnd: widget.scrollToEnd),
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
