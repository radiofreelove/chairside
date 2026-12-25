import 'dart:async';

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'focus_ring.dart';
import 'line_drawing.dart';

/// What a control is to assistive technology.
enum ControlKind {
  /// It does something at once.
  button,

  /// It opens a page outside the app.
  link,

  /// It is on or off by itself.
  toggle,

  /// It is one of several, and only one can be chosen.
  choice,

  /// It opens a part of the page and folds it away.
  disclosure,
}

/// Tells focused controls how to scroll clear of pinned bars on the page.
class FocusReveal extends InheritedWidget {
  /// Creates a scope that reveals focused controls via [reveal].
  const FocusReveal({required this.reveal, required super.child, super.key});

  /// Scrolls the enclosing page so [target] sits clear of pinned bars.
  final void Function(BuildContext target) reveal;

  /// Calls the enclosing [reveal] callback for [target], if one is in scope.
  static void revealIfPresent(BuildContext target) =>
      target.getInheritedWidgetOfExactType<FocusReveal>()?.reveal(target);

  /// Scrolls [controller] so [target] sits clear of [topClearance] and
  /// [bottomClearance] inside its enclosing [Scrollable].
  ///
  /// Jumps instead of animating when [theme] requests reduced motion or the
  /// motion duration is zero.
  static void scrollIntoView({
    required BuildContext target,
    required ScrollController controller,
    required ReaderThemeData theme,
    double topClearance = 0,
    double bottomClearance = 0,
  }) {
    if (!controller.hasClients) return;
    final targetBox = target.findRenderObject();
    final viewportBox = Scrollable.maybeOf(target)?.context.findRenderObject();
    if (targetBox is! RenderBox ||
        viewportBox is! RenderBox ||
        !targetBox.attached ||
        !viewportBox.attached) {
      return;
    }
    final visibleBottom = viewportBox.size.height - bottomClearance;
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

    final position = controller.position;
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
  bool updateShouldNotify(FocusReveal oldWidget) => reveal != oldWidget.reveal;
}

/// Anything that can be pressed, with a finger, a key, or assistive
/// technology.
class Pressable extends StatefulWidget {
  /// Creates a control that says [label] and looks like [child].
  const Pressable({
    required this.label,
    required this.onPressed,
    required this.child,
    this.semanticsLabel,
    this.kind = ControlKind.button,
    this.isOn = false,
    this.hint,
    this.order,
    this.focusNode,
    super.key,
  });

  /// What it says. The same words are always visible too.
  final String label;

  /// What assistive technology calls the control when it needs more context
  /// than [label].
  final String? semanticsLabel;

  /// What it does, or null while inactive.
  final VoidCallback? onPressed;

  /// How it looks.
  final Widget child;

  /// What it is.
  final ControlKind kind;

  /// Whether it is chosen, on, or open.
  final bool isOn;

  /// What happens when it is pressed, if the words leave that open.
  final String? hint;

  /// When a screen reader comes to it in its group, if not by its place.
  final int? order;

  /// Optional focus node for deterministic keyboard and screen-reader handoff.
  final FocusNode? focusNode;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  var _isPressed = false;
  var _hasFocus = false;

  void _setPressed(bool isPressed) => setState(() => _isPressed = isPressed);

