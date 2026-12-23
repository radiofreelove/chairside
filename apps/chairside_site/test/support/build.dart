import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_site/chairside_site.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:path/path.dart' as p;

/// The top folder of the repository.
Directory repositoryRoot() {
  var folder = Directory.current.absolute;
  while (!File(p.join(folder.path, 'config', 'design_tokens.json'))
      .existsSync()) {
    folder = folder.parent;
  }
  return folder;
}

/// When the test builds are made.
final buildTime = DateTime.utc(2027, 1, 15, 10, 30);

/// Before anything is public.
const beforeLaunch = LaunchSettings();

/// The repository is public, and the app is not out yet.
const repositoryPublic = LaunchSettings(
  sourceRepoUrl: 'https://github.com/radiofreelove/chairside',
);

/// The app is in the App Store.
const appStoreLive = LaunchSettings(
  sourceRepoUrl: 'https://github.com/radiofreelove/chairside',
  appStoreId: '1234567890',
);

/// The app can be ordered ahead.
const preOrder = LaunchSettings(
  sourceRepoUrl: 'https://github.com/radiofreelove/chairside',
  appStoreId: '1234567890',
  preOrder: true,
);

/// Every launch state by name.
const launchStates = {
  'before launch': beforeLaunch,
  'repository public': repositoryPublic,
  'pre-order': preOrder,
  'App Store live': appStoreLive,
};

/// Builds the whole site.
Future<Map<String, Uint8List>> build(
  LaunchSettings launch, {
  CorrectionsLog? corrections,
}) => buildSite(
  SiteInputs.read(
    repositoryRoot(),
    now: buildTime,
  ).copyWith(launch: launch, corrections: corrections),
);

/// The page at [path] in [site].
Document pageOf(Map<String, Uint8List> site, String path) =>
    parse(utf8.decode(site[path]!));

/// The visible words of [node], with every run of spaces as one space.
String wordsOf(Node? node) =>
    (node?.text ?? '').replaceAll(RegExp(r'[ \t\r\n\f]+'), ' ').trim();
