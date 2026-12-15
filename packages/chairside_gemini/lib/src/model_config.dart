import 'dart:convert';
import 'dart:io';

import 'money.dart';
import 'pricing.dart';
import 'spend_guard.dart';

/// The contents of `config/gemini_models.json`: which model does which job,
/// what each costs, and the monthly limits.
final class GeminiModelConfig {
  GeminiModelConfig({
    required Map<String, String> roles,
    required this.pricing,
    required this.guard,
  }) : roles = Map.unmodifiable(roles);

  factory GeminiModelConfig.fromJson(Map<String, Object?> json) {
    final rawRoles = json['roles'];
    if (rawRoles is! Map<String, Object?> || rawRoles.isEmpty) {
      throw const FormatException('roles must be a non-empty object');
    }
    final roles = <String, String>{};
    for (final MapEntry(:key, :value) in rawRoles.entries) {
      if (value is! String || value.isEmpty) {
        throw FormatException('roles.$key must be a model ID');
      }
      roles[key] = value;
    }
    final limits = json['limits'];
    if (limits is! Map<String, Object?>) {
      throw const FormatException('limits must be an object');
    }
    return GeminiModelConfig(
      roles: roles,
      pricing: PriceTable.fromJson(json),
      guard: SpendGuard(
        pauseScheduledAtMicros: _dollars(limits, 'pause_scheduled_usd'),
        stopAllAtMicros: _dollars(limits, 'stop_all_usd'),
        monthlyCapMicros: _dollars(limits, 'google_project_cap_usd'),
      ),
    );
  }

  /// Reads and parses a config file.
  static GeminiModelConfig load(String path) {
    final file = File(path);
    if (!file.existsSync()) {
      throw FileSystemException('Config file not found', path);
    }
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Config must be a JSON object');
    }
    return GeminiModelConfig.fromJson(decoded);
  }

  /// Job name to model ID, for example `triage` to `gemini-flash-lite-latest`.
  final Map<String, String> roles;

  final PriceTable pricing;

  final SpendGuard guard;

  /// The model for [role], or a [StateError] if the role is not configured.
  String modelFor(String role) {
    final model = roles[role];
    if (model == null) {
      throw StateError('No model configured for role "$role"');
    }
    return model;
  }

  static int _dollars(Map<String, Object?> limits, String key) {
    final value = limits[key];
    if (value is! num) {
      throw FormatException('limits.$key must be a number');
    }
    return dollarsToMicros(value);
  }
}
