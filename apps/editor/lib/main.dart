/// The Editor's entry point.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase/supabase.dart';

import 'src/app.dart';
import 'src/auth/auth.dart';
import 'src/auth/supabase_auth.dart';
import 'src/config.dart';
import 'src/desk/supabase_desk.dart';

void main() {
  final config = EditorConfig.fromEnvironment();
  final problem = config.problem;
  if (problem != null) {
    runApp(MisconfiguredApp(problem: problem));
    return;
  }
  final client = SupabaseClient(
    config.supabaseUrl,
    config.publishableKey,
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );
  final auth = AuthController(SupabaseAuthBackend(client));
  unawaited(auth.start());
  runApp(EditorApp(config: config, auth: auth, desk: SupabaseDesk(client)));
}
