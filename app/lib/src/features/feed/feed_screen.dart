import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../design_system/adaptive_controls.dart';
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
  bool _didScrollToEnd = false;
  bool _atEnd = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleScroll);
    _controller.dispose();
    super.dispose();
  }

  GlobalKey _keyForStory(String storyId) =>
      _cardKeys.putIfAbsent(storyId, GlobalKey.new);

  void _handleScroll() {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final nowAtEnd =
        pos.maxScrollExtent > 0 && pos.pixels >= (pos.maxScrollExtent - 24);
    if (nowAtEnd != _atEnd) {
      setState(() => _atEnd = nowAtEnd);
    }
  }

  Future<void> _nextCard(List<Story> visible) async {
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
  }

  void _backToTop() {
    if (!_controller.hasClients) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _controller.jumpTo(0);
    } else {
      _controller.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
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
    final tokens = context.tokens;
    final feed = ref.watch(feedProvider);
    final tag = ref.watch(comfortPreferencesProvider).cancerTag;
    final visible = _filterStories(feed, tag);
    final savedCount = feed.stories.isEmpty
        ? feed.savedIds.length
        : feed.stories.where((s) => feed.savedIds.contains(s.id)).length;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final scrollHeader = effectiveScale > 1.5;

    final overlayStyle = (tokens.isPaper
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light)
        .copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: tokens.card,
      systemNavigationBarIconBrightness:
          tokens.isPaper ? Brightness.dark : Brightness.light,
    );

    if (widget.scrollToEnd && !_didScrollToEnd && visible.isNotEmpty) {
      _didScrollToEnd = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients) {
          _controller.jumpTo(_controller.position.maxScrollExtent);
          if (mounted && !_atEnd) {
            setState(() => _atEnd = true);
          }
        }
      });
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: IosSafeFrame(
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
                                    constraints:
                                        const BoxConstraints(maxWidth: 680),
                                    child: const QuietPresenceHeader(),
                                  ),
                                ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 64),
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
                              onRefresh: () =>
                                  ref.read(feedProvider.notifier).refresh(),
                              child: SingleChildScrollView(
                                controller: _controller,
                                physics: _refreshablePhysics(context),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 680),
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
                                                .read(feedProvider.notifier)
                                                .refresh(),
                                          ),
                                        if (feed.errorMessage != null &&
                                            feed.stories.isEmpty)
                                          _FeedErrorCard(
                                            message: feed.errorMessage!,
                                            onRetry: () => ref
                                                .read(feedProvider.notifier)
                                                .refresh(),
                                          )
                                        else if (visible.isEmpty)
                                          _EmptyFilterCard(
                                            selectedTag: tag,
                                            onReset: () {
                                              if (tag ==
                                                  ComfortPreferences
                                                      .allCancerAdvancesTag) {
                                                ref
                                                    .read(feedProvider.notifier)
                                                    .refresh();
                                              } else {
                                                ref
                                                    .read(
                                                        comfortPreferencesProvider
                                                            .notifier)
                                                    .setCancerTag(
                                                      ComfortPreferences
                                                          .allCancerAdvancesTag,
                                                    );
                                              }
                                            },
                                          )
                                        else ...<Widget>[
                                          for (int i = 0;
                                              i < visible.length;
                                              i++)
                                            TwoLayerStoryCard(
                                              key: _keyForStory(visible[i].id),
                                              story: visible[i],
                                              expanded: feed.expandedId ==
                                                  visible[i].id,
                                              nodded: feed.noddedIds
                                                  .contains(visible[i].id),
                                              saved: feed.savedIds
                                                  .contains(visible[i].id),
                                              index: i,
                                              total: visible.length,
                                            ),
                                          EndOfFeedCard(key: _endCardKey),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Subtle 18dp top & bottom canvas fades soften scroll
                          // clipping so lines never slice harshly mid-glyph.
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: 18,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: <Color>[
                                      tokens.canvas,
                                      tokens.canvas.withValues(alpha: 0),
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
                            height: 18,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: <Color>[
                                      tokens.canvas,
                                      tokens.canvas.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              BottomThumbBar(
                onNext: () => _nextCard(visible),
                onBackToTop: _backToTop,
                atEnd: _atEnd,
                itemCount: visible.length,
                savedCount: savedCount,
              ),
            ],
          ),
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

    return Container(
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
    );
  }
}

class _EmptyFilterCard extends StatelessWidget {
  const _EmptyFilterCard({
    required this.selectedTag,
    required this.onReset,
  });

  final String selectedTag;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isSaved = selectedTag == ComfortPreferences.savedFilterTag;
    final isAll = selectedTag == ComfortPreferences.allCancerAdvancesTag;
    final headline = isSaved
        ? 'No saved stories yet'
        : isAll
            ? 'No stories available right now'
            : 'No $selectedTag stories in this edition yet';
    final detail = isSaved
        ? 'Tap "Save for my oncologist" on any card to keep it handy for your next clinic visit.'
        : 'Every published story is filtered privately on your device. You can return to all curated advances anytime.';

    return Container(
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
              onPressed: onReset,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(56, 52),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                side: BorderSide(color: tokens.sage),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'Show all cancer advances',
                softWrap: true,
                textAlign: TextAlign.center,
                style: TypographyScale.uiLabel(tokens)
                    .copyWith(color: tokens.sage),
              ),
            ),
          ),
        ],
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
    return Container(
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
    );
  }
}
