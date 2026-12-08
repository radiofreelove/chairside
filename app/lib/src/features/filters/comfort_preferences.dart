import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Handedness for the bottom thumb bar.
enum ThumbAlignment { left, right }

/// Persisted comfort preferences.
@immutable
class ComfortPreferences {
  const ComfortPreferences({
    this.paperMode = false,
    this.textScale = 1.0,
    this.thumbAlignment = ThumbAlignment.right,
    this.cancerTag = allCancerAdvancesTag,
  });

  final bool paperMode;

  /// One of 1.0, 1.2, or 1.4.
  final double textScale;
  final ThumbAlignment thumbAlignment;
  final String cancerTag;

  static const String allCancerAdvancesTag = 'All Cancer Advances';
  static const String savedFilterTag = 'Saved';
  static const List<double> allowedTextScales = <double>[1.0, 1.2, 1.4];

  /// All 13 database `cancer_tag` enum options matching Segment 1 schema.
  static const List<String> diagnosisTags = <String>[
    'Breast',
    'Lung',
    'Colorectal & GI',
    'Blood & Marrow',
    'Prostate',
    'Gynecologic',
    'Melanoma',
    'Kidney & Bladder',
    'Brain & CNS',
    'Head & Neck',
    'Sarcoma',
    'Other & Multi-Cancer',
    'Supportive Care',
  ];

  static const List<String> cancerTags = <String>[
    allCancerAdvancesTag,
    ...diagnosisTags,
  ];

  static const Map<String, String> _legacyTagAliases = <String, String>{
    'GI': 'Colorectal & GI',
    'Blood': 'Blood & Marrow',
  };

  static String normalizeCancerTag(String? rawTag) {
    if (rawTag == null) return allCancerAdvancesTag;
    final trimmed = rawTag.trim();
    final mapped = _legacyTagAliases[trimmed] ?? trimmed;
    if (mapped == allCancerAdvancesTag ||
        mapped == savedFilterTag ||
        diagnosisTags.contains(mapped)) {
      return mapped;
    }
    return allCancerAdvancesTag;
  }

  static double normalizeTextScale(Object? raw) {
    final parsed = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (parsed == null) return 1.0;
    for (final allowed in allowedTextScales) {
      if ((parsed - allowed).abs() < 0.001) return allowed;
    }
    return 1.0;
  }

  factory ComfortPreferences.fromJson(Map<String, dynamic> json) {
    final paperMode = json['paperMode'];
    final hand = json['thumbAlignment'];
    final tag = json['cancerTag'];
    return ComfortPreferences(
      paperMode: paperMode is bool ? paperMode : false,
      textScale: normalizeTextScale(json['textScale']),
      thumbAlignment:
          hand == 'left' ? ThumbAlignment.left : ThumbAlignment.right,
      cancerTag: normalizeCancerTag(tag is String ? tag : null),
    );
  }

  static ComfortPreferences? tryParseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return ComfortPreferences.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'paperMode': paperMode,
        'textScale': textScale,
        'thumbAlignment':
            thumbAlignment == ThumbAlignment.left ? 'left' : 'right',
        'cancerTag': cancerTag,
      };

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
    if (initial == null) {
      restore();
    }
  }

  static const String storageKey = 'chairside_comfort_preferences_v1';

  Future<void> restore() async {
    try {
      await _restoreInner();
    } catch (_) {
      // Storage is unavailable in some test and preview environments.
      // The in-memory defaults stay in effect.
    }
  }

  Future<void> _restoreInner() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || !mounted) return;

    final parsedJson = ComfortPreferences.tryParseJson(raw);
    if (parsedJson != null) {
      state = parsedJson;
      return;
    }

    // Best-effort migration from legacy pipe-delimited string format.
    final parts = raw.split('|');
    if (parts.length == 4) {
      final migrated = ComfortPreferences(
        paperMode: parts[0] == 'paper',
        textScale: ComfortPreferences.normalizeTextScale(parts[1]),
        thumbAlignment:
            parts[2] == 'left' ? ThumbAlignment.left : ThumbAlignment.right,
        cancerTag: ComfortPreferences.normalizeCancerTag(parts[3]),
      );
      state = migrated;
      await _persistInner();
    }
  }

  Future<void> _persist() async {
    try {
      await _persistInner();
    } catch (_) {
      // See restore. Preferences still apply for this session.
    }
  }

  Future<void> _persistInner() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode(state.toJson()));
  }

  void setPaperMode(bool value) {
    state = state.copyWith(paperMode: value);
    _persist();
  }

  void setTextScale(double value) {
    state = state.copyWith(
      textScale: ComfortPreferences.normalizeTextScale(value),
    );
    _persist();
  }

  void setThumbAlignment(ThumbAlignment value) {
    state = state.copyWith(thumbAlignment: value);
    _persist();
  }

  void setCancerTag(String value) {
    state = state.copyWith(
      cancerTag: ComfortPreferences.normalizeCancerTag(value),
    );
    _persist();
  }
}

final comfortPreferencesProvider =
    StateNotifierProvider<ComfortPreferencesNotifier, ComfortPreferences>(
        (ref) => ComfortPreferencesNotifier());
