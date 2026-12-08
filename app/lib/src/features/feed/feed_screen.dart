import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/platform/clinic_tools_channel.dart';
import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_theme.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/ios_safe_frame.dart';
import '../../design_system/typography_scale.dart';
import '../clinic_prep/clinic_visit_prep.dart';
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
  bool _userLeftEnd = false;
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
    _userLeftEnd = true;
    if (!_controller.hasClients || visible.length <= 1) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);

    final viewportBox =
        _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewportBox != null) {
      final atTop = _controller.position.pixels <= 8.0;
      for (int i = 0; i < visible.length; i++) {
        final story = visible[i];
        final ctx = _cardKeys[story.id]?.currentContext;
        final cardBox = ctx?.findRenderObject() as RenderBox?;
        if (ctx != null && cardBox != null && cardBox.hasSize) {
          final dy =
              cardBox.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
          final isInitialTopCard =
              i == 0 && atTop && dy < viewportBox.size.height * 0.6;
          if (dy > 24.0 && !isInitialTopCard) {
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
    _userLeftEnd = true;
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
      return feed.resolvedSavedStories;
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
        ref.read(speechProvider.notifier).stop();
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
    ref.listen<bool>(
      speechProvider.select((SpeechState s) => s.available),
      (bool? previous, bool next) {
        if (widget.scrollToEnd && !_userLeftEnd && previous != next) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _controller.hasClients) {
              _controller.jumpTo(_controller.position.maxScrollExtent);
              _syncScrollMetrics();
            }
          });
        }
      },
    );

    final tokens = context.tokens;
    final feed = ref.watch(feedProvider);
    final tag = ref.watch(comfortPreferencesProvider).cancerTag;
    final isSavedView = tag == ComfortPreferences.savedFilterTag;
    final hasActiveFilter = tag != ComfortPreferences.allCancerAdvancesTag;
    final visible = _filterStories(feed, tag);
    final savedCount = feed.resolvedSavedCount;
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

    final showFreshnessBar =
        feed.stories.isNotEmpty || feed.editionDate.isNotEmpty;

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
                                                if (hasActiveFilter)
                                                  _ActiveFilterStrip(
                                                    tag: tag,
                                                    savedCount: savedCount,
                                                    onClear: () => ref
                                                        .read(
                                                            comfortPreferencesProvider
                                                                .notifier)
                                                        .setCancerTag(
                                                          ComfortPreferences
                                                              .allCancerAdvancesTag,
                                                        ),
                                                  ),
                                                if (showFreshnessBar)
                                                  _EditionFreshnessBar(
                                                    editionDateLabel: feed
                                                        .formattedEditionDate,
                                                    cachedAt: feed.cachedAt,
                                                    isOfflineCache:
                                                        feed.isOfflineCache,
                                                    refreshing: feed.loading,
                                                    onRefresh: () => ref
                                                        .read(feedProvider
                                                            .notifier)
                                                        .refresh(),
                                                  ),
                                                if (feed.isOfflineCache)
                                                  _OfflineCacheBanner(
                                                    checking: feed.loading,
                                                    isStale: feed.isStaleCache,
                                                    onRetry: () => ref
                                                        .read(feedProvider
                                                            .notifier)
                                                        .refresh(),
                                                  ),
                                                if (isSavedView &&
                                                    (visible.isNotEmpty ||
                                                        feed.generalVisitQuestion
                                                            .isNotEmpty))
                                                  _ClinicVisitPrepHeader(
                                                    savedStories: visible,
                                                    snapshots:
                                                        feed.savedSnapshots,
                                                    inactiveIds:
                                                        feed.inactiveSavedIds,
                                                    generalQuestion:
                                                        feed.generalVisitQuestion,
                                                    onSaveGeneralQuestion: (q) =>
                                                        ref
                                                            .read(feedProvider
                                                                .notifier)
                                                            .setGeneralVisitQuestion(
                                                                q),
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
                                                      isInactiveSaved:
                                                          feed.isInactiveSaved(
                                                              visible[i].id),
                                                      savedQuestion:
                                                          feed.questionFor(
                                                                  visible[i]
                                                                      .id) ??
                                                              '',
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
                                                    onRefresh: () => ref
                                                        .read(feedProvider
                                                            .notifier)
                                                        .refresh(),
                                                    refreshing: feed.loading,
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

class _ActiveFilterStrip extends StatelessWidget {
  const _ActiveFilterStrip({
    required this.tag,
    required this.savedCount,
    required this.onClear,
  });

  final String tag;
  final int savedCount;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final displayLabel = tag == ComfortPreferences.savedFilterTag
        ? 'Showing: Saved ($savedCount)'
        : 'Showing: $tag';

    final clearButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
      child: OutlinedButton(
        key: const ValueKey<String>('clear-filter-button'),
        onPressed: onClear,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: BorderSide(color: tokens.sage),
          backgroundColor: tokens.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ).copyWith(
          side: CompanionTheme.focusAwareSide(tokens, tokens.sage),
          animationDuration: reduceMotion ? Duration.zero : null,
        ),
        child: Semantics(
          label: 'Show all cancer advances',
          child: Text(
            'Show all',
            softWrap: true,
            textAlign: TextAlign.center,
            style: TypographyScale.uiLabel(tokens).copyWith(
              color: tokens.sage,
            ),
          ),
        ),
      ),
    );

    final labelWidget = Text(
      displayLabel,
      style: TypographyScale.uiLabel(tokens).copyWith(
        color: tokens.primaryText,
      ),
    );

    return Container(
      key: const ValueKey<String>('active-filter-strip'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.well,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.controlBorder),
      ),
      child: effectiveScale > 1.5
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                labelWidget,
                const SizedBox(height: 10),
                clearButton,
              ],
            )
          : Row(
              children: <Widget>[
                Expanded(child: labelWidget),
                const SizedBox(width: 12),
                clearButton,
              ],
            ),
    );
  }
}

