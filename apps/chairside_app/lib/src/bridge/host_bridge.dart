import 'package:flutter/services.dart';

/// Platform bridge isolating the frozen iOS `AppDelegate.swift` method channel.
abstract interface class HostBridge {
  /// Returns backup-excluded local `caches` and `support` directories.
  Future<Map<String, String>> storagePaths();

  /// Plays a SHA-256-verified `.m4a` audio file at [path].
  Future<bool> audioPlay({required String path, required String title});

  /// Pauses active audio playback.
  Future<void> audioPause();

  /// Stops active audio playback.
  Future<void> audioStop();

  /// Speaks [text] using offline `AVSpeechSynthesizer` when VoiceOver is off.
  Future<bool> ttsSpeak(String text);

  /// Pauses offline device read-aloud.
  Future<void> ttsPause();

  /// Stops offline device read-aloud.
  Future<void> ttsStop();

  /// Starts a CoreHaptics breath curve when hardware supports haptics.
  Future<bool> hapticStart({required int intensityMilli});

  /// Stops active CoreHaptics playback.
  Future<void> hapticStop();

  /// Opens the native iOS share sheet for [text].
  Future<void> share(String text);

  /// Opens native iOS AirPrint for formatted Visit Prep HTML.
  Future<void> printHtml(String html);
}

/// Production iOS bridge bound to `com.readchairside.app/host`.
final class MethodChannelHostBridge implements HostBridge {
  /// Creates a bridge using the canonical channel name.
  const MethodChannelHostBridge();

  static const MethodChannel _channel = MethodChannel(
    'com.readchairside.app/host',
  );

  @override
  Future<Map<String, String>> storagePaths() async {
    final res = await _channel.invokeMapMethod<String, String>('storagePaths');
    return res ?? const {};
  }

  @override
  Future<bool> audioPlay({required String path, required String title}) async {
    return (await _channel.invokeMethod<bool>('audioPlay', {
          'path': path,
          'title': title,
        })) ??
        false;
  }

  @override
  Future<void> audioPause() => _channel.invokeMethod<void>('audioPause');

  @override
  Future<void> audioStop() => _channel.invokeMethod<void>('audioStop');

  @override
  Future<bool> ttsSpeak(String text) async {
    return (await _channel.invokeMethod<bool>('ttsSpeak', {'text': text})) ??
        false;
  }

  @override
  Future<void> ttsPause() => _channel.invokeMethod<void>('ttsPause');

  @override
  Future<void> ttsStop() => _channel.invokeMethod<void>('ttsStop');

  @override
  Future<bool> hapticStart({required int intensityMilli}) async {
    return (await _channel.invokeMethod<bool>('hapticStart', {
          'intensityMilli': intensityMilli,
        })) ??
        false;
  }

  @override
  Future<void> hapticStop() => _channel.invokeMethod<void>('hapticStop');

  @override
  Future<void> share(String text) =>
      _channel.invokeMethod<void>('share', {'text': text});

  @override
  Future<void> printHtml(String html) =>
      _channel.invokeMethod<void>('printHtml', {'html': html});
}

/// Deterministic in-memory bridge used by Linux widget and accessibility tests.
final class FakeHostBridge implements HostBridge {
  /// Recorded share sheet payloads.
  final List<String> sharedTexts = [];

  /// Recorded audio play titles.
  final List<String> playedTitles = [];

  /// Recorded print jobs.
  final List<String> printedHtml = [];

  /// Recorded TTS utterances.
  final List<String> spokenTexts = [];

  /// Whether CoreHaptics is simulated as active.
  bool hapticActive = false;

  @override
  Future<Map<String, String>> storagePaths() async => const {
    'caches': '/tmp/chairside-caches',
    'support': '/tmp/chairside-support',
  };

  @override
  Future<bool> audioPlay({required String path, required String title}) async {
    playedTitles.add(title);
    return true;
  }

  @override
  Future<void> audioPause() async {}

  @override
  Future<void> audioStop() async {}

  @override
  Future<bool> ttsSpeak(String text) async {
    spokenTexts.add(text);
    return true;
  }

  @override
  Future<void> ttsPause() async {}

  @override
  Future<void> ttsStop() async {}

  @override
  Future<bool> hapticStart({required int intensityMilli}) async {
    hapticActive = true;
    return true;
  }

  @override
  Future<void> hapticStop() async {
    hapticActive = false;
  }

  @override
  Future<void> share(String text) async {
    sharedTexts.add(text);
  }

  @override
  Future<void> printHtml(String html) async {
    printedHtml.add(html);
  }
}
