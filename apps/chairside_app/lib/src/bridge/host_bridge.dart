import 'package:chairside_core/chairside_core.dart';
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

  /// Starts a multi-cycle CoreHaptics breath curve when hardware supports haptics.
  Future<bool> hapticStart({required HapticPattern pattern});

  /// Stops active CoreHaptics playback.
  Future<void> hapticStop();

  /// Opens strictly an allowlisted `tel:`, `sms:`, or `https://` URL.
  Future<bool> openUrl(String url);

  /// Opens the native iOS share sheet for [text].
  Future<void> share(String text);

  /// Opens the native iOS share/print sheet for a generated PDF document.
  Future<bool> sharePdf({required Uint8List bytes, required String filename});

  /// Opens native iOS AirPrint for formatted Visit Prep HTML.
  Future<void> printHtml(String html);

  /// Registers a callback invoked when `.m4a` or `AVSpeechSynthesizer` playback finishes.
  void setOnAudioFinished(void Function()? callback);
}

/// Production iOS bridge bound to `com.readchairside.app/host`.
final class MethodChannelHostBridge implements HostBridge {
  /// Creates a bridge using the canonical channel name.
  const MethodChannelHostBridge();

  static const MethodChannel _channel = MethodChannel(
    'com.readchairside.app/host',
  );
  static void Function()? _onAudioFinished;
  static bool _handlerInstalled = false;

  @override
  void setOnAudioFinished(void Function()? callback) {
    _onAudioFinished = callback;
    if (!_handlerInstalled) {
      _handlerInstalled = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'audioFinished') {
          _onAudioFinished?.call();
        }
      });
    }
  }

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
  Future<bool> hapticStart({required HapticPattern pattern}) async {
    return (await _channel.invokeMethod<bool>('hapticStart', {
          'cycles': pattern.cycles,
          'inhaleMs': pattern.inhaleMs,
          'topUpInhaleMs': pattern.topUpInhaleMs,
          'holdMs': pattern.holdMs,
          'exhaleMs': pattern.exhaleMs,
          'pauseMs': pattern.pauseMs,
          'intensityMilli': pattern.intensityMilli,
        })) ??
        false;
  }

  @override
  Future<void> hapticStop() => _channel.invokeMethod<void>('hapticStop');

  @override
  Future<bool> openUrl(String url) async {
    return (await _channel.invokeMethod<bool>('openUrl', {'url': url})) ??
        false;
  }

  @override
  Future<void> share(String text) =>
      _channel.invokeMethod<void>('share', {'text': text});

  @override
  Future<bool> sharePdf({
    required Uint8List bytes,
    required String filename,
  }) async {
    return (await _channel.invokeMethod<bool>('sharePdf', {
          'bytes': bytes,
          'filename': filename,
        })) ??
        false;
  }

  @override
  Future<void> printHtml(String html) =>
      _channel.invokeMethod<void>('printHtml', {'html': html});
}

/// Deterministic in-memory bridge used by Linux widget and accessibility tests.
final class FakeHostBridge implements HostBridge {
  /// Creates a fake bridge with optional isolated cache/support directories.
  FakeHostBridge({
    this.cachesDir = '/tmp/chairside-caches',
    this.supportDir = '/tmp/chairside-support',
    this.voiceOverRunning = false,
    this.openUrlResult = true,
  });

  /// Simulated backup-excluded caches directory path.
  final String cachesDir;

  /// Simulated backup-excluded support directory path.
  final String supportDir;

  /// Simulated VoiceOver state (blocks audio/TTS playback when true).
  bool voiceOverRunning;

  /// Simulated return value for [openUrl] (set `false` to test Wi-Fi iPad fallback).
  bool openUrlResult;

  void Function()? _onAudioFinished;

  /// Recorded share sheet payloads.
  final List<String> sharedTexts = [];

  /// Recorded PDF share payloads (`filename`, raw bytes).
  final List<(String, Uint8List)> sharedPdfs = [];

  /// Recorded external URL requests.
  final List<String> openedUrls = [];

  /// Recorded audio play titles.
  final List<String> playedTitles = [];

  /// Recorded audio play file paths.
  final List<String> playedPaths = [];

  /// Recorded print jobs.
  final List<String> printedHtml = [];

  /// Recorded TTS utterances.
  final List<String> spokenTexts = [];

  /// Recorded haptic patterns started.
  final List<HapticPattern> startedHaptics = [];

  /// Whether CoreHaptics is simulated as active.
  bool hapticActive = false;

  @override
  void setOnAudioFinished(void Function()? callback) {
    _onAudioFinished = callback;
  }

  /// Simulates native audio or speech playback completing.
  void simulateAudioFinished() {
    _onAudioFinished?.call();
  }

  @override
  Future<Map<String, String>> storagePaths() async => {
    'caches': cachesDir,
    'support': supportDir,
  };

  @override
  Future<bool> audioPlay({required String path, required String title}) async {
    if (voiceOverRunning) return false;
    playedPaths.add(path);
    playedTitles.add(title);
    return true;
  }

  @override
  Future<void> audioPause() async {}

  @override
  Future<void> audioStop() async {}

  @override
  Future<bool> ttsSpeak(String text) async {
    if (voiceOverRunning) return false;
    spokenTexts.add(text);
    return true;
  }

  @override
  Future<void> ttsPause() async {}

  @override
  Future<void> ttsStop() async {}

  @override
  Future<bool> hapticStart({required HapticPattern pattern}) async {
    startedHaptics.add(pattern);
    hapticActive = true;
    return true;
  }

  @override
  Future<void> hapticStop() async {
    hapticActive = false;
  }

  @override
  Future<bool> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'tel' && scheme != 'sms' && scheme != 'https') {
      return false;
    }
    if (scheme == 'https' && uri.host.isEmpty) {
      return false;
    }
    if (!openUrlResult) {
      return false;
    }
    openedUrls.add(url);
    return true;
  }

  @override
  Future<void> share(String text) async {
    sharedTexts.add(text);
  }

  @override
  Future<bool> sharePdf({
    required Uint8List bytes,
    required String filename,
  }) async {
    if (bytes.isEmpty) return false;
    sharedPdfs.add((filename, bytes));
    return true;
  }

  @override
  Future<void> printHtml(String html) async {
    printedHtml.add(html);
  }
}