class _EditionFreshnessBar extends StatelessWidget {
  const _EditionFreshnessBar({
    required this.editionDateLabel,
    required this.cachedAt,
    required this.isOfflineCache,
    required this.refreshing,
    required this.onRefresh,
  });

  final String? editionDateLabel;
  final DateTime? cachedAt;
  final bool isOfflineCache;
  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final screenWidth = MediaQuery.sizeOf(context).width;

    final String stampText;
    final String spokenStamp;
    if (isOfflineCache) {
      final savedDate = cachedAt != null
          ? Story.formatCalendarDate(cachedAt!)
          : editionDateLabel;
      stampText = savedDate != null
          ? 'Offline edition \u00B7 saved $savedDate'
          : 'Offline edition \u00B7 saved locally';
      spokenStamp = savedDate != null
          ? 'Offline edition, saved $savedDate'
          : 'Offline edition, saved locally';
    } else {
      final liveDate = editionDateLabel ?? 'Latest';
      stampText = 'Edition \u00B7 $liveDate';
      spokenStamp = 'Edition, $liveDate';
    }

    final refreshButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
      child: OutlinedButton(
        key: const ValueKey<String>('edition-refresh-button'),
        onPressed: refreshing ? null : onRefresh,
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
          refreshing ? 'Refreshing...' : 'Refresh',
          softWrap: true,
          textAlign: TextAlign.center,
          style: TypographyScale.uiLabel(tokens).copyWith(
            color: refreshing ? tokens.secondaryText : tokens.sage,
            fontSize: 14,
          ),
        ),
      ),
    );

    final stampWidget = Text(
      stampText,
      semanticsLabel: spokenStamp,
      style: TypographyScale.badge(tokens).copyWith(
        color: tokens.secondaryText,
        fontWeight: FontWeight.w400,
        fontVariations: TypographyScale.weightVariation(FontWeight.w400),
      ),
    );

    final stackVertical =
        effectiveScale > 1.5 || (screenWidth > 0 && screenWidth < 340);

    return Padding(
      key: const ValueKey<String>('edition-freshness-bar'),
      padding: const EdgeInsets.fromLTRB(20, 4, 16, 6),
      child: stackVertical
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                stampWidget,
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: refreshButton,
                ),
              ],
            )
          : Row(
              children: <Widget>[
                Expanded(child: stampWidget),
                const SizedBox(width: 12),
                refreshButton,
              ],
            ),
    );
  }
}

class _ClinicVisitPrepHeader extends StatelessWidget {
  const _ClinicVisitPrepHeader({
    required this.savedStories,
    required this.snapshots,
    required this.inactiveIds,
    required this.generalQuestion,
    required this.onSaveGeneralQuestion,
  });

  final List<Story> savedStories;
  final Map<String, SavedStoryEntry> snapshots;
  final Set<String> inactiveIds;
  final String generalQuestion;
  final ValueChanged<String> onSaveGeneralQuestion;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final formattedList = ClinicVisitFormatter.formatVisitList(
      stories: savedStories,
      snapshots: snapshots,
      inactiveIds: inactiveIds,
      generalQuestion: generalQuestion,
    );

    return Container(
      key: const ValueKey<String>('clinic-visit-prep-header'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(18),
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
              'Clinic Visit Prep',
              style: TypographyScale.headline(tokens),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Saved summaries and your private questions stay locally on this device so you can review or print them before an appointment.',
            style: TypographyScale.secondary(tokens).copyWith(fontSize: 15),
          ),
          const SizedBox(height: 14),
          InlineClinicQuestionEditor(
            key: const ValueKey<String>('clinic-visit-general-editor'),
            addButtonKey:
                const ValueKey<String>('clinic-visit-header-add-question'),
            inputKey: const ValueKey<String>('clinic-visit-header-input'),
            title: 'Question for my oncologist',
            addButtonLabel: 'Add question for my oncologist',
            editButtonLabel: 'Edit visit question',
            hintText: 'Add a general question for your next appointment',
            question: generalQuestion,
            onSave: onSaveGeneralQuestion,
          ),
          if (savedStories.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
              child: OutlinedButton(
                key: const ValueKey<String>('share-visit-list-button'),
                onPressed: () => shareOrCopyVisitList(
                  context,
                  formattedText: formattedList,
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(56, 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  side: BorderSide(color: tokens.sage),
                  backgroundColor: tokens.well,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ).copyWith(
                  side: CompanionTheme.focusAwareSide(tokens, tokens.sage),
                  animationDuration: reduceMotion ? Duration.zero : null,
                ),
                child: Text(
                  'Share / Print visit list',
                  softWrap: true,
                  textAlign: TextAlign.center,
                  style: TypographyScale.uiLabel(tokens).copyWith(
                    color: tokens.sage,
                  ),
                ),
              ),
            ),
          ],
        ],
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
