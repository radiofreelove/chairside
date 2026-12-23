import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../generated/design_tokens.g.dart';
import '../reader_controller.dart';
import '../theme/reader_theme.dart';
import 'edition_screen.dart';

/// Gives the [ReaderController] to everything below it.
class ReaderScope extends InheritedNotifier<ReaderController> {
  /// Creates a scope for [child].
  const ReaderScope({
    required ReaderController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// The controller around [context], which rebuilds when it changes.
  static ReaderController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReaderScope>()!.notifier!;
}

/// The whole app.
class ChairsideTwin extends StatelessWidget {
  /// Creates the app around a [controller].
  const ChairsideTwin({
    required this.controller,
    this.reduceTransparency = false,
    super.key,
  });

  /// What the app knows and does.
  final ReaderController controller;

  /// Whether the device asks for solid surfaces.
  final bool reduceTransparency;

  @override
  Widget build(BuildContext context) => ReaderScope(
    controller: controller,
    child: CupertinoApp(
      title: AppCopy.homeScreenName,
      debugShowCheckedModeBanner: false,
      home: const EditionScreen(),
      builder: (context, child) {
        final device = MediaQuery.of(context);
        final comfort = ReaderScope.of(context).state.comfort;
        final theme = ReaderThemeData.from(
          device,
          comfort: comfort,
          reduceTransparency: reduceTransparency,
        );
        return ReaderTheme(
          data: theme,
          child: CupertinoTheme(
            data: CupertinoThemeData(
              brightness: theme.palette.canvas.computeLuminance() > 0.5
                  ? Brightness.light
                  : Brightness.dark,
              primaryColor: theme.palette.primaryText,
            ),
            // The theme has already sized and weighted every style.
            child: MediaQuery(
              data: device.copyWith(
                textScaler: TextScaler.noScaling,
                boldText: false,
              ),
              child: DefaultTextStyle(
                style: theme.text(ChairsideType.body),
                child: child!,
              ),
            ),
          ),
        );
      },
    ),
  );
}
