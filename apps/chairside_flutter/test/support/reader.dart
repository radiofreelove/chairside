import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show CheckedState, Tristate;

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The screens that the design has to fit, with the parts that the hardware
/// covers.
enum Screen {
  /// The smallest screen: an older small phone, or a narrow Split View.
  small(Size(320, 568), top: 20, bottom: 0),

  /// A phone of the usual size.
  phone(Size(393, 852), top: 59, bottom: 34),

  /// A large phone.
  large(Size(430, 932), top: 59, bottom: 34),

  /// A 13-inch tablet held upright.
  tablet(Size(1024, 1366), top: 24, bottom: 20),

  /// The outer display of a folding phone, which is wide and short.
  folded(Size(466, 678), top: 54, bottom: 34),

  /// The inner display of a folding phone.
  unfolded(Size(669, 951), top: 54, bottom: 34),

  /// The smallest phone on its side.
  sideways(Size(568, 320), top: 0, bottom: 0);

  const Screen(this.size, {required this.top, required this.bottom});

  /// The size in points.
  final Size size;

  /// The height of the status bar.
  final double top;

  /// The height of the strip for the home gesture.
  final double bottom;
}

/// The four palettes, chosen by the settings of the device.
enum Look {
  /// Light surfaces.
  daylight,

  /// Dark surfaces.
  evening,

  /// Light surfaces with Increase Contrast.
  daylightHighContrast,

  /// Dark surfaces with Increase Contrast.
  eveningHighContrast;

  /// Whether the device asks for dark surfaces.
  bool get isDark => this == evening || this == eveningHighContrast;

  /// Whether the device asks for more contrast.
  bool get highContrast =>
      this == daylightHighContrast || this == eveningHighContrast;

  /// The colors.
  ChairsidePalette get palette =>
      ChairsidePalette.of(dark: isDark, highContrast: highContrast);
}

/// A device that writes down what the app asks of it.
final class RecordingDevice implements ReaderDevice {
  /// The texts that were shared.
  final shared = <String>[];

  /// The pages that were printed.
  final printed = <String>[];

  /// The links that were opened.
  final opened = <String>[];

  /// What is read aloud now, or null when it is quiet.
  List<String>? speaking;

  /// Whether reading aloud is currently paused.
  var isPaused = false;

  /// How many times reading was paused.
  var pauses = 0;

  /// How many times reading was resumed.
  var resumes = 0;

  @override
  void share(String text) => shared.add(text);

  @override
  void printPage(String html) => printed.add(html);

  @override
  void openLink(String url) => opened.add(url);

  @override
  void speak(List<String> lines, {required void Function() whenDone}) {
    speaking = lines;
    isPaused = false;
    _whenDone = whenDone;
  }

  @override
  void pauseSpeaking() {
    pauses++;
    isPaused = true;
  }

  @override
  void resumeSpeaking() {
    resumes++;
    isPaused = false;
  }

  @override
  void stopSpeaking() {
    speaking = null;
    isPaused = false;
  }

  void Function()? _whenDone;

  /// Reads the last word.
  void finishSpeaking() {
    speaking = null;
    isPaused = false;
    _whenDone?.call();
  }
}

/// Somebody who opens the app on a device and uses it.
final class Reader {
  Reader._(this.tester, this.controller, this.device);

  /// Opens the app with the sample edition.
  static Future<Reader> open(
    WidgetTester tester, {
    Screen screen = Screen.phone,
    Look look = Look.daylight,
    double textScale = 1,
    bool reduceMotion = true,
    bool reduceTransparency = false,
    bool boldText = false,
    bool accessibleNavigation = false,
    ReaderState state = const ReaderState(),
    FetchEdition? fetch,
    DateTime? now,
  }) async {
    final view = tester.view
      ..devicePixelRatio = 1
      ..physicalSize = screen.size
      ..padding = FakeViewPadding(top: screen.top, bottom: screen.bottom)
      ..viewPadding = FakeViewPadding(top: screen.top, bottom: screen.bottom);
    final platform = tester.platformDispatcher
      ..textScaleFactorTestValue = textScale
      ..platformBrightnessTestValue = look.isDark
          ? Brightness.dark
          : Brightness.light
      ..accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
        highContrast: look.highContrast,
        reduceMotion: reduceMotion,
        boldText: boldText,
        accessibleNavigation: accessibleNavigation,
      );
    addTearDown(view.reset);
    addTearDown(platform.clearAllTestValues);
    final device = RecordingDevice();
    final controller = ReaderController(
      trustedKeys: {
        for (final MapEntry(:key, :value)
            in (await sampleTrustedKeys()).entries)
          key: decodeStrictBase64(value)!,
      },
      state: state,
      fetch: fetch ?? () => signed(sampleEdition),
      device: device,
      now: () => now ?? sampleNow,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ChairsideTwin(
        controller: controller,
        reduceTransparency: reduceTransparency,
      ),
    );
    // Real cryptography does not run on the test's own clock.
    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();
    return Reader._(tester, controller, device);
  }

  /// The test.
  final WidgetTester tester;

  /// What the app knows.
  final ReaderController controller;

  /// What the app asked of the device.
  final RecordingDevice device;

  /// Finds what is called [label] by its words.
  Finder button(String label) => find.byWidgetPredicate(
    (widget) => widget is Pressable && widget.label == label,
    description: 'a control named "$label"',
  );

  /// The decoration of the first [DecoratedBox] inside the control named
  /// [label], or null if it has none.
  BoxDecoration? buttonDecoration(String label) {
    final boxes = find.descendant(
      of: button(label),
      matching: find.byType(DecoratedBox),
    );
    if (boxes.evaluate().isEmpty) return null;
    return tester.widget<DecoratedBox>(boxes.first).decoration
        as BoxDecoration?;
  }

  /// Scrolls to a control and presses it.
  Future<void> press(String label) async {
    final control = button(label).last;
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  /// Goes on [times] pages.
  Future<void> turn([int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await press(AppCopy.dockNext);
    }
  }

  /// Scrolls the open page by [distance] points.
  Future<void> scroll(double distance) async {
    await tester.drag(
      find.byType(CustomScrollView).last,
      Offset(0, -distance),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
  }

  /// What a screen reader says from the top of the page to its end, one line
  /// for each stop.
  ///
  /// The test has to turn semantics on first.
  List<String> get heard => [
    for (final node in tester.semantics.simulatedAccessibilityTraversal())
      _spoken(node.getSemanticsData()),
  ];

  static String _spoken(SemanticsData node) {
    final flags = node.flagsCollection;
    final kind = switch (flags) {
      _ when flags.isTextField => 'field',
      _ when flags.isLink => 'link',
      _ when flags.isHeader => 'heading ${node.headingLevel}',
      _ when flags.isExpanded != Tristate.none =>
        flags.isExpanded == Tristate.isTrue ? 'open button' : 'folded button',
      _ when flags.isInMutuallyExclusiveGroup =>
        flags.isChecked == CheckedState.isTrue ? 'chosen' : 'choice',
      _ when flags.isToggled != Tristate.none =>
        flags.isToggled == Tristate.isTrue ? 'on' : 'off',
      _ when flags.isButton => 'button',
      _ when flags.isLiveRegion => 'news',
      _ => 'text',
    };
    final hint = node.hint.isEmpty ? '' : ' (${node.hint})';
    return '$kind: ${node.label}$hint';
  }

  /// Where the control named [label] is on the screen.
  Rect place(String label) => tester.getRect(button(label).last);
}

/// The signed file of [edition].
Future<Uint8List> signed(Edition edition) async =>
    utf8.encode(jsonEncode(await signedSample(edition.toJson())));
