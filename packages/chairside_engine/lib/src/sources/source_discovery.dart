import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';

import '../net/safe_http_client.dart';
import 'source_registry.dart';

/// A single candidate item discovered from one of the 17 content sources.
final class DiscoveredCandidate {
  /// Creates a discovered candidate.
  const DiscoveredCandidate({
    required this.clusterKey,
    required this.stream,
    required this.sourceId,
    required this.url,
    required this.title,
    required this.publishedOn,
    required this.sourceText,
    required this.licenseTier,
    required this.sourceCredit,
    this.trialStatus,
  });

  /// Stable deduplication key derived from canonical URL.
  final String clusterKey;

  /// Source stream (`research`, `safety`, `supportive`, or `drop`).
  final String stream;

  /// Source configuration ID from `config/sources.json`.
  final String sourceId;

  /// Canonical HTTPS source URL.
  final String url;

  /// Raw item headline or study title.
  final String title;

  /// Publication date string (`YYYY-MM-DD`).
  final String publishedOn;

  /// Plain-text excerpt capped at 12,000 characters.
  final String sourceText;

  /// License tier (`public_domain`, `open_access`, or `abstract_only`).
  final String licenseTier;

  /// Attribution line required on published cards.
  final String sourceCredit;

  /// Optional ClinicalTrials.gov trial status string.
  final String? trialStatus;
}

/// Aggregated outcome returned by [SourceDiscoveryAdapter.discoverAll].
final class DiscoveryBatch {
  /// Creates a discovery batch.
  const DiscoveryBatch({required this.candidates, required this.sourceErrors});

  /// Discovered candidate items across healthy sources.
  final List<DiscoveredCandidate> candidates;

  /// Non-fatal per-source fetch or parse errors keyed by source ID.
  final Map<String, String> sourceErrors;
}

/// Multi-format discovery adapter for the 17 Chairside oncology/caregiver sources.
final class SourceDiscoveryAdapter {
  /// Creates a discovery adapter backed by [safeHttp] and [registry].
  const SourceDiscoveryAdapter({
    required this.safeHttp,
    required this.registry,
    this.ncbiSpacing = const Duration(milliseconds: 400),
    this.maxItemsPerSourceOverride,
  });

  /// SSRF-hardened HTTPS transport.
  final SafeHttpClient safeHttp;

  /// Source configuration registry loaded from `config/sources.json`.
  final SourceRegistry registry;

  /// Minimum spacing between NCBI E-utilities requests (`400ms` default).
  final Duration ncbiSpacing;

  /// Optional test cap overriding per-source `maxItems`.
  final int? maxItemsPerSourceOverride;

  static final RegExp _oncologyScreenRegex = RegExp(
    r'\b(cancer|oncology|carcinoma|tumor|tumour|lymphoma|leukemia|leukaemia|myeloma|melanoma|sarcoma|glioma|chemotherapy|immunotherapy|radiotherapy)\b',
    caseSensitive: false,
  );
  static final RegExp _caregiverScreenRegex = RegExp(
    r'\b(caregiver|care partner|spouse|partner|financial|cost|insurance|fmla|ada|cobra|leave|distress|scanxiety|support)\b',
    caseSensitive: false,
  );

  /// Discovers candidates across all content streams, isolating source errors.
  Future<DiscoveryBatch> discoverAll({DateTime? nowUtc}) async {
    final today = (nowUtc ?? DateTime.now()).toUtc();
    final defaultDate = _isoDate(today);
    final candidates = <DiscoveredCandidate>[];
    final errors = <String, String>{};

    for (final source in registry.sources) {
      if (source.stream == 'lifeline') {
        continue;
      }
      final limit = maxItemsPerSourceOverride ?? source.maxItems;
      try {
        final found = switch (source.kind) {
          'rss' => await _discoverRss(source, limit, defaultDate),
          'html_listing' => await _discoverHtmlListing(
            source,
            limit,
            defaultDate,
          ),
          'govuk_json' => await _discoverGovUk(source, limit, defaultDate),
          'ncbi_eutils' => await _discoverNcbi(source, limit, defaultDate),
          'europe_pmc' => await _discoverEuropePmc(source, limit, defaultDate),
          'clinicaltrials_v2' => await _discoverClinicalTrials(
            source,
            limit,
            defaultDate,
          ),
          _ => const <DiscoveredCandidate>[],
        };
        candidates.addAll(found);
      } catch (e) {
        errors[source.id] = e.toString();
      }
    }

    return DiscoveryBatch(candidates: candidates, sourceErrors: errors);
  }

