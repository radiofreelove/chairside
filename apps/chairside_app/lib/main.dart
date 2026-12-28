import 'package:chairside_app/chairside_app.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

/// Application entrypoint for Chairside on iOS and iPadOS.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final editionClient = AnonymousEditionHttpClient(
    verifier: EditionVerifier(keySet: ChairsideSeedBundle.editionKeySet),
  );
  runApp(
    ChairsideApp(
      hostBridge: const MethodChannelHostBridge(),
      seedBundle: ChairsideSeedBundle.builtIn(),
      editionClient: editionClient,
    ),
  );
}
