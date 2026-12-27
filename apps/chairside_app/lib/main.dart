import 'package:chairside_app/chairside_app.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

/// Application entrypoint for Chairside on iOS and iPadOS.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChairsideApp(
      hostBridge: const MethodChannelHostBridge(),
      seedBundle: ChairsideSeedBundle.builtIn(),
    ),
  );
}