  Future<List<DiscoveredCandidate>> _discoverRss(
    SourceConfig source,
    int limit,
    String defaultDate,
  ) async {
    final resp = await safeHttp.getText(Uri.parse(source.url));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('HTTP ${resp.statusCode}');
    }
    final blocks = RegExp(
      r'<(?:item|entry)\b[^>]*>([\s\S]*?)</(?:item|entry)>',
      caseSensitive: false,
    ).allMatches(resp.body);
    final out = <DiscoveredCandidate>[];
    for (final match in blocks) {
      if (out.length >= limit) {
        break;
      }
      final block = match.group(1)!;
      final title = _cleanXmlText(
        RegExp(
          r'<title[^>]*>([\s\S]*?)</title>',
          caseSensitive: false,
        ).firstMatch(block)?.group(1),
      );
      final linkMatch = RegExp(
        r'<link[^>]*href="([^"]+)"[^>]*>|<link[^>]*>([\s\S]*?)</link>',
        caseSensitive: false,
      ).firstMatch(block);
      final url = _cleanXmlText(linkMatch?.group(1) ?? linkMatch?.group(2))
          .trim();
      final rawSummary = _cleanXmlText(
        RegExp(
              r'<(?:description|summary|content:encoded|content)[^>]*>([\s\S]*?)</(?:description|summary|content:encoded|content)>',
              caseSensitive: false,
            ).firstMatch(block)?.group(1) ??
            title,
      );
      final rawDate = _cleanXmlText(
        RegExp(
          r'<(?:pubDate|updated|published)[^>]*>([\s\S]*?)</(?:pubDate|updated|published)>',
          caseSensitive: false,
        ).firstMatch(block)?.group(1),
      );
      if (title.isEmpty || !url.startsWith('https://')) {
        continue;
      }
      final combined = '$title $rawSummary';
      if (source.filter == 'oncology_screen' &&
          !_oncologyScreenRegex.hasMatch(combined)) {
        continue;
      }
      if (source.filter == 'caregiver_financial_distress' &&
          !_caregiverScreenRegex.hasMatch(combined)) {
        continue;
      }
      final trimmed = _capSourceText(rawSummary.isEmpty ? title : rawSummary);
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: title,
          publishedOn: _normalizeDate(rawDate, defaultDate),
          sourceText: trimmed,
          licenseTier: source.licenseTier,
          sourceCredit: source.credit,
        ),
      );
    }
    return out;
  }

  Future<List<DiscoveredCandidate>> _discoverHtmlListing(
    SourceConfig source,
    int limit,
    String defaultDate,
  ) async {
    final baseUri = Uri.parse(source.url);
    final resp = await safeHttp.getText(baseUri);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('HTTP ${resp.statusCode}');
    }
    final anchorRegex = RegExp(
      r'<a\b[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final out = <DiscoveredCandidate>[];
    final seen = <String>{};
    for (final match in anchorRegex.allMatches(resp.body)) {
      if (out.length >= limit) {
        break;
      }
      final rawHref = match.group(1)!.trim();
      final resolved = baseUri.resolve(rawHref);
      if (resolved.scheme != 'https' ||
          !resolved.path.startsWith('/drugs/') ||
          !seen.add(resolved.toString())) {
        continue;
      }
      final title = _cleanXmlText(match.group(2));
      if (title.length < 15) {
        continue;
      }
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(resolved.toString())),
          stream: source.stream,
          sourceId: source.id,
          url: resolved.toString(),
          title: title,
          publishedOn: defaultDate,
          sourceText: _capSourceText(title),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit,
        ),
      );
    }
    return out;
  }

  Future<List<DiscoveredCandidate>> _discoverGovUk(
    SourceConfig source,
    int limit,
    String defaultDate,
  ) async {
    final resp = await safeHttp.getText(Uri.parse(source.url));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(resp.body) as Map<String, Object?>;
    final results = decoded['results'] as List<Object?>? ?? const [];
    final out = <DiscoveredCandidate>[];
    for (final raw in results) {
      if (out.length >= limit) {
        break;
      }
      if (raw is! Map<Object?, Object?>) {
        continue;
      }
      final title = (raw['title'] as String? ?? '').trim();
      final rawLink = (raw['link'] as String? ?? '').trim();
      if (title.isEmpty || rawLink.isEmpty) {
        continue;
      }
      final fullUrl = rawLink.startsWith('https://')
          ? rawLink
          : 'https://www.gov.uk$rawLink';
      final desc = (raw['description'] as String? ?? title).trim();
      final pub = (raw['public_timestamp'] as String? ?? '').trim();
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(fullUrl)),
          stream: source.stream,
          sourceId: source.id,
          url: fullUrl,
          title: title,
          publishedOn: _normalizeDate(pub, defaultDate),
          sourceText: _capSourceText(desc.isEmpty ? title : desc),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit,
        ),
      );
    }
    return out;
  }

  Future<List<DiscoveredCandidate>> _discoverNcbi(
    SourceConfig source,
    int limit,
    String defaultDate,
  ) async {
    final searchUri = Uri.parse(source.url).replace(
      queryParameters: {
        'db': 'pubmed',
        'retmode': 'json',
        'sort': 'pub date',
        'retmax': '$limit',
        'reldate': '${source.lookbackDays}',
        'datetype': 'edat',
        'tool': 'chairside',
        'email': 'editorial@readchairside.com',
        'term': source.query ?? 'cancer[tiab]',
      },
    );
    final searchResp = await safeHttp.getText(searchUri);
    if (searchResp.statusCode < 200 || searchResp.statusCode >= 300) {
      throw StateError('NCBI esearch HTTP ${searchResp.statusCode}');
    }
    final decoded = jsonDecode(searchResp.body) as Map<String, Object?>;
    final esearch = decoded['esearchresult'] as Map<String, Object?>?;
    final idList = (esearch?['idlist'] as List<Object?>? ?? const [])
        .cast<String>();
    if (idList.isEmpty) {
      return const [];
    }
    if (ncbiSpacing > Duration.zero) {
      await Future<void>.delayed(ncbiSpacing);
    }
    final fetchUri =
        Uri.parse('https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi')
            .replace(
              queryParameters: {
                'db': 'pubmed',
                'retmode': 'xml',
                'tool': 'chairside',
                'email': 'editorial@readchairside.com',
                'id': idList.take(limit).join(','),
              },
            );
    final fetchResp = await safeHttp.getText(fetchUri);
    if (fetchResp.statusCode < 200 || fetchResp.statusCode >= 300) {
      throw StateError('NCBI efetch HTTP ${fetchResp.statusCode}');
    }
    final articles = RegExp(
      r'<PubmedArticle\b[^>]*>([\s\S]*?)</PubmedArticle>',
      caseSensitive: false,
    ).allMatches(fetchResp.body);
    final out = <DiscoveredCandidate>[];
    for (final match in articles) {
      final block = match.group(1)!;
      final pmid = _cleanXmlText(
        RegExp(
          r'<PMID[^>]*>(\d+)</PMID>',
          caseSensitive: false,
        ).firstMatch(block)?.group(1),
      );
      if (pmid.isEmpty) {
        continue;
      }
      final title = _cleanXmlText(
        RegExp(
          r'<ArticleTitle[^>]*>([\s\S]*?)</ArticleTitle>',
          caseSensitive: false,
        ).firstMatch(block)?.group(1),
      );
      final abstractParts = RegExp(
        r'<AbstractText[^>]*>([\s\S]*?)</AbstractText>',
        caseSensitive: false,
      ).allMatches(block).map((m) => _cleanXmlText(m.group(1))).toList();
      final abstractText = abstractParts.join(' ').trim();
      final journal = _cleanXmlText(
        RegExp(
          r'<Title[^>]*>([\s\S]*?)</Title>',
          caseSensitive: false,
        ).firstMatch(block)?.group(1),
      );
      final url = 'https://pubmed.ncbi.nlm.nih.gov/$pmid/';
      final body = abstractText.isEmpty ? title : abstractText;
      if (title.isEmpty) {
        continue;
      }
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: title,
          publishedOn: defaultDate,
          sourceText: _capSourceText(body),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit.isNotEmpty
              ? source.credit
              : (journal.isNotEmpty
                    ? 'Source: $journal (PubMed).'
                    : 'Source: PubMed.'),
        ),
      );
    }
    return out;
  }

  Future<List<DiscoveredCandidate>> _discoverEuropePmc(
    SourceConfig source,
    int limit,
    String defaultDate,
  ) async {
    final uri = Uri.parse(source.url).replace(
      queryParameters: {
        'format': 'json',
        'pageSize': '$limit',
        'query': source.query ?? 'OPEN_ACCESS:y AND cancer',
      },
    );
    final resp = await safeHttp.getText(uri);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('Europe PMC HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(resp.body) as Map<String, Object?>;
    final listWrapper = decoded['resultList'] as Map<String, Object?>?;
    final results = listWrapper?['result'] as List<Object?>? ?? const [];
    final out = <DiscoveredCandidate>[];
    for (final raw in results) {
      if (out.length >= limit) {
        break;
      }
      if (raw is! Map<Object?, Object?>) {
        continue;
      }
      final title = (raw['title'] as String? ?? '').trim();
      final pmid = (raw['pmid'] as String? ?? '').trim();
      final id = (raw['id'] as String? ?? '').trim();
      final url = pmid.isNotEmpty
          ? 'https://pubmed.ncbi.nlm.nih.gov/$pmid/'
          : 'https://europepmc.org/article/MED/$id';
      if (title.isEmpty || (pmid.isEmpty && id.isEmpty)) {
        continue;
      }
      final abstractText = (raw['abstractText'] as String? ?? title).trim();
      final pubDate = (raw['firstPublicationDate'] as String? ?? '').trim();
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: _cleanXmlText(title),
          publishedOn: _normalizeDate(pubDate, defaultDate),
          sourceText: _capSourceText(_cleanXmlText(abstractText)),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit.isNotEmpty
              ? source.credit
              : 'Source: Europe PMC.',
        ),
      );
    }
    return out;
  }

  Future<List<DiscoveredCandidate>> _discoverClinicalTrials(
    SourceConfig source,
    int limit,
    String defaultDate,
  ) async {
    final uri = Uri.parse(source.url).replace(
      queryParameters: {
        'format': 'json',
        'pageSize': '$limit',
        'query.term': 'cancer',
        'filter.overallStatus': 'COMPLETED',
      },
    );
    final resp = await safeHttp.getText(uri);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('ClinicalTrials.gov HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(resp.body) as Map<String, Object?>;
    final studies = decoded['studies'] as List<Object?>? ?? const [];
    final out = <DiscoveredCandidate>[];
    for (final raw in studies) {
      if (out.length >= limit) {
        break;
      }
      if (raw is! Map<Object?, Object?>) {
        continue;
      }
      final proto = raw['protocolSection'] as Map<Object?, Object?>?;
      final ident = proto?['identificationModule'] as Map<Object?, Object?>?;
      final statusMod = proto?['statusModule'] as Map<Object?, Object?>?;
      final descMod = proto?['descriptionModule'] as Map<Object?, Object?>?;
      final nctId = (ident?['nctId'] as String? ?? '').trim();
      final title = (ident?['briefTitle'] as String? ?? '').trim();
      if (nctId.isEmpty || title.isEmpty) {
        continue;
      }
      final summary = (descMod?['briefSummary'] as String? ?? title).trim();
      final status = statusMod?['overallStatus'] as String?;
      final url = 'https://clinicaltrials.gov/study/$nctId';
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: title,
          publishedOn: defaultDate,
          sourceText: _capSourceText(summary),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit.isNotEmpty ? source.credit : 'Trial details from ClinicalTrials.gov record, summarized by Chairside.',
          trialStatus: status,
        ),
      );
    }
    return out;
  }

  String _capSourceText(String input) {
    final trimmed = input.trim();
    if (trimmed.length <= safeHttp.maxSourceChars) {
      return trimmed;
    }
    return trimmed.substring(0, safeHttp.maxSourceChars);
  }

  String _cleanXmlText(String? raw) {
    if (raw == null) {
      return '';
    }
    return raw
        .replaceAll(RegExp(r'<!\[CDATA\['), '')
        .replaceAll(RegExp(r'\]\]>'), '')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _normalizeDate(String raw, String fallback) {
    final isoMatch = RegExp(r'\b(\d{4}-\d{2}-\d{2})\b').firstMatch(raw);
    if (isoMatch != null) {
      return isoMatch.group(1)!;
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      return _isoDate(parsed.toUtc());
    }
    return fallback;
  }

  String _isoDate(DateTime utc) =>
      '${utc.year.toString().padLeft(4, '0')}-'
      '${utc.month.toString().padLeft(2, '0')}-'
      '${utc.day.toString().padLeft(2, '0')}';
}
