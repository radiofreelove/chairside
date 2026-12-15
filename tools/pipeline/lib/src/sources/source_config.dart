/// The reviewed source list in config/sources.json.
library;

import 'dart:convert';

import 'package:chairside_model/chairside_model.dart';

import '../desk_enums.dart';

/// How a source is read.
enum AdapterKind {
  /// RSS 2.0 or Atom.
  feed('feed'),

  /// The FDA's table of oncology and hematologic malignancy approvals.
  fdaApprovalsTable('fda_approvals_table'),

  /// PubMed E-utilities search and fetch.
  pubmed('pubmed'),

  /// Europe PMC REST search.
  europePmc('europe_pmc'),

  /// ClinicalTrials.gov API v2 study search.
  clinicalTrials('clinical_trials'),

  /// The GOV.UK search API.
  govukSearch('govuk_search');

  const AdapterKind(this.wire);

  final String wire;

  static AdapterKind? fromWire(String wire) {
    for (final value in values) {
      if (value.wire == wire) return value;
    }
    return null;
  }
}

/// A problem in the source list.
final class SourceConfigException implements Exception {
  const SourceConfigException(this.message);

  final String message;

  @override
  String toString() => 'SourceConfigException: $message';
}

/// One reviewed source.
final class SourceConfig {
  const SourceConfig({
    required this.id,
    required this.name,
    required this.lane,
    required this.authority,
    required this.licenseTier,
    required this.adapter,
    required this.url,
    required this.termsUrl,
    required this.termsSummary,
    required this.termsCheckedOn,
    required this.enabled,
    this.disabledReason,
    this.maxItems = 25,
    this.fetchItemPages = false,
    this.requireOncologyTerms = false,
    this.jurisdiction,
    this.query = const {},
    this.credit,
  });

  /// Stable slug, also the desk's `sources.id`.
  final String id;
  final String name;
  final SourceLane lane;
  final SourceAuthority authority;

  /// Decides what text may reach a model. See decision 0008.
  final LicenseTier licenseTier;
  final AdapterKind adapter;

  /// The feed or API endpoint.
  final Uri url;

  /// Where the source's terms of use were read.
  final Uri termsUrl;

  /// What the terms say about reuse, in a sentence.
  final String termsSummary;
  final CalendarDate termsCheckedOn;
  final bool enabled;

  /// Why a source is listed but not used.
  final String? disabledReason;

  /// The most items read from the source per run.
  final int maxItems;

  /// Whether to fetch each new item's own page for its full public text.
  /// Only allowed for public-domain and openly licensed sources.
  final bool fetchItemPages;

  /// Whether items must mention cancer or its treatment to be kept. Used
  /// for broad feeds such as FDA press releases.
  final bool requireOncologyTerms;

  /// For a regulator that acts in one place, that place. Code sets the
  /// story's jurisdiction from it instead of asking the model.
  final Jurisdiction? jurisdiction;

  /// Adapter settings, such as a PubMed search term.
  final Map<String, Object?> query;

  /// The credit the source's terms ask for, printed under the source link
  /// of every story drawn from it. Required when [termsSummary] mentions
  /// attribution, acknowledgement or credit.
  final String? credit;

  /// A string setting from [query].
  String? queryString(String key) {
    final value = query[key];
    return value is String ? value : null;
  }

  /// An integer setting from [query], or [fallback].
  int queryInt(String key, int fallback) {
    final value = query[key];
    return value is int ? value : fallback;
  }

  /// A list-of-strings setting from [query].
  List<String> queryList(String key) {
    final value = query[key];
    return value is List ? value.whereType<String>().toList() : const [];
  }
}

/// Who the pipeline says it is when it fetches.
final class ContactSettings {
  const ContactSettings({
    required this.tool,
    required this.email,
    required this.userAgent,
  });

  /// Sent as NCBI's `tool` parameter.
  final String tool;

