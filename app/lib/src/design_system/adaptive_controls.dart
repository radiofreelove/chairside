import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'companion_tokens.dart';
import 'typography_scale.dart';

/// Returns true when the active [ThemeData.platform] uses Cupertino idioms.
///
/// Checking [Theme.of] instead of `dart:io` keeps Flutter Web working and lets
/// widget and golden tests render both iOS and Android variants cleanly via
/// `debugDefaultTargetPlatformOverride`.
bool isCupertinoPlatform(BuildContext context) {
  final platform = Theme.of(context).platform;
  return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
}

/// Platform-appropriate subtle tactile confirmation.
class AdaptiveHaptics {
  const AdaptiveHaptics._();

  static void selection(BuildContext context) {
    if (isCupertinoPlatform(context)) {
      HapticFeedback.selectionClick();
    } else {
      HapticFeedback.lightImpact();
    }
  }
}

/// Motion-safe scroll physics (Guardrail #3).
///
/// Uses native iOS bouncing or Android clamping physics normally, but forces
/// [ClampingScrollPhysics] when [MediaQuery.disableAnimationsOf] is true.
ScrollPhysics adaptiveScrollPhysics(BuildContext context) {
  if (MediaQuery.disableAnimationsOf(context)) {
    return const ClampingScrollPhysics();
  }
  if (isCupertinoPlatform(context)) {
    return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }
  return const ClampingScrollPhysics();
}

/// Disables overscroll glow and stretch indicators when reduced motion is on.
class _ReducedMotionScrollBehavior extends ScrollBehavior {
  const _ReducedMotionScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// Wraps a scrollable widget so overscroll glow/stretch is suppressed whenever
/// reduced motion is enabled.
class AdaptiveScrollConfiguration extends StatelessWidget {
  const AdaptiveScrollConfiguration({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return ScrollConfiguration(
      behavior: const _ReducedMotionScrollBehavior(),
      child: child,
    );
  }
}

/// Calm loading indicator that adapts to iOS/Android and honors reduced motion.
class AdaptiveLoadingIndicator extends StatelessWidget {
  const AdaptiveLoadingIndicator({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      liveRegion: true,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (!reduceMotion) ...<Widget>[
              ExcludeSemantics(
                child: CircularProgressIndicator.adaptive(
                  valueColor: AlwaysStoppedAnimation<Color>(tokens.sage),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Text(message, style: TypographyScale.secondary(tokens)),
          ],
        ),
      ),
    );
  }
}

/// Presents a modal bottom sheet using iOS Cupertino sheet framing or Android
/// Material 3 sheet framing, always styled in [CompanionTokens] and honoring
/// reduced motion.
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final tokens = context.tokens;
  final isCupertino = isCupertinoPlatform(context);
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: tokens.card,
    barrierColor: Colors.black54,
    sheetAnimationStyle: reduceMotion ? AnimationStyle.noAnimation : null,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(isCupertino ? 22 : 28),
      ),
    ),
    builder: builder,
  );
}

/// Shared sheet header with a high-contrast decorative grabber pill (excluded
/// from semantics so Android does not emit a duplicate "Dismiss" node) and an
/// explicit `Done` button so readers never have to guess how to dismiss.
class AdaptiveSheetHeader extends StatelessWidget {
  const AdaptiveSheetHeader({
    super.key,
    required this.title,
    required this.onDone,
  });

  final String title;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isCupertino = isCupertinoPlatform(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final doneButton = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 56, minHeight: 52),
      child: isCupertino
          ? CupertinoButton(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              minimumSize: const Size(56, 52),
              focusColor: tokens.amber.withValues(alpha: 0.25),
              onPressed: onDone,
              child: Text(
                'Done',
                style: TypographyScale.uiLabel(tokens)
                    .copyWith(color: tokens.sage),
              ),
            )
          : TextButton(
              onPressed: onDone,
              style: TextButton.styleFrom(
                minimumSize: const Size(56, 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              ).copyWith(
                animationDuration: reduceMotion ? Duration.zero : null,
              ),
              child: Text(
                'Done',
                style: TypographyScale.uiLabel(tokens)
                    .copyWith(color: tokens.sage),
              ),
            ),
    );
    final titleWidget = Semantics(
      container: true,
      header: true,
      child: Text(title, style: TypographyScale.headline(tokens)),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExcludeSemantics(
          child: Center(
            child: Container(
              width: isCupertino ? 36 : 32,
              height: isCupertino ? 5 : 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: tokens.controlBorder,
                borderRadius: BorderRadius.circular(isCupertino ? 3 : 2),
              ),
            ),
          ),
        ),
        if (effectiveScale > 1.5)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              titleWidget,
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: doneButton,
              ),
            ],
          )
        else
          Row(
            children: <Widget>[
              Expanded(child: titleWidget),
              const SizedBox(width: 8),
              doneButton,
            ],
          ),
      ],
    );
  }
}

