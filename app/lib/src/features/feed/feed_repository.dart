import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import 'edition_cache_store.dart';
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

/// Privacy-safe REST repository with a file-backed offline edition cache.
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
    EditionCacheStore? cacheStore,
    DateTime Function()? clock,
  })  : _baseUrl = AppConfig.normalizeBaseUrl(baseUrl ?? AppConfig.supabaseUrl),
        _anonKey = (anonKey ?? AppConfig.supabaseAnonKey).trim(),
        _cacheStore = cacheStore ?? createDefaultEditionCacheStore(),
        _clock = clock ?? DateTime.now {
    if (_baseUrl.isEmpty || _anonKey.isEmpty) {
      throw StateError(
        'HTTPS SUPABASE_URL and SUPABASE_ANON_KEY must be configured.',
      );
    }
  }

  final http.Client? client;
  final String _baseUrl;
  final String _anonKey;
  final Duration timeout;
  final bool isReleaseMode;
  final EditionCacheStore _cacheStore;
  final DateTime Function() _clock;

  /// Legacy SharedPreferences key purged automatically when reading/saving
  /// the file-backed cache.
  static const String cacheKey = 'chairside_cached_edition_v1';

  static Future<void> clearDefaultCache() => clearDefaultEditionCacheStore();

  /// Builds the single unparameterized GET endpoint against `published_stories`.
  /// Never appends `cancer_tag` or user state.
  Uri buildFeedUri() {
    return Uri.parse(
      '$_baseUrl/rest/v1/published_stories'
      '?order=edition_date.desc,published_at.desc'
      '&limit=${AppConfig.feedFetchLimit}',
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

      final nowUtc = _clock().toUtc();
      final parsed = EditionPayload.fromJson(
        <String, dynamic>{
          'edition_date': '',
          'stories': decoded,
        },
        cachedAt: nowUtc,
      );
      final inferredDate = parsed.stories
          .map((s) => s.editionDate?.trim() ?? '')
          .firstWhere((d) => d.isNotEmpty, orElse: () => '');
      final payload = inferredDate.isNotEmpty
          ? parsed.copyWith(editionDate: inferredDate)
          : parsed;

      if (payload.stories.isEmpty) {
        // Never overwrite a valid non-empty local cache if the server returns [].
        final cached = await _loadValidCache();
        if (cached != null) {
          return cached;
        }
        return payload;
      }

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
      await _cacheStore.write(jsonEncode(payload.toJson()));
    } catch (_) {
      // Cache persistence is best-effort and never blocks a fresh network load.
    }
    await _purgeLegacyPrefsCache();
  }

  Future<void> _purgeLegacyPrefsCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(cacheKey)) {
        await prefs.remove(cacheKey);
      }
    } catch (_) {
      // SharedPreferences may be unavailable in restricted test/preview contexts.
    }
  }

  Future<EditionPayload?> _loadValidCache() async {
    try {
      final rawFile = await _cacheStore.read();
      if (rawFile != null && rawFile.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(rawFile);
          if (decoded is! Map<String, dynamic>) {
            await _cacheStore.delete();
          } else {
            final payload = EditionPayload.fromJson(decoded, fromCache: true);
            if (payload.stories.isNotEmpty) {
              await _purgeLegacyPrefsCache();
              return payload;
            }
            await _cacheStore.delete();
          }
        } catch (_) {
          await _cacheStore.delete();
        }
      }
    } catch (_) {
      // Fall through to legacy SharedPreferences cleanup/migration.
    }

    // One-time clean removal of oversized legacy SharedPreferences key so
    // NSUserDefaults / SharedPreferences never fsyncs ~855 KB on user taps.
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(cacheKey);
      if (legacy != null) {
        await prefs.remove(cacheKey);
        if (legacy.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(legacy);
            if (decoded is Map<String, dynamic>) {
              var payload = EditionPayload.fromJson(decoded, fromCache: true);
              if (payload.stories.isNotEmpty) {
                if (payload.cachedAt == null) {
                  payload = payload.copyWith(cachedAt: _clock().toUtc());
                }
                try {
                  await _cacheStore.write(jsonEncode(payload.toJson()));
                } catch (_) {
                  // Best-effort migration write.
                }
                return payload;
              }
            }
          } catch (_) {
            // Corrupt legacy entry has already been deleted from SharedPreferences.
          }
        }
      }
    } catch (_) {
      // Ignore if SharedPreferences is unavailable.
    }
    return null;
  }
}

/// Chooses the repository for the current build configuration.
///
/// Fails fast in release builds if HTTPS Supabase credentials are missing instead
/// of silently shipping bundled mock sample stories.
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
      'Missing valid HTTPS SUPABASE_URL or SUPABASE_ANON_KEY in release build.',
    );
  }
  return const MockFeedRepository();
}
