/// The Editor app: sign-in first, then the desk.
library;

import 'package:material_ui/material_ui.dart';

import 'auth/auth.dart';
import 'auth/sign_in_screen.dart';
import 'config.dart';
import 'desk/desk.dart';
import 'screens/shell.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';

class EditorApp extends StatelessWidget {
  const EditorApp({
    required this.config,
    required this.auth,
    required this.desk,
    super.key,
  });

  final EditorConfig config;
  final AuthController auth;
  final EditorDesk desk;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Chairside Editor',
    debugShowCheckedModeBanner: false,
    theme: editorTheme(),
    home: DeskScope(
      desk: desk,
      auth: auth,
      config: config,
      child: ListenableBuilder(
        listenable: auth,
        builder: (context, _) => switch (auth.step) {
          SignedIn(:final email) => DeskShell(email: email),
          _ => SignInScreen(auth: auth),
        },
      ),
    ),
  );
}

/// Shown when the build has no usable desk settings.
class MisconfiguredApp extends StatelessWidget {
  const MisconfiguredApp({required this.problem, super.key});

  final String problem;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Chairside Editor',
    debugShowCheckedModeBanner: false,
    theme: editorTheme(),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(problem, textAlign: TextAlign.center),
        ),
      ),
    ),
  );
}