  /// The project's public editorial address, sent as NCBI's `email` and
  /// Crossref's `mailto`.
  final String email;
  final String userAgent;
}

/// The whole source list.
final class SourceList {
  const SourceList({
    required this.checkedOn,
    required this.contact,
    required this.sources,
  });

  /// Parses and checks config/sources.json.
  factory SourceList.parse(String text) {
    final Object? root;
    try {
      root = json.decode(text);
    } on FormatException catch (error) {
      throw SourceConfigException('Not JSON: ${error.message}');
    }
    if (root is! Map<String, Object?>) {
      throw const SourceConfigException('Top level must be an object');
    }
    final checkedOn = _date(root, 'checked_on', 'the list');
    final contactJson = root['contact'];
    if (contactJson is! Map<String, Object?>) {
      throw const SourceConfigException('contact must be an object');
    }
    final contact = ContactSettings(
      tool: _string(contactJson, 'tool', 'contact'),
      email: _string(contactJson, 'email', 'contact'),
      userAgent: _string(contactJson, 'user_agent', 'contact'),
    );
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[a-z]+$').hasMatch(contact.email)) {
      throw const SourceConfigException('contact.email is not an address');
    }
    final list = root['sources'];
    if (list is! List<Object?> || list.isEmpty) {
      throw const SourceConfigException('sources must be a non-empty list');
    }
    final seen = <String>{};
    final sources = <SourceConfig>[];
    for (final entry in list) {
      if (entry is! Map<String, Object?>) {
        throw const SourceConfigException('Each source must be an object');
      }
      final source = _source(entry);
      if (!seen.add(source.id)) {
        throw SourceConfigException('Duplicate source id ${source.id}');
      }
      sources.add(source);
    }
    return SourceList(
      checkedOn: checkedOn,
      contact: contact,
      sources: List.unmodifiable(sources),
    );
  }

  final CalendarDate checkedOn;
  final ContactSettings contact;
  final List<SourceConfig> sources;

  Iterable<SourceConfig> get enabled => sources.where((s) => s.enabled);

  SourceConfig? byId(String id) {
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  static final _id = RegExp(r'^[a-z0-9]+(?:_[a-z0-9]+)*$');

  /// Terms that ask to be named when their text is reused.
  static final _asksForCredit = RegExp(
    r'attribut|acknowledg|credit',
    caseSensitive: false,
  );

  static SourceConfig _source(Map<String, Object?> json) {
    final id = _string(json, 'id', 'a source');
    if (!_id.hasMatch(id)) {
      throw SourceConfigException('Source id "$id" must be a lowercase slug');
    }
    final where = 'source $id';
    T parse<T>(String key, T? Function(String) from) {
      final wire = _string(json, key, where);
      final value = from(wire);
      if (value == null) {
        throw SourceConfigException('$where: unknown $key "$wire"');
      }
      return value;
    }

    final lane = parse('lane', SourceLane.fromWire);
    final authority = parse('authority', SourceAuthority.fromWire);
    final tier = parse('license_tier', LicenseTier.fromWire);
    final adapter = parse('adapter', AdapterKind.fromWire);
    final url = _https(json, 'url', where);
    final termsUrl = _https(json, 'terms_url', where);
    final enabled = json['enabled'];
    if (enabled is! bool) {
      throw SourceConfigException('$where: enabled must be true or false');
    }
    final reason = json['disabled_reason'];
    if (!enabled && (reason is! String || reason.trim().isEmpty)) {
      throw SourceConfigException('$where: a disabled source needs a reason');
    }
    if (enabled && reason != null) {
      throw SourceConfigException(
        '$where: only disabled sources have a reason',
      );
    }
    final maxItems = json['max_items'] ?? 25;
    if (maxItems is! int || maxItems < 1 || maxItems > 200) {
      throw SourceConfigException('$where: max_items must be 1 to 200');
    }
    final fetchPages = json['fetch_item_pages'] ?? false;
    if (fetchPages is! bool) {
      throw SourceConfigException('$where: fetch_item_pages must be a bool');
    }
    if (fetchPages && tier == LicenseTier.abstractOnly) {
      throw SourceConfigException(
        '$where: item pages may be fetched only for public-domain or openly '
        'licensed sources',
      );
    }
    final requireTerms = json['require_oncology_terms'] ?? false;
    if (requireTerms is! bool) {
      throw SourceConfigException(
        '$where: require_oncology_terms must be a bool',
      );
    }
    final jurisdictionWire = json['jurisdiction'];
    Jurisdiction? jurisdiction;
    if (jurisdictionWire != null) {
      jurisdiction = jurisdictionWire is String
          ? Jurisdiction.fromWire(jurisdictionWire)
          : null;
      if (jurisdiction == null || jurisdiction == Jurisdiction.international) {
        throw SourceConfigException(
          '$where: jurisdiction must be us, eu, uk or canada',
        );
      }
    }
    final query = json['query'] ?? const <String, Object?>{};
    if (query is! Map<String, Object?>) {
      throw SourceConfigException('$where: query must be an object');
    }
    final credit = json['credit'];
    if (credit != null &&
        (credit is! String || credit.trim().isEmpty || credit.length > 300)) {
      throw SourceConfigException(
        '$where: credit must be text of at most 300 characters',
      );
    }
    final termsSummary = _string(json, 'terms_summary', where);
    if (credit == null && _asksForCredit.hasMatch(termsSummary)) {
      throw SourceConfigException(
        '$where: the terms ask for attribution, so the source needs a credit',
      );
    }
    final source = SourceConfig(
      id: id,
      name: _string(json, 'name', where),
      lane: lane,
      authority: authority,
      licenseTier: tier,
      adapter: adapter,
      url: url,
      termsUrl: termsUrl,
      termsSummary: termsSummary,
      termsCheckedOn: _date(json, 'terms_checked_on', where),
      enabled: enabled,
      disabledReason: reason is String ? reason : null,
      maxItems: maxItems,
      fetchItemPages: fetchPages,
      requireOncologyTerms: requireTerms,
      jurisdiction: jurisdiction,
      query: Map.unmodifiable(query),
      credit: credit is String ? credit : null,
    );
    _checkQuery(source, where);
    return source;
  }

  static void _checkQuery(SourceConfig source, String where) {
    void need(String key) {
      if (source.queryString(key)?.trim().isEmpty ?? true) {
        throw SourceConfigException('$where: query.$key is required');
      }
    }

    switch (source.adapter) {
      case AdapterKind.pubmed:
        need('term');
        if (!source.url.path.endsWith('/')) {
          throw SourceConfigException(
            '$where: the E-utilities url must end in "/"',
          );
        }
      case AdapterKind.europePmc:
        need('term');
      case AdapterKind.clinicalTrials:
        need('condition');
      case AdapterKind.govukSearch:
        need('organisation');
      case AdapterKind.feed || AdapterKind.fdaApprovalsTable:
        break;
    }
    final days = source.query['days'];
    if (days != null && (days is! int || days < 1 || days > 120)) {
      throw SourceConfigException('$where: query.days must be 1 to 120');
    }
  }

  static String _string(Map<String, Object?> json, String key, String where) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw SourceConfigException('$where: $key must be a non-empty string');
    }
    return value;
  }

  static Uri _https(Map<String, Object?> json, String key, String where) {
    final text = _string(json, key, where);
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw SourceConfigException('$where: $key must be an https URL');
    }
    return uri;
  }

  static CalendarDate _date(
    Map<String, Object?> json,
    String key,
    String where,
  ) {
    final date = CalendarDate.tryParse(_string(json, key, where));
    if (date == null) {
      throw SourceConfigException('$where: $key must be a YYYY-MM-DD date');
    }
    return date;
  }
}
