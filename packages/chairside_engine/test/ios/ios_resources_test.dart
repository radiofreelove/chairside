import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

import '../support/png_pixels.dart';
import '../support/repository.dart';

void main() {
  final root = repositoryRoot();
  final resources = '$root/ios/Chairside/Resources';

  /// The value of a property list, as Dart lists, maps, strings, and booleans.
  Object? plistValue(XmlElement element) => switch (element.localName) {
    'dict' => <String, Object?>{
      for (var i = 0; i < element.childElements.length; i += 2)
        element.childElements.elementAt(i).innerText: plistValue(
          element.childElements.elementAt(i + 1),
        ),
    },
    'array' => [for (final child in element.childElements) plistValue(child)],
    'true' => true,
    'false' => false,
    'string' => element.innerText,
    final other => fail('Unexpected <$other> in a property list.'),
  };

  Map<String, Object?> plist(String path) =>
      plistValue(
            XmlDocument.parse(File('$resources/$path').readAsStringSync())
                .rootElement
                .childElements
                .single,
          )!
          as Map<String, Object?>;

  test('the privacy manifest declares one local use and no data', () {
    expect(plist('PrivacyInfo.xcprivacy'), {
      'NSPrivacyTracking': false,
      'NSPrivacyTrackingDomains': <Object?>[],
      'NSPrivacyCollectedDataTypes': <Object?>[],
      'NSPrivacyAccessedAPITypes': [
        {
          'NSPrivacyAccessedAPIType':
              'NSPrivacyAccessedAPICategoryUserDefaults',
          'NSPrivacyAccessedAPITypeReasons': ['CA92.1'],
        },
      ],
    });
  });

  test('the app names every bundled font and asks for no permission', () {
    final info = plist('Info.plist');
    final fonts = [
      for (final file in Directory('$resources/Fonts').listSync())
        if (file.path.endsWith('.ttf')) file.uri.pathSegments.last,
    ];
    expect(info['UIAppFonts'], unorderedEquals(fonts));
    expect(info['CFBundleDisplayName'], AppCopy.mastheadTitle);
    expect(info['ITSAppUsesNonExemptEncryption'], isFalse);
    expect(info['UILaunchScreen'], {'UIColorName': 'LaunchBackground'});
    expect(
      info.keys.where(
        (key) =>
            key.endsWith('UsageDescription') ||
            key == 'UIBackgroundModes' ||
            key == 'NSAppTransportSecurity',
      ),
      isEmpty,
    );
  });

  group('the app icon', () {
    final folder = '$resources/Assets.xcassets/AppIcon.appiconset';
    final icon = DesignTokens.parse(
      File('$root/config/design_tokens.json').readAsStringSync(),
    ).icon;
    const names = {
      IconLook.standard: 'AppIcon.png',
      IconLook.dark: 'AppIcon-Dark.png',
      IconLook.tinted: 'AppIcon-Tinted.png',
    };

    test('has a standard, a dark, and a tinted version', () {
      final contents = JsonObject.of(
        jsonDecode(File('$folder/Contents.json').readAsStringSync()),
      );
      expect(
        {
          for (final image in contents.objects('images'))
            image.text('filename'): image.raw.containsKey('appearances')
                ? image.objects('appearances').single.text('value')
                : 'any',
        },
        {
          names[IconLook.standard]: 'any',
          names[IconLook.dark]: 'dark',
          names[IconLook.tinted]: 'tinted',
        },
      );
      for (final image in contents.objects('images')) {
        expect(image.text('size'), '1024x1024');
        expect(image.text('platform'), 'ios');
        expect(image.text('idiom'), 'universal');
      }
    });

    for (final look in IconLook.values) {
      test('is an opaque picture of the drawing in the ${look.name} look', () {
        final picture = PngPixels.open('$folder/${names[look]}');
        final colors = icon.looks[look]!;
        expect(picture.width, icon.size);
        expect(picture.height, icon.size);
        expect(picture.hasAlpha, isFalse);

        void shows(RgbColor color, double x, double y) => expect(
          picture.hexAt(x.round(), y.round()),
          color.hex,
          reason: 'at $x, $y',
        );
        final size = icon.size;
        for (final y in [2.0, size / 2, size - 3]) {
          shows(colors.left, 2, y);
          shows(colors.left, icon.fold - 3, y);
          shows(colors.right, icon.fold + 2, y);
          shows(colors.right, size - 3, y);
        }
        for (final (index, pane) in icon.panes.indexed) {
          final light = index < icon.panes.length ~/ 2
              ? colors.leftLight
              : colors.rightLight;
          final middleX = pane.map((point) => point.x).reduce(_add) / 4;
          final middleY = pane.map((point) => point.y).reduce(_add) / 4;
          shows(light, middleX, middleY);
          for (final corner in pane) {
            // A little inside and a little outside of each corner.
            shows(
              light,
              corner.x + (middleX - corner.x) * 0.05,
              corner.y + (middleY - corner.y) * 0.05,
            );
            shows(
              index < icon.panes.length ~/ 2 ? colors.left : colors.right,
              corner.x - (middleX - corner.x) * 0.035,
              corner.y - (middleY - corner.y) * 0.035,
            );
          }
        }
      });
    }
  });
}

double _add(double a, double b) => a + b;
