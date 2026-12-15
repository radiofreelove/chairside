/// Canonical URL keys, study identifiers and clusters.
library;

import 'package:chairside_model/chairside_model.dart';

import 'sha256.dart';

/// Query parameters that only track visitors. They are dropped before a URL
/// is compared.
const _trackingParameters = {
  'fbclid',
  'gclid',
  'dclid',
  'msclkid',
  'mc_cid',
  'mc_eid',
  '_hsenc',
  '_hsmi',
  'igshid',
  'ref',
  'cmpid',
};

/// The normalized form of [url], or null when it is not an http or https
/// URL with a host.
///
/// Normalizing makes the same page look the same however it was linked:
/// the scheme becomes `https`, the host is lowercased without `www.`,
/// default ports, the fragment, tracking parameters (`utm_*` and the like)
/// and a trailing slash are removed, and the remaining query parameters are
/// sorted. The path keeps its case.
String? normalizeUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if ((scheme != 'http' && scheme != 'https') || uri.host.isEmpty) {
    return null;
  }
  var host = uri.host.toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);
  final port = uri.hasPort && uri.port != 80 && uri.port != 443
      ? ':${uri.port}'
      : '';
  var path = uri.path;
  while (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path == '/') path = '';
  final pairs = <(String, String)>[];
  if (uri.query.isNotEmpty) {
    for (final part in uri.query.split('&')) {
      if (part.isEmpty) continue;
      final equals = part.indexOf('=');
      final name = equals < 0 ? part : part.substring(0, equals);
      final lower = name.toLowerCase();
      if (lower.startsWith('utm_') || _trackingParameters.contains(lower)) {
        continue;
      }
      pairs.add((name, equals < 0 ? '' : part.substring(equals + 1)));
    }
  }
  pairs.sort((a, b) {
    final byName = a.$1.compareTo(b.$1);
    return byName != 0 ? byName : a.$2.compareTo(b.$2);
  });
  final query = pairs.isEmpty
      ? ''
      : '?${[for (final (n, v) in pairs) v.isEmpty ? n : '$n=$v'].join('&')}';
  return 'https://$host$port$path$query';
}

/// The canonical key for [url]: `url:` and the SHA-256 of its normalized
/// form, or null when the URL cannot be normalized.
String? canonicalUrlKey(String url) {
  final normalized = normalizeUrl(url);
  return normalized == null ? null : 'url:${sha256Hex(normalized)}';
}

final _doiPrefix = RegExp(
  r'^(?:https?://(?:dx\.)?doi\.org/|doi:\s*)',
  caseSensitive: false,
);
final _doiShape = RegExp(r'^10\.\d{4,9}/\S+$');
final _nctShape = RegExp(r'^NCT\d{8}$');
final _pmidShape = RegExp(r'^[1-9]\d{0,8}$');

/// The cluster keys for a source's identifiers: `doi:...` (lowercase),
/// `nct:NCT...` and `pmid:...`. Malformed identifiers are ignored.
Set<String> identifierKeys({String? doi, String? nct, String? pmid}) {
  final keys = <String>{};
  if (doi != null) {
    final value = doi.trim().replaceFirst(_doiPrefix, '').toLowerCase();
    if (_doiShape.hasMatch(value)) keys.add('doi:$value');
  }
  if (nct != null) {
    final value = nct.trim().toUpperCase();
    if (_nctShape.hasMatch(value)) keys.add('nct:$value');
  }
  if (pmid != null) {
    final value = pmid.trim().replaceFirst(RegExp('^0+'), '');
    if (_pmidShape.hasMatch(value)) keys.add('pmid:$value');
  }
  return keys;
}

/// A candidate as deduplication sees it.
final class SourceItem {
  const SourceItem({
    required this.url,
    required this.authority,
    this.doi,
    this.nct,
    this.pmid,
  });

  final String url;
  final SourceAuthority authority;
  final String? doi;
  final String? nct;
  final String? pmid;

  Set<String> get identifiers => identifierKeys(doi: doi, nct: nct, pmid: pmid);
}

/// Candidates that report the same study, with the one to draft from.
final class Cluster<T extends SourceItem> {
  Cluster._(this.items, this.primary, this.key);

  /// Every item in the cluster, in input order.
  final List<T> items;

  /// The most authoritative item; ties go to the earliest in input order.
  final T primary;

  /// A stable key for the cluster: its smallest identifier key, or the
  /// primary's canonical URL key when no item has an identifier. The desk
  /// uses it to avoid drafting the same study twice.
  final String key;
}

/// The result of deduplicating a batch.
final class Deduplicated<T extends SourceItem> {
  const Deduplicated(this.clusters, this.repeats, this.invalid);

  /// One cluster per study, in the input order of each cluster's first item.
  final List<Cluster<T>> clusters;

  /// Items dropped because an earlier item had the same canonical URL.
  final List<T> repeats;

  /// Items dropped because their URL is not http or https.
  final List<T> invalid;
}

/// Drops repeated URLs, then groups items that share any study identifier
/// (directly or through other items) into clusters.
Deduplicated<T> deduplicate<T extends SourceItem>(
  List<T> items, {
  Set<String> knownUrlKeys = const {},
}) {
  final kept = <T>[];
  final repeats = <T>[];
  final invalid = <T>[];
  final seen = {...knownUrlKeys};
  final urlKeys = <T, String>{};
  for (final item in items) {
    final key = canonicalUrlKey(item.url);
    if (key == null) {
      invalid.add(item);
    } else if (!seen.add(key)) {
      repeats.add(item);
    } else {
      kept.add(item);
      urlKeys[item] = key;
    }
  }

  // Union-find over item positions, joined through shared identifiers.
  final parent = List<int>.generate(kept.length, (i) => i);
  int find(int i) {
    while (parent[i] != i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  }

  final firstWithKey = <String, int>{};
  for (var i = 0; i < kept.length; i++) {
    for (final key in kept[i].identifiers) {
      final other = firstWithKey.putIfAbsent(key, () => i);
      final a = find(i);
      final b = find(other);
      if (a != b) parent[a > b ? a : b] = a < b ? a : b;
    }
  }
  final groups = <int, List<T>>{};
  for (var i = 0; i < kept.length; i++) {
    groups.putIfAbsent(find(i), () => []).add(kept[i]);
  }
  final clusters = [
    for (final members in groups.values)
      _cluster(members, urlKeys[_primaryOf(members)]!),
  ];
  return Deduplicated(clusters, repeats, invalid);
}

T _primaryOf<T extends SourceItem>(List<T> members) {
  var best = members.first;
  for (final item in members.skip(1)) {
    if (item.authority.rank < best.authority.rank) best = item;
  }
  return best;
}

Cluster<T> _cluster<T extends SourceItem>(List<T> members, String urlKey) {
  final identifiers = {for (final item in members) ...item.identifiers}.toList()
    ..sort();
  return Cluster._(
    List.unmodifiable(members),
    _primaryOf(members),
    identifiers.isEmpty ? urlKey : identifiers.first,
  );
}
