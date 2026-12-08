import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_theme.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/ios_safe_frame.dart';
import '../../design_system/typography_scale.dart';
import '../copresence/quiet_presence_header.dart';
import '../filters/bottom_thumb_bar.dart';
import '../filters/comfort_preferences.dart';
import 'end_of_feed_card.dart';
import 'feed_notifier.dart';
import 'story.dart';
import 'two_layer_story_card.dart';

export '../copresence/quiet_presence_header.dart';
export '../filters/about_safety_sheet.dart';
export '../filters/bottom_thumb_bar.dart';
export '../filters/comfort_settings_sheet.dart';
export '../filters/diagnosis_filter_sheet.dart';
export 'end_of_feed_card.dart';
export 'quiet_nod_button.dart';
export 'two_layer_story_card.dart';

/// The finite feed screen.
class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key, this.scrollToEnd = false});

  final bool scrollToEnd;

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final ScrollController _controller = ScrollController();
  final GlobalKey _viewportKey = GlobalKey();
  final GlobalKey _endCardKey = GlobalKey();
  final Map<String, GlobalKey> _cardKeys = <String, GlobalKey>{};
  final Map<String, FocusNode> _headlineFocusNodes = <String, FocusNode>{};
  final FocusNode _endCardFocusNode =
      FocusNode(debugLabel: 'end-of-feed-heading');
  bool _didScrollToEnd = false;
  bool _atEnd = false;
  bool _canScroll = true;
  bool _keyboardFocusMode = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
    _keyboardFocusMode =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    FocusManager.instance.addHighlightModeListener(_handleHighlightModeChange);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollMetrics());
  }

  @override
  void dispose() {
    FocusManager.instance
        .removeHighlightModeListener(_handleHighlightModeChange);
    _controller.removeListener(_handleScroll);
    _controller.dispose();
    _endCardFocusNode.dispose();
    for (final node in _headlineFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _handleHighlightModeChange(FocusHighlightMode mode) {
    final keyboard = mode == FocusHighlightMode.traditional;
    if (mounted && keyboard != _keyboardFocusMode) {
      setState(() => _keyboardFocusMode = keyboard);
    }
  }

  GlobalKey _keyForStory(String storyId) =>
      _cardKeys.putIfAbsent(storyId, GlobalKey.new);

  FocusNode _focusNodeForStory(String storyId) =>
      _headlineFocusNodes.putIfAbsent(
        storyId,
        () => FocusNode(debugLabel: 'story-headline-$storyId'),
      );

  void _handleScroll() => _syncScrollMetrics();

  void _syncScrollMetrics() {
    if (!mounted || !_controller.hasClients) return;
    final pos = _controller.position;
    final nextCanScroll = pos.maxScrollExtent > 1.0;
    final nextAtEnd = nextCanScroll && pos.pixels >= (pos.maxScrollExtent - 24);
    if (nextCanScroll != _canScroll || nextAtEnd != _atEnd) {
      setState(() {
        _canScroll = nextCanScroll;
        _atEnd = nextAtEnd;
      });
    }
  }

  void _focusDestination({
    required FocusNode focusNode,
    required String announcement,
  }) {
    if (!mounted) return;
    focusNode.requestFocus();
    if (MediaQuery.maybeSupportsAnnounceOf(context) ?? false) {
      final view = View.maybeOf(context);
      if (view != null) {
        SemanticsService.sendAnnouncement(
          view,
          announcement,
          Directionality.of(context),
        );
      }
    }
  }

  Future<void> _nextCard(
    List<Story> visible, {
    required bool isSavedView,
  }) async {
    if (!_controller.hasClients || visible.length <= 1) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);

    final viewportBox =
        _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewportBox != null) {
      for (final story in visible) {
        final ctx = _cardKeys[story.id]?.currentContext;
        final cardBox = ctx?.findRenderObject() as RenderBox?;
        if (ctx != null && cardBox != null && cardBox.hasSize) {
          final dy =
              cardBox.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
          if (dy > 24.0) {
            await Scrollable.ensureVisible(
              ctx,
              duration: duration,
              curve: Curves.easeOutCubic,
              alignment: 0.0,
            );
            _focusDestination(
              focusNode: _focusNodeForStory(story.id),
              announcement: story.headline,
            );
            return;
          }
        }
      }
      final endCtx = _endCardKey.currentContext;
      if (endCtx != null) {
        await Scrollable.ensureVisible(
          endCtx,
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: 0.0,
        );
        _focusDestination(
          focusNode: _endCardFocusNode,
          announcement: isSavedView
              ? AppConfig.savedEndOfFeedMessage
              : AppConfig.caughtUpMessage,
        );
        return;
      }
    }

    final target = _controller.position.maxScrollExtent;
    if (reduceMotion) {
      _controller.jumpTo(target);
    } else {
      await _controller.animateTo(
        target,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
    _focusDestination(
      focusNode: _endCardFocusNode,
      announcement: isSavedView
          ? AppConfig.savedEndOfFeedMessage
          : AppConfig.caughtUpMessage,
    );
  }

  Future<void> _backToTop(List<Story> visible) async {
    if (!_controller.hasClients) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _controller.jumpTo(0);
    } else {
      await _controller.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
    if (visible.isNotEmpty) {
      _focusDestination(
        focusNode: _focusNodeForStory(visible.first.id),
        announcement: visible.first.headline,
      );
    }
  }

  List<Story> _filterStories(FeedState feed, String tag) {
    if (tag == ComfortPreferences.savedFilterTag) {
      return feed.stories
          .where((s) => feed.savedIds.contains(s.id))
          .toList(growable: false);
    }
    return feed.stories
        .where((s) => s.matchesTag(tag))
        .take(AppConfig.sessionCap)
        .toList(growable: false);
  }

  ScrollPhysics _refreshablePhysics(BuildContext context) {
    final base = adaptiveScrollPhysics(context);
    if (base is AlwaysScrollableScrollPhysics) return base;
    return AlwaysScrollableScrollPhysics(parent: base);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(
      comfortPreferencesProvider.select((ComfortPreferences p) => p.cancerTag),
      (String? previous, String next) {
        if (previous == null || previous == next) return;
        ref.read(feedProvider.notifier).collapseExpanded();
        if (_controller.hasClients) {
          _controller.jumpTo(0);
        }
        if (mounted && _atEnd) {
          setState(() => _atEnd = false);
        }
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _syncScrollMetrics());
      },
    );

    final tokens = context.tokens;
    final feed = ref.watch(feedProvider);
    final tag = ref.watch(comfortPreferencesProvider).cancerTag;
    final isSavedView = tag == ComfortPreferences.savedFilterTag;
    final visible = _filterStories(feed, tag);
    final savedCount = feed.stories.isEmpty
        ? feed.savedIds.length
        : feed.stories.where((s) => feed.savedIds.contains(s.id)).length;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final screenSize = MediaQuery.sizeOf(context);
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;
    final isLandscapeCompact = screenHeight > 0 && screenHeight < 430;
    final scrollHeader = effectiveScale >= 1.35 ||
        isLandscapeCompact ||
        (screenWidth > 0 && screenWidth < 360 && effectiveScale >= 1.2) ||
        (screenHeight > 0 && screenHeight < 600 && effectiveScale >= 1.2);

    final overlayStyle = (tokens.isPaper
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light)
        .copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: tokens.card,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness:
          tokens.isPaper ? Brightness.dark : Brightness.light,
    );

    if (widget.scrollToEnd && !_didScrollToEnd && visible.isNotEmpty) {
      _didScrollToEnd = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients) {
          _controller.jumpTo(_controller.position.maxScrollExtent);
          _syncScrollMetrics();
        }
      });
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: Column(
          children: <Widget>[
            Expanded(
              child: IosSafeFrame(
                includeBottom: false,
                child: Column(
                  children: <Widget>[
                    if (!scrollHeader)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: const QuietPresenceHeader(),
                        ),
                      ),
                    Expanded(
                      key: _viewportKey,
                      child: feed.loading && feed.stories.isEmpty
                          ? AdaptiveScrollConfiguration(
                              child: SingleChildScrollView(
                                physics: _refreshablePhysics(context),
                                child: Column(
                                  children: <Widget>[
                                    if (scrollHeader)
                                      Center(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                              maxWidth: 680),
                                          child: const QuietPresenceHeader(),
                                        ),
                                      ),
                                    const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 64),
                                      child: AdaptiveLoadingIndicator(
                                        message: 'Loading your edition',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Stack(
                              children: <Widget>[
                                AdaptiveScrollConfiguration(
                                  child: RefreshIndicator.adaptive(
                                    color: tokens.sage,
                                    backgroundColor: tokens.card,
                                    onRefresh: () => ref
                                        .read(feedProvider.notifier)
                                        .refresh(),
                                    child: NotificationListener<
                                        ScrollMetricsNotification>(
                                      onNotification:
                                          (ScrollMetricsNotification _) {
                                        WidgetsBinding.instance
                                            .addPostFrameCallback((_) {
                                          _syncScrollMetrics();
                                        });
                                        return false;
                                      },
                                      child: SingleChildScrollView(
                                        controller: _controller,
                                        physics: _refreshablePhysics(context),
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        child: Center(
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                                maxWidth: 680),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: <Widget>[
                                                if (scrollHeader)
                                                  const QuietPresenceHeader(),
                                                if (feed.isOfflineCache)
                                                  _OfflineCacheBanner(
                                                    checking: feed.loading,
                                                    isStale: feed.isStaleCache,
                                                    onRetry: () => ref
                                                        .read(feedProvider
                                                            .notifier)
                                                        .refresh(),
                                                  ),
                                                if (feed.errorMessage != null &&
                                                    feed.stories.isEmpty)
                                                  _FeedErrorCard(
                                                    message: feed.errorMessage!,
                                                    onRetry: () => ref
                                                        .read(feedProvider
                                                            .notifier)
                                                        .refresh(),
                                                  )
                                                else if (visible.isEmpty)
                                                  _EmptyFilterCard(
                                                    selectedTag: tag,
                                                    hasAnyServerStories:
                                                        feed.stories.isNotEmpty,
                                                    onResetFilter: () => ref
                                                        .read(
                                                            comfortPreferencesProvider
                                                                .notifier)
                                                        .setCancerTag(
                                                          ComfortPreferences
                                                              .allCancerAdvancesTag,
                                                        ),
                                                    onRefresh: () => ref
                                                        .read(feedProvider
                                                            .notifier)
                                                        .refresh(),
                                                  )
                                                else ...<Widget>[
                                                  for (int i = 0;
                                                      i < visible.length;
                                                      i++)
                                                    TwoLayerStoryCard(
                                                      key: _keyForStory(
                                                          visible[i].id),
                                                      story: visible[i],
                                                      expanded:
                                                          feed.expandedId ==
                                                              visible[i].id,
                                                      nodded: feed.noddedIds
                                                          .contains(
                                                              visible[i].id),
                                                      saved: feed.savedIds
                                                          .contains(
                                                              visible[i].id),
                                                      index: i,
                                                      total: visible.length,
                                                      headlineFocusNode:
                                                          _focusNodeForStory(
                                                              visible[i].id),
                                                    ),
                                                  EndOfFeedCard(
                                                    key: _endCardKey,
                                                    isSavedView: isSavedView,
                                                    headingFocusNode:
                                                        _endCardFocusNode,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (!_keyboardFocusMode) ...<Widget>[
                                  // Subtle 8dp top & bottom canvas fades soften
                                  // scroll clipping when browsing by touch.
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    height: 8,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: <Color>[
                                              tokens.canvas,
                                              tokens.canvas
                                                  .withValues(alpha: 0),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    left: 0,
                                    right: 0,
                                    height: 8,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.bottomCenter,
                                            end: Alignment.topCenter,
                                            colors: <Color>[
                                              tokens.canvas,
                                              tokens.canvas
                                                  .withValues(alpha: 0),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
            BottomThumbBar(
              onNext: () => _nextCard(visible, isSavedView: isSavedView),
              onBackToTop: () => _backToTop(visible),
              atEnd: _atEnd,
              itemCount: visible.length,
              savedCount: savedCount,
              canScroll: _canScroll,
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineCacheBanner extends StatelessWidget {
  const _OfflineCacheBanner({
    required this.onRetry,
    this.checking = false,
    this.isStale = false,
  });

  final VoidCallback onRetry;
  final bool checking;
  final bool isStale;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final retryButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
      child: OutlinedButton(
        onPressed: checking ? null : onRetry,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: BorderSide(color: tokens.controlBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ).copyWith(
          side: CompanionTheme.focusAwareSide(tokens, tokens.controlBorder),
          animationDuration: reduceMotion ? Duration.zero : null,
        ),
        child: Text(
          checking ? 'Checking...' : 'Retry',
          softWrap: true,
          style: TypographyScale.uiLabel(tokens).copyWith(
            color: checking ? tokens.secondaryText : tokens.sage,
          ),
        ),
      ),
    );
    final bannerText = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          AppConfig.offlineCacheBannerText,
          style: TypographyScale.secondary(tokens)
              .copyWith(color: tokens.primaryText, fontSize: 15),
        ),
        if (isStale) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            'Saved edition is more than 7 days old.',
            style: TypographyScale.secondary(tokens).copyWith(fontSize: 14),
          ),
        ],
      ],
    );

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey<String>('offline-cache-banner'),
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: tokens.well,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tokens.controlBorder),
        ),
        child: effectiveScale > 1.5
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  bannerText,
                  const SizedBox(height: 10),
                  retryButton,
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(child: bannerText),
                  const SizedBox(width: 12),
                  retryButton,
                ],
              ),
      ),
    );
  }
}

class _EmptyFilterCard extends StatelessWidget {
  const _EmptyFilterCard({
    required this.selectedTag,
    required this.hasAnyServerStories,
    required this.onResetFilter,
    required this.onRefresh,
  });

  final String selectedTag;
  final bool hasAnyServerStories;
  final VoidCallback onResetFilter;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isSaved = selectedTag == ComfortPreferences.savedFilterTag;
    final isServerEmpty = !isSaved &&
        (!hasAnyServerStories ||
            selectedTag == ComfortPreferences.allCancerAdvancesTag);

    final String headline;
    final String detail;
    final String buttonLabel;
    final VoidCallback onAction;

    if (isSaved) {
      headline = 'No saved stories yet';
      detail =
          'Tap "Save for my oncologist" on any card to keep it handy for your next clinic visit.';
      buttonLabel = 'Show all cancer advances';
      onAction = onResetFilter;
    } else if (isServerEmpty) {
      headline = 'No stories available right now';
      detail =
          'The latest curated edition has no published stories yet. Check back soon or refresh to check for new summaries.';
      buttonLabel = 'Refresh edition';
      onAction = onRefresh;
    } else {
      headline = 'No $selectedTag stories in this edition yet';
      detail =
          'Every published story is filtered privately on your device. You can return to all curated advances anytime.';
      buttonLabel = 'Show all cancer advances';
      onAction = onResetFilter;
    }

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey<String>('empty-filter-card'),
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: tokens.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tokens.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              container: true,
              header: true,
              child: Text(
                headline,
                style: TypographyScale.headline(tokens),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              detail,
              style: TypographyScale.bodyLayerTwo(tokens),
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
              child: OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(56, 52),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  side: BorderSide(color: tokens.sage),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ).copyWith(
                  side: CompanionTheme.focusAwareSide(tokens, tokens.sage),
                  animationDuration: reduceMotion ? Duration.zero : null,
                ),
                child: Text(
                  buttonLabel,
                  softWrap: true,
                  textAlign: TextAlign.center,
                  style: TypographyScale.uiLabel(tokens)
                      .copyWith(color: tokens.sage),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedErrorCard extends StatelessWidget {
  const _FeedErrorCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey<String>('feed-error-card'),
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: tokens.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tokens.controlBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              container: true,
              header: true,
              child: Text(
                'Unable to reach the edition',
                style: TypographyScale.headline(tokens),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: TypographyScale.bodyLayerTwo(tokens),
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
              child: OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(56, 52),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  side: BorderSide(color: tokens.sage),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ).copyWith(
                  side: CompanionTheme.focusAwareSide(tokens, tokens.sage),
                  animationDuration: reduceMotion ? Duration.zero : null,
                ),
                child: Text(
                  'Try again',
                  softWrap: true,
                  textAlign: TextAlign.center,
                  style: TypographyScale.uiLabel(tokens)
                      .copyWith(color: tokens.sage),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
