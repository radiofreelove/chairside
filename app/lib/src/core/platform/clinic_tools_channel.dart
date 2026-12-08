import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/feed/story.dart';

/// Zero-dependency native bridge for Clinic Visit Prep sharing and calm
/// on-device text-to-speech read-aloud.
class ClinicToolsChannel {
  const ClinicToolsChannel._();

  static const MethodChannel channel =
      MethodChannel('com.readchairside.app/clinic_tools');

  static Future<bool> shareText({
    required String text,
    String subject = 'Chairside Clinic Visit Prep',
  }) async {
    try {
      final ok = await channel.invokeMethod<bool>(
        'shareText',
        <String, Object?>{
          'text': text,
          'subject': subject,
        },
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isTtsAvailable() async {
    try {
      final ok = await channel.invokeMethod<bool>('isTtsAvailable');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> speak(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    try {
      final ok = await channel.invokeMethod<bool>(
        'speak',
        <String, Object?>{'text': trimmed},
      );
      return ok ?? true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> stopSpeech() async {
    try {
      await channel.invokeMethod<bool>('stopSpeech');
    } on MissingPluginException {
      // Ignore on headless/test runners.
    } on PlatformException {
      // Ignore transient platform errors when stopping.
    }
  }

  /// Formats a calm spoken script from Layer 1 and optional Layer 2 study notes.
  static String buildSpeechText(
    Story story, {
    required bool includeStudyNotes,
  }) {
    final segments = <String>[
      _ensureSentenceEnd(story.headline),
      _ensureSentenceEnd(story.whyItMatters),
      if (includeStudyNotes) ...<String>[
        _ensureSentenceEnd(story.layerTwoBody),
        _ensureSentenceEnd(story.studyContext),
      ],
    ].where((s) => s.isNotEmpty).toList(growable: false);
    return segments.join(' ');
  }

  static String _ensureSentenceEnd(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.endsWith('.') || trimmed.endsWith('?')) {
      return trimmed;
    }
    return '$trimmed.';
  }
}

@immutable
class SpeechState {
  const SpeechState({
    this.speakingStoryId,
    this.available = false,
    this.unavailableStoryId,
  });

  final String? speakingStoryId;
  final bool available;
  final String? unavailableStoryId;

  bool isSpeaking(String storyId) => speakingStoryId == storyId;

  SpeechState copyWith({
    String? speakingStoryId,
    bool clearSpeaking = false,
    bool? available,
    String? unavailableStoryId,
    bool clearUnavailable = false,
  }) {
    return SpeechState(
      speakingStoryId:
          clearSpeaking ? null : (speakingStoryId ?? this.speakingStoryId),
      available: available ?? this.available,
      unavailableStoryId: clearUnavailable
          ? null
          : (unavailableStoryId ?? this.unavailableStoryId),
    );
  }
}

class SpeechNotifier extends StateNotifier<SpeechState> {
  SpeechNotifier({bool probeAvailability = true}) : super(const SpeechState()) {
    ClinicToolsChannel.channel.setMethodCallHandler(_handlePlatformCall);
    if (probeAvailability) {
      _probeAvailability();
    }
  }

  Future<void> _probeAvailability() async {
    final supported = await ClinicToolsChannel.isTtsAvailable();
    if (!mounted) return;
    if (supported != state.available) {
      state = state.copyWith(
        available: supported,
        clearSpeaking: !supported,
      );
    }
  }

  Future<Object?> _handlePlatformCall(MethodCall call) async {
    if (call.method == 'onSpeechFinished' || call.method == 'onSpeechCancelled') {
      if (mounted && state.speakingStoryId != null) {
        state = state.copyWith(clearSpeaking: true);
      }
    }
    return null;
  }

  Future<bool> toggleStory(
    Story story, {
    required bool includeStudyNotes,
  }) async {
    if (state.speakingStoryId == story.id) {
      await stop();
      return true;
    }

    final text = ClinicToolsChannel.buildSpeechText(
      story,
      includeStudyNotes: includeStudyNotes,
    );
    state = state.copyWith(
      speakingStoryId: story.id,
      clearUnavailable: true,
    );
    final started = await ClinicToolsChannel.speak(text);
    if (!mounted) return started;
    if (!started) {
      final stillAvailable = await ClinicToolsChannel.isTtsAvailable();
      if (!mounted) return false;
      state = state.copyWith(
        clearSpeaking: true,
        available: stillAvailable,
        unavailableStoryId: story.id,
      );
      return false;
    }
    return true;
  }

  Future<void> stop() async {
    final hadActive = state.speakingStoryId != null;
    if (hadActive) {
      state = state.copyWith(clearSpeaking: true);
    }
    await ClinicToolsChannel.stopSpeech();
  }

  @override
  void dispose() {
    if (state.speakingStoryId != null) {
      ClinicToolsChannel.stopSpeech();
    }
    super.dispose();
  }
}

final speechProvider = StateNotifierProvider<SpeechNotifier, SpeechState>(
  (ref) => SpeechNotifier(),
);
