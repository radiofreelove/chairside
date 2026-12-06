import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Handedness for the bottom thumb bar.
enum ThumbAlignment { left, right }

/// Persisted comfort preferences.
class ComfortPreferences {
  const ComfortPreferences({
    this.paperMode = false,
    this.textScale = 1.0,
    this.thumbAlignment = ThumbAlignment.right,
    this.cancerTag = 'All Cancer Advances',
  });

  final bool paperMode;

  /// One of 1.0, 1.2, or 1.4.
  final double textScale;
  final ThumbAlignment thumbAlignment;
  final String cancerTag;

  static const List<String> cancerTags = <String>[
    'All Cancer Advances',
    'Breast',
    'Lung',
    'GI',
    'Blood',
    'Prostate',
    'Gynecologic',
    'Melanoma',
    'Supportive Care',
  ];

  ComfortPreferences copyWith({
    bool? paperMode,
    double? textScale,
    ThumbAlignment? thumbAlignment,
    String? cancerTag,
  }) {
    return ComfortPreferences(
      paperMode: paperMode ?? this.paperMode,
      textScale: textScale ?? this.textScale,
      thumbAlignment: thumbAlignment ?? this.thumbAlignment,
      cancerTag: cancerTag ?? this.cancerTag,
    );
  }
}

class ComfortPreferencesNotifier extends StateNotifier<ComfortPreferences> {
  ComfortPreferencesNotifier([ComfortPreferences? initial])
      : super(initial ?? const ComfortPreferences()) {
    if (initial == null) _restore();
  }

  static const String _key = 'chairside_comfort_preferences_v1';

  Future<void> _restore() async {
    try {
      await _restoreInner();
    } catch (_) {
      // Storage is unavailable in some test and preview environments.
      // The in-memory defaults stay in effect.
    }
  }

  Future<void> _restoreInner() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || !mounted) return;
    final parts = raw.split('|');
    if (parts.length != 4) return;
    state = ComfortPreferences(
      paperMode: parts[0] == 'paper',
      textScale: double.tryParse(parts[1]) ?? 1.0,
      thumbAlignment:
          parts[2] == 'left' ? ThumbAlignment.left : ThumbAlignment.right,
      cancerTag: parts[3],
    );
  }

  Future<void> _persist() async {
    try {
      await _persistInner();
    } catch (_) {
      // See _restore. Preferences still apply for this session.
    }
  }

  Future<void> _persistInner() async {
    final prefs = await SharedPreferences.getInstance();
    final mode = state.paperMode ? 'paper' : 'dark';
    final hand = state.thumbAlignment == ThumbAlignment.left ? 'left' : 'right';
    await prefs.setString(
        _key, '$mode|${state.textScale}|$hand|${state.cancerTag}');
  }

  void setPaperMode(bool value) {
    state = state.copyWith(paperMode: value);
    _persist();
  }

  void setTextScale(double value) {
    state = state.copyWith(textScale: value);
    _persist();
  }

  void setThumbAlignment(ThumbAlignment value) {
    state = state.copyWith(thumbAlignment: value);
    _persist();
  }

  void setCancerTag(String value) {
    state = state.copyWith(cancerTag: value);
    _persist();
  }
}

final comfortPreferencesProvider =
    StateNotifierProvider<ComfortPreferencesNotifier, ComfortPreferences>(
        (ref) => ComfortPreferencesNotifier());
