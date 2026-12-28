import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:path/path.dart' as p;

import 'site_builder.dart';

/// Canonical live signed edition URL served by `chairside-edition`.
final Uri liveEditionEndpoint = Uri.parse(
  'https://readchairside.com/edition/v1/latest.json',
);

/// Runs the `chairside_site` static builder CLI and returns a POSIX exit code.
///
/// Supports `--edition-envelope <path>` (fail-closed Ed25519 verification of a
/// local signed envelope), `--from-live-edge` (fail-closed fetch and Ed25519
/// verification of `latest.json` via [SafeHttpClient]), `--offline-seed`
/// (explicit local seed build for tests and offline previews), and optional
/// `--out <dir>`.
Future<int> runSiteCli(
  List<String> args, {
  String? repoRoot,
  SafeHttpClient? safeHttp,
  EditionKeySet? keySetOverride,
  StringSink? out,
  StringSink? err,
}) async {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;

  final parser = ArgParser()
    ..addOption(
      'edition-envelope',
      help: 'Path to a local signed edition envelope JSON file.',
    )
    ..addFlag(
      'from-live-edge',
      negatable: false,
      help:
          'Fetch and verify https://readchairside.com/edition/v1/latest.json '
          'before rendering the site (fails closed on error).',
    )
    ..addFlag(
      'offline-seed',
      negatable: false,
      help:
          'Render explicitly from local config/ seeds without live stories '
          '(intended for local checks and unit tests).',
    )
    ..addOption(
      'out',
      help: 'Optional output directory override for generated static files.',
    );

  final ArgResults parsed;
  try {
    parsed = parser.parse(args);
  } on FormatException catch (e) {
    errSink
      ..writeln(e.message)
      ..writeln(parser.usage);
    return 64;
  }

  final envelopePath = parsed.option('edition-envelope')?.trim() ?? '';
  final fromLiveEdge = parsed.flag('from-live-edge');
  final offlineSeed = parsed.flag('offline-seed');
  final modeCount =
      (envelopePath.isNotEmpty ? 1 : 0) +
      (fromLiveEdge ? 1 : 0) +
      (offlineSeed ? 1 : 0);
  if (modeCount != 1) {
    errSink.writeln(
      'Pass exactly one of --edition-envelope, --from-live-edge, or --offline-seed.',
    );
    return 64;
  }

  var root = repoRoot ?? Directory.current.path;
  if (repoRoot == null &&
      !File(p.join(root, 'config', 'site.json')).existsSync()) {
    root = p.normalize(p.join(root, '..', '..'));
  }

  final outDir = parsed.option('out')?.trim().isNotEmpty == true
      ? parsed.option('out')!.trim()
      : p.join(root, 'apps', 'chairside_site', 'build', 'site');

  EditionPayload? verifiedEdition;
  if (envelopePath.isNotEmpty || fromLiveEdge) {
    final keySet = keySetOverride ?? _loadKeySet(root);
    final verifier = EditionVerifier(keySet: keySet);

    if (envelopePath.isNotEmpty) {
      final file = File(envelopePath);
      if (!file.existsSync()) {
        errSink.writeln('Edition envelope not found: $envelopePath');
        return 66;
      }
      try {
        final rawBytes = file.readAsBytesSync();
        verifiedEdition = await verifier.verifyAndDecode(
          rawEnvelopeBytes: rawBytes,
        );
        outSink.writeln(
          'Verified local edition envelope ${verifiedEdition.editionDate} '
          '(${verifiedEdition.lifelines.length} lifelines, '
          '${verifiedEdition.resets.length} resets).',
        );
      } catch (e) {
        errSink.writeln('Failed to verify edition envelope $envelopePath: $e');
        return 1;
      }
    } else {
      final client = safeHttp ?? SafeHttpClient();
      final ownsClient = safeHttp == null;
      final ({
        int statusCode,
        Uri finalUrl,
        List<int> bytes,
        Map<String, String> headers,
      })
      response;
      try {
        response = await client.getBytes(liveEditionEndpoint);
      } catch (e) {
        errSink.writeln('Live edition fetch failed (fail-closed): $e');
        return 1;
      } finally {
        if (ownsClient) {
          client.close();
        }
      }

      if (response.statusCode != 200) {
        errSink.writeln(
          'Live edition returned HTTP ${response.statusCode} (fail-closed).',
        );
        return 1;
      }
      try {
        verifiedEdition = await verifier.verifyAndDecode(
          rawEnvelopeBytes: Uint8List.fromList(response.bytes),
        );
        outSink.writeln(
          'Verified live edition ${verifiedEdition.editionDate} '
          '(${verifiedEdition.lifelines.length} lifelines, '
          '${verifiedEdition.resets.length} resets).',
        );
      } catch (e) {
        errSink.writeln(
          'Live edition HTTP 200 failed Ed25519 verification: $e',
        );
        return 1;
      }
    }
  } else {
    outSink.writeln('Rendering explicitly from offline config/ seeds.');
  }

  await ChairsideSiteBuilder(
    repoRoot: root,
    edition: verifiedEdition,
  ).build(outDir);
  outSink.writeln('Built 9 zero-JS Chairside routes to $outDir');
  return 0;
}

EditionKeySet _loadKeySet(String repoRoot) {
  final raw = jsonDecode(
    File(p.join(repoRoot, 'config', 'edition_keys.json')).readAsStringSync(),
  ) as Map<String, Object?>;
  return EditionKeySet.fromJson(raw);
}
