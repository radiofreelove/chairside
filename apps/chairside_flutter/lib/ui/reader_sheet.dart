import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'pressable.dart';

/// A sheet that rises from the dock and leaves the header in sight.
///
/// Its words scroll. `Done` stays at the bottom, where the main button of the
/// dock was, so the same thumb closes it.
class ReaderSheet extends StatelessWidget {
  /// Creates a sheet with a [title] over its [children].
  const ReaderSheet({
    required this.title,
    required this.children,
    this.closeLabel = AppCopy.sheetClose,
    super.key,
  }) : itemCount = null,
       itemBuilder = null;

  /// Creates a sheet with a [title] over lazily built items.
  ///
  /// Use this for long repeating sheets that already fill the available height,
  /// so offscreen items defer layout and headline measurement until scrolled
  /// into view.
  const ReaderSheet.builder({
    required this.title,
    required int this.itemCount,
    required IndexedWidgetBuilder this.itemBuilder,
    this.closeLabel = AppCopy.sheetClose,
    super.key,
  }) : children = const [];

  /// Finds the outside of the sheet.
  static const shapeKey = Key('sheet');

  /// Finds the part where a long sheet fades out above `Done`.
  static const fadeKey = Key('sheet fade');

  static const _border = 1.25;
  static const _fade = ChairsideTokens.spaceXl;

  /// What the sheet is about.
  final String title;

  /// The content, from top to bottom.
  final List<Widget> children;

  /// What the close button says. Defaults to [AppCopy.sheetClose].
  final String closeLabel;

  /// Number of lazily built items, or null when [children] are provided eagerly.
  final int? itemCount;

  /// Builder for lazily constructed sheet items, or null when [children] are
  /// provided eagerly.
  final IndexedWidgetBuilder? itemBuilder;

  /// Opens the sheet that [builder] makes.
  static Future<void> open(BuildContext context, WidgetBuilder builder) {
    final theme = ReaderTheme.of(context);
    return Navigator.of(context).push(
      _SheetRoute(
        builder: builder,
        duration: theme.duration(MotionToken.unfold),
        shade: theme.palette.primaryFill == theme.palette.light
            ? theme.palette.canvas
            : theme.palette.primaryText,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    const dock = ChairsideTokens.dock;
    const corner = Radius.circular(ChairsideTokens.radiusSheet);
    final edge = dock.margin + dock.padding;
    final kept = theme.isVeryLarge
        ? ChairsideTokens.spaceS
        : ChairsideTokens.layout.mastheadMinHeight;
    final padding = EdgeInsets.fromLTRB(
      theme.gutter,
      ChairsideTokens.spaceXxl,
      theme.gutter,
      _fade,
    );
    final header = Semantics(
      header: true,
      headingLevel: 1,
      child: WholeWords(title, style: ChairsideType.sheetTitle),
    );
    final builder = itemBuilder;
    final scrollable = builder != null
        ? ListView.separated(
            padding: padding,
            itemCount: itemCount! + 1,
            itemBuilder: (context, index) =>
                index == 0 ? header : builder(context, index - 1),
            separatorBuilder: (_, _) =>
                const SizedBox(height: ChairsideTokens.spaceL),
          )
        : SingleChildScrollView(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: ChairsideTokens.spaceL,
              children: [header, ...children],
            ),
          );
    final body = Stack(
      children: [
        scrollable,
        Positioned(
          left: ChairsideTokens.spaceXs,
          right: ChairsideTokens.spaceXs,
          bottom: 0,
          height: _fade,
          child: IgnorePointer(
            child: DecoratedBox(
              key: fadeKey,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [palette.card.withValues(alpha: 0), palette.card],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(
        top: theme.safeArea.top + kept,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: theme.columnWidth),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: title,
            child: DecoratedBox(
              key: shapeKey,
              decoration: BoxDecoration(
                color: palette.card,
                border: Border.all(
                  color: palette.controlBorder,
                  width: _border,
                ),
                borderRadius: const BorderRadius.vertical(top: corner),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    // Under low words some room stays free, so that the next
                    // larger text size still fits.
                    child: itemBuilder != null
                        ? body
                        : Align(
                            alignment: Alignment.topCenter,
                            heightFactor:
                                1 + ChairsideTokens.layout.sheetSpareRoom,
                            child: body,
                          ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      edge,
                      ChairsideTokens.spaceS,
                      edge,
                      theme.bottomMargin + dock.padding,
                    ),
                    child: MainButton(
                      label: closeLabel,
                      onOneLine: false,
                      onPressed: Navigator.of(context).pop,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetRoute extends PopupRoute<void> {
  _SheetRoute({
    required this.builder,
    required Duration duration,
    required this.shade,
  }) : transitionDuration = duration;

  final WidgetBuilder builder;

  /// The color that dims the page behind the sheet.
  final Color shade;

  @override
  final Duration transitionDuration;

  @override
  Color get barrierColor => shade.withValues(alpha: 0.28);

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => AppCopy.sheetClose;

  /// `Done` closes the sheet, so a screen reader hears it once.
  @override
  bool get semanticsDismissible => false;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => SlideTransition(
    position: animation.drive(
      Tween(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOut)),
    ),
    child: child,
  );
}
