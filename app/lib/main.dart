import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

void main() {
  runApp(const ChairsideApp());
}


/// Chairside root widget.
///
/// [initialStories], [initialPreferences], [expandedStoryId], and
/// [scrollToEnd] exist so golden mockup tests can render exact states
/// without network or storage.
class ChairsideApp extends StatelessWidget {
  const ChairsideApp({
    super.key,
    this.initialStories,
    this.initialPreferences,
    this.expandedStoryId,
    this.noddedStoryIds = const <String>{},
    this.scrollToEnd = false,
    this.platform,
  });

  final List<Story>? initialStories;
  final ComfortPreferences? initialPreferences;
  final String? expandedStoryId;
  final Set<String> noddedStoryIds;
  final bool scrollToEnd;
  final TargetPlatform? platform;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        if (initialStories != null)
          feedProvider.overrideWith((ref) {
            final notifier = FeedNotifier(
              _StaticRepository(initialStories!),
              initialStories: initialStories,
            );
            if (expandedStoryId != null) {
              notifier.toggleExpanded(expandedStoryId!);
            }
            for (final id in noddedStoryIds) {
              notifier.sendNod(id);
            }
            return notifier;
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
              final systemScale = media.textScaler.scale(1.0);
              final combined =
                  (systemScale * prefs.textScale).clamp(0.8, 2.0);
              return MediaQuery(
                data: media.copyWith(
                  textScaler: TextScaler.linear(combined),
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
