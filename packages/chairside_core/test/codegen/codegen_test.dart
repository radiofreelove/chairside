import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/codegen.dart';
import 'package:chairside_core/samples.dart';
import 'package:test/test.dart';

import '../support/codegen_inputs.dart';
import '../support/repository.dart';

void main() {
  late final CodegenInputs inputs;
  late final Map<String, Uint8List> files;
  late final DesignTokens tokens;

  setUpAll(() async {
    inputs = committedInputs();
    files = await generateFiles(inputs);
    tokens = DesignTokens.parse(inputs.designTokens);
  });

  String text(String path) => utf8.decode(files[path]!);

  test('writes every generated file of the repository', () {
    expect(
      files.keys,
      containsAll([
        'apps/chairside_site/web/styles/tokens.g.css',
        'apps/chairside_site/web/assets/favicon.svg',
        'apps/chairside_flutter/lib/generated/design_tokens.g.dart',
        'ios/Chairside/Generated/ChairsideContract.swift',
        launchBackgroundPath,
        'packages/chairside_core/lib/src/crypto/trusted_keys.g.dart',
        'test_vectors/ed25519_rfc8032.json',
        'test_vectors/edition_valid_full.json',
        'test_vectors/edition_retracted.json',
        'test_vectors/edition_invalid_cases.json',
        'test_vectors/reader_filter_visit_prep.json',
        'test_vectors/design_wcag_vectors.json',
      ]),
    );
  });

  test('writes the same bytes every time', () async {
    final again = await generateFiles(inputs);
    expect(again.keys, files.keys);
    for (final path in files.keys) {
      expect(again[path], files[path], reason: path);
    }
  });

  test('matches the files in the repository', () {
    for (final MapEntry(key: path, value: bytes) in files.entries) {
      final file = File('${repositoryRoot()}/$path');
      expect(file.existsSync(), isTrue, reason: '$path is missing');
      expect(file.readAsBytesSync(), bytes, reason: '$path is out of date');
    }
  });

  test('says in every text file that it is generated', () {
    for (final path in files.keys) {
      if (path.endsWith('.ttf') || path.endsWith('.woff2')) continue;
      expect(
        const LineSplitter().convert(text(path)).take(4).join(),
        contains('chairside_engine codegen'),
        reason: path,
      );
      expect(text(path), endsWith('\n'), reason: path);
      expect(text(path), isNot(contains('\t')), reason: path);
    }
  });

  test('copies each font to the places that bundle it', () {
    for (final font in tokens.fonts.values) {
      final name = font.file.split('/').last;
      final ttf = inputs.fonts['assets/fonts/${font.file}.ttf'];
      final woff2 = inputs.fonts['assets/fonts/${font.file}.woff2'];
      expect(files['apps/chairside_flutter/fonts/$name.ttf'], ttf);
      expect(files['ios/Chairside/Resources/Fonts/$name.ttf'], ttf);
      expect(files['apps/chairside_site/web/fonts/$name.woff2'], woff2);
    }
  });

  test('refuses tokens that break a design rule', () {
    expect(
      () => generateFiles(
        CodegenInputs(
          designTokens: inputs.designTokens.replaceFirst(
            '"#2F2131"',
            '"#8F8191"',
          ),
          editionKeys: inputs.editionKeys,
          fonts: inputs.fonts,
        ),
      ),
      throwsA(
        isA<CodegenException>().having(
          (error) => error.message,
          'message',
          contains('primaryTextContrast'),
        ),
      ),
    );
  });

  group('the website tokens', () {
    /// The custom properties of the first block after [start].
    Map<String, String> block(String start) {
      final css = text('apps/chairside_site/web/styles/tokens.g.css');
      final at = css.indexOf(start);
      if (at < 0) fail('No $start in the style sheet.');
      final open = css.indexOf('{', at + start.length - 1);
      final body = css.substring(open + 1, css.indexOf('}', open));
      return {
        for (final match in RegExp(
          r'(--[a-z0-9-]+): ([^;]+);',
        ).allMatches(body))
          match[1]!: match[2]!,
      };
    }

    test('lift the words beside the rail level with its panes', () {
      expect(
        block(':root {')['--pane-word-shift'],
        '${RailDrawing(tokens.panes, total: 1).wordShift}px',
      );
    });

    test('carry every color of every look', () {
      const starts = {
        PaletteId.daylight: ':root {',
        PaletteId.evening: '@media (prefers-color-scheme: dark) {\n  :root {',
        PaletteId.daylightHighContrast:
            '@media (prefers-contrast: more) {\n  :root {',
        PaletteId.eveningHighContrast:
            '@media (prefers-contrast: more) and (prefers-color-scheme: dark) '
            '{\n  :root {',
      };
      for (final MapEntry(key: id, value: start) in starts.entries) {
        final found = block(start);
        for (final role in PaletteColor.values) {
          expect(
            found['--${role.wire.replaceAll('_', '-')}'],
            tokens.palettes[id]![role].hex,
            reason: '${id.wire} ${role.wire}',
          );
        }
        for (final surface in WebSurface.values) {
          expect(
            found['--${surface.wire.replaceAll('_', '-')}'],
            tokens.webPalettes[id]![surface].hex,
            reason: '${id.wire} ${surface.wire}',
          );
        }
      }
    });

    test('let the device in the studio keep its own look and text size', () {
      final evening = block(
        '.studio:has(#studio-look-evening:checked) .device {',
      );
      expect(evening['--canvas'], '#201B21');
      final largest = block(
        '.studio:has(#studio-text-largest:checked) .device {',
      );
      expect(largest['--text-scale'], '1.4');
      expect(
        block('.device {')['--type-headline'],
        'normal 600 calc(1.5rem * var(--text-scale))/1.2 var(--font-display)',
      );
    });

    test('size website text in rem so that it follows the reader', () {
      final root = block(':root {');
      expect(
        root['--web-hero'],
        'normal 600 clamp(2.5rem, 1.913rem + 2.6087vw, 4rem)/1.05 '
        'var(--font-display)',
      );
      expect(
        root['--web-control'],
        'normal 550 1.0625rem/1.25 var(--font-body)',
      );
    });

    test('stop every movement when motion is reduced', () {
      final reduced = block(
        '@media (prefers-reduced-motion: reduce) {\n  :root {',
      );
      expect(reduced.keys, [
        for (final part in MotionToken.values)
          '--motion-${part.wire.replaceAll('_', '-')}',
      ]);
      expect(reduced.values.toSet(), {'0s'});
    });
  });

  test('the icon is drawn from the token panes', () {
    final svg = text('apps/chairside_site/web/assets/favicon.svg');
    expect('<path'.allMatches(svg), hasLength(8));
    expect(svg, contains('viewBox="0 0 1024 1024"'));
    expect(svg, contains(tokens.icon.looks[IconLook.standard]!.leftLight.hex));
    expect(svg, isNot(contains('style')));
    expect(svg, isNot(contains('<script')));
  });

  test('the launch screen has the background of the first page', () {
    final set = JsonObject.of(jsonDecode(text(launchBackgroundPath)));
    final colors = {
      for (final entry in set.objects('colors'))
        [
          if (entry.raw.containsKey('appearances'))
            for (final look in entry.objects('appearances'))
              '${look.text('appearance')} ${look.text('value')}',
        ].join(', '): entry.object(
          'color',
        ),
    };
    const looks = {
      '': PaletteId.daylight,
      'luminosity dark': PaletteId.evening,
      'contrast high': PaletteId.daylightHighContrast,
      'luminosity dark, contrast high': PaletteId.eveningHighContrast,
    };
    expect(colors.keys, looks.keys);
    for (final MapEntry(key: look, value: palette) in looks.entries) {
      final color = colors[look]!;
      expect(color.text('color-space'), 'srgb');
      final parts = color.object('components');
      expect(parts.text('alpha'), '1.000');
      expect(
        '#${[
          for (final part in ['red', 'green', 'blue']) parts.text(part).substring(2), //
        ].join()}',
        tokens.palettes[palette]![PaletteColor.canvas].hex,
        reason: look,
      );
    }
  });

  group('the trusted keys', () {
    test('leave placeholders out of both platforms', () async {
      final generated = await generateFiles(
        CodegenInputs(
          designTokens: inputs.designTokens,
          editionKeys: jsonEncode({
            'format': 'chairside.edition-keys',
            'version': 1,
            'active_key_id': '2027-01',
            'next_key_id': '2027-02',
            'placeholder_key_ids': ['2027-01', '2027-02'],
            'keys': {
              '2027-01': 'UExBQ0VIT0xERVIgMjAyNy0wMSBBV0FJVFMgT1dORVI=',
              '2027-02': 'UExBQ0VIT0xERVIgMjAyNy0wMiBBV0FJVFMgT1dORVI=',
            },
          }),
          fonts: inputs.fonts,
        ),
      );
      expect(
        utf8.decode(
          generated['packages/chairside_core/lib/src/crypto/trusted_keys.g.dart']!,
        ),
        contains('const trustedEditionKeysBase64 = <String, String>{};'),
      );
      expect(
        utf8.decode(
          generated['ios/Chairside/Generated/ChairsideContract.swift']!,
        ),
        contains('static let publicKeys: [String: String] = [:]'),
      );
    });

    test('carry real keys to both platforms', () async {
      Future<String> key(int seed) async => encodeStandardBase64(
        (await Ed25519Signer.fromSeed(
          Uint8List.fromList(List.filled(32, seed)),
        )).publicKey,
      );
      final active = await key(1);
      final next = await key(2);
      final generated = await generateFiles(
        CodegenInputs(
          designTokens: inputs.designTokens,
          editionKeys: jsonEncode({
            'format': 'chairside.edition-keys',
            'version': 1,
            'active_key_id': '2027-01',
            'next_key_id': '2027-02',
            'placeholder_key_ids': <String>[],
            'keys': {'2027-01': active, '2027-02': next},
          }),
          fonts: inputs.fonts,
        ),
      );
      final dart = utf8.decode(
        generated['packages/chairside_core/lib/src/crypto/trusted_keys.g.dart']!,
      );
      expect(dart, contains("'2027-01': '$active',"));
      expect(dart, contains("'2027-02': '$next',"));
      final swift = utf8.decode(
        generated['ios/Chairside/Generated/ChairsideContract.swift']!,
      );
      expect(swift, contains('"2027-01": "$active",'));
      expect(swift, contains('"2027-02": "$next",'));
    });
  });

  group('the Swift contract', () {
    late final String swift = text(
      'ios/Chairside/Generated/ChairsideContract.swift',
    );

    /// The body of the type that starts with [header].
    String body(String header) {
      final start = swift.indexOf('$header ');
      if (start < 0) fail('No $header in the contract.');
      final end = swift.indexOf('\n}\n', start);
      return swift.substring(start, end + 1);
    }

    List<String> wireKeys(String struct) {
      final cases = body('struct $struct:');
      final keys = cases.substring(cases.indexOf('enum CodingKeys'));
      return [
        for (final match in RegExp(
          r'^    case (\w+)(?: = "([^"]+)")?$',
          multiLine: true,
        ).allMatches(keys.substring(0, keys.indexOf('\n  }'))))
          match[2] ?? match[1]!,
      ];
    }

    test('reads exactly the fields that Dart writes', () async {
      final story = sampleEdition.stories.first;
      final envelope = await signEditionPayload(
        payload: utf8.encode('{}'),
        keyId: sampleKeyId,
        signer: await sampleEditionSigner(),
      );
      final expected = {
        'ChairsideEditionEnvelope': envelope.toJson(),
        'ChairsideEdition': sampleEdition.toJson(),
        'ChairsideStory': story.toJson(),
        'ChairsideTakeaway': story.keyTakeaways.first.toJson(),
        'ChairsideGlossaryItem': story.glossary.first.toJson(),
        'ChairsidePrimarySource': story.primarySource.toJson(),
        'ChairsideSourceIdentifiers': story.primarySource.identifiers.toJson(),
        'ChairsideAuditStamp': story.audit.toJson(),
      };
      for (final MapEntry(key: struct, value: json) in expected.entries) {
        expect(wireKeys(struct), json.keys, reason: struct);
      }
    });

    test('has the frozen vocabularies in order', () {
      List<String> rawValues(String name) => [
        for (final match in RegExp(
          r'^  case \w+ = "([^"]+)"$',
          multiLine: true,
        ).allMatches(body('enum $name:')))
          match[1]!,
      ];
      expect(rawValues('CancerTag'), CancerTag.values.map((e) => e.wire));
      expect(
        rawValues('EvidenceStage'),
        EvidenceStage.values.map((e) => e.wire),
      );
      expect(rawValues('Jurisdiction'), Jurisdiction.values.map((e) => e.wire));
      expect(
        rawValues('ApprovalPathway'),
        ApprovalPathway.values.map((e) => e.wire),
      );
      expect(
        rawValues('ChairsideReaderLook'),
        ReaderLook.values.map((e) => e.wire),
      );
      expect(
        rawValues('ChairsideThumbSide'),
        ThumbSide.values.map((e) => e.wire),
      );
      expect(
        rawValues('ChairsideComfortSize'),
        ComfortSize.values.map((e) => e.wire),
      );
    });

    test('says every fixed string', () {
      final copy = body('enum ChairsideCopy');
      for (final MapEntry(:key, :value) in AppCopy.all.entries) {
        // A space that never breaks has to be seen in the code.
        final words = value.replaceAll('\u00A0', r'\u{A0}');
        final blanks = copyBlanks(value);
        if (blanks.isEmpty) {
          expect(copy, contains('  static let $key = "$words"\n'));
          continue;
        }
        expect(copy, contains('  static func $key('), reason: key);
        var literal = words;
        for (final blank in blanks) {
          literal = literal.replaceFirst('{$blank}', '\\($blank)');
        }
        expect(copy, contains('"$literal"'), reason: key);
      }
    });

    test('has every color of every palette', () {
      final palettes = body('struct ChairsidePalette:');
      for (final palette in tokens.palettes.values) {
        for (final role in PaletteColor.values) {
          expect(
            palettes,
            contains('0x${palette[role].hex.substring(1)}'),
            reason: '${palette.id.wire} ${role.wire}',
          );
        }
      }
    });

    test('knows how settled each kind of evidence is', () {
      final certainty = body('struct ChairsideCertainty:');
      for (final stage in EvidenceStage.values) {
        for (final pathway in ApprovalPathway.values) {
          final expected = evidenceCertainty(stage, pathway: pathway);
          expect(
            certainty,
            contains(
              'case (.${stage.name}, .${pathway.name}):\n'
              '      ChairsideCertainty(steps: ${expected.steps}, '
              'label: "${expected.label}")\n',
            ),
          );
        }
      }
    });

    test('shares every limit and pattern', () {
      for (final line in [
        'static let maxPayloadBytes = $maxPayloadBytes',
        'static let maxEnvelopeBytes = $maxEnvelopeBytes',
        'static let maxQuestionLength = $maxQuestionLength',
        'static let maxNods = $maxNods',
        'static let maxVisitNoteLength = $maxVisitNoteLength',
        'static let maxClockSkewSeconds = ${maxClockSkew.inSeconds}',
        'static let refetchAfterSeconds = ${refetchAfter.inSeconds}',
        'static let staleAfterSeconds = ${staleAfter.inSeconds}',
        'static let uuid = ##"$uuidPattern"##',
        'static let keyID = ##"$keyIdPattern"##',
        'static let httpsURL = ##"$httpsUrlPattern"##',
        'static let comparedQuantity = ##"$comparedQuantityPattern"##',
        'static let editionURL = "${AppLinks.editionUrl}"',
        for (final MapEntry(key: id, value: name) in modelNames.entries)
          '  "$id": "$name",',
      ]) {
        expect(swift, contains('$line\n'), reason: line);
      }
    });

    test('has balanced braces and no line that runs on', () {
      expect('{'.allMatches(swift).length, '}'.allMatches(swift).length);
      expect('('.allMatches(swift).length, ')'.allMatches(swift).length);
    });
  });

  group('the sample test signer', () {
    test(
      'reuses the signer instance and returns independent trusted key maps',
      () async {
        final firstSigner = await sampleEditionSigner();
        final secondSigner = await sampleEditionSigner();
        expect(identical(firstSigner, secondSigner), isTrue);

        final firstKeys = await sampleTrustedKeys();
        final secondKeys = await sampleTrustedKeys();
        expect(secondKeys, firstKeys);
        expect(identical(firstKeys, secondKeys), isFalse);

        firstKeys['mutated'] = 'value';
        expect(await sampleTrustedKeys(), isNot(contains('mutated')));
      },
    );

    test('returns independent copies of the signed sample edition', () async {
      final firstEnvelope = await signedSampleEdition();
      final secondEnvelope = await signedSampleEdition();
      expect(secondEnvelope, firstEnvelope);
      expect(identical(firstEnvelope, secondEnvelope), isFalse);
      expect(firstEnvelope, await signedSample(sampleEdition.toJson()));

      firstEnvelope['mutated'] = true;
      expect(await signedSampleEdition(), isNot(contains('mutated')));
    });

    test(
      'completes in the caller zone after warming in another zone',
      () async {
        await sampleEditionSigner();
        await signedSampleEdition();

        var signerZoneMicrotasks = 0;
        await runZoned(
          () => sampleEditionSigner().then((signer) {
            expect(signer.publicKey, hasLength(32));
          }),
          zoneSpecification: ZoneSpecification(
            scheduleMicrotask: (self, parent, zone, f) {
              signerZoneMicrotasks++;
              parent.scheduleMicrotask(zone, f);
            },
          ),
        );
        expect(signerZoneMicrotasks, greaterThan(0));

        var envelopeZoneMicrotasks = 0;
        await runZoned(
          () => signedSampleEdition().then((envelope) {
            expect(envelope['key_id'], sampleKeyId);
          }),
          zoneSpecification: ZoneSpecification(
            scheduleMicrotask: (self, parent, zone, f) {
              envelopeZoneMicrotasks++;
              parent.scheduleMicrotask(zone, f);
            },
          ),
        );
        expect(envelopeZoneMicrotasks, greaterThan(0));
      },
    );
  });
}
