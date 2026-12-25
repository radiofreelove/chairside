import 'dart:async';

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'pressable.dart';

/// A sheet that rises from the dock and leaves the header in sight.
///
/// Its words scroll. `Done` stays at the bottom, where the main button of the
/// dock was, so the same thumb closes it. While the keyboard is up, `Done`
/// stands right above it and first puts the keyboard away.
class ReaderSheet extends StatefulWidget {
  /// Creates a sheet with a [title] over its [children].
  const ReaderSheet({
    required this.title,
    required this.children,
    this.footer,
    this.closeLabel = AppCopy.sheetClose,
    super.key,
  });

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

  /// Optional widget pinned directly above the bottom close button.
  final Widget? footer;

  /// What the close button says. Defaults to [AppCopy.sheetClose].
  final String closeLabel;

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
  State<ReaderSheet> createState() => _ReaderSheetState();
}

class _ReaderSheetState extends State<ReaderSheet> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _revealFocused(BuildContext target) {
    if (!mounted) return;
    FocusReveal.scrollIntoView(
      target: target,
      controller: _scroll,
      theme: ReaderTheme.of(context),
      topClearance: ChairsideTokens.spaceS,
      bottomClearance: ReaderSheet._fade + ChairsideTokens.spaceS,
    );
  }

  void _handleDone() {
    if (DoneBar.isTypingIn(context)) {
      DoneBar.hideKeyboard();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    const dock = ChairsideTokens.dock;
    final edge = dock.margin + dock.padding;
    const corner = Radius.circular(ChairsideTokens.radiusSheet);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final kept = theme.isVeryLarge
        ? ChairsideTokens.spaceS
        : ChairsideTokens.layout.mastheadMinHeight;
    return Padding(
      padding: EdgeInsets.only(
        top: theme.safeArea.top + kept,
        bottom: keyboardInset,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: theme.columnWidth),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: widget.title,
            child: DecoratedBox(
              key: ReaderSheet.shapeKey,
              decoration: BoxDecoration(
                color: palette.card,
                border: Border.all(
                  color: palette.controlBorder,
                  width: ReaderSheet._border,
                ),
                borderRadius: const BorderRadius.vertical(top: corner),
              ),
              child: FocusTraversalGroup(
                policy: OrderedTraversalPolicy(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      // Under low words some room stays free, so that the next
                      // larger text size still fits.
                      child: FocusTraversalOrder(
                        order: const NumericFocusOrder(0),
                        child: FocusTraversalGroup(
                          policy: ReadingOrderTraversalPolicy(),
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor:
                                1 + ChairsideTokens.layout.sheetSpareRoom,
                            child: Stack(
                              children: [
                                FocusReveal(
                                  reveal: _revealFocused,
                                  child: SingleChildScrollView(
                                    controller: _scroll,
                                    keyboardDismissBehavior:
                                        ScrollViewKeyboardDismissBehavior
                                            .onDrag,
                                    padding: EdgeInsets.fromLTRB(
                                      theme.gutter,
                                      ChairsideTokens.spaceXxl,
                                      theme.gutter,
                                      ReaderSheet._fade,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      spacing: ChairsideTokens.spaceL,
                                      children: [
                                        Semantics(
                                          header: true,
                                          headingLevel: 1,
                                          child: WholeWords(
                                            widget.title,
                                            style: ChairsideType.sheetTitle,
                                          ),
                                        ),
                                        ...widget.children,
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: ChairsideTokens.spaceXs,
                                  right: ChairsideTokens.spaceXs,
                                  bottom: 0,
                                  height: ReaderSheet._fade,
                                  child: IgnorePointer(
                                    child: DecoratedBox(
                                      key: ReaderSheet.fadeKey,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            palette.card.withValues(alpha: 0),
                                            palette.card,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.footer case final pinnedFooter?)
                      FocusTraversalOrder(
                        order: const NumericFocusOrder(0.5),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            edge,
                            ChairsideTokens.spaceS,
                            edge,
                            0,
                          ),
                          child: pinnedFooter,
                        ),
                      ),
                    FocusTraversalOrder(
                      order: const NumericFocusOrder(1),
                      child: DoneBar(
                        label: widget.closeLabel,
                        onPressed: _handleDone,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `Done`, on a bar at the bottom of a sheet or right above the keyboard.
///
/// When [surface] is provided, the bar paints a solid background with a fade
/// above it so scrolling words dissolve cleanly into the bar.
class DoneBar extends StatelessWidget {
  /// Creates a bar whose main button says [label] and runs [onPressed].
  ///
  /// When [isTyping] is null, the bar observes keyboard insets and editable
  /// focus directly so its enclosing sheet does not rebuild on focus changes.
  const DoneBar({
    required this.onPressed,
    this.isTyping,
    this.label = AppCopy.sheetClose,
    this.surface,
    super.key,
  });

  /// Finds the fade gradient rendered above a standalone [DoneBar].
  static const fadeKey = Key('done bar fade');

  static final Set<FocusNode> _focusedEditableNodes = <FocusNode>{};
  static final ValueNotifier<bool> _editableFocus = ValueNotifier<bool>(false);

  /// Notifies listeners whenever editable text focus changes.
  static ValueListenable<bool> get editableFocusListenable => _editableFocus;

  /// Records whether [node] currently holds focus inside an editable field.
  static void updateEditableFocus(FocusNode node, {required bool hasFocus}) {
    final changed = hasFocus
        ? _focusedEditableNodes.add(node)
        : _focusedEditableNodes.remove(node);
    if (!changed) return;
    final next = _focusedEditableNodes.isNotEmpty;
    if (_editableFocus.value == next) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final current = _focusedEditableNodes.isNotEmpty;
        if (_editableFocus.value != current) {
          _editableFocus.value = current;
        }
      });
    } else {
      _editableFocus.value = next;
    }
  }

  /// Whether an editable text field currently holds focus.
  static bool hasEditableFocus() => _focusedEditableNodes.isNotEmpty;

  /// Whether the keyboard is open or an editable field currently has focus.
  static bool isTypingIn(BuildContext context) =>
      MediaQuery.viewInsetsOf(context).bottom > 0 || hasEditableFocus();

  /// Unfocuses any active text input and asks the platform to hide the
  /// keyboard.
  static void hideKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
  }

  /// Whether the bar stands right above the keyboard, or null to track
  /// keyboard insets and editable focus automatically.
  final bool? isTyping;

  /// What the button says. Defaults to [AppCopy.sheetClose].
  final String label;

  /// What tapping the button does.
  final VoidCallback onPressed;

  /// Optional solid background color for a standalone bar above the keyboard.
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    const dock = ChairsideTokens.dock;
    final edge = dock.margin + dock.padding;
    final mainButton = MainButton(
      label: label,
      onOneLine: false,
      onPressed: onPressed,
    );
    final Widget button;
    if (isTyping case final explicit?) {
      button = Padding(
        padding: EdgeInsets.fromLTRB(
          edge,
          ChairsideTokens.spaceS,
          edge,
          explicit ? edge : theme.bottomMargin + dock.padding,
        ),
        child: mainButton,
      );
    } else {
      final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
      button = ValueListenableBuilder<bool>(
        valueListenable: editableFocusListenable,
        builder: (context, hasEditable, child) {
          final typing = keyboardInset > 0 || hasEditable;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              edge,
              ChairsideTokens.spaceS,
              edge,
              typing ? edge : theme.bottomMargin + dock.padding,
            ),
            child: child,
          );
        },
        child: mainButton,
      );
    }

    final Widget content;
    if (surface case final color?) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IgnorePointer(
            child: SizedBox(
              height: ChairsideTokens.spaceXl,
              child: DecoratedBox(
                key: fadeKey,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [color.withValues(alpha: 0), color],
                  ),
                ),
              ),
            ),
          ),
          ColoredBox(
            color: color,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: theme.columnWidth),
                child: button,
              ),
            ),
          ),
        ],
      );
    } else {
      content = button;
    }

    return TextFieldTapRegion(child: content);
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
