import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'line_drawing.dart';
import 'pressable.dart';

/// One button of the dock.
@immutable
final class DockAction {
  /// Creates a button that says [label].
  const DockAction(
    this.label,
    this.icon,
    this.onPressed, {
    this.isActive = false,
    this.isAttention = false,
    this.semanticsLabel,
  });

  /// What it says.
  final String label;

  /// What assistive technology calls the button when it needs more context
  /// than [label].
  final String? semanticsLabel;

  /// The drawing beside the words.
  final LineIcon icon;

  /// What it does.
  final VoidCallback onPressed;

  /// Whether this button reflects an active mode.
  final bool isActive;

  /// Whether this button marks an item that needs attention.
  final bool isAttention;
}

/// The buttons of one page.
@immutable
final class DockActions {
  /// Creates the buttons.
  const DockActions({required this.tools, this.previous, this.main});

  /// The four sheets.
  final List<DockAction> tools;

  /// The way back. The first page has none.
  final DockAction? previous;

  /// The way on. An edition with a single page has none.
  final DockAction? main;
}

/// How the dock is arranged at this width and text size, and how high it is.
@immutable
final class DockShape {
  const DockShape._(this.layout, this.toolHeight, this.turnHeight, this.height);

  /// Measures the dock for [actions].
  factory DockShape.of(ReaderThemeData theme, DockActions actions) {
    const dock = ChairsideTokens.dock;
    const target = ChairsideTokens.target;
    final layout = dock.layoutFor(
      width: math.min(theme.screen.width, theme.columnWidth + 2 * dock.margin),
      scale: theme.scale,
      target: target,
    );
    double line(TextStyle style) => measureText('Xy', theme.text(style)).height;
    final tool = math.max(
      target.dock,
      LineIcon.size +
          _iconGap +
          line(ChairsideType.dockLabel) +
          ChairsideTokens.spaceS,
    );
    final turn = math.max(
      target.dockPrimary,
      line(ChairsideType.dockPrimary) + ChairsideTokens.spaceL,
    );
    final hasTurns = actions.main != null || actions.previous != null;
    final (toolHeight, turnHeight) = switch (layout) {
      DockLayout.oneRow => (math.max(tool, turn), math.max(tool, turn)),
      _ => (tool, turn),
    };
    final content = switch (layout) {
      DockLayout.oneRow => toolHeight,
      DockLayout.twoRows =>
        toolHeight + (hasTurns ? target.gap + turnHeight : 0),
      DockLayout.stacked => hasTurns ? turnHeight : 0.0,
    };
    return DockShape._(
      layout,
      toolHeight,
      turnHeight,
      content == 0 ? 0 : content + 2 * dock.padding,
    );
  }

  static const _iconGap = 5.0;

  /// The arrangement.
  final DockLayout layout;

  /// The height of a tool.
  final double toolHeight;

  /// The height of Previous and the main button.
  final double turnHeight;

  /// The height of the whole dock, or zero when nothing is left in it.
  final double height;
}

/// The floating dock: level, with the same corner on every side.
///
/// Every button is in sight, and no tool moves from one page to the next, so
/// the tools can be found without looking. The main button stands on the side
/// of the reader's thumb.
class Dock extends StatelessWidget {
  /// Creates a dock with the buttons of the open page.
  const Dock({required this.shape, required this.actions, super.key});

  /// Finds the outside of the dock.
  static const shapeKey = Key('dock');

  /// The arrangement.
  final DockShape shape;

