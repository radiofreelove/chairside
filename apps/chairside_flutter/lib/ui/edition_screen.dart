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
  String? _lastPageKey;
  FocusNode? _activePageFocus;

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

  void _openSheet(Widget sheet) {
    _cancelHandoff();
    _openSheets++;
    unawaited(
      ReaderSheet.open(context, (_) => sheet).whenComplete(() {
        _openSheets--;
      }),
    );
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
    final ReaderController(:deck, :stories) = controller;
    final actions = DockActions(
      tools: [
        DockAction(
          AppCopy.dockFilter,
          LineIcon.filter,
          () => _openSheet(const FilterSheet()),
        ),
        DockAction(
          AppCopy.dockComfort,
          LineIcon.comfort,
          () => _openSheet(const ComfortSheet()),
        ),
        DockAction(
          AppCopy.dockVisitPrep,
          LineIcon.visitPrep,
          () => _openSheet(const VisitPrepSheet()),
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
        _RestingPage(after: after, headline: ReaderNotice.noStories.text),
      ),
      _ when stories.isEmpty => ('notice', _NoticePage(after: after)),
      _ when deck.isAtEnd => (
        'end',
        _RestingPage(after: after, headline: AppCopy.endCardHeadline),
      ),
      _ => (
        stories[deck.index].id,
        _StoryPage(
          story: stories[deck.index],
          place: EditionPlace.story(deck.index + 1, stories.length),
          after: after,
          onOpenWord: (item) => _openSheet(GlossarySheet(item)),
        ),
      ),
    };
    if (_lastPageKey != null && _lastPageKey != key) {
      _schedulePageFocus(theme);
    }
    _lastPageKey = key;
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: theme.palette.canvas),
          FocusTraversalOrder(
            order: const NumericFocusOrder(0),
            child: FocusTraversalGroup(
              policy: ReadingOrderTraversalPolicy(),
              child: _TurningPages(
                index: deck.index,
                child: KeyedSubtree(key: ValueKey(key), child: page),
              ),
            ),
          ),
          if (dock.height > 0) ...[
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
            Positioned(
              left: ChairsideTokens.dock.margin,
              right: ChairsideTokens.dock.margin,
              bottom: theme.bottomMargin,
              child: FocusTraversalOrder(
                order: const NumericFocusOrder(1),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: theme.columnWidth),
                    child: SizedBox(
                      height: dock.height,
                      child: Dock(shape: dock, actions: actions),
                    ),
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
    if (!mounted || !_scroll.hasClients) return;
    final targetBox = target.findRenderObject();
    final viewportBox = Scrollable.maybeOf(target)?.context.findRenderObject();
    if (targetBox is! RenderBox ||
        viewportBox is! RenderBox ||
        !targetBox.attached ||
        !viewportBox.attached) {
      return;
    }
    final theme = ReaderTheme.of(context);
    final topClearance =
        (widget.header.scrollsAway ? theme.safeArea.top : widget.header.strip) +
        ChairsideTokens.spaceS;
    final visibleBottom = viewportBox.size.height - widget.bottomClearance;
    final targetTop = targetBox
        .localToGlobal(Offset.zero, ancestor: viewportBox)
        .dy;
    final targetBottom = targetTop + targetBox.size.height;

    final double delta;
    if (targetBottom > visibleBottom) {
      delta = targetBottom - visibleBottom;
    } else if (targetTop < topClearance &&
        targetBox.size.height <= visibleBottom - topClearance) {
      delta = targetTop - topClearance;
    } else {
      return;
    }

    final position = _scroll.position;
    final nextOffset = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((nextOffset - position.pixels).abs() < 0.5) return;

    final duration = theme.duration(MotionToken.press);
    if (theme.reduceMotion || duration == Duration.zero) {
      position.jumpTo(nextOffset);
    } else {
      unawaited(
        position.animateTo(
          nextOffset,
          duration: duration,
          curve: Curves.easeOut,
        ),
      );
    }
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
  });

  final Story story;
  final EditionPlace place;
  final _AfterPage after;
  final ValueChanged<GlossaryItem> onOpenWord;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final controller = ReaderScope.of(context, aspect: ReaderAspect.edition);
    final isFirst = place.current == 1;
    final note = isFirst ? controller.editionNote : null;
    return _SheetPage(
      header: isFirst
          ? MastheadLayout.opening(
              theme,
              date: controller.state.edition?.editionDate,
              place: place,
            )
          : MastheadLayout.strip(theme, place: place),
      after: after,
      children: [
        if (note != null) ShadedPart(child: _Notice(note)),
        StorySheet(
          story: story,
          controller: controller,
          onOpenWord: onOpenWord,
        ),
      ],
    );
  }
}

/// A calm sentence, and a way to do something about it if there is one.
class _Notice extends StatelessWidget {
  const _Notice(this.notice, {this.style = ChairsideType.note});

  final ReaderNotice notice;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.read(context);
    final action = switch (notice) {
      ReaderNotice(canRetry: true) => (
        AppCopy.retry,
        () => unawaited(controller.refresh()),
      ),
      ReaderNotice.filterEmpty || ReaderNotice.nothingSaved => (
        AppCopy.filterClear,
        controller.showEverything,
      ),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceM,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(notice.text, style: ReaderTheme.of(context).text(style)),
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
  const _NoticePage({required this.after});

  final _AfterPage after;

  @override
  Widget build(BuildContext context) {
    final controller = ReaderScope.of(context, aspect: ReaderAspect.edition);
    return _SheetPage(
      header: MastheadLayout.opening(
        ReaderTheme.of(context),
        date: controller.state.edition?.editionDate,
      ),
      after: after,
      children: [
        for (final notice in [?controller.editionNote, ?controller.emptyNote])
          Inside(
            top: ChairsideTokens.spaceXxl,
            child: _Notice(notice, style: ChairsideType.lead),
          ),
      ],
    );
  }
}

/// The last page. It has nothing left to do.
class _RestingPage extends StatelessWidget {
  const _RestingPage({required this.after, required this.headline});

  final _AfterPage after;
  final String headline;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final header = MastheadLayout.strip(
      theme,
      place: EditionPlace.end(
        ReaderScope.of(context, aspect: ReaderAspect.navigation).stories.length,
      ),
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
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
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
