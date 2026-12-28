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
  const DiscoveryBatch({
    required this.candidates,
    required this.sourceErrors,
    this.sourceCounts = const {},
  });

  /// Discovered candidate items across healthy sources.
  final List<DiscoveredCandidate> candidates;

  /// Non-fatal per-source fetch or parse errors keyed by source ID.
  final Map<String, String> sourceErrors;

  /// Candidate count discovered per source ID.
  final Map<String, int> sourceCounts;
}

/// Multi-format discovery adapter for the 17 Chairside oncology/caregiver sources.
final class SourceDiscoveryAdapter {
  /// Creates a discovery adapter backed by [safeHttp] and [registry].
  SourceDiscoveryAdapter({
    required this.safeHttp,
    required this.registry,
    this.ncbiSpacing = const Duration(milliseconds: 450),
    this.ncbiRetryDelay = const Duration(seconds: 2),
    this.maxItemsPerSourceOverride,
  });

  /// SSRF-hardened HTTPS transport.
  final SafeHttpClient safeHttp;

  /// Source configuration registry loaded from `config/sources.json`.
  final SourceRegistry registry;

  /// Minimum spacing between NCBI E-utilities requests (`450ms` default).
  final Duration ncbiSpacing;

  /// Backoff delay before a single retry after an NCBI HTTP `429`.
  final Duration ncbiRetryDelay;

  /// Optional test cap overriding per-source `maxItems`.
  final int? maxItemsPerSourceOverride;

  DateTime? _lastNcbiRequestAt;

  static final Set<String> _trustedHttpUpgradeHosts = {
    'www.fda.gov',
    'fda.gov',
    'www.ema.europa.eu',
    'www.cancer.gov',
    'triagecancer.org',
  };

  static const Map<String, int> _monthMap = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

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
    final candidates = <DiscoveredCandidate>[];
    final errors = <String, String>{};
    final counts = <String, int>{};

    for (final source in registry.sources) {
      if (source.stream == 'lifeline') {
        continue;
      }
      final limit = maxItemsPerSourceOverride ?? source.maxItems;
      try {
        final found = switch (source.kind) {
          'rss' => await _discoverRss(source, limit, today, errors),
          'html_listing' => await _discoverHtmlListing(
            source,
            limit,
            today,
            errors,
          ),
          'govuk_json' => await _discoverGovUk(source, limit, today, errors),
          'ncbi_eutils' => await _discoverNcbi(source, limit, today),
          'europe_pmc' => await _discoverEuropePmc(source, limit, today),
          'clinicaltrials_v2' => await _discoverClinicalTrials(
            source,
            limit,
            today,
          ),
          _ => const <DiscoveredCandidate>[],
        };
        counts[source.id] = found.length;
        candidates.addAll(found);
      } catch (e) {
        counts[source.id] = 0;
        _appendSourceError(errors, source.id, e.toString());
      }
    }

    final fdaApprovals = candidates
        .where((c) => c.sourceId == 'fda_oncology_approvals')
        .toList(growable: false);
    final deduped = fdaApprovals.isEmpty
        ? candidates
        : candidates
              .where(
                (c) =>
                    c.sourceId != 'fda_press_releases' ||
                    !fdaApprovals.any((a) => _isDuplicateFdaApproval(c, a)),
              )
              .toList(growable: false);
    if (fdaApprovals.isNotEmpty && counts.containsKey('fda_press_releases')) {
      counts['fda_press_releases'] = deduped
          .where((c) => c.sourceId == 'fda_press_releases')
          .length;
    }

