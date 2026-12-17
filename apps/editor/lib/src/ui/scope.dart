/// What every desk screen needs: the desk, sign-in and the app's settings.
library;

import 'package:material_ui/material_ui.dart';

import '../auth/auth.dart';
import '../config.dart';
import '../desk/desk.dart';

final class DeskScope extends InheritedWidget {
  const DeskScope({
    required this.desk,
    required this.auth,
    required this.config,
    required super.child,
    super.key,
  });

  final EditorDesk desk;
  final AuthController auth;
  final EditorConfig config;

  static DeskScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DeskScope>() ??
      (throw StateError('No DeskScope above this widget'));

  @override
  bool updateShouldNotify(DeskScope oldWidget) =>
      desk != oldWidget.desk ||
      auth != oldWidget.auth ||
      config != oldWidget.config;
}

/// Runs a desk change and reports the outcome. Returns true when it worked.
///
/// A refusal for want of a session sends the editor back to sign-in; a
/// stale row asks for a reload; any other refusal shows the desk's own
/// message, which names the rule or state that stopped it.
Future<bool> runDeskChange(
  BuildContext context,
  Future<void> Function(EditorDesk desk) change, {
  String? done,
}) async {
  final scope = DeskScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await change(scope.desk);
    if (done != null) {
      messenger.showSnackBar(SnackBar(content: Text(done)));
    }
    return true;
  } on DeskException catch (error) {
    switch (error.failure) {
      case DeskFailure.signIn:
        scope.auth.sessionRefused(error.message);
      case DeskFailure.stale:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${error.message} Nothing was changed; reload to see the '
              'latest version.',
            ),
          ),
        );
      case _:
        messenger.showSnackBar(
          SnackBar(content: Text('Not done: ${error.message}')),
        );
    }
    return false;
  } on Object catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('Not done: $error')));
    return false;
  }
}
