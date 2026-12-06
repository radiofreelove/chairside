import 'package:flutter/widgets.dart';

/// iOS safe frame helper.
///
/// The bottom buffer adds 8dp beyond the Home Indicator clearance so a
/// fatigued one-handed tap never triggers the iOS home-bar swipe by
/// accident.
class IosSafeFrame extends StatelessWidget {
  const IosSafeFrame({super.key, required this.child});

  final Widget child;

  static const double dynamicIslandClearance = 59;
  static const double homeIndicatorClearance = 34;
  static const double extraBottomBuffer = 8;

  @override
  Widget build(BuildContext context) {
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final padding = MediaQuery.paddingOf(context);
    final top = viewPadding.top > padding.top ? viewPadding.top : padding.top;
    final bottom =
        viewPadding.bottom > padding.bottom ? viewPadding.bottom : padding.bottom;
    return Padding(
      padding: EdgeInsets.only(
        top: top,
        bottom: bottom + extraBottomBuffer,
        left: padding.left,
        right: padding.right,
      ),
      child: child,
    );
  }
}