    return DiscoveryBatch(
      candidates: deduped,
      sourceErrors: errors,
      sourceCounts: counts,
    );
  }

  void _appendSourceError(
    Map<String, String> errors,
    String sourceId,
    String message,
  ) {
    final existing = errors[sourceId];
    errors[sourceId] = (existing == null || existing.isEmpty)
        ? message
        : '$existing; $message';
  }

  Future<List<DiscoveredCandidate>> _discoverRss(
    SourceConfig source,
    int limit,
    DateTime todayUtc,
    Map<String, String> errors,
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
      final rawUrl = _cleanXmlText(linkMatch?.group(1) ?? linkMatch?.group(2))
          .trim();
      final url = _upgradeTrustedHttps(rawUrl);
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
      final pubDate = _parseDateStrict(rawDate);
      if (title.isEmpty ||
          !url.startsWith('https://') ||
          !_withinLookback(pubDate, todayUtc, source.lookbackDays)) {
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
      var combinedText = rawSummary.isEmpty ? title : rawSummary;
      if (countWords(rawSummary) < 120) {
        String? detailWarn;
        try {
          final detailResp = await safeHttp.getText(
            Uri.parse(url),
            enforceSourceCharCap: false,
          );
          if (detailResp.statusCode >= 200 && detailResp.statusCode < 300) {
            final mainText = _extractMainHtmlText(detailResp.body);
            if (mainText.isNotEmpty) {
              combinedText =
                  (rawSummary.isNotEmpty && !mainText.contains(rawSummary))
                  ? '$rawSummary $mainText'
                  : mainText;
            } else {
              detailWarn = 'empty article body for $url';
            }
          } else {
            detailWarn = 'HTTP ${detailResp.statusCode} for $url';
          }
        } catch (e) {
          detailWarn = '$e for $url';
        }
        if (detailWarn != null && countWords(combinedText) < 100) {
          _appendSourceError(
            errors,
            source.id,
            'RSS detail fetch incomplete ($detailWarn)',
          );
        }
      }
      final trimmed = _capSourceText(combinedText);
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: title,
          publishedOn: _isoDate(pubDate!),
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
    DateTime todayUtc,
    Map<String, String> errors,
  ) async {
    final baseUri = Uri.parse(source.url);
    final resp = await safeHttp.getText(baseUri);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('HTTP ${resp.statusCode}');
    }
    final out = <DiscoveredCandidate>[];
    final seen = <String>{};

    // Parse 3-column FDA oncology approvals table rows directly (newest first)
    // to avoid crawling 200+ historical detail pages on every run.
    final rowMatches = RegExp(
      r'<tr\b[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    ).allMatches(resp.body);
    final cellRegex = RegExp(
      r'<td\b[^>]*>([\s\S]*?)</td>',
      caseSensitive: false,
    );
    final anchorRegex = RegExp(
      r'<a\b[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    var sawThreeColRows = false;
    for (final rowMatch in rowMatches) {
      final cells = cellRegex
          .allMatches(rowMatch.group(1)!)
          .map((m) => m.group(1)!)
          .toList(growable: false);
      if (cells.length < 3) {
        continue;
      }
      final linkMatch = anchorRegex.firstMatch(cells[0]);
      if (linkMatch == null) {
        continue;
      }
      final rawHref = _cleanXmlText(linkMatch.group(1)).trim();
      final resolved = baseUri.resolve(rawHref);
      final normalizedUrl = _upgradeTrustedHttps(resolved.toString());
      final checkedUri = Uri.tryParse(normalizedUrl);
      if (checkedUri == null || checkedUri.scheme != 'https') {
        continue;
      }
      if (!_isFdaApprovalDetailPath(checkedUri.path)) {
        continue;
      }
      sawThreeColRows = true;
      final pubDate = _parseDateStrict(_cleanXmlText(cells[2]));
      if (pubDate != null) {
        final pubUtc = pubDate.toUtc();
        if (todayUtc.difference(pubUtc).inDays > source.lookbackDays) {
          break;
        }
      }
      if (!_withinLookback(pubDate, todayUtc, source.lookbackDays)) {
        continue;
      }
      if (!seen.add(normalizedUrl)) {
        continue;
      }
      final title = _cleanXmlText(linkMatch.group(2));
      if (title.isEmpty) {
        continue;
      }
      final description = _cleanXmlText(cells[1]);
      final baseSummary = description.isEmpty ? title : description;
      var combinedSourceText = baseSummary;
      var detailOk = false;
      String? detailWarn;
      try {
        final detailResp = await safeHttp.getText(
          checkedUri,
          enforceSourceCharCap: false,
        );
        if (detailResp.statusCode >= 200 && detailResp.statusCode < 300) {
          final mainText = _extractMainHtmlText(detailResp.body);
          if (mainText.isNotEmpty) {
            detailOk = true;
            combinedSourceText =
                (description.isNotEmpty && !mainText.contains(description))
                ? '$description $mainText'
                : mainText;
          } else {
            detailWarn = 'empty detail body for $normalizedUrl';
          }
        } else {
          detailWarn = 'HTTP ${detailResp.statusCode} for $normalizedUrl';
        }
      } catch (e) {
        detailWarn = '$e for $normalizedUrl';
        combinedSourceText = baseSummary;
      }
      if (!detailOk && countWords(combinedSourceText) < 100) {
        _appendSourceError(
          errors,
          source.id,
          'FDA detail fetch incomplete ($detailWarn); skipped <100-word row for retry.',
        );
        continue;
      }
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(normalizedUrl)),
          stream: source.stream,
          sourceId: source.id,
          url: normalizedUrl,
          title: title,
          publishedOn: _isoDate(pubDate!),
          sourceText: _capSourceText(combinedSourceText),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit,
        ),
      );
      if (out.length >= limit) {
        break;
      }
    }
    if (sawThreeColRows) {
      return out;
    }

    for (final match in anchorRegex.allMatches(resp.body)) {
      if (out.length >= limit) {
        break;
      }
      final rawHref = _cleanXmlText(match.group(1)).trim();
      final resolved = baseUri.resolve(rawHref);
      final normalizedUrl = _upgradeTrustedHttps(resolved.toString());
      final checkedUri = Uri.tryParse(normalizedUrl);
      if (checkedUri == null || checkedUri.scheme != 'https') {
        continue;
      }
      if (!_isFdaApprovalDetailPath(checkedUri.path) ||
          !seen.add(normalizedUrl)) {
        continue;
      }
      final title = _cleanXmlText(match.group(2));
      if (title.length < 15) {
        continue;
      }
      // Fetch detail article page so Stage 3..6 see actual clinical summary and date.
      var sourceText = title;
      DateTime? pubDate;
      var detailOk = false;
      String? detailWarn;
      try {
        final detailResp = await safeHttp.getText(
          checkedUri,
          enforceSourceCharCap: false,
        );
        if (detailResp.statusCode >= 200 && detailResp.statusCode < 300) {
          final metaDate = RegExp(
            r'<meta[^>]+(?:name|property)="(?:dcterms\.created|article:published_time|date|DC\.date\.issued)"[^>]+content="([^"]+)"',
            caseSensitive: false,
          ).firstMatch(detailResp.body)?.group(1);
          final timeTag = RegExp(
            r'<time[^>]+datetime="([^"]+)"',
            caseSensitive: false,
          ).firstMatch(detailResp.body)?.group(1);
          final onText = RegExp(
            r'\bOn\s+((?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2},\s+\d{4})\b',
            caseSensitive: false,
          ).firstMatch(detailResp.body)?.group(1);
          pubDate = _parseDateStrict(metaDate ?? timeTag ?? onText ?? '');
          final rawContent = _extractMainHtmlText(detailResp.body);
          if (rawContent.isNotEmpty) {
            detailOk = true;
            sourceText = rawContent;
          } else {
            detailWarn = 'empty detail body for $normalizedUrl';
          }
        } else {
          detailWarn = 'HTTP ${detailResp.statusCode} for $normalizedUrl';
        }
      } catch (e) {
        _appendSourceError(
          errors,
          source.id,
          'FDA detail fetch failed ($e for $normalizedUrl); skipped for retry.',
        );
        continue;
      }
      if (!detailOk || countWords(sourceText) < 100) {
        _appendSourceError(
          errors,
          source.id,
          'FDA detail fetch incomplete (${detailWarn ?? "under 100 words"} for $normalizedUrl); skipped for retry.',
        );
        continue;
      }
      if (!_withinLookback(pubDate, todayUtc, source.lookbackDays)) {
        continue;
      }
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(normalizedUrl)),
          stream: source.stream,
          sourceId: source.id,
          url: normalizedUrl,
          title: title,
          publishedOn: _isoDate(pubDate!),
          sourceText: _capSourceText(sourceText),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit,
        ),
      );
    }
    return out;
  }

  bool _isFdaApprovalDetailPath(String rawPath) {
    final pathLower = rawPath.toLowerCase();
    if (pathLower.endsWith(
      '/oncology-cancerhematologic-malignancies-approval-notifications',
    )) {
      return false;
    }
    const prefixes = [
      '/drugs/resources-information-approved-drugs/',
      '/drugs/cancer-approvals/',
    ];
    for (final prefix in prefixes) {
      if (pathLower.startsWith(prefix) &&
          pathLower.length > prefix.length + 4) {
        return true;
      }
    }
    return false;
  }

  Future<List<DiscoveredCandidate>> _discoverGovUk(
    SourceConfig source,
    int limit,
    DateTime todayUtc,
    Map<String, String> errors,
  ) async {
    final baseUri = Uri.parse(source.url);
    final uri = baseUri.queryParameters.containsKey('order')
        ? baseUri
        : baseUri.replace(
            queryParameters: {
              ...baseUri.queryParameters,
              'order': '-public_timestamp',
            },
          );
    final resp = await safeHttp.getText(uri);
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
      final pub = _parseDateStrict(
        (raw['public_timestamp'] as String? ?? '').trim(),
      );
      if (!_withinLookback(pub, todayUtc, source.lookbackDays)) {
        continue;
      }
      var combinedText = desc.isEmpty ? title : desc;
      String? detailWarn;
      try {
        final detailResp = await safeHttp.getText(
          Uri.parse(fullUrl),
          enforceSourceCharCap: false,
        );
        if (detailResp.statusCode >= 200 && detailResp.statusCode < 300) {
          String bodyText = '';
          if (detailResp.body.trimLeft().startsWith('{')) {
            final contentDecoded =
                jsonDecode(detailResp.body) as Map<String, Object?>;
            final details = contentDecoded['details'] as Map<Object?, Object?>?;
            bodyText = _cleanXmlText(details?['body'] as String?);
          } else {
            bodyText = _extractMainHtmlText(detailResp.body);
          }
          if (bodyText.isNotEmpty) {
            combinedText = (desc.isNotEmpty && !bodyText.contains(desc))
                ? '$desc $bodyText'
                : bodyText;
          } else {
            detailWarn = 'empty detail body for $fullUrl';
          }
        } else {
          detailWarn = 'HTTP ${detailResp.statusCode} for $fullUrl';
        }
      } catch (e) {
        detailWarn = '$e for $fullUrl';
      }
      if (detailWarn != null && countWords(combinedText) < 100) {
        _appendSourceError(
          errors,
          source.id,
          'GOV.UK detail fetch incomplete ($detailWarn)',
        );
      }
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(fullUrl)),
          stream: source.stream,
          sourceId: source.id,
          url: fullUrl,
          title: title,
          publishedOn: _isoDate(pub!),
          sourceText: _capSourceText(combinedText),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit,
        ),
      );
    }
    return out;
  }

  Future<SafeHttpResponse> _getNcbiResponse(Uri uri) async {
    if (_lastNcbiRequestAt != null && ncbiSpacing > Duration.zero) {
      final elapsed = DateTime.now().difference(_lastNcbiRequestAt!);
      if (elapsed < ncbiSpacing) {
        await Future<void>.delayed(ncbiSpacing - elapsed);
      }
    }
    _lastNcbiRequestAt = DateTime.now();
    var resp = await safeHttp.getText(uri);
    if (resp.statusCode == 429) {
      if (ncbiRetryDelay > Duration.zero) {
        await Future<void>.delayed(ncbiRetryDelay);
      }
      _lastNcbiRequestAt = DateTime.now();
      resp = await safeHttp.getText(uri);
    }
    return resp;
  }

  Future<List<DiscoveredCandidate>> _discoverNcbi(
    SourceConfig source,
    int limit,
    DateTime todayUtc,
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
    final searchResp = await _getNcbiResponse(searchUri);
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
    final fetchResp = await _getNcbiResponse(fetchUri);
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
      final pubDate = _extractPubMedDate(block);
      final url = 'https://pubmed.ncbi.nlm.nih.gov/$pmid/';
      final body = abstractText.isEmpty ? title : abstractText;
      if (title.isEmpty ||
          !_withinLookback(pubDate, todayUtc, source.lookbackDays)) {
        continue;
      }
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: title,
          publishedOn: _isoDate(pubDate!),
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
    DateTime todayUtc,
  ) async {
    final minDate = _isoDate(
      todayUtc.subtract(Duration(days: source.lookbackDays)),
    );
    final maxDate = _isoDate(todayUtc);
    final baseQuery = source.query ?? 'OPEN_ACCESS:y AND cancer';
    final rangedQuery = '($baseQuery) AND FIRST_PDATE:[$minDate TO $maxDate]';
    final uri = Uri.parse(source.url).replace(
      queryParameters: {
        'format': 'json',
        'pageSize': '$limit',
        'resultType': 'core',
        'sort': 'FIRST_PDATE_D desc',
        'query': rangedQuery,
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
      final pubDate = _parseDateStrict(
        (raw['firstPublicationDate'] as String? ?? '').trim(),
      );
      if (!_withinLookback(pubDate, todayUtc, source.lookbackDays)) {
        continue;
      }
      final abstractText = (raw['abstractText'] as String? ?? title).trim();
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: _cleanXmlText(title),
          publishedOn: _isoDate(pubDate!),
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
    DateTime todayUtc,
  ) async {
    final uri = Uri.parse(source.url).replace(
      queryParameters: {
        'format': 'json',
        'pageSize': '$limit',
        'query.term': 'cancer',
        'aggFilters': 'results:with,phase:3',
        'sort': 'ResultsFirstPostDate:desc',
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
      final firstResultsStruct =
          statusMod?['resultsFirstPostDateStruct'] as Map<Object?, Object?>?;
      final lastUpdateStruct =
          statusMod?['lastUpdatePostDateStruct'] as Map<Object?, Object?>?;
      final dateStr =
          (firstResultsStruct?['date'] as String?) ??
          (lastUpdateStruct?['date'] as String?) ??
          '';
      final pubDate = _parseDateStrict(dateStr);
      if (!_withinLookback(pubDate, todayUtc, source.lookbackDays)) {
        continue;
      }
      final summaryBase = (descMod?['briefSummary'] as String? ?? title).trim();
      final outcomeSummary = _extractPrimaryOutcomes(raw['resultsSection']);
      final summary = outcomeSummary.isEmpty
          ? summaryBase
          : '$summaryBase Primary outcomes: $outcomeSummary';
      final status = statusMod?['overallStatus'] as String?;
      final url = 'https://clinicaltrials.gov/study/$nctId';
      out.add(
        DiscoveredCandidate(
          clusterKey: await sha256Hex(utf8.encode(url)),
          stream: source.stream,
          sourceId: source.id,
          url: url,
          title: title,
          publishedOn: _isoDate(pubDate!),
          sourceText: _capSourceText(summary),
          licenseTier: source.licenseTier,
          sourceCredit: source.credit.isNotEmpty ? source.credit : 'Trial details from ClinicalTrials.gov record, summarized by Chairside.',
          trialStatus: status,
        ),
      );
    }
    return out;
  }

  String _extractPrimaryOutcomes(Object? resultsSectionRaw) {
    if (resultsSectionRaw is! Map<Object?, Object?>) return '';
    final mod = resultsSectionRaw['outcomeMeasuresModule'];
    if (mod is! Map<Object?, Object?>) return '';
    final rawMeasures = mod['outcomeMeasures'];
    if (rawMeasures is! List<Object?> || rawMeasures.isEmpty) return '';
    final typedMeasures = rawMeasures.whereType<Map<Object?, Object?>>().toList(
      growable: false,
    );
    final primaries = typedMeasures
        .where((m) => (m['type'] as String? ?? '').toUpperCase() == 'PRIMARY')
        .toList(growable: false);
    final selected = (primaries.isNotEmpty ? primaries : typedMeasures)
        .take(2)
        .toList(growable: false);
    final parts = <String>[];
    for (final m in selected) {
      final mTitle = (m['title'] as String? ?? '').trim();
      final mTime = (m['timeFrame'] as String? ?? '').trim();
      final mDesc = (m['description'] as String? ?? '').trim();
      final unit = (m['unitOfMeasure'] as String? ?? '').trim();
      final groupTitles = <String, String>{};
      final rawGroups = m['groups'];
      if (rawGroups is List<Object?>) {
        for (final g in rawGroups.whereType<Map<Object?, Object?>>()) {
          final gid = (g['id'] as String? ?? '').trim();
          final gt = (g['title'] as String? ?? '').trim();
          if (gid.isNotEmpty && gt.isNotEmpty) {
            groupTitles[gid] = gt;
          }
        }
      }
      final measurements = <String>[];
      final rawClasses = m['classes'];
      if (rawClasses is List<Object?>) {
        for (final cls in rawClasses.whereType<Map<Object?, Object?>>()) {
          final cats = cls['categories'];
          if (cats is! List<Object?>) continue;
          for (final cat in cats.whereType<Map<Object?, Object?>>()) {
            final ms = cat['measurements'];
            if (ms is! List<Object?>) continue;
            for (final mv in ms.whereType<Map<Object?, Object?>>()) {
              final val = (mv['value'] as String? ?? '').trim();
              if (val.isEmpty) continue;
              final gid = (mv['groupId'] as String? ?? '').trim();
              final gName = groupTitles[gid];
              measurements.add(
                gName != null && gName.isNotEmpty
                    ? '$gName: $val${unit.isNotEmpty ? " $unit" : ""}'
                    : '$val${unit.isNotEmpty ? " $unit" : ""}',
              );
              if (measurements.length >= 4) break;
            }
            if (measurements.length >= 4) break;
          }
          if (measurements.length >= 4) break;
        }
      }
      final pieces = <String>[
        if (mTitle.isNotEmpty) mTitle,
        if (mTime.isNotEmpty) '($mTime)',
        if (mDesc.isNotEmpty) mDesc,
        if (measurements.isNotEmpty) measurements.join('; '),
      ];
      if (pieces.isNotEmpty) {
        parts.add(pieces.join(' '));
      }
    }
    return parts.join(' | ');
  }

  String _upgradeTrustedHttps(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return rawUrl.trim();
    if (uri.scheme.toLowerCase() == 'http' &&
        _trustedHttpUpgradeHosts.contains(uri.host.toLowerCase())) {
      return uri.replace(scheme: 'https').toString();
    }
    return uri.toString();
  }

  bool _withinLookback(DateTime? pubDate, DateTime todayUtc, int lookbackDays) {
    if (pubDate == null) return false;
    final utc = pubDate.toUtc();
    if (utc.isAfter(todayUtc.add(const Duration(days: 1)))) return false;
    return todayUtc.difference(utc).inDays <= lookbackDays;
  }

  DateTime? _extractPubMedDate(String articleXml) {
    // Prefer PubMedPubDate with PubStatus="entrez" or "pubmed" (exact indexing date).
    for (final status in const ['entrez', 'pubmed']) {
      final blockMatch = RegExp(
        '<PubMedPubDate[^>]*PubStatus="$status"[^>]*>([\\s\\S]*?)</PubMedPubDate>',
        caseSensitive: false,
      ).firstMatch(articleXml);
      if (blockMatch != null) {
        final parsed = _parseXmlYmd(blockMatch.group(1)!);
        if (parsed != null) return parsed;
      }
    }
    final pubDateBlock = RegExp(
      r'<PubDate[^>]*>([\s\S]*?)</PubDate>',
      caseSensitive: false,
    ).firstMatch(articleXml)?.group(1);
    if (pubDateBlock != null) {
      final parsed = _parseXmlYmd(pubDateBlock);
      if (parsed != null) return parsed;
      final medline = _cleanXmlText(
        RegExp(
          r'<MedlineDate[^>]*>([\s\S]*?)</MedlineDate>',
          caseSensitive: false,
        ).firstMatch(pubDateBlock)?.group(1),
      );
      if (medline.isNotEmpty) {
        return _parseDateStrict(medline);
      }
    }
    return null;
  }

  DateTime? _parseXmlYmd(String xmlBlock) {
    final yearStr = _cleanXmlText(
      RegExp(
        r'<Year[^>]*>(\d{4})</Year>',
        caseSensitive: false,
      ).firstMatch(xmlBlock)?.group(1),
    );
    if (yearStr.isEmpty) return null;
    final year = int.tryParse(yearStr);
    if (year == null) return null;
    final monthStr = _cleanXmlText(
      RegExp(
        r'<Month[^>]*>([A-Za-z0-9]+)</Month>',
        caseSensitive: false,
      ).firstMatch(xmlBlock)?.group(1),
    );
    final dayStr = _cleanXmlText(
      RegExp(
        r'<Day[^>]*>(\d{1,2})</Day>',
        caseSensitive: false,
      ).firstMatch(xmlBlock)?.group(1),
    );
    final month =
        int.tryParse(monthStr) ?? _monthMap[monthStr.toLowerCase()] ?? 1;
    final day = int.tryParse(dayStr) ?? 1;
    return DateTime.utc(year, month.clamp(1, 12), day.clamp(1, 28));
  }

  DateTime? _parseDateStrict(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final isoMatch = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b').firstMatch(text);
    if (isoMatch != null) {
      final y = int.tryParse(isoMatch.group(1)!);
      final m = int.tryParse(isoMatch.group(2)!);
      final d = int.tryParse(isoMatch.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime.utc(y, m, d);
      }
    }
    // US slash date: e.g. "12/28/2026"
    final slashMatch = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$')
        .firstMatch(text);
    if (slashMatch != null) {
      final m = int.tryParse(slashMatch.group(1)!);
      final d = int.tryParse(slashMatch.group(2)!);
      final y = int.tryParse(slashMatch.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime.utc(y, m, d);
      }
    }
    // RFC-2822: e.g. "Mon, 28 Dec 2026 06:00:00 GMT" or "28 Dec 2026"
    final rfcMatch = RegExp(r'\b(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})\b')
        .firstMatch(text);
    if (rfcMatch != null) {
      final d = int.tryParse(rfcMatch.group(1)!);
      final m = _monthMap[rfcMatch.group(2)!.toLowerCase()];
      final y = int.tryParse(rfcMatch.group(3)!);
      if (y != null && m != null && d != null && d >= 1 && d <= 31) {
        return DateTime.utc(y, m, d);
      }
    }
    // US Month-Day-Year: e.g. "Dec 28, 2026" or "December 28, 2026"
    final mdyMatch = RegExp(r'\b([A-Za-z]{3,9})\s+(\d{1,2}),?\s+(\d{4})\b')
        .firstMatch(text);
    if (mdyMatch != null) {
      final m = _monthMap[mdyMatch.group(1)!.toLowerCase()];
      final d = int.tryParse(mdyMatch.group(2)!);
      final y = int.tryParse(mdyMatch.group(3)!);
      if (y != null && m != null && d != null && d >= 1 && d <= 31) {
        return DateTime.utc(y, m, d);
      }
    }
    final parsed = DateTime.tryParse(text);
    if (parsed != null) {
      return parsed.toUtc();
    }
    return null;
  }

  static const Set<String> _genericFdaSubjects = {
    'cancer',
    'oncology',
    'breast cancer',
    'lung cancer',
    'patients',
    'adults',
  };

  bool _isDuplicateFdaApproval(
    DiscoveredCandidate press,
    DiscoveredCandidate approval,
  ) {
    if (press.url == approval.url) {
      return true;
    }
    final normPressTitle = _normalizeAlphaNum(press.title);
    final normApprovalTitle = _normalizeAlphaNum(approval.title);
    if (normPressTitle.isNotEmpty && normPressTitle == normApprovalTitle) {
      return true;
    }
    final approvalSubject = _extractFdaSubject(approval.title);
    if (_subjectMatchesTitle(approvalSubject, normPressTitle)) {
      return true;
    }
    final pressDate = _parseDateStrict(press.publishedOn);
    final approvalDate = _parseDateStrict(approval.publishedOn);
    if (pressDate != null && approvalDate != null) {
      final dayDiff =
          DateTime.utc(pressDate.year, pressDate.month, pressDate.day)
              .difference(
                DateTime.utc(
                  approvalDate.year,
                  approvalDate.month,
                  approvalDate.day,
                ),
              )
              .inDays
              .abs();
      if (dayDiff <= 1 &&
          _subjectMatchesTitle(
            approvalSubject,
            _normalizeAlphaNum(press.sourceText),
          )) {
        return true;
      }
    }
    final pressSubject = _extractFdaSubject(press.title);
    if (_subjectMatchesTitle(pressSubject, normApprovalTitle)) {
      return true;
    }
    return false;
  }

  bool _subjectMatchesTitle(String subject, String normalizedTitle) {
    if (subject.length < 4 || normalizedTitle.isEmpty) {
      return false;
    }
    if (RegExp(r'\b' + RegExp.escape(subject) + r'\b')
        .hasMatch(normalizedTitle)) {
      return true;
    }
    final bioSuffixMatch = RegExp(r'^([a-z0-9]{6,})\s+[a-z]{4}$')
        .firstMatch(subject);
    if (bioSuffixMatch != null) {
      final stem = bioSuffixMatch.group(1)!;
      if (RegExp(r'\b' + RegExp.escape(stem) + r'\b')
          .hasMatch(normalizedTitle)) {
        return true;
      }
    }
    return false;
  }

  String _extractFdaSubject(String rawTitle) {
    var text = rawTitle.toLowerCase().trim();
    text = text.replaceFirst(
      RegExp(
        r'^(?:u\.?s\.?\s+)?fda\s+(?:(?:approves|approved|expands\s+approval\s+of|grants\s+(?:accelerated\s+|traditional\s+|regular\s+)?approval\s+(?:to|for))\s+)?(?:(?:first|new|novel|oral|targeted)\s+)*',
      ),
      '',
    );
    text = text.replaceAll(RegExp(r'\([^)]*\)'), ' ');
    final splitMatch = RegExp(r'\s+(?:for|in|to\s+treat|with|plus)\b')
        .firstMatch(text);
    if (splitMatch != null) {
      text = text.substring(0, splitMatch.start);
    }
    text = _normalizeAlphaNum(text);
    text = text.replaceFirst(
      RegExp(r'^(?:therapy|treatment|drug|agent|regimen|combination)\s+'),
      '',
    );
    text = text.trim();
    if (_genericFdaSubjects.contains(text)) {
      return '';
    }
    return text;
  }

  String _normalizeAlphaNum(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  String _extractMainHtmlText(String html) {
    final mainMatch = RegExp(
      r'<main\b[^>]*>([\s\S]*?)</main>',
      caseSensitive: false,
    ).firstMatch(html);
    final articleMatch = mainMatch == null
        ? RegExp(
            r'<article\b[^>]*>([\s\S]*?)</article>',
            caseSensitive: false,
          ).firstMatch(html)
        : null;
    final bodyMatch = (mainMatch == null && articleMatch == null)
        ? RegExp(
            r'<body\b[^>]*>([\s\S]*?)</body>',
            caseSensitive: false,
          ).firstMatch(html)
        : null;
    var raw = (mainMatch ?? articleMatch ?? bodyMatch)?.group(1);
    if (raw == null || raw.isEmpty) {
      return '';
    }
    if (bodyMatch != null) {
      raw = raw
          .replaceAll(
            RegExp(r'<nav\b[^>]*>[\s\S]*?</nav>', caseSensitive: false),
            ' ',
          )
          .replaceAll(
            RegExp(r'<header\b[^>]*>[\s\S]*?</header>', caseSensitive: false),
            ' ',
          )
          .replaceAll(
            RegExp(r'<footer\b[^>]*>[\s\S]*?</footer>', caseSensitive: false),
            ' ',
          )
          .replaceAll(
            RegExp(r'<aside\b[^>]*>[\s\S]*?</aside>', caseSensitive: false),
            ' ',
          );
    }
    final stripped = raw
        .replaceAll(
          RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false),
          ' ',
        )
        .replaceAll(
          RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false),
          ' ',
        )
        .replaceAll(
          RegExp(r'<noscript\b[^>]*>[\s\S]*?</noscript>', caseSensitive: false),
          ' ',
        );
    return _cleanXmlText(stripped);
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
    var text = raw
        .replaceAll(RegExp(r'<!\[CDATA\['), '')
        .replaceAll(RegExp(r'\]\]>'), '')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&middot;', '\u00B7');
    text = text.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) return ' ';
      return String.fromCharCode(code);
    });
    text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      if (code == null || code <= 0 || code > 0x10FFFF) return ' ';
      return String.fromCharCode(code);
    });
    text = text.replaceAllMapped(
      RegExp(r'(\d)\u00B7(\d)'),
      (m) => '${m.group(1)}.${m.group(2)}',
    );
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String _isoDate(DateTime utc) =>
      '${utc.year.toString().padLeft(4, '0')}-'
      '${utc.month.toString().padLeft(2, '0')}-'
      '${utc.day.toString().padLeft(2, '0')}';
}
