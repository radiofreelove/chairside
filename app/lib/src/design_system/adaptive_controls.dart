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
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!reduceMotion) ...<Widget>[
            CircularProgressIndicator.adaptive(
              valueColor: AlwaysStoppedAnimation<Color>(tokens.sage),
            ),
            const SizedBox(height: 16),
          ],
          Text(message, style: TypographyScale.secondary(tokens)),
        ],
      ),
    );
  }
}

/// Presents a modal bottom sheet using iOS Cupertino sheet framing or Android
/// Material 3 drag-handle sheet framing, always styled in [CompanionTokens].
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final tokens = context.tokens;
  final isCupertino = isCupertinoPlatform(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: !isCupertino,
    backgroundColor: tokens.card,
    barrierColor: Colors.black54,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(isCupertino ? 22 : 28),
      ),
    ),
    builder: builder,
  );
}

/// Shared sheet header with an iOS grabber pill (Android uses the native
/// Material 3 drag handle) and a clear `Done` button so readers with shaky
/// hands never have to guess how to dismiss the sheet.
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
              ),
              child: Text(
                'Done',
                style: TypographyScale.uiLabel(tokens)
                    .copyWith(color: tokens.sage),
              ),
            ),
    );
    final titleWidget = Semantics(
      header: true,
      child: Text(title, style: TypographyScale.headline(tokens)),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (isCupertino) ...<Widget>[
          ExcludeSemantics(
            child: Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: tokens.secondaryText.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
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
/// - On iOS: [CupertinoSlidingSegmentedControl] styled in [CompanionTokens].
/// - On Android: Material 3 [SegmentedButton] styled in [CompanionTokens].
/// - Guardrail #2: When `MediaQuery.textScalerOf(context).scale(1.0) > 1.5`,
///   automatically switches to a stacked vertical option list so large text
///   never clips or overflows up to 3.1x scale.
class AdaptiveSegmentedControl<T extends Object> extends StatelessWidget {
  const AdaptiveSegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    if (effectiveScale > 1.5) {
      return AdaptiveOptionList<T>(
        options: segments.entries
            .map((e) => AdaptiveOption<T>(value: e.key, label: e.value))
            .toList(growable: false),
        selectedValue: value,
        onSelected: onChanged,
      );
    }

    if (isCupertinoPlatform(context)) {
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tokens.controlBorder),
        ),
        child: CupertinoSlidingSegmentedControl<T>(
          groupValue: value,
          backgroundColor: tokens.well,
          thumbColor: tokens.card,
          padding: const EdgeInsets.all(4),
          children: <T, Widget>{
            for (final entry in segments.entries)
              entry.key: Container(
                constraints: const BoxConstraints(minHeight: 52),
                alignment: Alignment.center,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Text(
                  entry.value,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TypographyScale.uiLabel(tokens).copyWith(
                    color: entry.key == value
                        ? tokens.sage
                        : tokens.primaryText,
                  ),
                ),
              ),
          },
          onValueChanged: (T? next) {
            if (next != null && next != value) {
              AdaptiveHaptics.selection(context);
              onChanged(next);
            }
          },
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        segments: <ButtonSegment<T>>[
          for (final entry in segments.entries)
            ButtonSegment<T>(
              value: entry.key,
              label: Text(
                entry.value,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TypographyScale.uiLabel(tokens).copyWith(
                  color: entry.key == value ? tokens.sage : tokens.primaryText,
                ),
              ),
            ),
        ],
        selected: <T>{value},
        onSelectionChanged: (Set<T> next) {
          if (next.isNotEmpty && next.first != value) {
            AdaptiveHaptics.selection(context);
            onChanged(next.first);
          }
        },
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all<Size>(const Size(56, 52)),
          padding: WidgetStateProperty.all<EdgeInsetsGeometry>(
            const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          ),
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (Set<WidgetState> states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? tokens.sage
                  : tokens.controlBorder,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) => states.contains(WidgetState.selected)
                ? tokens.well
                : tokens.card,
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) => states.contains(WidgetState.selected)
                ? tokens.sage
                : tokens.primaryText,
          ),
        ),
      ),
    );
  }
}

/// One option in an [AdaptiveOptionList].
@immutable
class AdaptiveOption<T extends Object> {
  const AdaptiveOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Platform-adaptive vertical selection list.
///
/// - On iOS: inset-grouped card with 1px hairline dividers and a sage check.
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
      return Container(
        decoration: BoxDecoration(
          color: tokens.well,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tokens.controlBorder),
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

    if (isCupertino) {
      return Semantics(
        container: true,
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () {
            AdaptiveHaptics.selection(context);
            onSelected(option.value);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      option.label,
                      style: TypographyScale.uiLabel(tokens).copyWith(
                        color: selected ? tokens.sage : tokens.primaryText,
                      ),
                    ),
                  ),
                  if (selected) _CheckmarkIcon(color: tokens.sage),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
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
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            AdaptiveHaptics.selection(context);
            onSelected(option.value);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      option.label,
                      style: TypographyScale.uiLabel(tokens).copyWith(
                        color: selected ? tokens.sage : tokens.primaryText,
                      ),
                    ),
                  ),
                  if (selected) _CheckmarkIcon(color: tokens.sage),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckmarkIcon extends StatelessWidget {
  const _CheckmarkIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 18,
        height: 18,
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