  /// The buttons.
  final DockActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    const dock = ChairsideTokens.dock;
    final radius = BorderRadius.circular(dock.radius);
    final isSolid = theme.reduceTransparency;
    final body = DecoratedBox(
      key: shapeKey,
      decoration: BoxDecoration(
        color: theme.palette.dock.withValues(alpha: isSolid ? 1 : dock.opacity),
        border: Border.all(color: theme.palette.controlBorder, width: 1.25),
        borderRadius: radius,
      ),
      child: Padding(
        padding: EdgeInsets.all(dock.padding),
        // A screen reader and a keyboard come to the tools, Previous, and the
        // main button, whichever hand holds the device.
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            child: switch (shape.layout) {
              DockLayout.oneRow => _oneRow(theme),
              DockLayout.twoRows => Column(
                mainAxisSize: MainAxisSize.min,
                spacing: ChairsideTokens.target.gap,
                children: [_tools(), if (actions.main != null) _turns(theme)],
              ),
              DockLayout.stacked => SizedBox(
                height: shape.turnHeight,
                child: _main(hasIcon: false),
              ),
            },
          ),
        ),
      ),
    );
    if (isSolid) return body;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: dock.blur, sigmaY: dock.blur),
        child: body,
      ),
    );
  }

  Widget _tools() => SizedBox(
    height: shape.toolHeight,
    child: Row(
      spacing: ChairsideTokens.target.gap,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, tool) in actions.tools.indexed)
          Expanded(child: _Tool(tool, order: index)),
      ],
    ),
  );

  /// The two rows of a phone side by side.
  Widget _oneRow(ReaderThemeData theme) {
    if (actions.main == null) return _tools();
    return Row(
      spacing: ChairsideTokens.target.gap,
      children: _forThumb(theme, [
        Expanded(flex: 9, child: _tools()),
        Expanded(flex: 10, child: _turns(theme)),
      ]),
    );
  }

  /// Puts the last of [parts] on the side of the reader's thumb.
  static List<Widget> _forThumb(ReaderThemeData theme, List<Widget> parts) =>
      theme.thumbSide == ThumbSide.right ? parts : parts.reversed.toList();

  /// Previous and the main button, which takes most of the free space.
  Widget _turns(ReaderThemeData theme) => SizedBox(
    height: shape.turnHeight,
    child: switch (actions.previous) {
      null => _main(hasIcon: true),
      final previous => LayoutBuilder(
        builder: (context, constraints) {
          final gap = ChairsideTokens.target.gap;
          final room = constraints.maxWidth - gap;
          double width(DockAction action, TextStyle style, double icon) =>
              measureText(action.label, theme.text(style)).width +
              icon +
              2 * ChairsideTokens.spaceL;
          (double, double) widths(double icon) => (
            width(previous, ChairsideType.control, icon),
            width(actions.main!, ChairsideType.dockPrimary, icon),
          );
          const icon = LineIcon.size + ChairsideTokens.spaceS;
          final withIcons = widths(icon);
          final hasIcons = withIcons.$1 + withIcons.$2 <= room;
          final (back, on) = hasIcons ? withIcons : widths(0);
          return Row(
            spacing: gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _forThumb(theme, [
              SizedBox(
                width: back + math.max(0, room - back - on) / 5,
                child: _Turn(
                  previous,
                  hasIcon: hasIcons,
                  order: actions.tools.length,
                ),
              ),
              Expanded(child: _main(hasIcon: hasIcons)),
            ]),
          );
        },
      ),
    },
  );

  Widget _main({required bool hasIcon}) => MainButton(
    label: actions.main!.label,
    icon: hasIcon ? actions.main!.icon : null,
    order: actions.tools.length + 1,
    onPressed: actions.main!.onPressed,
  );
}

class _Tool extends StatelessWidget {
  const _Tool(this.action, {required this.order});

  final DockAction action;
  final int order;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final foreground = action.isAttention
        ? theme.palette.accentAttention
        : theme.palette.primaryText;
    Widget content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: DockShape._iconGap,
      children: [
        LineDrawing(action.icon, color: foreground),
        Text(
          action.label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: theme.text(ChairsideType.dockLabel, color: foreground),
        ),
      ],
    );
    if (action.isActive || action.isAttention) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          color: theme.palette.wash,
          border: Border.all(
            color: action.isAttention
                ? theme.palette.accentAttention
                : theme.palette.controlBorder,
            width: 1.25,
          ),
          borderRadius: BorderRadius.circular(ChairsideTokens.radiusControl),
        ),
        child: content,
      );
    }
    return Pressable(
      label: action.label,
      semanticsLabel: action.semanticsLabel,
      order: order,
      onPressed: action.onPressed,
      child: content,
    );
  }
}

/// The outlined way back.
class _Turn extends StatelessWidget {
  const _Turn(this.action, {required this.hasIcon, required this.order});

  final DockAction action;
  final bool hasIcon;
  final int order;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    return Pressable(
      label: action.label,
      order: order,
      onPressed: action.onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: palette.controlBorder, width: 1.25),
          borderRadius: BorderRadius.circular(ChairsideTokens.radiusControl),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: ChairsideTokens.spaceS,
          children: [
            if (hasIcon) LineDrawing(action.icon, color: palette.primaryText),
            Text(
              action.label,
              maxLines: 1,
              softWrap: false,
              style: theme.text(ChairsideType.control),
            ),
          ],
        ),
      ),
    );
  }
}

/// The buttons that leave the dock when text is very large.
///
/// They follow the page as full-width rows, with the way back first.
class DockRows extends StatelessWidget {
  /// Creates the rows for [actions].
  const DockRows(this.actions, {super.key});

  /// The buttons.
  final DockActions actions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ChairsideTokens.target.gap,
    children: [
      for (final action in [?actions.previous, ...actions.tools])
        Capsule(
          label: action.label,
          semanticsLabel: action.semanticsLabel,
          icon: action.icon,
          isOn: action.isActive || action.isAttention,
          isAttention: action.isAttention,
          hasCheckMark: false,
          onPressed: action.onPressed,
        ),
    ],
  );
}
