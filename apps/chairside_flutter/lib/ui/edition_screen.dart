import 'dart:async';
import 'dart:math' as math;

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../reader_controller.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'chairside_twin.dart';
import 'dock.dart';
import 'masthead.dart';
import 'panes.dart';
import 'pressable.dart';
import 'reader_sheet.dart';
import 'sheets.dart';
import 'story_sheet.dart';

/// The whole edition: one story on each page, and rest on the last.
///
/// Only buttons turn a page. Nothing depends on a swipe.
class EditionScreen extends StatefulWidget {
  /// Creates the screen.
  const EditionScreen({super.key});

  /// Finds the part where a page fades out behind the dock.
  static const fadeKey = Key('fade');

  /// Finds what covers the page behind the status bar.
  static const clockKey = Key('clock');

  @override
  State<EditionScreen> createState() => _EditionScreenState();
}

class _EditionScreenState extends State<EditionScreen> {
  Timer? _handoffTimer;
  var _handoffGeneration = 0;
  var _openSheets = 0;
  var _pendingJumpFocus = false;
  var _accessibleNavigation = false;
  String? _lastPageKey;
  FocusNode? _activePageFocus;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final accessibleNavigation = MediaQuery.accessibleNavigationOf(context);
    if (accessibleNavigation && !_accessibleNavigation) {
      if (ReaderScope.read(context).speakingStoryId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _accessibleNavigation) {
            ReaderScope.read(context).stopListening();
          }
        });
      }
    }
    _accessibleNavigation = accessibleNavigation;
  }

  void _cancelHandoff() {
    _handoffGeneration++;
    _handoffTimer?.cancel();
    _handoffTimer = null;
  }

  void _attachPageFocus(FocusNode node) => _activePageFocus = node;

  void _detachPageFocus(FocusNode node) {
    if (_activePageFocus == node) _activePageFocus = null;
  }

  void _schedulePageFocus(ReaderThemeData theme) {
    _cancelHandoff();
    if (_openSheets > 0) return;
    final generation = _handoffGeneration;
    void land() {
      if (!mounted || _openSheets > 0 || generation != _handoffGeneration) {
        return;
      }
      final node = _activePageFocus;
      if (node != null && node.canRequestFocus) node.requestFocus();
    }

    final delay = theme.duration(MotionToken.advance);
    if (theme.reduceMotion || delay == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) => land());
    } else {
      _handoffTimer = Timer(delay, land);
    }
  }

  void _openSheet(Widget sheet, {VoidCallback? onClose}) {
    _cancelHandoff();
    ReaderScope.read(context).pauseListening();
    setState(() => _openSheets++);
    unawaited(
      ReaderSheet.open(context, (_) => sheet).whenComplete(() {
        if (mounted) {
          setState(() => _openSheets--);
        } else {
          _openSheets--;
        }
        onClose?.call();
        if (_pendingJumpFocus && _openSheets == 0 && mounted) {
          _pendingJumpFocus = false;
          _schedulePageFocus(ReaderTheme.of(context));
        }
      }),
    );
  }

  void _jumpToStory(String storyId) {
    ReaderScope.read(context).jumpToStory(storyId);
    _pendingJumpFocus = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _cancelHandoff();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final controller = ReaderScope.of(context, aspect: ReaderAspect.navigation);
    final filter = ReaderScope.of(
      context,
      aspect: ReaderAspect.filter,
    ).state.filter;
    final ReaderController(:deck, :stories) = controller;
    final filterLabel = switch (filter) {
      StoryFilter(savedOnly: true) => AppCopy.filterSaved,
      StoryFilter(:final topics) when topics.isNotEmpty =>
        AppCopy.dockFilterCount(topics.length),
      _ => AppCopy.dockFilter,
    };
    void openVisitPrep() => _openSheet(
      VisitPrepSheet(onJumpToStory: _jumpToStory),
      onClose: () =>
          controller.clearLastRemoved(origin: RemovalOrigin.visitPrep),
    );
    final visitPrepLabel = controller.hasRetractedSaved
        ? AppCopy.dockVisitPrepCount(controller.retractedSavedCount)
        : AppCopy.dockVisitPrep;
    final actions = DockActions(
      tools: [
        DockAction(
          filterLabel,
          LineIcon.filter,
          () => _openSheet(const FilterSheet()),
          isActive: !filter.isEverything,
        ),
        DockAction(
          AppCopy.dockComfort,
          LineIcon.comfort,
          () => _openSheet(const ComfortSheet()),
        ),
        DockAction(
          visitPrepLabel,
          LineIcon.visitPrep,
          openVisitPrep,
          isAttention: controller.hasRetractedSaved,
          semanticsLabel: controller.hasRetractedSaved
              ? AppCopy.dockVisitPrepRetracted(controller.retractedSavedCount)
              : null,
        ),
        DockAction(
          AppCopy.dockAbout,
          LineIcon.about,
          () => _openSheet(const AboutSheet()),
        ),
      ],
      previous: deck.canGoBack
          ? DockAction(
              AppCopy.dockPrevious,
              LineIcon.previous,
              controller.previous,
            )
          : null,
      main: switch (deck) {
        _ when stories.isEmpty => null,
        EditionDeck(isAtEnd: true) => DockAction(
          AppCopy.dockTop,
          LineIcon.top,
          controller.toTop,
        ),
        _ => DockAction(AppCopy.dockNext, LineIcon.next, controller.next),
      },
    );
    final dock = DockShape.of(theme, actions);
    final after = _AfterPage(
      room: dock.height == 0
          ? theme.bottomMargin + ChairsideTokens.spaceXl
          : dock.height + theme.bottomMargin + ChairsideTokens.spaceXxl,
      bottomClearance: dock.height == 0
          ? theme.bottomMargin + ChairsideTokens.spaceM
          : dock.height + theme.bottomMargin + ChairsideTokens.spaceM,
      rows: dock.layout == DockLayout.stacked ? DockRows(actions) : null,
      onPageFocusAttach: _attachPageFocus,
      onPageFocusDetach: _detachPageFocus,
    );
    final (key, page) = switch (controller.emptyNote) {
      ReaderNotice.noStories => (
        'end',
        _RestingPage(
          after: after,
          headline: ReaderNotice.noStories.text,
          onReviewVisitPrep: openVisitPrep,
          isNoStories: true,
        ),
      ),
      _ when stories.isEmpty => (
        'notice',
        _NoticePage(after: after, onReviewVisitPrep: openVisitPrep),
      ),
      _ when deck.isAtEnd => (
        'end',
        _RestingPage(
          after: after,
          headline: switch (filter) {
            StoryFilter(savedOnly: true) => AppCopy.endCardSavedHeadline,
            StoryFilter(:final topics) when topics.isNotEmpty =>
              AppCopy.endCardFilteredHeadline,
            _ => AppCopy.endCardHeadline,
          },
          onReviewVisitPrep: openVisitPrep,
        ),
      ),
      _ => (
        stories[deck.index].id,
        _StoryPage(
          story: stories[deck.index],
          place: EditionPlace.story(deck.index + 1, stories.length),
          after: after,
          onOpenWord: (item) => _openSheet(GlossarySheet(item)),
          onReviewVisitPrep: openVisitPrep,
        ),
      ),
    };
    if (_lastPageKey != null && _lastPageKey != key) {
      _schedulePageFocus(theme);
    }
    _lastPageKey = key;
    final isTyping = MediaQuery.viewInsetsOf(context).bottom > 0;
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: theme.palette.canvas),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(0),
                  child: FocusTraversalGroup(
                    policy: ReadingOrderTraversalPolicy(),
                    child: _TurningPages(
                      index: deck.index,
                      child: KeyedSubtree(key: ValueKey(key), child: page),
                    ),
                  ),
                ),
              ),
              if (dock.height == 0)
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: theme.columnWidth),
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(0.5),
                      child: InlineUndoBar(
                        isVisible: !isTyping && _openSheets == 0,
                        padding: EdgeInsets.fromLTRB(
                          ChairsideTokens.dock.margin,
                          ChairsideTokens.spaceS,
                          ChairsideTokens.dock.margin,
                          theme.bottomMargin,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BottomChrome(
              dock: dock,
              actions: actions,
              showUndoBar: _openSheets == 0,
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders either the keyboard-first [DoneBar] while typing on the page or the
/// floating [Dock], isolating focus and inset rebuilds from [EditionScreen].
class _BottomChrome extends StatefulWidget {
  const _BottomChrome({
    required this.dock,
    required this.actions,
    required this.showUndoBar,
  });

  final DockShape dock;
  final DockActions actions;
  final bool showUndoBar;

  @override
  State<_BottomChrome> createState() => _BottomChromeState();
}

class _BottomChromeState extends State<_BottomChrome> {
  var _hasEditableFocus = false;

  @override
  void initState() {
    super.initState();
    _hasEditableFocus = DoneBar.hasEditableFocus();
    DoneBar.editableFocusListenable.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    DoneBar.editableFocusListenable.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final hasEditable = DoneBar.hasEditableFocus();
    if (hasEditable != _hasEditableFocus) {
      setState(() => _hasEditableFocus = hasEditable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    final isTypingOnPage =
        isCurrentRoute && (keyboardInset > 0 || _hasEditableFocus);
    if (isTypingOnPage) {
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: FocusTraversalOrder(
          order: const NumericFocusOrder(1),
          child: DoneBar(
            surface: theme.palette.canvas,
            isTyping: true,
            onPressed: DoneBar.hideKeyboard,
          ),
        ),
      );
    }
    final dock = widget.dock;
    if (dock.height <= 0) return const SizedBox.shrink();
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: math.max(
            0,
            dock.height + theme.bottomMargin - ChairsideTokens.spaceXxl,
          ),
          child: IgnorePointer(
            child: DecoratedBox(
              key: EditionScreen.fadeKey,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.6],
                  colors: [
                    theme.palette.canvas.withValues(alpha: 0),
                    theme.palette.canvas,
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            ChairsideTokens.dock.margin,
            0,
            ChairsideTokens.dock.margin,
            theme.bottomMargin,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: theme.columnWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FocusTraversalOrder(
                    order: const NumericFocusOrder(0.5),
                    child: InlineUndoBar(
                      isVisible: widget.showUndoBar,
                      padding: const EdgeInsets.only(
                        bottom: ChairsideTokens.spaceS,
                      ),
                    ),
                  ),
                  FocusTraversalOrder(
                    order: const NumericFocusOrder(1),
                    child: SizedBox(
                      height: dock.height,
                      child: Dock(shape: dock, actions: widget.actions),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One page dissolves into the next, with a short step in the same direction.
class _TurningPages extends StatefulWidget {
  const _TurningPages({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_TurningPages> createState() => _TurningPagesState();
}

class _TurningPagesState extends State<_TurningPages> {
  var _direction = 1.0;

  @override
  void didUpdateWidget(_TurningPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: ReaderTheme.of(context).duration(MotionToken.advance),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeOut,
    layoutBuilder: (current, previous) =>
        Stack(fit: StackFit.expand, children: [...previous, ?current]),
    transitionBuilder: (page, animation) {
      final isArriving = page.key == widget.child.key;
      return FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, page) => Transform.translate(
            offset: Offset(
              (1 - animation.value) *
                  ChairsideTokens.spaceXl *
                  (isArriving ? _direction : -_direction),
              0,
            ),
            child: page,
          ),
          child: page,
        ),
      );
    },
    child: widget.child,
  );
}

/// What stands under the end of a page.
class _AfterPage {
  const _AfterPage({
    required this.room,
    required this.bottomClearance,
    required this.rows,
    required this.onPageFocusAttach,
    required this.onPageFocusDetach,
  });

  /// The space that the dock covers.
  final double room;

  /// The vertical clearance kept below focused controls above the dock.
  final double bottomClearance;

  /// The buttons that left the dock, if any.
  final Widget? rows;

  /// Registers the page's focus anchor when it mounts.
  final ValueChanged<FocusNode> onPageFocusAttach;

  /// Unregisters the page's focus anchor when it unmounts.
  final ValueChanged<FocusNode> onPageFocusDetach;
}

/// The reading column of a page, centered on a wide window.
class _Column extends StatelessWidget {
  const _Column({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: ReaderTheme.of(context).columnInset,
    ),
    child: child,
  );
}

/// A header, and content that scrolls under it.
class _ScrollingPage extends StatefulWidget {
  const _ScrollingPage({
    required this.background,
    required this.header,
    required this.bottomClearance,
    required this.onFocusAttach,
    required this.onFocusDetach,
    required this.child,
  });

  final Widget background;
  final MastheadLayout header;
  final double bottomClearance;
  final ValueChanged<FocusNode> onFocusAttach;
  final ValueChanged<FocusNode> onFocusDetach;
  final Widget child;

  @override
  State<_ScrollingPage> createState() => _ScrollingPageState();
}

class _ScrollingPageState extends State<_ScrollingPage> {
  final _scroll = ScrollController();
  final _pageFocus = FocusNode(debugLabel: 'page');

  @override
  void initState() {
    super.initState();
    widget.onFocusAttach(_pageFocus);
  }

  @override
  void dispose() {
    widget.onFocusDetach(_pageFocus);
    _pageFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _revealFocused(BuildContext target) {
    if (!mounted) return;
    final theme = ReaderTheme.of(context);
    final topClearance =
        (widget.header.scrollsAway ? theme.safeArea.top : widget.header.strip) +
        ChairsideTokens.spaceS;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final doneBarClearance =
        keyboardInset +
        ChairsideTokens.spaceXl +
        ChairsideTokens.spaceS +
        ChairsideTokens.target.dockPrimary +
        ChairsideTokens.dock.margin +
        ChairsideTokens.dock.padding +
        ChairsideTokens.spaceS;
    final bottomClearance = keyboardInset > 0 || DoneBar.hasEditableFocus()
        ? math.max(widget.bottomClearance, doneBarClearance)
        : widget.bottomClearance;
    FocusReveal.scrollIntoView(
      target: target,
      controller: _scroll,
      theme: theme,
      topClearance: topClearance,
      bottomClearance: bottomClearance,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final clock = theme.safeArea.top;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.background,
        FocusReveal(
          reveal: _revealFocused,
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              MastheadSliver(widget.header, focusNode: _pageFocus),
              SliverToBoxAdapter(child: widget.child),
            ],
          ),
        ),
        // A header that scrolls away leaves the clock over the words.
        if (widget.header.scrollsAway && clock > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: clock,
            child: ListenableBuilder(
              listenable: _scroll,
              builder: (context, _) => ColoredBox(
                key: EditionScreen.clockKey,
                color: theme.palette.canvas.withValues(
                  alpha: _scroll.hasClients
                      ? (_scroll.offset / clock).clamp(0, 1)
                      : 0,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A page on the sheet of paper.
class _SheetPage extends StatelessWidget {
  const _SheetPage({
    required this.header,
    required this.after,
    required this.children,
  });

  final MastheadLayout header;
  final _AfterPage after;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _ScrollingPage(
    background: _Column(
      child: ColoredBox(color: ReaderTheme.of(context).palette.card),
    ),
    header: header,
    bottomClearance: after.bottomClearance,
    onFocusAttach: after.onPageFocusAttach,
    onFocusDetach: after.onPageFocusDetach,
    child: _Column(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...children,
          if (after.rows case final rows?)
            Inside(top: ChairsideTokens.spaceXxl, child: rows),
          SizedBox(height: after.room),
        ],
      ),
    ),
  );
}

/// The page of one story.
///
/// It knows its own place. A page is built again while it fades out, and by
/// then its story can be gone from the list.
class _StoryPage extends StatelessWidget {
  const _StoryPage({
    required this.story,
    required this.place,
    required this.after,
    required this.onOpenWord,
    required this.onReviewVisitPrep,
  });

  final Story story;
  final EditionPlace place;
  final _AfterPage after;
  final ValueChanged<GlossaryItem> onOpenWord;
  final VoidCallback onReviewVisitPrep;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final controller = ReaderScope.of(context, aspect: ReaderAspect.edition);
    final filter = ReaderScope.of(
      context,
      aspect: ReaderAspect.filter,
    ).state.filter;
    final isFirst = place.current == 1;
    final notes = [?controller.editionNote, ?controller.retractedSavedNote];
    final showFilterBanner = !filter.isEverything;
    return _SheetPage(
      header: isFirst
          ? MastheadLayout.opening(
              theme,
              date: controller.state.edition?.editionDate,
              savedOnly: filter.savedOnly,
              place: place,
            )
          : MastheadLayout.strip(
              theme,
              place: place,
              savedOnly: filter.savedOnly,
            ),
      after: after,
      children: [
        if (notes.isNotEmpty || showFilterBanner)
          ShadedPart(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: ChairsideTokens.spaceL,
              children: [
                for (final note in notes)
                  _Notice(note, onReviewVisitPrep: onReviewVisitPrep),
                if (showFilterBanner)
                  _FilterBanner(filter: filter, count: place.total),
              ],
            ),
          ),
        StorySheet(
          story: story,
          controller: controller,
          onOpenWord: onOpenWord,
        ),
      ],
    );
  }
}

/// Names the active filter on each story page and offers a one-tap reset.
class _FilterBanner extends StatelessWidget {
  const _FilterBanner({required this.filter, required this.count});

  final StoryFilter filter;
  final int count;

  String get _summary {
    if (filter.savedOnly) return AppCopy.filterBannerSaved(count);
    final topics = [
      for (final tag in CancerTag.values)
        if (filter.topics.contains(tag)) tag.wire,
    ].join(', ');
    return AppCopy.filterBannerTopics(count, topics);
  }

  String get _buttonLabel =>
      filter.savedOnly ? AppCopy.backToToday : AppCopy.filterClear;

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.read(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceM,
      children: [
        Text(_summary, style: ReaderTheme.of(context).text(ChairsideType.note)),
        CapsuleGroup(
          children: [
            Capsule(label: _buttonLabel, onPressed: controller.showEverything),
          ],
        ),
      ],
    );
  }
}

/// A calm sentence, and a way to do something about it if there is one.
class _Notice extends StatelessWidget {
  const _Notice(
    this.notice, {
    required this.onReviewVisitPrep,
    this.style = ChairsideType.note,
  });

  final ReaderNotice notice;
  final VoidCallback onReviewVisitPrep;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final controller = ReaderScope.read(context);
    final color = notice == ReaderNotice.retractedSaved
        ? theme.palette.accentAttention
        : null;
    final action = switch (notice) {
      ReaderNotice(canRetry: true) => (
        AppCopy.retry,
        () => unawaited(controller.refresh(manual: true)),
      ),
      ReaderNotice.checking => (AppCopy.retry, null),
      ReaderNotice.filterEmpty => (
        AppCopy.filterClear,
        controller.showEverything,
      ),
      ReaderNotice.nothingSaved => (
        AppCopy.backToToday,
        controller.showEverything,
      ),
      ReaderNotice.retractedSaved => (
        AppCopy.reviewVisitPrep,
        onReviewVisitPrep,
      ),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceM,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(notice.text, style: theme.text(style, color: color)),
        ),
        if (action case (final label, final onPressed))
          CapsuleGroup(
            children: [Capsule(label: label, onPressed: onPressed)],
          ),
      ],
    );
  }
}

/// The first page when there is no story to show.
class _NoticePage extends StatelessWidget {
  const _NoticePage({required this.after, required this.onReviewVisitPrep});

  final _AfterPage after;
  final VoidCallback onReviewVisitPrep;

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context, aspect: ReaderAspect.edition);
    final filter = ReaderScope.of(
      context,
      aspect: ReaderAspect.filter,
    ).state.filter;
    return _SheetPage(
      header: MastheadLayout.opening(
        ReaderTheme.of(context),
        date: controller.state.edition?.editionDate,
        savedOnly: filter.savedOnly,
      ),
      after: after,
      children: [
        if (controller.retractedSavedNote case final retracted?)
          ShadedPart(
            child: _Notice(retracted, onReviewVisitPrep: onReviewVisitPrep),
          ),
        for (final notice in [?controller.editionNote, ?controller.emptyNote])
          Inside(
            top: ChairsideTokens.spaceXxl,
            child: _Notice(
              notice,
              style: ChairsideType.lead,
              onReviewVisitPrep: onReviewVisitPrep,
            ),
          ),
      ],
    );
  }
}

/// The last page. It has nothing left to do.
class _RestingPage extends StatelessWidget {
  const _RestingPage({
    required this.after,
    required this.headline,
    required this.onReviewVisitPrep,
    this.isNoStories = false,
  });

  final _AfterPage after;
  final String headline;
  final VoidCallback onReviewVisitPrep;
  final bool isNoStories;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final controller = ReaderScope.of(context, aspect: ReaderAspect.navigation);
    final filter = ReaderScope.of(
      context,
      aspect: ReaderAspect.filter,
    ).state.filter;
    final editionController = ReaderScope.of(
      context,
      aspect: ReaderAspect.edition,
    );
    final notes = [
      ?editionController.editionNote,
      ?editionController.retractedSavedNote,
    ];
    final railWords = switch (filter) {
      _ when isNoStories => AppCopy.railEnd,
      StoryFilter(savedOnly: true) => AppCopy.railEndSaved,
      StoryFilter(:final topics) when topics.isNotEmpty =>
        AppCopy.railEndFiltered,
      _ => AppCopy.railEnd,
    };
    final header = MastheadLayout.strip(
      theme,
      place: EditionPlace.end(controller.stories.length, words: railWords),
      isClear: true,
    );
    return _ScrollingPage(
      background: const WindowLight(ChairsideTokens.endCardLight),
      header: header,
      bottomClearance: after.bottomClearance,
      onFocusAttach: after.onPageFocusAttach,
      onFocusDetach: after.onPageFocusDetach,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: math.max(0, theme.screen.height - header.full),
        ),
        child: _Column(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: notes.isEmpty
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              if (notes.isNotEmpty)
                ShadedPart(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: ChairsideTokens.spaceL,
                    children: [
                      for (final note in notes)
                        _Notice(note, onReviewVisitPrep: onReviewVisitPrep),
                    ],
                  ),
                ),
              Inside(
                top: ChairsideTokens.spaceXxxl,
                child: Semantics(
                  header: true,
                  headingLevel: 2,
                  child: WholeWords(headline, style: ChairsideType.endHeadline),
                ),
              ),
              Inside(
                top: ChairsideTokens.spaceL,
                child: Text(
                  AppCopy.endCardReminder,
                  style: theme.text(ChairsideType.body),
                ),
              ),
              if (!isNoStories && !filter.isEverything)
                Inside(
                  top: ChairsideTokens.spaceXl,
                  child: CapsuleGroup(
                    children: [
                      Capsule(
                        label: AppCopy.backToToday,
                        onPressed: controller.showEverything,
                      ),
                    ],
                  ),
                ),
              if (after.rows case final rows?)
                Inside(top: ChairsideTokens.spaceXxl, child: rows),
              SizedBox(height: after.room),
            ],
          ),
        ),
      ),
    );
  }
}
