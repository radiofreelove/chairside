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

class EditorApp extends StatefulWidget {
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
  State<EditorApp> createState() => _EditorAppState();
}

class _EditorAppState extends State<EditorApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_onAuthChanged);
  }

  @override
  void didUpdateWidget(EditorApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.auth != widget.auth) {
      oldWidget.auth.removeListener(_onAuthChanged);
      widget.auth.addListener(_onAuthChanged);
    }
  }

  @override
  void dispose() {
    widget.auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (widget.auth.step is! SignedIn) {
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) => DeskScope(
    desk: widget.desk,
    auth: widget.auth,
    config: widget.config,
    child: MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Chairside Editor',
      debugShowCheckedModeBanner: false,
      theme: editorTheme(),
      home: ListenableBuilder(
        listenable: widget.auth,
        builder: (context, _) => switch (widget.auth.step) {
          SignedIn(:final email) => DeskShell(email: email),
          _ => SignInScreen(auth: widget.auth),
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
