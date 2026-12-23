import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_folder.dart';
import 'support/picture_comparator.dart';

/// Loads the bundled fonts before any test, so words measure and look the way
/// they do in the app, and compares screens with the pictures in this folder.
///
/// The files are read from the folder itself. That works the same whether the
/// tests start here or at the root of the repository.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const families = {
    'Chairside Display': 'ChairsideDisplay-Variable.ttf',
    'Chairside Figures': 'ChairsideFigures-Variable.ttf',
    'Chairside Text': 'ChairsideText-Variable.ttf',
  };
  for (final MapEntry(key: family, value: file) in families.entries) {
    final bytes = File('${appFolder().path}/fonts/$file').readAsBytesSync();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
  goldenFileComparator = PictureComparator(
    Uri.file('${appFolder().path}/test/pictures_test.dart'),
  );
  await testMain();
}