/// Adaptive segmented control for 2- and 3-option settings.
///
/// - On iOS: [CupertinoSlidingSegmentedControl] (or instant zero-animation
///   segmented row under reduced motion) styled in [CompanionTokens] with an
///   explicit leading checkmark, bold selected label, and sage thumb border.
/// - On Android: equal-width Material 3 tonal segment buttons with an 8dp gap
///   so only the selected segment draws a sage border and well fill.
/// - Guardrail #2: When `MediaQuery.textScalerOf(context).scale(1.0) > 1.5`,
///   automatically switches to a stacked vertical option list so large text
///   never clips or overflows up to 3.1x scale.
class AdaptiveSegmentedControl<T extends Object> extends StatelessWidget {
  const AdaptiveSegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.segmentSemanticsLabels,
  });

  final Map<T, String> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final Map<T, String>? segmentSemanticsLabels;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    if (effectiveScale > 1.5) {
      return AdaptiveOptionList<T>(
        options: segments.entries
            .map(
              (e) => AdaptiveOption<T>(
                value: e.key,
                label: e.value,
                semanticsLabel: segmentSemanticsLabels?[e.key],
              ),
            )
            .toList(growable: false),
        selectedValue: value,
        onSelected: onChanged,
      );
    }

    if (isCupertinoPlatform(context)) {
      if (reduceMotion) {
        return _InstantCupertinoSegmentedControl<T>(
          segments: segments,
          value: value,
          segmentSemanticsLabels: segmentSemanticsLabels,
          onChanged: (T next) {
            AdaptiveHaptics.selection(context);
            onChanged(next);
          },
        );
      }
      return _FocusRingWrapper(
        borderRadius: BorderRadius.circular(10),
        restingBorderColor: tokens.controlBorder,
        focusBorderColor: tokens.amber,
        child: SizedBox(
          width: double.infinity,
          child: CupertinoSlidingSegmentedControl<T>(
            groupValue: value,
            backgroundColor: tokens.well,
            thumbColor: tokens.card,
            padding: const EdgeInsets.all(4),
            children: <T, Widget>{
              for (final entry in segments.entries)
                entry.key: _buildCupertinoSegmentChild(
                  tokens: tokens,
                  label: entry.value,
                  spokenLabel: segmentSemanticsLabels?[entry.key],
                  selected: entry.key == value,
                ),
            },
            onValueChanged: (T? next) {
              if (next != null && next != value) {
                AdaptiveHaptics.selection(context);
                onChanged(next);
              }
            },
          ),
        ),
      );
    }

    final entries = segments.entries.toList(growable: false);
    return Row(
      children: <Widget>[
        for (int i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _buildAndroidSegment(
              context: context,
              tokens: tokens,
              entry: entries[i],
              isSelected: entries[i].key == value,
              spokenLabel: segmentSemanticsLabels?[entries[i].key],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAndroidSegment({
    required BuildContext context,
    required CompanionTokens tokens,
    required MapEntry<T, String> entry,
    required bool isSelected,
    required String? spokenLabel,
  }) {
    final borderRadius = BorderRadius.circular(12);
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      selected: isSelected,
      button: true,
      child: Material(
        color: isSelected ? tokens.well : tokens.card,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(
            color: isSelected ? tokens.sage : tokens.controlBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: _AdaptiveOptionInk(
          borderRadius: borderRadius,
          onTap: () {
            if (!isSelected) {
              AdaptiveHaptics.selection(context);
              onChanged(entry.key);
            }
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (isSelected) ...<Widget>[
                    _CheckmarkIcon(color: tokens.sage, size: 15),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: Text(
                      entry.value,
                      semanticsLabel: spokenLabel,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TypographyScale.uiLabel(tokens).copyWith(
                        color: isSelected ? tokens.sage : tokens.primaryText,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        fontVariations: TypographyScale.weightVariation(
                          isSelected ? FontWeight.w700 : FontWeight.w500,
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
    );
  }

  static Widget _buildCupertinoSegmentChild({
    required CompanionTokens tokens,
    required String label,
    required String? spokenLabel,
    required bool selected,
  }) {
    if (!selected) {
      return Container(
        constraints: const BoxConstraints(minHeight: 52),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Text(
          label,
          semanticsLabel: spokenLabel,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TypographyScale.uiLabel(tokens).copyWith(
            color: tokens.primaryText,
            fontWeight: FontWeight.w500,
            fontVariations: TypographyScale.weightVariation(FontWeight.w500),
          ),
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: tokens.sage, width: 1.5),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          _CheckmarkIcon(color: tokens.sage, size: 14),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              semanticsLabel: spokenLabel,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TypographyScale.uiLabel(tokens).copyWith(
                color: tokens.sage,
                fontWeight: FontWeight.w700,
                fontVariations: TypographyScale.weightVariation(FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstantCupertinoSegmentedControl<T extends Object>
    extends StatelessWidget {
  const _InstantCupertinoSegmentedControl({
    required this.segments,
    required this.value,
    required this.onChanged,
    this.segmentSemanticsLabels,
  });

  final Map<T, String> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final Map<T, String>? segmentSemanticsLabels;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.well,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: tokens.controlBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: <Widget>[
            for (final entry in segments.entries)
              Expanded(
                child: Semantics(
                  container: true,
                  inMutuallyExclusiveGroup: true,
                  selected: entry.key == value,
                  button: true,
                  child: _AdaptiveOptionInk(
                    borderRadius: BorderRadius.circular(7),
                    onTap: () {
                      if (entry.key != value) {
                        onChanged(entry.key);
                      }
                    },
                    child: AdaptiveSegmentedControl._buildCupertinoSegmentChild(
                      tokens: tokens,
                      label: entry.value,
                      spokenLabel: segmentSemanticsLabels?[entry.key],
                      selected: entry.key == value,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FocusRingWrapper extends StatefulWidget {
  const _FocusRingWrapper({
    required this.borderRadius,
    required this.restingBorderColor,
    required this.focusBorderColor,
    required this.child,
  });

  final BorderRadius borderRadius;
  final Color restingBorderColor;
  final Color focusBorderColor;
  final Widget child;

  @override
  State<_FocusRingWrapper> createState() => _FocusRingWrapperState();
}

class _FocusRingWrapperState extends State<_FocusRingWrapper> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (bool focused) {
        if (_hasFocus != focused) {
          setState(() => _hasFocus = focused);
        }
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          border: Border.all(
            color:
                _hasFocus ? widget.focusBorderColor : widget.restingBorderColor,
            width: _hasFocus ? 2.5 : 1.0,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}

/// One option in an [AdaptiveOptionList].
@immutable
class AdaptiveOption<T extends Object> {
  const AdaptiveOption({
    required this.value,
    required this.label,
    this.semanticsLabel,
  });

  final T value;
  final String label;
  final String? semanticsLabel;
}

/// Platform-adaptive vertical selection list.
///
/// - On iOS: inset-grouped [Material] card with 1px hairline dividers, visible
///   focus rings, and a sage check.
/// - On Android: Material 3 tonal selectable rows with 52dp+ touch targets.
class AdaptiveOptionList<T extends Object> extends StatelessWidget {
  const AdaptiveOptionList({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
  });

  final List<AdaptiveOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isCupertino = isCupertinoPlatform(context);

    if (isCupertino) {
      return Material(
        color: tokens.well,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: tokens.controlBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < options.length; i++) ...<Widget>[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: 16,
                  color: tokens.border,
                ),
              _buildRow(context, options[i], isCupertino: true),
            ],
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < options.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 6),
          _buildRow(context, options[i], isCupertino: false),
        ],
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    AdaptiveOption<T> option, {
    required bool isCupertino,
  }) {
    final tokens = context.tokens;
    final selected = option.value == selectedValue;

    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                option.label,
                semanticsLabel: option.semanticsLabel,
                style: TypographyScale.uiLabel(tokens).copyWith(
                  color: selected ? tokens.sage : tokens.primaryText,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontVariations: TypographyScale.weightVariation(
                    selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (selected) _CheckmarkIcon(color: tokens.sage),
          ],
        ),
      ),
    );

    if (isCupertino) {
      return Semantics(
        container: true,
        inMutuallyExclusiveGroup: true,
        button: true,
        selected: selected,
        child: _AdaptiveOptionInk(
          borderRadius: BorderRadius.zero,
          onTap: () {
            AdaptiveHaptics.selection(context);
            onSelected(option.value);
          },
          child: rowContent,
        ),
      );
    }

    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? tokens.well : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? tokens.sage : tokens.controlBorder,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: _AdaptiveOptionInk(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            AdaptiveHaptics.selection(context);
            onSelected(option.value);
          },
          child: rowContent,
        ),
      ),
    );
  }
}

class _AdaptiveOptionInk extends StatefulWidget {
  const _AdaptiveOptionInk({
    required this.borderRadius,
    required this.onTap,
    required this.child,
  });

  final BorderRadius borderRadius;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_AdaptiveOptionInk> createState() => _AdaptiveOptionInkState();
}

class _AdaptiveOptionInkState extends State<_AdaptiveOptionInk> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        border: _focused ? Border.all(color: tokens.amber, width: 2.5) : null,
      ),
      child: InkWell(
        borderRadius: widget.borderRadius,
        focusColor: tokens.amber.withValues(alpha: 0.22),
        highlightColor: tokens.sage.withValues(alpha: 0.12),
        splashColor: tokens.sage.withValues(alpha: 0.14),
        onFocusChange: (bool focused) {
          if (_focused != focused) {
            setState(() => _focused = focused);
          }
        },
        onTap: widget.onTap,
        child: widget.child,
      ),
    );
  }
}

class _CheckmarkIcon extends StatelessWidget {
  const _CheckmarkIcon({required this.color, this.size = 18});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _CheckmarkPainter(color)),
      ),
    );
  }
}

class _CheckmarkPainter extends CustomPainter {
  const _CheckmarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.16, size.height * 0.54)
      ..lineTo(size.width * 0.40, size.height * 0.78)
      ..lineTo(size.width * 0.84, size.height * 0.24);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CheckmarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
