import 'dart:io';

import 'package:chairside_site/chairside_site.dart';

/// Builds the zero-JS Chairside static site into `apps/chairside_site/build/site`.
Future<void> main(List<String> args) async {
  exitCode = await runSiteCli(args);
}
