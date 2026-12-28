import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';

/// Outcome of probing a single lifeline URL during the Monday grant watchdog sweep.
final class WatchdogProbeResult {
  /// Creates a probe result.
  const WatchdogProbeResult({
    required this.lifelineId,
    required this.status,
    required this.statusNote,
    required this.consecutiveFetchFailures,
    required this.shouldOpenBrokenIssue,
  });

  /// Lifeline program ID.
  final String lifelineId;

  /// Classified status after respecting bot-challenge safeguards.
  final LifelineLiveStatus status;

  /// Human-readable status note.
  final String statusNote;

  /// Updated failure count (`404`, `410`, or DNS errors only).
  final int consecutiveFetchFailures;

  /// Whether a `broken-lifeline` issue should be opened (strictly 2+ consecutive sweeps).
  final bool shouldOpenBrokenIssue;
}

/// Loads all 20 discovery sources and classifies live grant-watchdog probes.
final class SourceRegistry {
  /// Creates a source registry from parsed [sources].
  const SourceRegistry({required this.sources, required this.blockedHosts});

  /// Loads `config/sources.json` from disk.
  factory SourceRegistry.fromFile(String path) {
    final json =
        jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;
    final list = (json['sources']! as List<Object?>)
        .map((e) => SourceConfig.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final blocked = (json['blocked_commercial_wire_hosts']! as List<Object?>)
        .cast<String>()
        .toSet();
    return SourceRegistry(sources: list, blockedHosts: blocked);
  }

  /// All 20 configured primary oncology, caregiver, and watchdog sources.
  final List<SourceConfig> sources;

  /// Blocked commercial wire hosts.
  final Set<String> blockedHosts;

  static final RegExp _closedGrantRegex = RegExp(
    r'\b(?:fund(?:s|ing)?\s+(?:is|are)?\s*(?:currently\s+)?(?:closed|paused|exhausted|depleted)|not\s+accepting\s+(?:new\s+)?applications|applications?\s+(?:are|is)?\s*(?:currently\s+)?closed|waitlist\s+is\s+(?:closed|full)|check\s+back\s+(?:next\s+(?:month|year|quarter)|later)|temporarily\s+(?:suspended|unavailable|paused)|funding\s+capacity\s+reached)\b',
    caseSensitive: false,
  );

  /// Extracts candidate titles and URLs from an RSS or Atom XML feed safely.
  List<({String title, String url})> parseRssItems(
    String xml, {
    int limit = 20,
  }) {
    final items = <({String title, String url})>[];
    final itemMatches = RegExp(
      r'<(?:item|entry)\b[^>]*>([\s\S]*?)</(?:item|entry)>',
      caseSensitive: false,
    ).allMatches(xml);
    for (final m in itemMatches) {
      if (items.length >= limit) break;
      final block = m.group(1)!;
      final titleMatch = RegExp(
        r'<title[^>]*>([\s\S]*?)</title>',
        caseSensitive: false,
      ).firstMatch(block);
      final linkMatch = RegExp(
        r'<link[^>]*href="([^"]+)"[^>]*>|<link[^>]*>([\s\S]*?)</link>',
        caseSensitive: false,
      ).firstMatch(block);
      final title = _stripCdata(titleMatch?.group(1) ?? '').trim();
      final url = _stripCdata(linkMatch?.group(1) ?? linkMatch?.group(2) ?? '')
          .trim();
      if (title.isNotEmpty && url.startsWith('https://')) {
        items.add((title: title, url: url));
      }
    }
    return items;
  }

  static const Set<String> _umbrellaMultiFundHosts = {
    'healthwellfoundation.org',
    'totalassist.org',
  };

  /// Classifies a lifeline HTTP probe without false-alarming on WAF/403/429 challenges.
  WatchdogProbeResult classifyLifelineProbe({
    required String lifelineId,
    required int? httpStatus,
    required bool dnsFailed,
    required String body,
    required int priorFailures,
    String? configuredUrl,
    String? finalUrl,
  }) {
    if (dnsFailed || httpStatus == 404 || httpStatus == 410) {
      final failures = priorFailures + 1;
      return WatchdogProbeResult(
        lifelineId: lifelineId,
        status: LifelineLiveStatus.verifyOnSite,
        statusNote:
            'Page unavailable across $failures check(s). Verify on site.',
        consecutiveFetchFailures: failures,
        shouldOpenBrokenIssue: failures >= 2,
      );
    }
    if (httpStatus == 403 ||
        httpStatus == 429 ||
        _looksLikeBotChallenge(body)) {
      return WatchdogProbeResult(
        lifelineId: lifelineId,
        status: LifelineLiveStatus.verifyOnSite,
        statusNote:
            'Automated check blocked by site protection. Verify on site.',
        consecutiveFetchFailures: 0,
        shouldOpenBrokenIssue: false,
      );
    }
    if (httpStatus != null && httpStatus >= 200 && httpStatus < 300) {
      final visibleBody = _stripHtmlToVisibleText(body);
      if (_closedGrantRegex.hasMatch(visibleBody)) {
        return WatchdogProbeResult(
          lifelineId: lifelineId,
          status: LifelineLiveStatus.paused,
          statusNote: 'Program page shows paused or closed funding language.',
          consecutiveFetchFailures: 0,
          shouldOpenBrokenIssue: false,
        );
      }
      final configuredRoot = _registrableRoot(configuredUrl);
      final finalRoot = _registrableRoot(finalUrl);
      if (configuredRoot != null &&
          finalRoot != null &&
          configuredRoot != finalRoot) {
        return WatchdogProbeResult(
          lifelineId: lifelineId,
          status: LifelineLiveStatus.verifyOnSite,
          statusNote:
              'Site redirected to $finalRoot; check live fund availability on site.',
          consecutiveFetchFailures: 0,
          shouldOpenBrokenIssue: false,
        );
      }
      if ((finalRoot != null && _umbrellaMultiFundHosts.contains(finalRoot)) ||
          (configuredRoot != null &&
              _umbrellaMultiFundHosts.contains(configuredRoot))) {
        return WatchdogProbeResult(
          lifelineId: lifelineId,
          status: LifelineLiveStatus.verifyOnSite,
          statusNote: 'Site reachable; check live fund availability on site.',
          consecutiveFetchFailures: 0,
          shouldOpenBrokenIssue: false,
        );
      }
      return WatchdogProbeResult(
        lifelineId: lifelineId,
        status: LifelineLiveStatus.open,
        statusNote: 'Site checked; no closed-grant notice found.',
        consecutiveFetchFailures: 0,
        shouldOpenBrokenIssue: false,
      );
    }
    return WatchdogProbeResult(
      lifelineId: lifelineId,
      status: LifelineLiveStatus.verifyOnSite,
      statusNote: 'Unexpected status $httpStatus. Verify on site.',
      consecutiveFetchFailures: 0,
      shouldOpenBrokenIssue: false,
    );
  }

  String? _registrableRoot(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.host.isEmpty) return null;
    var host = uri.host.toLowerCase();
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    final parts = host.split('.');
    if (parts.length <= 2) return host;
    return '${parts[parts.length - 2]}.${parts[parts.length - 1]}';
  }

  bool _looksLikeBotChallenge(String body) {
    final lower = body.toLowerCase();
    return lower.contains('cf-browser-verification') ||
        lower.contains('just a moment') ||
        lower.contains('attention required');
  }

  String _stripHtmlToVisibleText(String raw) {
    return raw
        .replaceAll(
          RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false),
          ' ',
        )
        .replaceAll(
          RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false),
          ' ',
        )
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _stripCdata(String raw) {
    return raw
        .replaceAll(RegExp(r'<!\[CDATA\['), '')
        .replaceAll(RegExp(r'\]\]>'), '')
        .replaceAll(RegExp(r'<[^>]+>'), '');
  }
}
