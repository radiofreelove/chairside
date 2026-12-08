import 'package:material_ui/material_ui.dart';

/// Platform-aware safe frame helper.
///
/// On iOS, adds an extra 8dp buffer beyond the Home Indicator clearance so a
/// fatigued one-handed tap never triggers the iOS home-bar swipe by accident.
/// On Android, respects gesture and 3-button navigation bar insets directly.
class IosSafeFrame extends StatelessWidget {
  const IosSafeFrame({super.key, required this.child});

  final Widget child;

  static const double dynamicIslandClearance = 59;
  static const double homeIndicatorClearance = 34;
  static const double extraBottomBuffer = 8;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isCupertino =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final padding = MediaQuery.paddingOf(context);
    final top = viewPadding.top > padding.top ? viewPadding.top : padding.top;
    final bottom = viewPadding.bottom > padding.bottom
        ? viewPadding.bottom
        : padding.bottom;
    return Padding(
      padding: EdgeInsets.only(
        top: top,
        bottom: bottom + (isCupertino ? extraBottomBuffer : 0),
        left: padding.left,
        right: padding.right,
      ),
      child: child,
    );
  }
}
