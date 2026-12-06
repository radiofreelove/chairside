import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import 'story.dart';

/// Source of the daily edition.
abstract class FeedRepository {
  Future<EditionPayload> loadEdition();
}

/// Offline repository backed by the bundled sample edition asset.
class MockFeedRepository implements FeedRepository {
  const MockFeedRepository();

  @override
  Future<EditionPayload> loadEdition() async {
    final raw =
        await rootBundle.loadString('assets/mock/sample_edition.json');
    return EditionPayload.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}

/// REST repository with a SharedPreferences offline cache.
///
/// It reads published stories from the Supabase REST endpoint and caches
/// the last good edition. On any network failure it returns the cache,
/// and when no cache exists it returns the bundled mock edition.
class CachedRestFeedRepository implements FeedRepository {
  CachedRestFeedRepository({http.Client? client}) : _client = client;

  final http.Client? _client;
  static const String _cacheKey = 'chairside_cached_edition_v1';

  @override
  Future<EditionPayload> loadEdition() async {
    try {
      final client = _client ?? http.Client();
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/stories'
        '?select=*&status=eq.published&order=published_at.desc'
        '&limit=${AppConfig.sessionCap}',
      );
      final response = await client.get(uri, headers: <String, String>{
        'apikey': AppConfig.supabaseAnonKey,
        'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
      });
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        final payload = EditionPayload.fromJson(<String, dynamic>{
          'edition_date': '',
          'stories': list,
        });
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cacheKey, jsonEncode(payload.toJson()));
        return payload;
      }
      throw StateError('Unexpected status ${response.statusCode}');
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null) {
        return EditionPayload.fromJson(
            jsonDecode(cached) as Map<String, dynamic>);
      }
      return const MockFeedRepository().loadEdition();
    }
  }
}

/// Chooses the repository for the current build configuration.
FeedRepository defaultFeedRepository() {
  if (AppConfig.hasBackend) return CachedRestFeedRepository();
  return const MockFeedRepository();
}
