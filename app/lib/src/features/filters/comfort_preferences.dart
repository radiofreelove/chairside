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

  @override
  bool operator ==(Object other) =>
      other is ComfortPreferences &&
      other.paperMode == paperMode &&
      other.textScale == textScale &&
      other.thumbAlignment == thumbAlignment &&
      other.cancerTag == cancerTag;

  @override
  int get hashCode =>
      Object.hash(paperMode, textScale, thumbAlignment, cancerTag);
}

class ComfortPreferencesNotifier extends StateNotifier<ComfortPreferences> {
  ComfortPreferencesNotifier([ComfortPreferences? initial])
      : super(initial ?? const ComfortPreferences()) {
    if (initial == null) {
      restore();
    }
  }

  static const String storageKey = 'chairside_comfort_preferences_v1';

  int _mutationGeneration = 0;

  /// Pre-warms saved comfort preferences before `runApp` so Warm Paper readers
  /// never experience a Warm Dark cold-start flash.
  static Future<ComfortPreferences> loadInitial({
    SharedPreferences? prefs,
  }) async {
    try {
      final store = prefs ?? await SharedPreferences.getInstance();
      final decoded = await _readAndMigrate(store);
      return decoded ?? const ComfortPreferences();
    } catch (_) {
      return const ComfortPreferences();
    }
  }

  static Future<ComfortPreferences?> _readAndMigrate(
    SharedPreferences prefs,
  ) async {
    final raw = prefs.getString(storageKey);
    if (raw == null) return null;

    final parsedJson = ComfortPreferences.tryParseJson(raw);
    if (parsedJson != null) {
      return parsedJson;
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
      try {
        await prefs.setString(storageKey, jsonEncode(migrated.toJson()));
      } catch (_) {
        // Persistence is best-effort.
      }
      return migrated;
    }
    return null;
  }

  Future<void> restore() async {
    try {
      await _restoreInner();
    } catch (_) {
      // Storage is unavailable in some test and preview environments.
      // The in-memory defaults stay in effect.
    }
  }

  Future<void> _restoreInner() async {
    final startGeneration = _mutationGeneration;
    final prefs = await SharedPreferences.getInstance();
    final restored = await _readAndMigrate(prefs);
    if (restored == null || !mounted || _mutationGeneration != startGeneration) {
      return;
    }
    state = restored;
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
    _mutationGeneration++;
    state = state.copyWith(paperMode: value);
    _persist();
  }

  void setTextScale(double value) {
    _mutationGeneration++;
    state = state.copyWith(
      textScale: ComfortPreferences.normalizeTextScale(value),
    );
    _persist();
  }

  void setThumbAlignment(ThumbAlignment value) {
    _mutationGeneration++;
    state = state.copyWith(thumbAlignment: value);
    _persist();
  }

  void setCancerTag(String value) {
    _mutationGeneration++;
    state = state.copyWith(
      cancerTag: ComfortPreferences.normalizeCancerTag(value),
    );
    _persist();
  }
}

final comfortPreferencesProvider =
    StateNotifierProvider<ComfortPreferencesNotifier, ComfortPreferences>(
        (ref) => ComfortPreferencesNotifier());