  void _handleFocusHighlight(bool hasFocus) {
    setState(() => _hasFocus = hasFocus);
    if (!hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _hasFocus) FocusReveal.revealIfPresent(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final Pressable(:kind, :isOn, :order, :onPressed) = widget;
    final isEnabled = onPressed != null;
    Widget control = FocusableActionDetector(
      focusNode: widget.focusNode,
      enabled: isEnabled,
      mouseCursor: isEnabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onShowFocusHighlight: _handleFocusHighlight,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onPressed?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onPressed,
        onTapDown: isEnabled ? (_) => _setPressed(true) : null,
        onTapUp: isEnabled ? (_) => _setPressed(false) : null,
        onTapCancel: isEnabled ? () => _setPressed(false) : null,
        child: ExcludeSemantics(
          child: FocusRing(
            isFocused: isEnabled && _hasFocus,
            child: AnimatedOpacity(
              opacity: isEnabled && _isPressed ? 0.7 : 1,
              duration: theme.duration(MotionToken.press),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
    if (order != null) {
      control = FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: control,
      );
    }
    return Semantics(
      container: true,
      enabled: isEnabled,
      label: widget.semanticsLabel ?? widget.label,
      hint: widget.hint,
      sortKey: order == null ? null : OrdinalSortKey(order.toDouble()),
      button: switch (kind) {
        ControlKind.link || ControlKind.choice => null,
        _ => true,
      },
      link: kind == ControlKind.link ? true : null,
      toggled: kind == ControlKind.toggle ? isOn : null,
      inMutuallyExclusiveGroup: kind == ControlKind.choice ? true : null,
      checked: kind == ControlKind.choice ? isOn : null,
      expanded: kind == ControlKind.disclosure ? isOn : null,
      onTap: onPressed,
      child: control,
    );
  }
}

/// A round control with an outline. A chosen one is lit and has a check mark.
class Capsule extends StatelessWidget {
  /// Creates a capsule that says [label].
  const Capsule({
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
    this.kind = ControlKind.button,
    this.isOn = false,
    this.isAttention = false,
    this.hasCheckMark = true,
    this.hint,
    this.icon,
    this.focusNode,
    super.key,
  });

  /// What it says.
  final String label;

  /// What assistive technology calls the capsule when it needs more context
  /// than [label].
  final String? semanticsLabel;

  /// What it does, or null while inactive.
  final VoidCallback? onPressed;

  /// What it is.
  final ControlKind kind;

  /// Whether it is chosen, on, or open.
  final bool isOn;

  /// Whether the capsule marks a careful action, such as confirming removal.
  final bool isAttention;

  /// Whether a chosen capsule shows a check mark.
  final bool hasCheckMark;

  /// What happens when it is pressed, if the words leave that open.
  final String? hint;

  /// A drawing before the words.
  final LineIcon? icon;

  /// Optional focus node for deterministic keyboard and screen-reader handoff.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    final isDisclosure = kind == ControlKind.disclosure;
    final isLit = isOn && !isDisclosure;
    final leading = isLit && hasCheckMark ? LineIcon.chosen : icon;
    final iconSize = LineIcon.size * theme.drawingScale;
    final isEnabled = onPressed != null;
    final foreground = !isEnabled
        ? palette.secondaryText
        : isAttention
        ? palette.accentAttention
        : palette.primaryText;
    final borderColor = isAttention && isEnabled
        ? palette.accentAttention
        : isLit
        ? palette.primaryText
        : palette.controlBorder;
    return Pressable(
      label: label,
      semanticsLabel: semanticsLabel,
      hint: hint,
      kind: kind,
      isOn: isOn,
      focusNode: focusNode,
      onPressed: onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isLit ? palette.wash : null,
          border: Border.all(color: borderColor, width: 1.25),
          borderRadius: BorderRadius.circular(ChairsideTokens.radiusControl),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: ChairsideTokens.target.primaryHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ChairsideTokens.spaceXl,
              vertical: ChairsideTokens.spaceS,
            ),
            child: Row(
              mainAxisSize: isDisclosure || theme.stacksRows
                  ? MainAxisSize.max
                  : MainAxisSize.min,
              spacing: ChairsideTokens.spaceS,
              children: [
                if (leading != null)
                  LineDrawing(leading, color: foreground, size: iconSize),
                Flexible(
                  fit: isDisclosure ? FlexFit.tight : FlexFit.loose,
                  child: WholeWords(
                    label,
                    style: ChairsideType.control,
                    color: foreground,
                  ),
                ),
                if (isDisclosure)
                  AnimatedRotation(
                    turns: isOn ? 0.5 : 0,
                    duration: theme.duration(MotionToken.unfold),
                    child: LineDrawing(
                      LineIcon.unfold,
                      color: foreground,
                      size: iconSize,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Capsules in rows that wrap, or in one column when there is less room.
class CapsuleGroup extends StatelessWidget {
  /// Creates a group of [children].
  const CapsuleGroup({required this.children, super.key});

  /// The capsules.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final gap = ChairsideTokens.target.gap;
    return ReaderTheme.of(context).stacksRows
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: children,
          )
        : Wrap(spacing: gap, runSpacing: gap, children: children);
  }
}

/// The filled button for the one thing that most readers want next.
class MainButton extends StatelessWidget {
  /// Creates a main button that says [label].
  const MainButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.order,
    this.onOneLine = true,
    super.key,
  });

  /// What it says.
  final String label;

  /// What it does.
  final VoidCallback onPressed;

  /// A drawing after the words.
  final LineIcon? icon;

  /// When a screen reader comes to it in its group, if not by its place.
  final int? order;

  /// Whether to shrink further to keep the label on one line.
  final bool onOneLine;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderTheme.of(context).palette;
    return Pressable(
      label: label,
      order: order,
      onPressed: onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.primaryFill,
          borderRadius: BorderRadius.circular(ChairsideTokens.radiusControl),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: ChairsideTokens.target.dockPrimary,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ChairsideTokens.spaceL,
              vertical: ChairsideTokens.spaceS,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: ChairsideTokens.spaceS,
              children: [
                Flexible(
                  child: WholeWords(
                    label,
                    style: ChairsideType.dockPrimary,
                    color: palette.primaryLabel,
                    textAlign: TextAlign.center,
                    onOneLine: onOneLine,
                  ),
                ),
                if (icon case final icon?)
                  LineDrawing(icon, color: palette.primaryLabel),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
