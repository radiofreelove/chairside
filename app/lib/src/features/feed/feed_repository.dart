import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import 'story.dart';

/// Thrown when live stories cannot be fetched and no valid offline cache exists.
class FeedUnavailableException implements Exception {
  const FeedUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Source of the published Chairside edition.
abstract class FeedRepository {
  Future<EditionPayload> loadEdition();
}

/// Offline repository backed by the bundled sample edition asset.
///
/// Used strictly in non-release builds when backend env vars are not set.
class MockFeedRepository implements FeedRepository {
  const MockFeedRepository();

  @override
  Future<EditionPayload> loadEdition() async {
    final raw =
        await rootBundle.loadString('assets/mock/sample_edition.json');
    return EditionPayload.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}

/// Privacy-safe REST repository with a SharedPreferences offline cache.
///
/// Fetches all published stories via a single unparameterized GET request so
/// diagnosis tags never appear in network requests or server logs.
class CachedRestFeedRepository implements FeedRepository {
  CachedRestFeedRepository({
    this.client,
    String? baseUrl,
    String? anonKey,
    this.timeout = AppConfig.httpTimeout,
    this.isReleaseMode = kReleaseMode,
  })  : _baseUrl = AppConfig.normalizeBaseUrl(baseUrl ?? AppConfig.supabaseUrl),
        _anonKey = (anonKey ?? AppConfig.supabaseAnonKey).trim() {
    if (_baseUrl.isEmpty || _anonKey.isEmpty) {
      throw StateError(
        'SUPABASE_URL and SUPABASE_ANON_KEY must be configured.',
      );
    }
  }

  final http.Client? client;
  final String _baseUrl;
  final String _anonKey;
  final Duration timeout;
  final bool isReleaseMode;

  static const String cacheKey = 'chairside_cached_edition_v1';

  /// Builds the single unparameterized GET endpoint. Never appends `cancer_tag`.
  Uri buildFeedUri() {
    return Uri.parse(
      '$_baseUrl/rest/v1/stories'
      '?select=*&status=eq.published&retraction_status=eq.clear'
      '&order=published_at.desc&limit=${AppConfig.feedFetchLimit}',
    );
  }

  @override
  Future<EditionPayload> loadEdition() async {
    final ownsClient = client == null;
    final activeClient = client ?? http.Client();
    try {
      final uri = buildFeedUri();
      final response = await activeClient.get(
        uri,
        headers: <String, String>{
          'apikey': _anonKey,
          'Authorization': 'Bearer $_anonKey',
        },
      ).timeout(timeout);

      if (response.statusCode != 200) {
        throw StateError('Unexpected status ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List<dynamic>) {
        throw const FormatException('Expected JSON array of stories');
      }

      final payload = EditionPayload.fromJson(<String, dynamic>{
        'edition_date': '',
        'stories': decoded,
      });

      await _saveCache(payload);
      return payload;
    } catch (_) {
      final cached = await _loadValidCache();
      if (cached != null) {
        return cached;
      }
      throw const FeedUnavailableException(
        'Unable to load the latest edition right now. Check your connection and try again.',
      );
    } finally {
      if (ownsClient) {
        activeClient.close();
      }
    }
  }

  Future<void> _saveCache(EditionPayload payload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cacheKey, jsonEncode(payload.toJson()));
    } catch (_) {
      // Cache persistence is best-effort and never blocks a fresh network load.
    }
  }

  Future<EditionPayload?> _loadValidCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(cacheKey);
      if (cached == null || cached.trim().isEmpty) return null;
      try {
        final decoded = jsonDecode(cached);
        if (decoded is! Map<String, dynamic>) {
          await prefs.remove(cacheKey);
          return null;
        }
        return EditionPayload.fromJson(decoded, fromCache: true);
      } catch (_) {
        await prefs.remove(cacheKey);
        return null;
      }
    } catch (_) {
      return null;
    }
  }
}

/// Chooses the repository for the current build configuration.
///
/// Fails fast in release builds if Supabase credentials are missing instead of
/// silently shipping bundled mock sample stories.
FeedRepository defaultFeedRepository({
  bool isReleaseMode = kReleaseMode,
  String? supabaseUrl,
  String? supabaseAnonKey,
  http.Client? client,
}) {
  final url = AppConfig.normalizeBaseUrl(supabaseUrl ?? AppConfig.supabaseUrl);
  final key = (supabaseAnonKey ?? AppConfig.supabaseAnonKey).trim();
  if (url.isNotEmpty && key.isNotEmpty) {
    return CachedRestFeedRepository(
      client: client,
      baseUrl: url,
      anonKey: key,
      isReleaseMode: isReleaseMode,
    );
  }
  if (isReleaseMode) {
    throw StateError(
      'Missing SUPABASE_URL or SUPABASE_ANON_KEY in release build.',
    );
  }
  return const MockFeedRepository();
}
