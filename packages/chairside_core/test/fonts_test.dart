import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import 'support/font_file.dart';
import 'support/repository.dart';

void main() {
  final root = repositoryRoot();
  final folder = '$root/assets/fonts';
  final record = File('$folder/fonts.json').existsSync()
      ? JsonObject.of(jsonDecode(File('$folder/fonts.json').readAsStringSync()))
      : null;
  final families = record?.objects('families') ?? const <JsonObject>[];
  final tokens = DesignTokens.parse(
    File('$root/config/design_tokens.json').readAsStringSync(),
  );

  test('the record lists one display, one body, and one mono family', () {
    expect(record, isNotNull, reason: 'assets/fonts/fonts.json is missing');
    expect(families.map((family) => family.text('id')), [
      'display',
      'body',
      'mono',
    ]);
  });

  test('no font file is missing from the record', () {
    final listed = {
      for (final family in families)
        for (final file in family.objects('files')) file.text('path'),
    };
    final present = {
      for (final file in Directory(folder).listSync(recursive: true))
        if (file is File &&
            RegExp(r'\.(?:ttf|otf|woff2?)$').hasMatch(file.path))
          file.path.substring(folder.length + 1),
    };
    expect(present, hasLength(6));
    expect(listed, present);
  });

  for (final id in ['display', 'body', 'mono']) {
    group('the $id font', () {
      late JsonObject family;
      late FontToken token;
      late FontFile font;

      setUp(() {
        family = families.singleWhere((family) => family.text('id') == id);
        token = tokens.fonts[id]!;
        font = FontFile.open('$folder/${token.file}.ttf');
      });

      test('matches its pinned size and SHA-256', () {
        final files = family.objects('files');
        expect(files.map((file) => file.text('path')), [
          '${token.file}.ttf',
          '${token.file}.woff2',
        ]);
        for (final file in files) {
          final bytes = File('$folder/${file.text('path')}').readAsBytesSync();
          expect(bytes.length, file.count('bytes'));
          expect('${sha256.convert(bytes)}', file.text('sha256'));
        }
      });

      test('ships its SIL Open Font License beside it', () {
        final license = File('$folder/${family.text('license_file')}')
            .readAsStringSync();
        expect(license, contains('SIL OPEN FONT LICENSE Version 1.1'));
        expect(license, startsWith('Copyright'));
        expect(family.text('license_file'), '$id/OFL.txt');
      });

      test('carries no reserved font name', () {
        expect(token.family, family.text('family'));
        expect(font.names[1], token.family);
        expect(font.names[16], token.family);
        expect(font.names[6], token.postScriptName);
        for (final reserved in family.texts('reserved_font_names')) {
          for (final id in [1, 3, 4, 6, 16, 25]) {
            expect(
              font.names[id]!.toLowerCase(),
              isNot(contains(reserved.toLowerCase())),
              reason: 'name $id',
            );
          }
        }
      });

      test('has every weight that a text style asks for', () {
        final (least, greatest) = font.axes['wght']!;
        for (final style in tokens.type.values) {
          if (style.font.id != id) continue;
          expect(style.weight, inInclusiveRange(least, greatest));
        }
      });

      test('lets its lines stand as close as the design wants', () {
        // SwiftUI can add space between two lines and never take it away.
        const oneLine = {
          'masthead', 'figure', 'control', 'dock_label', 'dock_primary', //
        };
        for (final MapEntry(key: name, value: style) in tokens.type.entries) {
          if (style.font.id != id || oneLine.contains(name)) continue;
          expect(
            font.lineHeight,
            lessThanOrEqualTo(style.lineHeight),
            reason: name,
          );
        }
      });

      test('names its upstream project and what was changed', () {
        expect(family.text('upstream_url'), startsWith('https://github.com/'));
        expect(isPlainHttpsUrl(family.text('obtained_from')), isTrue);
        expect(
          family.text('source_sha256'),
          matches(RegExp(r'^[0-9a-f]{64}$')),
        );
        expect(family.text('changes'), isNotEmpty);
        expect(family.text('copyright'), startsWith('Copyright'));
      });

      test('is listed in the third-party notices', () {
        final notices = File('$root/THIRD_PARTY_NOTICES.md').readAsStringSync();
        expect(notices, contains(family.text('derived_from')));
        expect(notices, contains(family.text('copyright')));
        for (final file in family.objects('files')) {
          expect(notices, contains(file.text('sha256')));
        }
      });
    });
  }

  group('no fixed string falls back to another font', () {
    void covers(String id, Iterable<String> strings) {
      final font = FontFile.open('$folder/${tokens.fonts[id]!.file}.ttf');
      for (final text in strings) {
        final missing = text.runes.toSet().difference(font.characters);
        expect(String.fromCharCodes(missing), isEmpty, reason: '$id: $text');
      }
    }

    test('body', () => covers('body', AppCopy.all.values));

    test('display', () {
      covers('display', [
        AppCopy.mastheadTitle,
        AppCopy.endCardHeadline,
        AppCopy.aboutTitle,
        AppCopy.filterTitle,
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789',
        '.,:;?()%\$&/\'"-+=',
      ]);
    });

    test('mono', () {
      covers('mono', [
        AppCopy.storyPosition(2, 6),
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789',
        '.,:/()%·-+<=>',
        for (final tag in CancerTag.values) tag.wire,
      ]);
    });
  });
}
