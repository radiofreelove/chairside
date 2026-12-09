// Chairside feed ingestion Edge Function.
//
// Protected by constant-time X-Chairside-Cron-Secret authentication (POST only).
// Implements RSS 2.0, Atom 1.0, RDF 1.0, PubMed E-utilities (esearch -> efetch
// XML with NCBI_API_KEY, tool=chairside, email, rate throttle + automatic Europe
// PMC fallback on 429/5xx), Europe PMC (SRC:MED + OPEN_ACCESS:Y + FIRST_PDATE
// range), openFDA Drug Approvals (/drug/drugsfda.json + /drug/label.json
// enrichment), openFDA Drug Shortages, FDA Oncology HTML tables, Health Canada
// NOC API, NICE Technology Appraisals HTML, and ClinicalTrials.gov v2 Phase 3
// results adapters. Enforces SSRF URL guarding, HTTP-200 Bot-Wall rejection,
// bounded concurrency (4 feeds at a time), prefilter, dedupe/authority
// clustering, TDM purge windows, and raw_candidates persistence.

import { jsonResponse, readEnv, verifyCronRequest } from "../_shared/edge_auth.ts";
import {
  classifySourceAuthority,
  dedupeForCandidate,
  type ExtractedStudyIds,
  extractPrimaryStudyIds,
  extractStudyIds,
  resolveClusterWinner,
  stripNonPrimarySections,
} from "../_shared/dedupe.ts";
import {
  countSubstantiveWords,
  isGeneralFeedItem,
  ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE,
  prefilter,
} from "../_shared/prefilter.ts";
import {
  createSupabaseAdminClient,
  type FetchLike,
  getSupabaseConfigFromEnv,
  type SupabaseAdminClient,
} from "../_shared/supabase_client.ts";
import { safeFetch, UnsafeUrlError } from "../_shared/url_guard.ts";

export type LicenseTier = "public_domain" | "open_access" | "restricted";

export interface SourceRecord {
  id: string;
  name: string;
  feed_url: string;
  source_kind:
    | "api"
    | "rss"
    | "atom"
    | "html"
    | "reference"
    | "pubmed_query"
    | "europe_pmc_query"
    | "gov_uk_search_api"
    | "pmc_oa_query";
  active?: boolean;
  is_general_feed?: boolean;
  is_guideline?: boolean;
  jurisdiction?: string | null;
  requires_primary_doi?: boolean | null;
  last_fetched_at?: string | null;
  last_attempted_at?: string | null;
  last_fetch_status?: string | null;
  last_fetch_error?: string | null;
  consecutive_failures?: number | null;
  config?: Record<string, unknown> | null;
}

export interface FeedItem {
  title: string;
  url: string;
  text: string;
  publishedAt?: string | null;
  externalId?: string | null;
  sourceId?: string;
  sourceName?: string;
  feedUrl?: string;
  sourceKind?: string;
  isGeneralFeed?: boolean;
  isGuideline?: boolean;
  jurisdiction?: string | null;
  isPublicDomain?: boolean;
  isOpenAccess?: boolean;
  licenseTier?: LicenseTier;
  extractedIds?: Partial<ExtractedStudyIds>;
}

export interface KeptCandidate extends FeedItem {
  dedupeKey: string;
  storyClusterKey: string;
  extractedIds: ExtractedStudyIds;
  authorityTier: string;
  authorityRank: number;
  suppressedByCluster: boolean;
  licenseTier: LicenseTier;
}

export interface IngestSummary {
  fetched: number;
  kept: number;
  dropped: number;
  suppressedDuplicates: number;
  dropReasons: Record<string, number>;
}

export class BotWallError extends Error {
  constructor(sourceUrl: string, detail: string) {
    super(`Bot-wall HTML detected for ${sourceUrl}: ${detail}`);
    this.name = "BotWallError";
  }
}

export class HttpStatusError extends Error {
  readonly status: number;
  readonly url: string;

  constructor(url: string, status: number) {
    super(`HTTP ${status} fetching ${url}`);
    this.name = "HttpStatusError";
    this.status = status;
    this.url = url;
  }
}

const NAMED_ENTITIES: Record<string, string> = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
  nbsp: " ",
  ndash: "-",
  mdash: "-",
  minus: "-",
  lsquo: "'",
  rsquo: "'",
  ldquo: '"',
  rdquo: '"',
  ge: ">=",
  le: "<=",
  plusmn: "±",
  times: "×",
  micro: "µ",
  alpha: "α",
  beta: "β",
  gamma: "γ",
  delta: "δ",
  deg: "°",
  sup2: "²",
  sup3: "³",
  middot: "·",
  hellip: "...",
  thinsp: " ",
  ensp: " ",
  emsp: " ",
};

const PUBLIC_DOMAIN_HOST_SUFFIXES = [
  "fda.gov",
  "cancer.gov",
  "clinicaltrials.gov",
  "ema.europa.eu",
  "gov.uk",
  "nice.org.uk",
  "canada.ca",
  "cdc.gov",
];

// Trusted regulatory, public-health, and medical society hosts whose legacy
// RSS/Atom feeds sometimes emit http:// item links that serve over https://.
export const HTTPS_UPGRADEABLE_HOSTS = new Set<string>([
  "www.fda.gov",
  "fda.gov",
  "www.accessdata.fda.gov",
  "www.cancer.gov",
  "cancer.gov",
  "www.ema.europa.eu",
  "ema.europa.eu",
  "www.gov.uk",
  "gov.uk",
  "recalls-rappels.canada.ca",
  "health-products.canada.ca",
  "www.canada.ca",
  "www.esmo.org",
  "esmo.org",
  "mascc.org",
  "www.mascc.org",
]);

// Trusted regulatory, public-health, and society hosts eligible for bounded
// detail-page HTML enrichment (regulatory/public-health prose or society DOI
// discovery only).
export const DETAIL_ENRICHABLE_HOSTS = new Set<string>([
  "www.fda.gov",
  "fda.gov",
  "www.cancer.gov",
  "cancer.gov",
  "www.ema.europa.eu",
  "ema.europa.eu",
  "www.gov.uk",
  "gov.uk",
  "recalls-rappels.canada.ca",
  "www.esmo.org",
  "esmo.org",
  "mascc.org",
  "www.mascc.org",
]);

const ONCOLOGY_DRUG_OR_SHORTAGE_RE =
  /\b(?:oncology|antineoplastic|cytotoxic|alkylating|platinum|vinca|taxane|anthracycline|antimetabolite|immunomodulat|cisplatin|carboplatin|oxaliplatin|methotrexate|fluorouracil|5-fu|cyclophosphamide|doxorubicin|paclitaxel|docetaxel|vinblastine|vincristine|etoposide|irinotecan|gemcitabine|capecitabine|temozolomide|fludarabine|azacitidine|decitabine|bortezomib|lenalidomide|filgrastim|pegfilgrastim|ondansetron|granisetron|aprepitant|leucovorin|mesna|dexrazoxane|bleomycin|dacarbazine|mitomycin|melphalan|busulfan|rituximab|trastuzumab|pembrolizumab|nivolumab|durvalumab|atezolizumab)\b/i;

const PERMISSIVE_OA_LICENSE_RE =
  /(?:creativecommons\.org\/licenses\/by(?:-sa)?(?:\/|$)|creativecommons\.org\/publicdomain\/|\bcc[ -]?by(?:-sa)?\b|\bcc[ -]?0\b|\bpublic\s+domain\b)/i;
const RESTRICTIVE_CC_MODIFIER_RE =
  /\bby[ -]?(?:nc|nd)\b|\b(?:nc|nd)\b|[-/](?:nc|nd)(?:\b|[-/]|$)|\bnon[ -]?commercial\b|\bno[ -]?deriv(?:ative)?s?\b/i;

export function isPermissiveOpenAccessLicense(
  license: string | null | undefined,
): boolean {
  const normalized = (license ?? "").trim().replace(/\s+/g, " ");
  if (!normalized) return false;
  if (RESTRICTIVE_CC_MODIFIER_RE.test(normalized)) return false;
  return PERMISSIVE_OA_LICENSE_RE.test(normalized);
}

export function isPublicDomainUrl(rawUrl: string): boolean {
  try {
    const hostname = new URL(rawUrl).hostname.toLowerCase().replace(
      /^www\./,
      "",
    );
    return PUBLIC_DOMAIN_HOST_SUFFIXES.some((suffix) =>
      hostname === suffix || hostname.endsWith(`.${suffix}`)
    );
  } catch {
    return false;
  }
}

export function computeLicenseTier(
  candidate: Pick<
    FeedItem,
    "url" | "isPublicDomain" | "isOpenAccess" | "licenseTier"
  >,
): LicenseTier {
  if (candidate.licenseTier) return candidate.licenseTier;
  if (candidate.isPublicDomain === true || isPublicDomainUrl(candidate.url)) {
    return "public_domain";
  }
  if (candidate.isOpenAccess === true) {
    return "open_access";
  }
  return "restricted";
}

export function computeRawTextPurgeAfter(
  candidate: Pick<
    FeedItem,
    "url" | "isPublicDomain" | "isOpenAccess" | "licenseTier"
  >,
  fetchedAt: Date,
): string | null {
  const tier = computeLicenseTier(candidate);
  if (tier === "public_domain" || tier === "open_access") {
    return null;
  }
  return new Date(fetchedAt.getTime() + 14 * 86_400_000).toISOString();
}

export function decodeHtmlEntities(input: string): string {
  // Decode character references in up to two passes, including double-escaped
  // entities common in RSS feeds (e.g. &amp;amp; -> &).
  let current = input;
  for (let pass = 0; pass < 2; pass += 1) {
    const next = current.replace(
      /&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z0-9]+);/g,
      (full, entity: string) => {
        if (entity.startsWith("#x") || entity.startsWith("#X")) {
          const code = Number.parseInt(entity.slice(2), 16);
          return Number.isFinite(code) && code > 0 && code <= 0x10ffff
            ? String.fromCodePoint(code)
            : full;
        }
        if (entity.startsWith("#")) {
          const code = Number.parseInt(entity.slice(1), 10);
          return Number.isFinite(code) && code > 0 && code <= 0x10ffff
            ? String.fromCodePoint(code)
            : full;
        }
        return NAMED_ENTITIES[entity.toLowerCase()] ?? full;
      },
    );
    if (next === current) break;
    current = next;
  }
  return current;
}

export function unwrapCdata(input: string): string {
  return input.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1");
}

const ENTITY_ENCODED_HTML_WRAPPER_RE =
  /&lt;\/?(?:p|div|span|br|ul|ol|li|strong|em|b|i|u|h[1-6]|table|thead|tbody|tr|td|th|img|blockquote|section|article|header|footer|hr)(?:\s+[^&<>]*)?\s*\/?&gt;|&lt;a\s+href=[^&<>]*&gt;|&lt;\/a&gt;/gi;

export function stripHtml(input: string): string {
  // CRITICAL: Strip script/style/comments and HTML/XML tags BEFORE decoding
  // entities so clinical inequalities (e.g. "p &lt; 0.0001 ... &gt;= 65")
  // are never turned into "< ... >" and deleted by the tag-stripping regex.
  const withoutTags = unwrapCdata(input)
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ")
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ")
    .replace(/<!--[\s\S]*?-->/g, " ")
    .replace(/<\/?[a-zA-Z][^>]*>/g, " ")
    .replace(ENTITY_ENCODED_HTML_WRAPPER_RE, " ");

  return decodeHtmlEntities(withoutTags)
    .replace(/\s+/g, " ")
    .trim();
}

export function parseDateToIso(raw: string | null | undefined): string | null {
  if (!raw) return null;
  const cleaned = stripHtml(raw).trim();
  if (!cleaned) return null;
  const parsed = new Date(cleaned);
  return Number.isNaN(parsed.getTime()) ? null : parsed.toISOString();
}

function extractTagValue(block: string, tagPatterns: string[]): string {
  for (const tag of tagPatterns) {
    const escaped = tag.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const re = new RegExp(
      `<${escaped}(?:\\s+(?:[^>"']|"[^"]*"|'[^']*')*[^/])?\\s*>([\\s\\S]*?)<\\/${escaped}>`,
      "gi",
    );
    for (const match of block.matchAll(re)) {
      if (match[1]) {
        const unwrapped = unwrapCdata(match[1]).trim();
        if (unwrapped.length > 0) {
          return match[1];
        }
      }
    }
  }
  return "";
}

function extractAttr(tagHtml: string, attrName: string): string | null {
  const re = new RegExp(
    `\\b${attrName}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`,
    "i",
  );
  const match = tagHtml.match(re);
  return match ? (match[1] ?? match[2] ?? null) : null;
}

const BOT_WALL_MARKER_RE =
  /(?:cf-browser-verification|cdn-cgi\/challenge-platform|__cf_chl_|challenge-form|just a moment\.\.\.|attention required!|verify you are human|checking your browser before accessing|enable javascript and cookies to continue|<title[^>]*>\s*(?:just a moment|attention required|access denied|security check)\b)/i;

export function isHtmlBotWall(
  body: string,
  contentType: string | null,
  expected: "xml" | "json" | "html",
): boolean {
  const ct = (contentType ?? "").toLowerCase();
  const trimmed = body.trim();
  const head = trimmed.slice(0, 4096).toLowerCase();

  if (BOT_WALL_MARKER_RE.test(head)) {
    return true;
  }

  if (expected === "html") {
    if (
      /^(?:<!doctype\s+html|<html\b)[\s\S]{0,600}<title[^>]*>\s*access denied\s*<\/title>/i
        .test(head)
    ) {
      return true;
    }
    return false;
  }

  if (expected === "json") {
    if (ct.includes("text/html") || ct.includes("application/xhtml+xml")) {
      return true;
    }
    if (/^(?:<\?xml\b[\s\S]{0,300})?(?:<!doctype\s+html|<html\b|<head\b)/i.test(head)) {
      return true;
    }
    if (!trimmed.startsWith("{") && !trimmed.startsWith("[")) {
      return /<html|cloudflare|cf-browser-verification|just a moment|attention required|access denied/i
        .test(head);
    }
    return false;
  }

  // expected === "xml"
  const isXhtmlOrHtml =
    /^(?:<\?xml\b[\s\S]{0,300})?(?:<!doctype\s+html|<html\b|<head\b)/i.test(
      trimmed,
    ) ||
    /xmlns\s*=\s*["']http:\/\/www\.w3\.org\/1999\/xhtml["']/i.test(head);
  if (isXhtmlOrHtml) {
    return true;
  }

  const looksLikeFeedOrXml =
    /^<(?:rss|feed|rdf:rdf|pubmedarticleset|pmc-articleset|esearchresult|esummaryresult)\b/i
      .test(trimmed) ||
    /^<!doctype\s+pmc-articleset\b/i.test(trimmed) ||
    (/^<\?xml\b/i.test(trimmed) &&
      /<(?:rss|feed|rdf:rdf|pubmedarticleset|pmc-articleset|esearchresult|esummaryresult)\b/i
        .test(head));

  if (
    (ct.includes("text/html") || ct.includes("application/xhtml+xml")) &&
    !looksLikeFeedOrXml
  ) {
    return true;
  }
  if (!looksLikeFeedOrXml && /<(?:html|body|head)\b|access denied/i.test(head)) {
    return true;
  }
  return false;
}

export function normalizeTrustedFeedUrl(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return "";
  try {
    const parsed = new URL(trimmed);
    if (
      parsed.protocol === "http:" &&
      HTTPS_UPGRADEABLE_HOSTS.has(parsed.hostname.toLowerCase())
    ) {
      parsed.protocol = "https:";
      return parsed.toString();
    }
    return trimmed;
  } catch {
    return trimmed;
  }
}

function isHttpsUrlString(raw: string): boolean {
  try {
    return new URL(raw).protocol === "https:";
  } catch {
    return false;
  }
}

export function resolveEmaEparAuthorizationDate(input: {
  url: string;
  title: string;
  text: string;
}): string | null {
  let isEmaHost = false;
  try {
    const hostname = new URL(input.url).hostname.toLowerCase();
    isEmaHost = hostname === "ema.europa.eu" ||
      hostname.endsWith(".ema.europa.eu");
  } catch {
    isEmaHost = false;
  }

  const combined = `${input.title} ${input.text}`;
  const isEmaEpar = isEmaHost ||
    /European\s+public\s+assessment\s+report\s*\(\s*EPAR\s*\)/i.test(combined);
  if (!isEmaEpar) return null;

  const match = combined.match(
    /\bDate\s+of\s+authori[sz]ation\s*:\s*(?:(\d{1,2})\/(\d{1,2})\/(\d{4})|(\d{4})-(\d{2})-(\d{2}))\b/i,
  );
  if (!match) return null;

  let year: number;
  let month: number;
  let day: number;
  if (match[1] && match[2] && match[3]) {
    day = Number.parseInt(match[1], 10);
    month = Number.parseInt(match[2], 10);
    year = Number.parseInt(match[3], 10);
  } else {
    year = Number.parseInt(match[4], 10);
    month = Number.parseInt(match[5], 10);
    day = Number.parseInt(match[6], 10);
  }

  if (
    !Number.isFinite(year) ||
    !Number.isFinite(month) ||
    !Number.isFinite(day) ||
    month < 1 ||
    month > 12 ||
    day < 1 ||
    day > 31
  ) {
    return null;
  }

  const dt = new Date(Date.UTC(year, month - 1, day));
  if (
    dt.getUTCFullYear() !== year ||
    dt.getUTCMonth() !== month - 1 ||
    dt.getUTCDate() !== day
  ) {
    return null;
  }

  return dt.toISOString();
}

export function parseRssItems(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const blocks = xml.split(/<item(?:\s[^>]*)?>/i).slice(1);
  for (const rawBlock of blocks) {
    const block = rawBlock.split(/<\/item>/i)[0] ?? rawBlock;
    const title = stripHtml(extractTagValue(block, ["title"]));

    const linkValue = normalizeTrustedFeedUrl(
      decodeHtmlEntities(
        unwrapCdata(extractTagValue(block, ["link"])),
      ),
    );

    const guidMatch = block.match(/<guid\b([^>]*)>([\s\S]*?)<\/guid>/i);
    const guidAttrs = guidMatch?.[1] ?? "";
    const guidRawValue = guidMatch
      ? decodeHtmlEntities(unwrapCdata(guidMatch[2])).trim()
      : "";
    const guidNormalizedUrl = normalizeTrustedFeedUrl(guidRawValue);
    const isPermaLink = extractAttr(guidAttrs, "isPermaLink")?.trim()
      .toLowerCase();

    let url = "";
    if (linkValue && isHttpsUrlString(linkValue)) {
      url = linkValue;
    } else if (
      isPermaLink === "true" &&
      guidNormalizedUrl &&
      isHttpsUrlString(guidNormalizedUrl)
    ) {
      url = guidNormalizedUrl;
    }

    const desc = stripHtml(
      extractTagValue(block, ["content:encoded", "description", "summary"]),
    );
    const pubDate = parseDateToIso(
      extractTagValue(block, ["pubDate", "dc:date", "published", "updated"]),
    );
    const guid = stripHtml(guidRawValue) || null;

    if (title && url) {
      const itemText = desc || title;
      const publishedAt =
        resolveEmaEparAuthorizationDate({ url, title, text: itemText }) ??
          pubDate;
      items.push({
        title,
        url,
        text: itemText,
        publishedAt,
        externalId: guid,
      });
    }
  }
  return items;
}

export function parseAtomEntries(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const blocks = xml.split(/<entry(?:\s[^>]*)?>/i).slice(1);
  for (const rawBlock of blocks) {
    const block = rawBlock.split(/<\/entry>/i)[0] ?? rawBlock;
    const title = stripHtml(extractTagValue(block, ["title"]));

    let url = "";
    const linkTags = block.match(/<link\b[^>]*>/gi) ?? [];
    for (const tag of linkTags) {
      const rel = (extractAttr(tag, "rel") ?? "alternate").toLowerCase();
      const href = extractAttr(tag, "href");
      const candidate = href
        ? normalizeTrustedFeedUrl(decodeHtmlEntities(href))
        : "";
      if (candidate && isHttpsUrlString(candidate) && rel === "alternate") {
        url = candidate;
        break;
      }
      if (candidate && isHttpsUrlString(candidate) && !url) {
        url = candidate;
      }
    }
    if (!url) {
      const tagLink = normalizeTrustedFeedUrl(
        decodeHtmlEntities(
          unwrapCdata(extractTagValue(block, ["link"])),
        ),
      );
      if (tagLink && isHttpsUrlString(tagLink)) {
        url = tagLink;
      }
    }

    const text = stripHtml(extractTagValue(block, ["content", "summary"]));
    const rawPublishedAt = parseDateToIso(
      extractTagValue(block, ["published", "updated", "dc:date"]),
    );
    const entryId = stripHtml(extractTagValue(block, ["id"])) || null;

    if (title && url) {
      const itemText = text || title;
      const publishedAt =
        resolveEmaEparAuthorizationDate({ url, title, text: itemText }) ??
          rawPublishedAt;
      items.push({
        title,
        url,
        text: itemText,
        publishedAt,
        externalId: entryId,
      });
    }
  }
  return items;
}

export function parseRdfItems(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const itemMatches = xml.matchAll(/<item\b([^>]*)>([\s\S]*?)<\/item>/gi);
  for (const match of itemMatches) {
    const attrs = match[1] ?? "";
    const block = match[2] ?? "";
    const title = stripHtml(extractTagValue(block, ["title"]));
    const linkValue = decodeHtmlEntities(
      unwrapCdata(extractTagValue(block, ["link"])),
    ).trim();
    const rdfAbout = decodeHtmlEntities(
      extractAttr(attrs, "rdf:about") ?? "",
    ).trim();
    const candidateUrl = normalizeTrustedFeedUrl(linkValue || rdfAbout);
    const url = isHttpsUrlString(candidateUrl) ? candidateUrl : "";
    const description = stripHtml(
      extractTagValue(block, ["description", "content:encoded"]),
    );
    const dcIdentifier = stripHtml(
      extractTagValue(block, ["dc:identifier", "prism:doi"]),
    );
    const combinedText = [description, dcIdentifier].filter(Boolean).join(" ")
      .trim();
    const rawPublishedAt = parseDateToIso(
      extractTagValue(block, ["dc:date", "prism:publicationDate", "pubDate"]),
    );

    if (title && url) {
      const itemText = combinedText || title;
      const publishedAt =
        resolveEmaEparAuthorizationDate({ url, title, text: itemText }) ??
          rawPublishedAt;
      items.push({
        title,
        url,
        text: itemText,
        publishedAt,
        externalId: dcIdentifier || url,
      });
    }
  }
  return items;
}

export function parseFeedXml(xml: string): FeedItem[] {
  const head = xml.slice(0, 1500).toLowerCase();
  if (head.includes("<rdf:rdf") || /<item\b[^>]*\brdf:about\s*=/i.test(xml)) {
    return parseRdfItems(xml);
  }
  if (head.includes("<feed") && /<entry[\s>]/i.test(xml)) {
    return parseAtomEntries(xml);
  }
  return parseRssItems(xml);
}

const MONTH_MAP: Record<string, string> = {
  jan: "01",
  feb: "02",
  mar: "03",
  apr: "04",
  may: "05",
  jun: "06",
  jul: "07",
  aug: "08",
  sep: "09",
  oct: "10",
  nov: "11",
  dec: "12",
};

function parseBoundedPubmedDateBlock(block: string): string | null {
  const yMatch = block.match(/<Year>\s*(\d{4})\s*<\/Year>/i);
  if (!yMatch) return null;
  const y = yMatch[1];
  const mMatch = block.match(/<Month>\s*([^<\s]+)\s*<\/Month>/i);
  const mRaw = (mMatch?.[1] ?? "01").trim().toLowerCase();
  const m = /^\d+$/.test(mRaw)
    ? mRaw.padStart(2, "0")
    : (MONTH_MAP[mRaw.slice(0, 3)] ?? "01");
  const dMatch = block.match(/<Day>\s*(\d{1,2})\s*<\/Day>/i);
  const d = (dMatch?.[1] ?? "01").padStart(2, "0");
  const iso = `${y}-${m}-${d}T00:00:00.000Z`;
  return Number.isNaN(new Date(iso).getTime()) ? null : iso;
}

export function parsePubmedDate(articleXml: string): string | null {
  const cleanXml = articleXml.replace(
    /<ReferenceList\b[^>]*>[\s\S]*?<\/ReferenceList>/gi,
    "",
  );

  // 1. Check bounded <ArticleDate> blocks (preferring DateType="Electronic").
  const articleDateBlocks = [
    ...cleanXml.matchAll(/<ArticleDate\b([^>]*)>([\s\S]*?)<\/ArticleDate>/gi),
  ];
  const electronicBlock = articleDateBlocks.find((m) =>
    extractAttr(m[1] ?? "", "DateType")?.toLowerCase() === "electronic"
  );
  if (electronicBlock) {
    const parsed = parseBoundedPubmedDateBlock(electronicBlock[2] ?? "");
    if (parsed) return parsed;
  }
  for (const match of articleDateBlocks) {
    const parsed = parseBoundedPubmedDateBlock(match[2] ?? "");
    if (parsed) return parsed;
  }

  // 2. Check bounded <PubMedPubDate> blocks (epublish > pubmed > entrez > medline).
  const pubMedPubDateBlocks = [
    ...cleanXml.matchAll(
      /<PubMedPubDate\b([^>]*)>([\s\S]*?)<\/PubMedPubDate>/gi,
    ),
  ];
  for (const preferredStatus of ["epublish", "pubmed", "entrez", "medline"]) {
    const match = pubMedPubDateBlocks.find((m) =>
      extractAttr(m[1] ?? "", "PubStatus")?.toLowerCase() === preferredStatus
    );
    if (match) {
      const parsed = parseBoundedPubmedDateBlock(match[2] ?? "");
      if (parsed) return parsed;
    }
  }
  for (const match of pubMedPubDateBlocks) {
    const parsed = parseBoundedPubmedDateBlock(match[2] ?? "");
    if (parsed) return parsed;
  }

  // 3. Fallback to bounded <PubDate> inside <JournalIssue>.
  for (
    const match of cleanXml.matchAll(/<PubDate\b[^>]*>([\s\S]*?)<\/PubDate>/gi)
  ) {
    const parsed = parseBoundedPubmedDateBlock(match[1] ?? "");
    if (parsed) return parsed;
  }

  return null;
}

function extractArticleDoiFromPubmed(articleNoRefs: string): string {
  const pubmedData =
    articleNoRefs.match(/<PubmedData\b[^>]*>([\s\S]*?)<\/PubmedData>/i)?.[1] ??
      "";
  if (pubmedData) {
    const articleIdList = pubmedData.match(
      /<ArticleIdList\b[^>]*>([\s\S]*?)<\/ArticleIdList>/i,
    )?.[1] ?? "";
    const doiMatch = articleIdList.match(
      /<ArticleId\b[^>]*\bIdType\s*=\s*["']doi["'][^>]*>([\s\S]*?)<\/ArticleId>/i,
    );
    if (doiMatch?.[1]) {
      return stripHtml(doiMatch[1]);
    }
  }

  const headerOrArticle =
    articleNoRefs.match(/<ArticleHeader\b[^>]*>([\s\S]*?)<\/ArticleHeader>/i)
      ?.[1] ??
    articleNoRefs.match(/<Article\b[^>]*>([\s\S]*?)<\/Article>/i)?.[1] ??
    "";
  if (headerOrArticle) {
    const elocMatch = headerOrArticle.match(
      /<ELocationID\b[^>]*\bEIdType\s*=\s*["']doi["'][^>]*>([\s\S]*?)<\/ELocationID>/i,
    );
    if (elocMatch?.[1]) {
      return stripHtml(elocMatch[1]);
    }
    const headerIdMatch = headerOrArticle.match(
      /<ArticleId\b[^>]*\bIdType\s*=\s*["']doi["'][^>]*>([\s\S]*?)<\/ArticleId>/i,
    );
    if (headerIdMatch?.[1]) {
      return stripHtml(headerIdMatch[1]);
    }
  }

  return "";
}

export function parsePubmedEfetchXml(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const articles = xml.split(/<PubmedArticle(?:\s[^>]*)?>/i).slice(1);
  for (const rawArticle of articles) {
    const article = rawArticle.split(/<\/PubmedArticle>/i)[0] ?? rawArticle;
    const articleNoRefs = article.replace(
      /<ReferenceList\b[^>]*>[\s\S]*?<\/ReferenceList>/gi,
      "",
    );

    const pmid = stripHtml(
      articleNoRefs.match(/<PMID[^>]*>(\d+)<\/PMID>/i)?.[1] ?? "",
    );
    const title = stripHtml(extractTagValue(articleNoRefs, ["ArticleTitle"]));
    if (!pmid || !title) continue;

    const abstractParts: string[] = [];
    for (
      const match of articleNoRefs.matchAll(
        /<AbstractText\b([^>]*)>([\s\S]*?)<\/AbstractText>/gi,
      )
    ) {
      const label = extractAttr(match[1] ?? "", "Label");
      const content = stripHtml(match[2] ?? "");
      if (content) {
        abstractParts.push(label ? `${label}: ${content}` : content);
      }
    }

    const journal = stripHtml(
      extractTagValue(articleNoRefs, ["ISOAbbreviation", "Title"]),
    );
    const doi = extractArticleDoiFromPubmed(articleNoRefs);
    const pubTypes = [
      ...articleNoRefs.matchAll(
        /<PublicationType[^>]*>([\s\S]*?)<\/PublicationType>/gi,
      ),
    ].map((m) => stripHtml(m[1] ?? ""));
    const ncts = [
      ...articleNoRefs.matchAll(
        /<AccessionNumber[^>]*>(NCT\d{8})<\/AccessionNumber>/gi,
      ),
    ].map((m) => m[1].toUpperCase());

    const metadataBits = [
      journal ? `Journal: ${journal}.` : "",
      pubTypes.length ? `Publication type: ${pubTypes.join(", ")}.` : "",
      `PMID: ${pmid}.`,
      doi ? `DOI: ${doi}.` : "",
      ncts.length ? `ClinicalTrials.gov: ${ncts.join(", ")}.` : "",
    ].filter(Boolean);

    const text = [...abstractParts, ...metadataBits].join(" ").trim();
    const isGuideline = pubTypes.some((pt) => /guideline/i.test(pt));

    items.push({
      title,
      url: `https://pubmed.ncbi.nlm.nih.gov/${pmid}/`,
      text: text || title,
      publishedAt: parsePubmedDate(articleNoRefs),
      externalId: pmid,
      isGuideline,
    });
  }
  return items;
}

export interface NcbiRateLimiter {
  schedule<T>(
    hasApiKey: boolean,
    fn: () => Promise<T>,
    sleepFn?: (ms: number) => Promise<void>,
  ): Promise<T>;
  reset(): void;
}

export const NCBI_MIN_SPACING_NO_KEY_MS = 380;
export const NCBI_MIN_SPACING_WITH_KEY_MS = 125;

const defaultSleep = (ms: number) =>
  new Promise<void>((resolve) => setTimeout(resolve, ms));

export function createNcbiRateLimiter(
  nowMsFn: () => number = () => Date.now(),
): NcbiRateLimiter {
  let tail: Promise<void> = Promise.resolve();
  let lastRequestAtMs = 0;

  return {
    schedule<T>(
      hasApiKey: boolean,
      fn: () => Promise<T>,
      sleepFn: (ms: number) => Promise<void> = defaultSleep,
    ): Promise<T> {
      const minSpacingMs = hasApiKey
        ? NCBI_MIN_SPACING_WITH_KEY_MS
        : NCBI_MIN_SPACING_NO_KEY_MS;
      const run = tail.then(async () => {
        if (lastRequestAtMs > 0) {
          const elapsed = nowMsFn() - lastRequestAtMs;
          const waitMs = minSpacingMs - elapsed;
          if (waitMs > 0) {
            await sleepFn(waitMs);
          }
        }
        lastRequestAtMs = nowMsFn();
        return await fn();
      });
      tail = run.then(() => {}, () => {});
      return run;
    },
    reset() {
      tail = Promise.resolve();
      lastRequestAtMs = 0;
    },
  };
}

export const defaultNcbiRateLimiter = createNcbiRateLimiter();

export function resetNcbiRateLimiter(): void {
  defaultNcbiRateLimiter.reset();
}

export interface AdapterOptions {
  fetchImpl?: FetchLike;
  ncbiApiKey?: string;
  ncbiEmail?: string;
  sleepFn?: (ms: number) => Promise<void>;
  ncbiRateLimiter?: NcbiRateLimiter;
  now?: Date;
}

export async function fetchWithTimeout(
  url: string,
  expected: "xml" | "json" | "html",
  fetchImpl: FetchLike = fetch,
  timeoutMs = 15000,
): Promise<string> {
  const acceptHeader = expected === "json"
    ? "application/json, text/plain;q=0.9"
    : expected === "html"
    ? "text/html, application/xhtml+xml;q=0.9"
    : "application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9";

  const res = await safeFetch(
    url,
    {
      method: "GET",
      headers: {
        Accept: acceptHeader,
        "User-Agent": "ChairsideIngest/1.0 (+https://readchairside.com)",
      },
    },
    { fetchImpl, maxRedirects: 3, timeoutMs },
  );

  if (!res.ok) {
    await res.body?.cancel?.().catch(() => {});
    throw new HttpStatusError(url, res.status);
  }

  const body = await res.text();
  if (isHtmlBotWall(body, res.headers.get("content-type"), expected)) {
    throw new BotWallError(url, "Received HTML bot-wall/challenge payload");
  }
  return body;
}

export function translatePubmedTermToEuropePmcQuery(term: string): string {
  const cleaned = term
    .replace(/\s*AND\s*\(\s*publisher\[sb\]\s+OR\s+inprocess\[sb\]\s*\)/gi, "")
    .replace(/\(\s*publisher\[sb\]\s+OR\s+inprocess\[sb\]\s*\)\s*AND\s*/gi, "")
    .replace(/("[^"]+"|[^\s()]+)\[ta\]/gi, "JOURNAL:$1")
    .replace(/"([^"\/]+)(?:\/[^"]+)?"\[MeSH\]/gi, 'MESH:"$1"')
    .replace(/([^\s()"]+)\[MeSH\]/gi, "MESH:$1")
    .replace(/("[^"]+"|[^\s()]+)\[pt\]/gi, "PUB_TYPE:$1")
    .replace(/("[^"]+"|[^\s()]+)\[ti\]/gi, "TITLE:$1")
    .replace(/("[^"]+"|[^\s()]+)\[tiab\]/gi, "TITLE_ABS:$1")
    .replace(/\s+/g, " ")
    .trim();

  return cleaned || "Neoplasms";
}

function applyNcbiEsearchConfigParams(
  esearchUrl: URL,
  config: Record<string, unknown> | null | undefined,
  defaultRetmax: string,
): void {
  const rawReldate = config?.reldate ?? config?.reldate_days;
  const reldateNum = typeof rawReldate === "number"
    ? rawReldate
    : typeof rawReldate === "string"
    ? Number.parseInt(rawReldate, 10)
    : NaN;
  if (
    !esearchUrl.searchParams.has("reldate") &&
    Number.isFinite(reldateNum) &&
    reldateNum > 0
  ) {
    esearchUrl.searchParams.set("reldate", String(Math.floor(reldateNum)));
  }

  const configDatetype = typeof config?.datetype === "string"
    ? config.datetype.trim()
    : "";
  if (!esearchUrl.searchParams.has("datetype")) {
    if (configDatetype) {
      esearchUrl.searchParams.set("datetype", configDatetype);
    } else if (esearchUrl.searchParams.has("reldate")) {
      esearchUrl.searchParams.set("datetype", "edat");
    }
  }

  if (!esearchUrl.searchParams.has("retmax")) {
    const rawRetmax = config?.retmax;
    const retmaxVal = typeof rawRetmax === "number" && rawRetmax > 0
      ? String(Math.floor(rawRetmax))
      : typeof rawRetmax === "string" && /^\d+$/.test(rawRetmax.trim())
      ? rawRetmax.trim()
      : defaultRetmax;
    esearchUrl.searchParams.set("retmax", retmaxVal);
  }
}

function parsePmcArticleDate(articleMeta: string): string | null {
  const pubDateBlocks = [
    ...articleMeta.matchAll(/<pub-date\b([^>]*)>([\s\S]*?)<\/pub-date>/gi),
  ];
  const preferredOrder = ["epub", "electronic", "pub", "collection"];
  for (const preferred of preferredOrder) {
    const match = pubDateBlocks.find((m) => {
      const attrs = m[1] ?? "";
      const pubType = extractAttr(attrs, "pub-type")?.toLowerCase() ?? "";
      const dateType = extractAttr(attrs, "date-type")?.toLowerCase() ?? "";
      const pubFmt = extractAttr(attrs, "publication-format")?.toLowerCase() ??
        "";
      return pubType === preferred || dateType === preferred ||
        pubFmt === preferred;
    });
    if (match) {
      const parsed = parseBoundedPubmedDateBlock(match[2] ?? "");
      if (parsed) return parsed;
    }
  }
  for (const match of pubDateBlocks) {
    const parsed = parseBoundedPubmedDateBlock(match[2] ?? "");
    if (parsed) return parsed;
  }
  return null;
}

export function extractPmcLicenseTier(
  articleMeta: string,
): { isOpenAccess: boolean; licenseTier: LicenseTier } {
  const permissionsBlocks = [
    ...articleMeta.matchAll(
      /<permissions\b[^>]*>([\s\S]*?)<\/permissions>/gi,
    ),
  ].map((m) => m[1] ?? "");
  const searchRegions = permissionsBlocks.length > 0
    ? permissionsBlocks
    : [articleMeta];

  const licenseMatches: Array<{ attrs: string; body: string }> = [];
  for (const region of searchRegions) {
    for (
      const match of region.matchAll(
        /<license\b([^>]*?)(?:\/>|>([\s\S]*?)<\/license>)/gi,
      )
    ) {
      licenseMatches.push({
        attrs: match[1] ?? "",
        body: match[2] ?? "",
      });
    }
  }

  if (licenseMatches.length === 0) {
    return { isOpenAccess: false, licenseTier: "restricted" };
  }

  let foundPermissive = false;
  for (const lic of licenseMatches) {
    const attrHrefs = [
      ...lic.attrs.matchAll(
        /(?:xlink:)?href\s*=\s*(?:"([^"]*)"|'([^']*)')/gi,
      ),
    ].map((m) => decodeHtmlEntities(m[1] ?? m[2] ?? "").trim());
    const innerHrefs = [
      ...lic.body.matchAll(
        /(?:xlink:)?href\s*=\s*(?:"([^"]*)"|'([^']*)')/gi,
      ),
    ].map((m) => decodeHtmlEntities(m[1] ?? m[2] ?? "").trim());
    const licenseText = stripHtml(lic.body);

    const signal = [...attrHrefs, ...innerHrefs, licenseText]
      .filter(Boolean)
      .join(" ")
      .replace(/\s+/g, " ")
      .trim();

    if (!signal) continue;
    if (RESTRICTIVE_CC_MODIFIER_RE.test(signal)) {
      return { isOpenAccess: false, licenseTier: "restricted" };
    }
    if (isPermissiveOpenAccessLicense(signal)) {
      foundPermissive = true;
    }
  }

  return foundPermissive
    ? { isOpenAccess: true, licenseTier: "open_access" }
    : { isOpenAccess: false, licenseTier: "restricted" };
}

export function parsePmcEfetchXml(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const articles = xml.split(/<article(?:\s[^>]*)?>/i).slice(1);
  for (const rawArticle of articles) {
    const article = rawArticle.split(/<\/article>/i)[0] ?? rawArticle;
    const articleNoRefs = article
      .replace(/<back\b[^>]*>[\s\S]*?<\/back>/gi, "")
      .replace(/<ref-list\b[^>]*>[\s\S]*?<\/ref-list>/gi, "");

    const front = articleNoRefs.match(/<front\b[^>]*>([\s\S]*?)<\/front>/i)
      ?.[1] ?? articleNoRefs;
    const articleMeta = front.match(
      /<article-meta\b[^>]*>([\s\S]*?)<\/article-meta>/i,
    )?.[1] ?? front;

    const pmcRaw = stripHtml(
      articleMeta.match(
        /<article-id\b[^>]*\bpub-id-type\s*=\s*["'](?:pmc|pmcid)["'][^>]*>([\s\S]*?)<\/article-id>/i,
      )?.[1] ?? "",
    );
    const pmcDigits = pmcRaw.replace(/^PMC/i, "").trim();
    const pmcid = /^\d+$/.test(pmcDigits) ? `PMC${pmcDigits}` : "";

    const pmidRaw = stripHtml(
      articleMeta.match(
        /<article-id\b[^>]*\bpub-id-type\s*=\s*["']pmid["'][^>]*>([\s\S]*?)<\/article-id>/i,
      )?.[1] ?? "",
    );
    const pmid = /^\d+$/.test(pmidRaw) ? pmidRaw : "";

    const doi = stripHtml(
      articleMeta.match(
        /<article-id\b[^>]*\bpub-id-type\s*=\s*["']doi["'][^>]*>([\s\S]*?)<\/article-id>/i,
      )?.[1] ?? "",
    );

    const title = stripHtml(
      extractTagValue(articleMeta, ["article-title", "title"]),
    );
    if (!title || (!pmcid && !pmid && !doi)) continue;

    const journal = stripHtml(
      extractTagValue(front, ["journal-title"]) ||
        (front.match(
          /<journal-id\b[^>]*\bjournal-id-type\s*=\s*["']nlm-ta["'][^>]*>([\s\S]*?)<\/journal-id>/i,
        )?.[1] ?? ""),
    );

    const abstractText = stripHtml(extractTagValue(articleMeta, ["abstract"]));
    const bodyPreview = stripHtml(
      (articleNoRefs.match(/<body\b[^>]*>([\s\S]*?)<\/body>/i)?.[1] ?? "")
        .slice(0, 6000),
    );
    const nctIds = extractStudyIds(
      `${articleMeta} ${bodyPreview.slice(0, 3000)}`,
    ).nct_ids;

    const url = pmcid
      ? `https://pmc.ncbi.nlm.nih.gov/articles/${pmcid}/`
      : pmid
      ? `https://pubmed.ncbi.nlm.nih.gov/${pmid}/`
      : `https://doi.org/${doi}`;

    const metadataBits = [
      journal ? `Journal: ${journal}.` : "",
      pmcid ? `PMCID: ${pmcid}.` : "",
      pmid ? `PMID: ${pmid}.` : "",
      doi ? `DOI: ${doi}.` : "",
      nctIds.length ? `ClinicalTrials.gov: ${nctIds.join(", ")}.` : "",
    ].filter(Boolean);

    const primaryBody = abstractText || truncateSection(bodyPreview, 2000);
    const text = [primaryBody, ...metadataBits].filter(Boolean).join(" ")
      .trim();
    const license = extractPmcLicenseTier(articleMeta);

    items.push({
      title,
      url,
      text: text || title,
      publishedAt: parsePmcArticleDate(articleMeta),
      externalId: pmcid || pmid || doi || null,
      isGuideline: /\bguideline\b/i.test(title),
      isPublicDomain: false,
      isOpenAccess: license.isOpenAccess,
      licenseTier: license.licenseTier,
    });
  }
  return items;
}

const DEFAULT_PMC_OA_LICENSE_FILTER =
  '("cc by license"[Filter] OR "cc0 license"[Filter])';

export function buildDefaultPmcOaTerm(
  config: Record<string, unknown> | null | undefined,
): string {
  if (typeof config?.term === "string" && config.term.trim()) {
    return config.term.trim();
  }
  const journals = Array.isArray(config?.journals)
    ? (config.journals as unknown[])
      .filter((j): j is string => typeof j === "string" && j.trim().length > 0)
      .map((j) => `"${j.trim()}"[Journal]`)
    : [];
  const licenseFilter = typeof config?.license_filter === "string" &&
      config.license_filter.trim()
    ? config.license_filter.trim()
    : DEFAULT_PMC_OA_LICENSE_FILTER;
  const topicClause =
    '(cancer[Title] OR carcinoma[Title] OR oncology[Title] OR tumor[Title] OR tumour[Title] OR leukemia[Title] OR lymphoma[Title] OR myeloma[Title] OR melanoma[Title] OR chemotherapy[Title] OR immunotherapy[Title] OR "supportive care"[Title] OR palliative[Title]) AND (randomized[Abstract] OR randomised[Abstract] OR "phase 2"[Abstract] OR "phase II"[Abstract] OR "phase 3"[Abstract] OR "phase III"[Abstract] OR "clinical trial"[Abstract] OR guideline[Title])';
  const parts = [
    journals.length > 0 ? `(${journals.join(" OR ")})` : "",
    licenseFilter,
    topicClause,
  ].filter(Boolean);
  return parts.join(" AND ");
}

export async function fetchPmcOaQuery(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const sleepFn = options.sleepFn ?? defaultSleep;
  const ncbiRateLimiter = options.ncbiRateLimiter ?? defaultNcbiRateLimiter;
  const apiKey = options.ncbiApiKey ?? readEnv("NCBI_API_KEY");
  const email = options.ncbiEmail ?? readEnv("NCBI_CONTACT_EMAIL") ??
    "editorial@readchairside.com";

  const esearchUrl = new URL(source.feed_url);
  esearchUrl.searchParams.set("db", "pmc");
  esearchUrl.searchParams.set("retmode", "json");
  if (
    !esearchUrl.searchParams.has("sort") &&
    typeof source.config?.sort === "string" &&
    source.config.sort.trim()
  ) {
    esearchUrl.searchParams.set("sort", source.config.sort.trim());
  }
  if (!esearchUrl.searchParams.has("term")) {
    esearchUrl.searchParams.set("term", buildDefaultPmcOaTerm(source.config));
  }
  applyNcbiEsearchConfigParams(esearchUrl, source.config, "15");
  esearchUrl.searchParams.set("tool", "chairside");
  esearchUrl.searchParams.set("email", email);
  if (apiKey) {
    esearchUrl.searchParams.set("api_key", apiKey);
  }

  const searchJsonRaw = await ncbiRateLimiter.schedule(
    Boolean(apiKey),
    () => fetchWithTimeout(esearchUrl.toString(), "json", fetchImpl),
    sleepFn,
  );
  const searchJson = JSON.parse(searchJsonRaw) as {
    esearchresult?: { idlist?: string[] };
  };
  const ids = (searchJson.esearchresult?.idlist ?? [])
    .map((id) => id.replace(/^PMC/i, "").trim())
    .filter((id) => /^\d+$/.test(id));
  if (ids.length === 0) return [];

  const efetchUrl = new URL(
    "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi",
  );
  efetchUrl.searchParams.set("db", "pmc");
  efetchUrl.searchParams.set("id", ids.join(","));
  efetchUrl.searchParams.set("retmode", "xml");
  efetchUrl.searchParams.set("tool", "chairside");
  efetchUrl.searchParams.set("email", email);
  if (apiKey) {
    efetchUrl.searchParams.set("api_key", apiKey);
  }

  const efetchXml = await ncbiRateLimiter.schedule(
    Boolean(apiKey),
    () => fetchWithTimeout(efetchUrl.toString(), "xml", fetchImpl),
    sleepFn,
  );

  return parsePmcEfetchXml(efetchXml).map((item) => {
    const licenseTier: LicenseTier = item.licenseTier ??
      (item.isOpenAccess === true ? "open_access" : "restricted");
    const isOpenAccess = licenseTier === "open_access" &&
      item.isOpenAccess === true;
    return {
      ...item,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: source.source_kind,
      isGeneralFeed: source.is_general_feed ?? false,
      jurisdiction: source.jurisdiction ?? "GLOBAL_TRIAL",
      isPublicDomain: false,
      isOpenAccess,
      licenseTier,
    };
  });
}

export async function lookupPermissiveOpenAccessPmids(
  pmids: string[],
  fetchImpl: FetchLike = fetch,
): Promise<Set<string>> {
  const cleanPmids = Array.from(
    new Set(
      pmids
        .map((id) => id.trim())
        .filter((id) => /^\d+$/.test(id)),
    ),
  ).slice(0, 25);
  const openAccessPmids = new Set<string>();
  if (cleanPmids.length === 0) return openAccessPmids;

  const query = `SRC:MED AND (${
    cleanPmids.map((id) => `EXT_ID:${id}`).join(" OR ")
  })`;
  const url =
    `https://www.ebi.ac.uk/europepmc/webservices/rest/search?synonym=FALSE&format=json&resultType=core&pageSize=25&query=${
      encodeURIComponent(query)
    }`;

  try {
    const raw = await fetchWithTimeout(url, "json", fetchImpl);
    const parsed = JSON.parse(raw) as {
      resultList?: {
        result?: Array<{
          pmid?: string;
          id?: string;
          source?: string;
          license?: string;
        }>;
      };
    };
    for (const rec of parsed.resultList?.result ?? []) {
      const recPmid = (
        rec.pmid ?? (rec.source === "MED" ? rec.id : "") ?? ""
      ).trim();
      if (recPmid && isPermissiveOpenAccessLicense(rec.license)) {
        openAccessPmids.add(recPmid);
      }
    }
  } catch {
    // Non-fatal: PubMed ingestion must proceed even if Europe PMC lookup fails or times out.
  }
  return openAccessPmids;
}

export async function fetchPubmedQuery(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const initialUrl = new URL(source.feed_url);
  if (
    source.source_kind === "pmc_oa_query" ||
    source.config?.db === "pmc" ||
    source.config?.adapter === "pmc_oa_query" ||
    initialUrl.searchParams.get("db")?.toLowerCase() === "pmc"
  ) {
    return await fetchPmcOaQuery(source, options);
  }

  const fetchImpl = options.fetchImpl ?? fetch;
  const sleepFn = options.sleepFn ?? defaultSleep;
  const ncbiRateLimiter = options.ncbiRateLimiter ?? defaultNcbiRateLimiter;
  const apiKey = options.ncbiApiKey ?? readEnv("NCBI_API_KEY");
  const email = options.ncbiEmail ?? readEnv("NCBI_CONTACT_EMAIL") ??
    "editorial@readchairside.com";

  const esearchUrl = new URL(source.feed_url);
  esearchUrl.searchParams.set("db", "pubmed");
  esearchUrl.searchParams.set("retmode", "json");
  if (!esearchUrl.searchParams.has("sort")) {
    esearchUrl.searchParams.set("sort", "pub_date");
  }
  applyNcbiEsearchConfigParams(esearchUrl, source.config, "25");
  esearchUrl.searchParams.set("tool", "chairside");
  esearchUrl.searchParams.set("email", email);
  if (apiKey) {
    esearchUrl.searchParams.set("api_key", apiKey);
  }

  try {
    const searchJsonRaw = await ncbiRateLimiter.schedule(
      Boolean(apiKey),
      () => fetchWithTimeout(esearchUrl.toString(), "json", fetchImpl),
      sleepFn,
    );
    const searchJson = JSON.parse(searchJsonRaw) as {
      esearchresult?: { idlist?: string[] };
    };
    const ids = (searchJson.esearchresult?.idlist ?? []).filter((id) =>
      /^\d+$/.test(id)
    );
    if (ids.length === 0) return [];

    const efetchUrl = new URL(
      "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi",
    );
    efetchUrl.searchParams.set("db", "pubmed");
    efetchUrl.searchParams.set("id", ids.join(","));
    efetchUrl.searchParams.set("retmode", "xml");
    efetchUrl.searchParams.set("tool", "chairside");
    efetchUrl.searchParams.set("email", email);
    if (apiKey) {
      efetchUrl.searchParams.set("api_key", apiKey);
    }

    const efetchXml = await ncbiRateLimiter.schedule(
      Boolean(apiKey),
      () => fetchWithTimeout(efetchUrl.toString(), "xml", fetchImpl),
      sleepFn,
    );
    const parsedItems = parsePubmedEfetchXml(efetchXml);
    if (parsedItems.length === 0) return [];

    const openAccessPmids = await lookupPermissiveOpenAccessPmids(
      parsedItems.map((item) => item.externalId ?? ""),
      fetchImpl,
    );

    return parsedItems.map((item) => {
      const isPermissiveOa = Boolean(
        item.externalId && openAccessPmids.has(item.externalId),
      );
      return {
        ...item,
        sourceId: source.id,
        sourceName: source.name,
        feedUrl: source.feed_url,
        sourceKind: source.source_kind,
        isGeneralFeed: source.is_general_feed ?? false,
        jurisdiction: source.jurisdiction ?? "GLOBAL_TRIAL",
        isPublicDomain: false,
        isOpenAccess: isPermissiveOa,
        licenseTier: isPermissiveOa ? "open_access" : "restricted",
      };
    });
  } catch (err) {
    if (
      err instanceof HttpStatusError &&
      (err.status === 429 || (err.status >= 500 && err.status < 600))
    ) {
      const translated = translatePubmedTermToEuropePmcQuery(
        esearchUrl.searchParams.get("term") ?? "Neoplasms",
      );
      const fallbackSource: SourceRecord = {
        ...source,
        feed_url:
          `https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=${encodeURIComponent(translated)}`,
        source_kind: "europe_pmc_query",
      };
      const items = await fetchEuropePmcQuery(fallbackSource, options);
      return items.map((item) => ({
        ...item,
        sourceId: source.id,
        sourceName: source.name,
        feedUrl: source.feed_url,
        sourceKind: source.source_kind,
        jurisdiction: source.jurisdiction ?? "GLOBAL_TRIAL",
      }));
    }
    throw err;
  }
}

interface EuropePmcRecord {
  pmid?: string;
  doi?: string;
  title?: string;
  abstractText?: string;
  journalTitle?: string;
  firstPublicationDate?: string;
  isOpenAccess?: string;
  license?: string;
  pubTypeList?: { pubType?: string[] };
}

export function parseEuropePmcResponse(jsonRaw: string): FeedItem[] {
  const parsed = JSON.parse(jsonRaw) as {
    resultList?: { result?: EuropePmcRecord[] };
  };
  const records = parsed.resultList?.result ?? [];

  // Always sort deterministically in code by firstPublicationDate desc, then PMID desc.
  const sorted = [...records].sort((a, b) => {
    const dateA = a.firstPublicationDate ?? "";
    const dateB = b.firstPublicationDate ?? "";
    if (dateA !== dateB) return dateB.localeCompare(dateA);
    return Number(b.pmid ?? "0") - Number(a.pmid ?? "0");
  });

  const items: FeedItem[] = [];
  for (const rec of sorted) {
    const pmid = rec.pmid?.trim();
    const doi = rec.doi?.trim();
    const title = stripHtml(rec.title ?? "");
    if (!title || (!pmid && !doi)) continue;

    const url = pmid
      ? `https://pubmed.ncbi.nlm.nih.gov/${pmid}/`
      : `https://doi.org/${doi}`;
    const pubTypes = rec.pubTypeList?.pubType ?? [];
    const text = [
      stripHtml(rec.abstractText ?? ""),
      rec.journalTitle ? `Journal: ${rec.journalTitle}.` : "",
      pubTypes.length ? `Publication type: ${pubTypes.join(", ")}.` : "",
      pmid ? `PMID: ${pmid}.` : "",
      doi ? `DOI: ${doi}.` : "",
    ]
      .filter(Boolean)
      .join(" ")
      .trim();

    const permissiveOpenAccess = isPermissiveOpenAccessLicense(rec.license);
    items.push({
      title,
      url,
      text: text || title,
      publishedAt: parseDateToIso(rec.firstPublicationDate),
      externalId: pmid ?? doi ?? null,
      isGuideline: pubTypes.some((pt) => /guideline/i.test(pt)),
      isPublicDomain: false,
      isOpenAccess: permissiveOpenAccess,
      licenseTier: permissiveOpenAccess ? "open_access" : "restricted",
    });
  }
  return items;
}

const DEFAULT_EUROPE_PMC_ONCOLOGY_QUERY =
  '(MESH:"Neoplasms" OR TITLE_ABS:(cancer OR carcinoma OR lymphoma OR leukemia OR myeloma OR melanoma OR sarcoma OR "supportive care")) AND (TITLE_ABS:("phase 3" OR "phase III" OR "phase 2" OR "phase II" OR randomized OR randomised) OR PUB_TYPE:"Randomized Controlled Trial" OR PUB_TYPE:"Practice Guideline")';

export async function fetchEuropePmcQuery(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const now = options.now ?? new Date();
  const lookbackDays = source.is_guideline ? 90 : 30;
  const startDate = new Date(now.getTime() - lookbackDays * 86_400_000)
    .toISOString()
    .slice(0, 10);
  const endDate = now.toISOString().slice(0, 10);

  const url = new URL(source.feed_url);
  const configQuery = typeof source.config?.query === "string" &&
      source.config.query.trim()
    ? source.config.query.trim()
    : "";
  let query = url.searchParams.get("query") ??
    (configQuery || DEFAULT_EUROPE_PMC_ONCOLOGY_QUERY);
  if (!/\bSRC:MED\b/i.test(query)) {
    query = `(${query}) AND SRC:MED`;
  }
  const configFilter = typeof source.config?.query_filter === "string"
    ? source.config.query_filter.trim()
    : "";

  if (configFilter && !query.toLowerCase().includes(configFilter.toLowerCase())) {
    query = `${query} AND ${configFilter}`;
  } else if (
    source.config?.open_access_only === true &&
    !/\bOPEN_ACCESS:Y\b/i.test(query)
  ) {
    query = `${query} AND OPEN_ACCESS:Y`;
  }

  if (!/\bFIRST_PDATE:/i.test(query)) {
    query = `${query} AND FIRST_PDATE:[${startDate} TO ${endDate}]`;
  }
  url.searchParams.set("query", query);
  url.searchParams.set("format", "json");
  if (!url.searchParams.has("synonym")) {
    const synonymConfig = source.config?.synonym;
    const synonymValue = typeof synonymConfig === "boolean"
      ? (synonymConfig ? "TRUE" : "FALSE")
      : typeof synonymConfig === "string" && synonymConfig.trim()
      ? synonymConfig.trim().toUpperCase()
      : "FALSE";
    url.searchParams.set("synonym", synonymValue);
  }
  url.searchParams.set(
    "resultType",
    typeof source.config?.result_type === "string"
      ? source.config.result_type
      : "core",
  );
  if (!url.searchParams.has("pageSize")) {
    const pageSize = typeof source.config?.page_size === "number"
      ? String(source.config.page_size)
      : "25";
    url.searchParams.set("pageSize", pageSize);
  }

  let raw = "";
  for (let attempt = 0; attempt < 2; attempt += 1) {
    try {
      raw = await fetchWithTimeout(url.toString(), "json", fetchImpl, 22000);
      break;
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      const isRetryable = attempt === 0 &&
        !(err instanceof UnsafeUrlError) &&
        ((err instanceof Error &&
          (err.name === "TimeoutError" || err.name === "AbortError")) ||
          /\b(?:timed\s*out|HTTP\s*5\d\d|ECONNRESET|ETIMEDOUT|fetch\s+failed)\b/i
            .test(msg));
      if (!isRetryable) throw err;
      if (options.sleepFn) {
        await options.sleepFn(1200);
      } else if (!options.fetchImpl) {
        await new Promise((r) => setTimeout(r, 1200));
      }
    }
  }
  return parseEuropePmcResponse(raw).map((item) => ({
    ...item,
    sourceId: source.id,
    sourceName: source.name,
    feedUrl: source.feed_url,
    sourceKind: source.source_kind,
    isGeneralFeed: source.is_general_feed ?? false,
    jurisdiction: source.jurisdiction ?? "GLOBAL_TRIAL",
  }));
}

interface OpenFdaSubmission {
  submission_type?: string;
  submission_number?: string;
  submission_status?: string;
  submission_status_date?: string;
  submission_class_code?: string;
  submission_class_code_description?: string;
}

interface OpenFdaLabelRecord {
  indications_and_usage?: string[];
  clinical_studies?: string[];
  boxed_warning?: string[];
  adverse_reactions?: string[];
  openfda?: {
    brand_name?: string[];
    generic_name?: string[];
    pharm_class_epc?: string[];
  };
}

function truncateSection(text: string, maxChars: number): string {
  const cleaned = stripHtml(text);
  if (cleaned.length <= maxChars) return cleaned;
  return `${cleaned.slice(0, maxChars).trim()}...`;
}

function isExcludedSubmissionClass(
  sub: OpenFdaSubmission,
  excludedCodes: string[],
): boolean {
  const code = (sub.submission_class_code ?? "").trim().toUpperCase();
  const desc = (sub.submission_class_code_description ?? "").trim()
    .toUpperCase();
  if (!code && !desc) return false;
  return excludedCodes.some((excl) => {
    const u = excl.toUpperCase();
    return code === u || desc.includes(u);
  });
}

function isQualifyingEfficacySubmission(
  sub: OpenFdaSubmission,
  allowedClasses: string[],
  excludedCodes: string[],
): boolean {
  if (sub.submission_status !== "AP" || !sub.submission_status_date) {
    return false;
  }
  const subType = (sub.submission_type ?? "").trim().toUpperCase();
  if (subType !== "ORIG" && subType !== "SUPPL") return false;
  if (subType === "ORIG") {
    return !isExcludedSubmissionClass(sub, excludedCodes);
  }

  // SUPPL: exclude labeling, CMC/manufacturing, REMS, etc.
  if (isExcludedSubmissionClass(sub, excludedCodes)) return false;

  const code = (sub.submission_class_code ?? "").trim().toUpperCase();
  const desc = (sub.submission_class_code_description ?? "").trim()
    .toUpperCase();
  if (!code && !desc) {
    // Allow minimal submission metadata when class code is omitted.
    return true;
  }

  if (/\b(?:EFFICACY|NEW\s+INDICATION|CLINICAL\s+DATA|BIOSIMILAR)\b/.test(`${code} ${desc}`)) {
    return true;
  }
  return allowedClasses.some((allowed) => {
    const u = allowed.toUpperCase();
    return code === u || desc.includes(u);
  });
}

export async function fetchOpenFdaApprovals(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const now = options.now ?? new Date();
  const url = new URL(source.feed_url);

  if (!url.searchParams.has("search")) {
    url.searchParams.set(
      "search",
      '(application_number:NDA* OR application_number:BLA*) AND submissions.submission_status:"AP" AND (submissions.submission_type:"ORIG" OR submissions.submission_type:"SUPPL")',
    );
  }
  if (!url.searchParams.has("sort")) {
    url.searchParams.set("sort", "submissions.submission_status_date:desc");
  }
  if (!url.searchParams.has("limit")) {
    url.searchParams.set("limit", "100");
  }

  const raw = await fetchWithTimeout(url.toString(), "json", fetchImpl);
  const json = JSON.parse(raw) as {
    results?: Array<{
      application_number?: string;
      sponsor_name?: string;
      openfda?: {
        brand_name?: string[];
        generic_name?: string[];
        pharm_class_epc?: string[];
        indication_and_usage?: string[];
      };
      products?: Array<{
        brand_name?: string;
        active_ingredients?: Array<{ name?: string }>;
      }>;
      submissions?: OpenFdaSubmission[];
    }>;
  };

  const allowedPrefixes = Array.isArray(source.config?.application_prefixes)
    ? (source.config?.application_prefixes as string[]).map((p) =>
      p.toUpperCase()
    )
    : ["NDA", "BLA"];
  const allowedClasses = Array.isArray(source.config?.submission_class_codes)
    ? (source.config?.submission_class_codes as string[])
    : [
      "EFFICACY",
      "NEW_INDICATION",
      "TYPE 1",
      "TYPE 1/4",
      "TYPE 3",
      "TYPE 4",
      "TYPE 5",
      "TYPE 6",
    ];
  const excludedCodes = Array.isArray(
    source.config?.exclude_submission_class_codes,
  )
    ? (source.config?.exclude_submission_class_codes as string[])
    : ["LABELING", "MANUFACTURING (CMC)", "REMS", "CMC", "PACKAGING"];
  const labelEndpoint = typeof source.config?.enrichment_endpoint === "string"
    ? source.config.enrichment_endpoint
    : "https://api.fda.gov/drug/label.json";

  const labelCache = new Map<string, OpenFdaLabelRecord | null>();

  async function lookupDrugLabel(
    appNo: string,
  ): Promise<OpenFdaLabelRecord | null> {
    const key = appNo.toUpperCase();
    if (labelCache.has(key)) return labelCache.get(key) ?? null;
    try {
      const labelUrl = new URL(labelEndpoint);
      labelUrl.searchParams.set(
        "search",
        `openfda.application_number:"${key}"`,
      );
      labelUrl.searchParams.set("limit", "1");
      const labelRaw = await fetchWithTimeout(
        labelUrl.toString(),
        "json",
        fetchImpl,
      );
      const parsed = JSON.parse(labelRaw) as {
        results?: OpenFdaLabelRecord[];
      };
      const record = parsed.results?.[0] ?? null;
      labelCache.set(key, record);
      return record;
    } catch (err) {
      if (err instanceof UnsafeUrlError) throw err;
      labelCache.set(key, null);
      return null;
    }
  }

  const items: FeedItem[] = [];
  const seenSubmissionKeys = new Set<string>();

  for (const row of json.results ?? []) {
    const appNo = row.application_number?.trim().toUpperCase() ?? "";
    if (!appNo) continue;
    if (!allowedPrefixes.some((prefix) => appNo.startsWith(prefix))) continue;

    const qualifyingSubs = (row.submissions ?? [])
      .filter((s) =>
        isQualifyingEfficacySubmission(s, allowedClasses, excludedCodes)
      )
      .sort((a, b) => {
        const dateCmp = (b.submission_status_date ?? "").localeCompare(
          a.submission_status_date ?? "",
        );
        if (dateCmp !== 0) return dateCmp;
        return Number(b.submission_number ?? "0") -
          Number(a.submission_number ?? "0");
      });

    if (qualifyingSubs.length === 0) continue;

    // Emit all qualifying submissions within the 90-day lookback window (or
    // the single latest submission if all are older) so distinct oncology
    // supplements under one multi-indication BLA/NDA are never collapsed.
    const recentSubs = qualifyingSubs.filter((s) => {
      const rawDate = s.submission_status_date ?? "";
      const iso = /^\d{8}$/.test(rawDate)
        ? `${rawDate.slice(0, 4)}-${rawDate.slice(4, 6)}-${rawDate.slice(6, 8)}T00:00:00.000Z`
        : parseDateToIso(rawDate);
      if (!iso) return false;
      const ageDays = (now.getTime() - new Date(iso).getTime()) / 86_400_000;
      return ageDays <= 90;
    });
    const subsToEmit = recentSubs.length > 0 ? recentSubs : [qualifyingSubs[0]];

    const label = await lookupDrugLabel(appNo);
    const labelIndications = truncateSection(
      (label?.indications_and_usage ?? []).join(" "),
      3500,
    );
    const labelClinicalStudies = truncateSection(
      (label?.clinical_studies ?? []).join(" "),
      4500,
    );
    const labelBoxedWarning = truncateSection(
      (label?.boxed_warning ?? []).join(" "),
      1500,
    );
    const labelAdverseReactions = truncateSection(
      (label?.adverse_reactions ?? []).join(" "),
      2000,
    );

    const drugNames = [
      ...(label?.openfda?.generic_name ?? []),
      ...(label?.openfda?.brand_name ?? []),
      ...(row.openfda?.generic_name ?? []),
      ...(row.openfda?.brand_name ?? []),
      ...(row.products?.map((p) => p.brand_name ?? "") ?? []),
      ...(row.products?.flatMap((p) =>
        p.active_ingredients?.map((i) => i.name ?? "") ?? []
      ) ?? []),
    ].filter(Boolean);
    const uniqueDrugNames = [...new Set(drugNames)];
    const primaryDrug = uniqueDrugNames[0] ?? appNo;

    const oncologyHaystack = [
      uniqueDrugNames.join(" "),
      (label?.openfda?.pharm_class_epc ?? []).join(" "),
      (row.openfda?.pharm_class_epc ?? []).join(" "),
      (row.openfda?.indication_and_usage ?? []).join(" "),
      labelIndications,
      labelClinicalStudies,
    ].join(" ");

    const isOncology = ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE.test(oncologyHaystack) ||
      ONCOLOGY_DRUG_OR_SHORTAGE_RE.test(oncologyHaystack);
    if (!isOncology) continue;

    const numericApp = appNo.replace(/^[A-Za-z]+/, "");

    for (const sub of subsToEmit) {
      const subType = (sub.submission_type ?? "ORIG").trim().toUpperCase();
      const subNum = (sub.submission_number ?? "").trim() ||
        (sub.submission_status_date ?? "0");
      const submissionKey = `${appNo}-${subType}-${subNum}`;
      if (seenSubmissionKeys.has(submissionKey)) continue;
      seenSubmissionKeys.add(submissionKey);

      const rawDate = sub.submission_status_date ?? "";
      const isoDate = /^\d{8}$/.test(rawDate)
        ? `${rawDate.slice(0, 4)}-${rawDate.slice(4, 6)}-${rawDate.slice(6, 8)}T00:00:00.000Z`
        : parseDateToIso(rawDate);

      const candidateUrl =
        `https://www.accessdata.fda.gov/scripts/cder/daf/index.cfm?event=overview.process&ApplNo=${encodeURIComponent(numericApp || appNo)}&SubmissionType=${encodeURIComponent(subType)}&SubmissionNo=${encodeURIComponent(subNum)}`;

      const textParts = [
        `FDA approval ${appNo} (${subType} ${subNum}) for ${uniqueDrugNames.join(", ") || primaryDrug}.`,
        row.sponsor_name ? `Sponsor: ${row.sponsor_name}.` : "",
        sub.submission_class_code_description
          ? `Submission class: ${sub.submission_class_code_description}.`
          : sub.submission_class_code
          ? `Submission class: ${sub.submission_class_code}.`
          : "",
        labelIndications ? `Indications and usage: ${labelIndications}` : "",
        labelClinicalStudies ? `Clinical studies: ${labelClinicalStudies}` : "",
        labelBoxedWarning ? `Boxed warning: ${labelBoxedWarning}` : "",
        labelAdverseReactions
          ? `Adverse reactions: ${labelAdverseReactions}`
          : "",
      ].filter(Boolean);

      items.push({
        title: `FDA approves ${primaryDrug} (${appNo} ${subType}-${subNum})`,
        url: candidateUrl,
        text: textParts.join(" "),
        publishedAt: isoDate,
        externalId: submissionKey,
        sourceId: source.id,
        sourceName: source.name,
        feedUrl: source.feed_url,
        sourceKind: source.source_kind,
        isGeneralFeed: label ? false : true,
        jurisdiction: source.jurisdiction ?? "US_FDA",
        isPublicDomain: true,
      });
    }
  }

  return items;
}

export function parseFdaApprovalHtml(
  html: string,
  baseUrl: string,
  source: Pick<SourceRecord, "id" | "name" | "feed_url" | "source_kind" | "jurisdiction">,
): FeedItem[] {
  const items: FeedItem[] = [];
  const seenUrls = new Set<string>();
  const cleanedHtml = html
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ")
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ")
    .replace(/<header\b[^>]*>[\s\S]*?<\/header>/gi, " ")
    .replace(/<footer\b[^>]*>[\s\S]*?<\/footer>/gi, " ")
    .replace(/<nav\b[^>]*>[\s\S]*?<\/nav>/gi, " ")
    .replace(/<aside\b[^>]*>[\s\S]*?<\/aside>/gi, " ");

  const pushCandidate = (
    rawHref: string,
    rawTitle: string,
    rowContext: string,
    rawDateHint: string,
  ) => {
    let resolvedUrl: string;
    try {
      const parsed = new URL(decodeHtmlEntities(rawHref).trim(), baseUrl);
      if (parsed.protocol !== "https:") return;
      const host = parsed.hostname.toLowerCase();
      if (
        host === "archive-it.org" ||
        host.endsWith(".archive-it.org") ||
        host === "web.archive.org" ||
        host.endsWith(".web.archive.org")
      ) {
        return;
      }
      if (
        !host.endsWith("fda.gov") ||
        !parsed.pathname.includes("/drugs/")
      ) {
        return;
      }
      if (
        parsed.pathname === new URL(baseUrl).pathname ||
        /\/drugs\/(?:cancer-approvals|development-approval-process-drugs)\/?$/i
          .test(parsed.pathname) ||
        /\/drugs\/cancer-approvals\/(?:oncology-cancerhematologic-malignancies-approval-notifications|ongoing-cancer-accelerated-approvals|verified-clinical-benefit-cancer-accelerated-approvals|withdrawn-cancer-accelerated-approvals|other-cancer-accelerated-approvals)\/?$/i
          .test(parsed.pathname)
      ) {
        return;
      }
      resolvedUrl = parsed.toString();
    } catch {
      return;
    }

    if (seenUrls.has(resolvedUrl)) return;
    const title = stripHtml(rawTitle);
    if (!title || title.length < 8) return;

    const contextText = stripHtml(rowContext);
    const publishedAt = parseDateToIso(rawDateHint) ??
      extractDateFromText(contextText);
    if (!publishedAt) return;

    seenUrls.add(resolvedUrl);

    items.push({
      title,
      url: resolvedUrl,
      text: contextText || title,
      publishedAt,
      externalId: resolvedUrl,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: source.source_kind,
      isGeneralFeed: false,
      jurisdiction: source.jurisdiction ?? "US_FDA",
      isPublicDomain: true,
    });
  };

  // 1. Parse FDA approval table rows (<tr>...</tr>).
  for (const rowMatch of cleanedHtml.matchAll(/<tr\b[^>]*>([\s\S]*?)<\/tr>/gi)) {
    const rowHtml = rowMatch[1] ?? "";
    const cells = [...rowHtml.matchAll(/<td\b[^>]*>([\s\S]*?)<\/td>/gi)].map(
      (m) => m[1] ?? "",
    );
    if (cells.length === 0) continue;

    const anchorMatch = rowHtml.match(
      /<a\b[^>]*\bhref\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>([\s\S]*?)<\/a>/i,
    );
    if (!anchorMatch) continue;
    const href = anchorMatch[1] ?? anchorMatch[2] ?? "";
    const anchorText = anchorMatch[3] ?? "";
    const cellTexts = cells.map((c) => stripHtml(c)).filter(Boolean);
    const dateCell = cells.find((c) => /\b\d{1,2}\/\d{1,2}\/\d{4}\b|\b20\d{2}-\d{2}-\d{2}\b|\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2},\s+\d{4}\b/i.test(stripHtml(c))) ??
      "";
    const rowText = [
      `U.S. FDA oncology approval notification: ${stripHtml(anchorText)}.`,
      ...cellTexts,
    ].join(" ");

    pushCandidate(href, anchorText, rowText, dateCell);
  }

  // 2. Fallback: list items / article links ONLY when zero table rows were extracted.
  if (items.length === 0) {
    for (
      const itemMatch of cleanedHtml.matchAll(
        /<li\b[^>]*>([\s\S]*?)<\/li>/gi,
      )
    ) {
      const liHtml = itemMatch[1] ?? "";
      const anchorMatch = liHtml.match(
        /<a\b[^>]*\bhref\s*=\s*(?:"([^"]*\/drugs\/(?:cancer-approvals|resources-information-approved-drugs)\/[^"]*)"|'([^']*\/drugs\/(?:cancer-approvals|resources-information-approved-drugs)\/[^']*)')[^>]*>([\s\S]*?)<\/a>/i,
      );
      if (!anchorMatch) continue;
      const href = anchorMatch[1] ?? anchorMatch[2] ?? "";
      const anchorText = anchorMatch[3] ?? "";
      const timeText =
        liHtml.match(/<time[^>]*\bdatetime=["']([^"']+)["']/i)?.[1] ??
          liHtml.match(/<time[^>]*>([\s\S]*?)<\/time>/i)?.[1] ?? "";
      pushCandidate(href, anchorText, liHtml, timeText);
    }
  }

  return items;
}

function extractDateFromText(text: string): string | null {
  const m = text.match(
    /\b(\d{4}-\d{2}-\d{2}|\d{1,2}\/\d{1,2}\/\d{4}|(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\.?\s+\d{1,2},\s+\d{4})\b/i,
  );
  return m ? parseDateToIso(m[1]) : null;
}

function extractHtmlMainText(html: string): string {
  const mainMatch = html.match(/<main\b[^>]*>([\s\S]*?)<\/main>/i) ??
    html.match(/<article\b[^>]*>([\s\S]*?)<\/article>/i);
  const section = mainMatch?.[1] ?? html;
  return truncateSection(section, 6000);
}

export async function fetchFdaHtmlApprovals(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const html = await fetchWithTimeout(source.feed_url, "html", fetchImpl);
  const parsed = parseFdaApprovalHtml(html, source.feed_url, source);

  // Enrich short table-row snippets from FDA approval detail pages (bounded to 10 pages).
  const enriched: FeedItem[] = [];
  let detailFetches = 0;
  for (const item of parsed) {
    if (
      detailFetches < 10 &&
      item.text.split(/\s+/).length < 45
    ) {
      detailFetches += 1;
      if (detailFetches > 1) {
        if (options.sleepFn) {
          await options.sleepFn(300);
        } else if (!options.fetchImpl) {
          await new Promise((r) => setTimeout(r, 300));
        }
      }
      try {
        const detailHtml = await fetchWithTimeout(item.url, "html", fetchImpl);
        const detailText = extractHtmlMainText(detailHtml);
        if (detailText.length > item.text.length) {
          enriched.push({
            ...item,
            text: `${item.text} ${detailText}`.trim(),
          });
          continue;
        }
      } catch (err) {
        if (err instanceof UnsafeUrlError) throw err;
        // Gracefully fall back to the listing row snippet if a detail page errors.
      }
    }
    enriched.push(item);
  }
  return enriched;
}

interface OpenFdaShortageRow {
  generic_name?: string;
  brand_name?: string;
  status?: string;
  therapeutic_category?: string | string[];
  dosage_form?: string;
  presentation?: string;
  company_name?: string;
  update_date?: string;
  initial_posting_date?: string;
  availability?: string;
  shortage_reason?: string;
  openfda?: {
    generic_name?: string[];
    brand_name?: string[];
    pharm_class_epc?: string[];
    route?: string[];
  };
}

export function parseOpenFdaShortagesResponse(
  jsonRaw: string,
  source: Pick<SourceRecord, "id" | "name" | "feed_url" | "source_kind" | "jurisdiction">,
): FeedItem[] {
  const parsed = JSON.parse(jsonRaw) as { results?: OpenFdaShortageRow[] };
  const grouped = new Map<string, {
    drugName: string;
    status: string;
    categories: Set<string>;
    forms: Set<string>;
    reasons: Set<string>;
    availability: Set<string>;
    companies: Set<string>;
    latestDate: string;
  }>();

  for (const row of parsed.results ?? []) {
    const statusRaw = stripHtml(row.status ?? "");
    if (!/^(?:current|resolved)$/i.test(statusRaw)) continue;
    const statusLabel = statusRaw.toLowerCase() === "resolved"
      ? "Resolved"
      : "Current";

    const drugName = stripHtml(
      row.generic_name ??
        row.openfda?.generic_name?.[0] ??
        row.brand_name ??
        row.openfda?.brand_name?.[0] ??
        "",
    );
    if (!drugName) continue;

    const categories = Array.isArray(row.therapeutic_category)
      ? row.therapeutic_category.map((c) => stripHtml(c)).filter(Boolean)
      : row.therapeutic_category
      ? [stripHtml(row.therapeutic_category)]
      : [];
    const pharmClasses = (row.openfda?.pharm_class_epc ?? [])
      .map((c) => stripHtml(c))
      .filter(Boolean);
    const routes = (row.openfda?.route ?? []).map((r) => stripHtml(r)).filter(
      Boolean,
    );
    const dosageForm = stripHtml(row.dosage_form ?? "");
    const presentation = stripHtml(row.presentation ?? "");
    const reason = stripHtml(row.shortage_reason ?? "");
    const availability = stripHtml(row.availability ?? "");
    const company = stripHtml(row.company_name ?? "");
    const dateRaw = stripHtml(
      row.update_date ?? row.initial_posting_date ?? "",
    );

    const haystack = [
      drugName,
      categories.join(" "),
      pharmClasses.join(" "),
      dosageForm,
      presentation,
      reason,
    ].join(" ");

    const isOncologyOrSupportive =
      ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE.test(haystack) ||
      ONCOLOGY_DRUG_OR_SHORTAGE_RE.test(haystack);
    if (!isOncologyOrSupportive) continue;

    const isoDate = parseDateToIso(dateRaw);
    const isoDay = (isoDate ?? "unknown").slice(0, 10);
    const slug = drugName.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(
      /^-|-$/g,
      "",
    );
    const key = `${slug}:${statusLabel}:${isoDay}`;

    const entry = grouped.get(key) ?? {
      drugName,
      status: statusLabel,
      categories: new Set<string>(),
      forms: new Set<string>(),
      reasons: new Set<string>(),
      availability: new Set<string>(),
      companies: new Set<string>(),
      latestDate: isoDate ?? "",
    };

    for (const c of [...categories, ...pharmClasses]) entry.categories.add(c);
    for (const f of [dosageForm, ...routes].filter(Boolean)) {
      entry.forms.add(f);
    }
    if (reason) entry.reasons.add(reason);
    if (availability) entry.availability.add(availability);
    if (company) entry.companies.add(company);
    if (isoDate && isoDate > entry.latestDate) entry.latestDate = isoDate;
    grouped.set(key, entry);
  }

  const items: FeedItem[] = [];
  for (const [key, entry] of grouped.entries()) {
    const [, statusLabel, isoDay] = key.split(":");
    const url =
      `https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=${encodeURIComponent(entry.drugName)}&st=${statusLabel === "Resolved" ? "r" : "c"}&tab=tabs-1`;
    const formsList = [...entry.forms].join(", ") || "injectable or oral oncology formulation";
    const catList = [...entry.categories].join(", ") || "Oncology";
    const reasonList = [...entry.reasons].join("; ") ||
      "Supply and demand update";
    const availList = [...entry.availability].join("; ") ||
      "Check manufacturer allocation details";
    const companyList = [...entry.companies].slice(0, 5).join(", ");

    const title = statusLabel === "Resolved"
      ? `FDA drug shortage resolved for oncology drug ${entry.drugName}`
      : `FDA active drug shortage update for oncology drug ${entry.drugName}`;

    const text = [
      `U.S. FDA Drug Shortages status: ${statusLabel} shortage update for oncology and supportive care medication ${entry.drugName}.`,
      `Therapeutic category: ${catList}.`,
      `Dosage form and route: ${formsList}.`,
      `Reported reason: ${reasonList}.`,
      `Availability status: ${availList}.`,
      companyList ? `Reported manufacturers: ${companyList}.` : "",
      `Published update date: ${isoDay}.`,
      `Patients receiving ${entry.drugName} for cancer care should discuss supply and treatment scheduling with their oncology team.`,
    ].filter(Boolean).join(" ");

    items.push({
      title,
      url,
      text,
      publishedAt: entry.latestDate || null,
      externalId: `shortage-${key}`,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: source.source_kind,
      isGeneralFeed: false,
      jurisdiction: source.jurisdiction ?? "US_FDA",
      isPublicDomain: true,
      isOpenAccess: false,
      licenseTier: "public_domain",
    });
  }

  return items;
}

export async function fetchOpenFdaShortages(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const url = new URL(source.feed_url);
  if (!url.searchParams.has("sort")) {
    const sortParam = typeof source.config?.sort === "string" &&
        source.config.sort.trim()
      ? source.config.sort.trim()
      : "update_date:desc";
    url.searchParams.set("sort", sortParam);
  }
  if (!url.searchParams.has("limit")) {
    const limitParam = typeof source.config?.limit === "number" &&
        source.config.limit > 0
      ? String(Math.floor(source.config.limit))
      : "100";
    url.searchParams.set("limit", limitParam);
  }
  const raw = await fetchWithTimeout(url.toString(), "json", fetchImpl);
  return parseOpenFdaShortagesResponse(raw, source);
}

interface HealthCanadaNocRow {
  noc_number?: string | number;
  noc_date?: string;
  noc_on_submission_type?: string;
  submission_type?: string;
  noc_sub_class?: string;
  submission_class?: string;
  noc_reason_filing?: string;
  reason_for_filing?: string;
  noc_status_with_conditions?: string | boolean;
  noc_therapeutic_class?: string;
  therapeutic_class?: string;
  noc_manufacturer_name?: string;
  manufacturer_name?: string;
  noc_vet_flag?: string;
  noc_product_type?: string;
  noc_br_brandname?: string;
  brand_name?: string;
  noc_ingredient_name?: string;
  active_ingredient?: string;
  medicinal_ingredient?: string;
}

export function parseHealthCanadaNocResponse(
  jsonRaw: string,
  source: Pick<SourceRecord, "id" | "name" | "feed_url" | "source_kind" | "jurisdiction">,
): FeedItem[] {
  const parsed = JSON.parse(jsonRaw) as
    | HealthCanadaNocRow[]
    | { results?: HealthCanadaNocRow[]; data?: HealthCanadaNocRow[] };
  const rows = Array.isArray(parsed)
    ? parsed
    : (parsed.results ?? parsed.data ?? []);

  const sorted = [...rows].sort((a, b) =>
    String(b.noc_date ?? "").localeCompare(String(a.noc_date ?? ""))
  );

  const items: FeedItem[] = [];
  for (const row of sorted) {
    if (
      String(row.noc_vet_flag ?? "").toUpperCase() === "Y" ||
      /veterinary/i.test(String(row.noc_product_type ?? ""))
    ) {
      continue;
    }

    const nocNo = String(row.noc_number ?? "").trim();
    if (!nocNo) continue;

    const brand = stripHtml(row.noc_br_brandname ?? row.brand_name ?? "");
    const ingredient = stripHtml(
      row.noc_ingredient_name ?? row.active_ingredient ??
        row.medicinal_ingredient ?? "",
    );
    const therapeuticClass = stripHtml(
      row.noc_therapeutic_class ?? row.therapeutic_class ?? "",
    );
    const reason = stripHtml(
      row.noc_reason_filing ?? row.reason_for_filing ?? "",
    );
    const subClass = stripHtml(
      row.noc_sub_class ?? row.submission_class ?? "",
    );
    const subType = stripHtml(
      row.noc_on_submission_type ?? row.submission_type ?? "",
    );
    const manufacturer = stripHtml(
      row.noc_manufacturer_name ?? row.manufacturer_name ?? "",
    );
    const conditional = row.noc_status_with_conditions === true ||
      String(row.noc_status_with_conditions ?? "").toUpperCase() === "Y";

    const oncologyHaystack = [
      therapeuticClass,
      reason,
      brand,
      ingredient,
      subClass,
    ].join(" ");
    const matchesOncology = ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE.test(
      oncologyHaystack,
    ) ||
      /\b(?:antineoplastic|immunomodulat|oncology|hematolog)/i.test(
        oncologyHaystack,
      );
    if (!matchesOncology) continue;

    const displayDrug = [brand, ingredient ? `(${ingredient})` : ""]
      .filter(Boolean)
      .join(" ") || `NOC ${nocNo}`;
    const approvalType = conditional
      ? "Health Canada Notice of Compliance with Conditions (NOC/c)"
      : "Health Canada Notice of Compliance (NOC)";
    const url = `https://health-products.canada.ca/noc-ac/nocInfo?no=${encodeURIComponent(nocNo)}`;
    const publishedAt = parseDateToIso(row.noc_date);

    const text = [
      `${approvalType} ${nocNo} issued for ${displayDrug}.`,
      therapeuticClass ? `Therapeutic class: ${therapeuticClass}.` : "",
      reason ? `Reason for filing and indication: ${reason}.` : "",
      subType ? `Submission type: ${subType}.` : "",
      subClass ? `Submission class: ${subClass}.` : "",
      manufacturer ? `Manufacturer: ${manufacturer}.` : "",
      row.noc_date ? `Notice date: ${row.noc_date}.` : "",
      `Health Canada regulatory authorization for human oncology or supportive care use.`,
    ].filter(Boolean).join(" ");

    items.push({
      title: `${approvalType} approves ${displayDrug}`,
      url,
      text,
      publishedAt,
      externalId: `NOC-${nocNo}`,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: source.source_kind,
      isGeneralFeed: false,
      jurisdiction: source.jurisdiction ?? "HEALTH_CANADA",
      isPublicDomain: true,
    });

    if (items.length >= 50) break;
  }

  return items;
}

export async function fetchHealthCanadaNoc(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const raw = await fetchWithTimeout(source.feed_url, "json", fetchImpl);
  return parseHealthCanadaNocResponse(raw, source);
}

interface ClinicalTrialsStudy {
  protocolSection?: {
    identificationModule?: {
      nctId?: string;
      briefTitle?: string;
      officialTitle?: string;
    };
    statusModule?: {
      overallStatus?: string;
      resultsFirstPostDateStruct?: { date?: string };
    };
    designModule?: {
      phases?: string[];
      enrollmentInfo?: { count?: number; type?: string };
    };
    conditionsModule?: { conditions?: string[] };
    armsInterventionsModule?: {
      interventions?: Array<{ type?: string; name?: string }>;
    };
  };
  resultsSection?: {
    outcomeMeasuresModule?: {
      outcomeMeasures?: Array<{
        type?: string;
        title?: string;
        timeFrame?: string;
        groups?: Array<{ id?: string; title?: string }>;
        classes?: Array<{
          categories?: Array<{
            measurements?: Array<{
              groupId?: string;
              value?: string;
              spread?: string;
            }>;
          }>;
        }>;
        analyses?: Array<{
          paramType?: string;
          paramValue?: string;
          ciPctValue?: string;
          ciLowerLimit?: string;
          ciUpperLimit?: string;
          pValue?: string;
        }>;
      }>;
    };
  };
}

export function parseClinicalTrialsResponse(
  jsonRaw: string,
  source: Pick<SourceRecord, "id" | "name" | "feed_url" | "source_kind" | "jurisdiction">,
): FeedItem[] {
  const parsed = JSON.parse(jsonRaw) as { studies?: ClinicalTrialsStudy[] };
  const items: FeedItem[] = [];

  for (const study of parsed.studies ?? []) {
    const idMod = study.protocolSection?.identificationModule;
    const statusMod = study.protocolSection?.statusModule;
    const nctId = idMod?.nctId?.trim().toUpperCase() ?? "";
    const overallStatus = (statusMod?.overallStatus ?? "").toUpperCase();
    if (!nctId) continue;
    if (
      overallStatus === "TERMINATED" ||
      overallStatus === "WITHDRAWN" ||
      overallStatus === "SUSPENDED"
    ) {
      continue;
    }

    const title = stripHtml(idMod?.briefTitle ?? idMod?.officialTitle ?? "");
    if (!title) continue;

    const officialTitle = stripHtml(idMod?.officialTitle ?? "");
    const enrollment = study.protocolSection?.designModule?.enrollmentInfo
      ?.count;
    const conditions = (study.protocolSection?.conditionsModule?.conditions ??
      []).map((c) => stripHtml(c)).filter(Boolean);
    const interventions =
      (study.protocolSection?.armsInterventionsModule?.interventions ?? [])
        .map((i) => stripHtml(i.name ?? ""))
        .filter(Boolean);

    const allMeasures =
      study.resultsSection?.outcomeMeasuresModule?.outcomeMeasures ?? [];
    const primaryMeasures = allMeasures.filter((m) =>
      (m.type ?? "").toUpperCase() === "PRIMARY"
    );
    const measuresToReport = primaryMeasures.length > 0
      ? primaryMeasures
      : allMeasures.slice(0, 1);

    const outcomeSummaries: string[] = [];
    for (const measure of measuresToReport.slice(0, 3)) {
      const mTitle = stripHtml(measure.title ?? "");
      if (!mTitle) continue;
      const groupMap = new Map<string, string>();
      for (const g of measure.groups ?? []) {
        if (g.id && g.title) groupMap.set(g.id, stripHtml(g.title));
      }
      const measurements: string[] = [];
      for (const cls of measure.classes ?? []) {
        for (const cat of cls.categories ?? []) {
          for (const meas of cat.measurements ?? []) {
            if (!meas.value) continue;
            const gName = (meas.groupId && groupMap.get(meas.groupId)) ||
              meas.groupId || "Arm";
            measurements.push(`${gName}: ${meas.value}`);
          }
        }
      }
      const stats: string[] = [];
      for (const analysis of measure.analyses ?? []) {
        const parts: string[] = [];
        if (analysis.paramType && analysis.paramValue) {
          parts.push(`${analysis.paramType} ${analysis.paramValue}`);
        }
        if (analysis.ciLowerLimit && analysis.ciUpperLimit) {
          parts.push(
            `${analysis.ciPctValue ?? "95"}% CI ${analysis.ciLowerLimit} to ${analysis.ciUpperLimit}`,
          );
        }
        if (analysis.pValue) {
          parts.push(`p = ${analysis.pValue}`);
        }
        if (parts.length > 0) stats.push(parts.join(", "));
      }

      outcomeSummaries.push(
        [
          `Primary outcome ${mTitle}${measure.timeFrame ? ` (${stripHtml(measure.timeFrame)})` : ""}`,
          measurements.length ? `Results: ${measurements.join(" vs ")}` : "",
          stats.length ? `Statistics: ${stats.join("; ")}` : "",
        ].filter(Boolean).join(". "),
      );
    }

    const publishedAt = parseDateToIso(
      statusMod?.resultsFirstPostDateStruct?.date,
    );
    const url = `https://clinicaltrials.gov/study/${nctId}`;

    const text = [
      `ClinicalTrials.gov Phase 3 study ${nctId}${officialTitle && officialTitle !== title ? `: ${officialTitle}` : ""}.`,
      enrollment ? `Enrolled ${enrollment} patients.` : "",
      conditions.length ? `Conditions: ${conditions.join(", ")}.` : "",
      interventions.length
        ? `Interventions: ${interventions.join(", ")}.`
        : "",
      overallStatus ? `Trial status: ${overallStatus}.` : "",
      ...outcomeSummaries,
    ].filter(Boolean).join(" ");

    items.push({
      title,
      url,
      text,
      publishedAt,
      externalId: nctId,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: source.source_kind,
      isGeneralFeed: false,
      jurisdiction: source.jurisdiction ?? "GLOBAL_TRIAL",
      isPublicDomain: true,
    });
  }

  return items;
}

export async function fetchClinicalTrialsResults(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const url = new URL(source.feed_url);
  const queryParams =
    (source.config?.query_params &&
        typeof source.config.query_params === "object")
      ? (source.config.query_params as Record<string, unknown>)
      : {};

  const defaults: Record<string, string> = {
    "query.cond": "cancer",
    "filter.advanced": "AREA[Phase]PHASE3 AND AREA[HasResults]true",
    sort: "ResultsFirstPostDate:desc",
    pageSize: "25",
  };
  for (const [key, value] of Object.entries(queryParams)) {
    if (!url.searchParams.has(key) && value !== undefined && value !== null) {
      url.searchParams.set(key, String(value));
    }
  }
  for (const [key, value] of Object.entries(defaults)) {
    if (!url.searchParams.has(key)) {
      url.searchParams.set(key, value);
    }
  }
  if (!url.searchParams.has("format")) {
    url.searchParams.set("format", "json");
  }

  const raw = await fetchWithTimeout(url.toString(), "json", fetchImpl);
  return parseClinicalTrialsResponse(raw, source);
}

export function parseNiceGuidanceHtml(
  html: string,
  baseUrl: string,
  source: Pick<SourceRecord, "id" | "name" | "feed_url" | "source_kind" | "jurisdiction">,
): FeedItem[] {
  const items: FeedItem[] = [];
  const seenUrls = new Set<string>();
  const cleanedHtml = html
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ")
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ");

  const blocks = [
    ...cleanedHtml.matchAll(/<tr\b[^>]*>([\s\S]*?)<\/tr>/gi),
    ...cleanedHtml.matchAll(/<li\b[^>]*>([\s\S]*?)<\/li>/gi),
  ];

  for (const match of blocks) {
    const blockHtml = match[1] ?? "";
    const anchorMatch = blockHtml.match(
      /<a\b[^>]*\bhref\s*=\s*(?:"([^"]*\/guidance\/ta\d+[^"]*)"|'([^']*\/guidance\/ta\d+[^']*)')[^>]*>([\s\S]*?)<\/a>/i,
    );
    if (!anchorMatch) continue;
    const rawHref = anchorMatch[1] ?? anchorMatch[2] ?? "";
    const title = stripHtml(anchorMatch[3] ?? "");
    if (!title) continue;

    let resolvedUrl = "";
    try {
      const parsed = new URL(decodeHtmlEntities(rawHref).trim(), baseUrl);
      if (parsed.protocol !== "https:") continue;
      if (!parsed.hostname.toLowerCase().endsWith("nice.org.uk")) continue;
      resolvedUrl = parsed.toString();
    } catch {
      continue;
    }

    if (seenUrls.has(resolvedUrl)) continue;
    seenUrls.add(resolvedUrl);

    const taId = resolvedUrl.match(/\/guidance\/(ta\d+)/i)?.[1]?.toUpperCase() ??
      null;
    const contextText = stripHtml(blockHtml);
    const timeText =
      blockHtml.match(/<time[^>]*datetime=["']([^"']+)["']/i)?.[1] ??
        blockHtml.match(/<time[^>]*>([\s\S]*?)<\/time>/i)?.[1] ?? "";
    const publishedAt = parseDateToIso(timeText) ??
      extractDateFromText(contextText);

    items.push({
      title,
      url: resolvedUrl,
      text: `NICE Technology Appraisal guidance ${taId ?? ""}: ${contextText}`
        .trim(),
      publishedAt,
      externalId: taId ?? resolvedUrl,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: source.source_kind,
      isGeneralFeed: true,
      isGuideline: true,
      jurisdiction: source.jurisdiction ?? "UK_MHRA",
      isPublicDomain: true,
    });
  }

  return items;
}

export async function fetchNiceHtmlGuidance(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const html = await fetchWithTimeout(source.feed_url, "html", fetchImpl);
  return parseNiceGuidanceHtml(html, source.feed_url, source);
}

export interface ExtractedDetailPage {
  prose: string;
  ids: ExtractedStudyIds;
  pageTitle: string | null;
  publishedAt: string | null;
}

function parseDetailDateCandidate(raw: string | null | undefined): string | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  const parsed = new Date(trimmed);
  return Number.isNaN(parsed.getTime()) ? null : parsed.toISOString();
}

export function extractDetailPageContent(
  html: string,
  options: { allowProseDoiPmid?: boolean } = {},
): ExtractedDetailPage {
  const withoutScriptsAndStyles = html
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ")
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ")
    .replace(/<noscript\b[^>]*>[\s\S]*?<\/noscript>/gi, " ")
    .replace(/<svg\b[^>]*>[\s\S]*?<\/svg>/gi, " ")
    .replace(/<!--[\s\S]*?-->/g, " ");

  const mainMatch = withoutScriptsAndStyles.match(
    /<main\b[^>]*>([\s\S]*?)<\/main>/i,
  );
  const articleInMain = mainMatch?.[1]?.match(
    /<article\b[^>]*>([\s\S]*?)<\/article>/i,
  );
  const articleMatch = articleInMain ??
    withoutScriptsAndStyles.match(/<article\b[^>]*>([\s\S]*?)<\/article>/i);
  const bodyMatch = withoutScriptsAndStyles.match(
    /<body\b[^>]*>([\s\S]*?)<\/body>/i,
  );

  const primaryRegion = articleMatch?.[1] ?? mainMatch?.[1] ??
    bodyMatch?.[1] ?? withoutScriptsAndStyles;

  const cleanedRegion = primaryRegion
    .replace(/<nav\b[^>]*>[\s\S]*?<\/nav>/gi, " ")
    .replace(/<footer\b[^>]*>[\s\S]*?<\/footer>/gi, " ")
    .replace(/<aside\b[^>]*>[\s\S]*?<\/aside>/gi, " ")
    .replace(/<form\b[^>]*>[\s\S]*?<\/form>/gi, " ");

  let publishedAt: string | null = null;
  for (
    const dateMetaMatch of withoutScriptsAndStyles.matchAll(
      /<meta\b[^>]*\b(?:name|property|itemprop)\s*=\s*["'](?:article:published_time|og:published_time|dc\.date(?:\.issued)?|dcterms\.issued|dcterms\.created|datepublished|pubdate|publish-date|date|citation_publication_date|citation_online_date)["'][^>]*>/gi,
    )
  ) {
    const parsedDate = parseDetailDateCandidate(
      extractAttr(dateMetaMatch[0], "content"),
    );
    if (parsedDate) {
      publishedAt = parsedDate;
      break;
    }
  }
  if (!publishedAt) {
    const timeMatch = cleanedRegion.match(/<time\b[^>]*>/i) ??
      withoutScriptsAndStyles.match(/<time\b[^>]*>/i);
    if (timeMatch) {
      publishedAt = parseDetailDateCandidate(
        extractAttr(timeMatch[0], "datetime") ?? stripHtml(timeMatch[0]),
      );
    }
  }

  const metaTagValues = [
    ...withoutScriptsAndStyles.matchAll(
      /<meta\b[^>]*\b(?:name|property)\s*=\s*["'](?:citation_doi|dc\.identifier|prism\.doi|citation_pmid)["'][^>]*>/gi,
    ),
  ]
    .map((m) => extractAttr(m[0], "content") ?? "")
    .filter(Boolean)
    .join(" ");

  const decodedRegionForIds = stripNonPrimarySections(
    decodeHtmlEntities(cleanedRegion),
  );
  if (!publishedAt) {
    const visibleDateMatch = stripHtml(cleanedRegion).match(
      /\b(?:Published(?:\s+online)?|Date\s+of\s+issue|Content\s+current\s+as\s+of|Release\s+Date)\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},\s*\d{4}|\d{4}-\d{2}-\d{2}|\d{1,2}\/\d{1,2}\/\d{4})\b/i,
    );
    if (visibleDateMatch) {
      publishedAt = parseDetailDateCandidate(visibleDateMatch[1]);
    }
  }

  const metaIds = extractPrimaryStudyIds({
    url: "",
    title: "",
    text: metaTagValues,
  });
  const proseIds = extractPrimaryStudyIds({
    url: "",
    title: "",
    text: decodedRegionForIds,
  });
  const allowProseDoiPmid = options.allowProseDoiPmid === true;
  const nctMerged = [
    ...new Set([...metaIds.nct_ids, ...proseIds.nct_ids]),
  ];
  const ids: ExtractedStudyIds = {
    doi: metaIds.doi ?? (allowProseDoiPmid ? proseIds.doi : null),
    pmid: metaIds.pmid ?? (allowProseDoiPmid ? proseIds.pmid : null),
    nct_ids: nctMerged,
  };

  const h1Raw = cleanedRegion.match(/<h1\b[^>]*>([\s\S]*?)<\/h1>/i)?.[1] ?? "";
  const titleRaw =
    withoutScriptsAndStyles.match(/<title\b[^>]*>([\s\S]*?)<\/title>/i)?.[1] ??
      "";
  const pageTitle = stripHtml(h1Raw) || stripHtml(titleRaw) || null;
  const prose = truncateSection(cleanedRegion, 3500);

  return {
    prose,
    ids,
    pageTitle,
    publishedAt,
  };
}

async function fetchDetailHtml(
  url: string,
  fetchImpl: FetchLike = fetch,
  timeoutMs = 8000,
): Promise<string | null> {
  const res = await safeFetch(
    url,
    {
      method: "GET",
      headers: {
        Accept: "text/html, application/xhtml+xml;q=0.9",
        "User-Agent": "ChairsideIngest/1.0 (+https://readchairside.com)",
      },
    },
    { fetchImpl, maxRedirects: 3, timeoutMs },
  );

  if (!res.ok) {
    await res.body?.cancel?.().catch(() => {});
    return null;
  }

  const contentType = (res.headers.get("content-type") ?? "").toLowerCase();
  const body = await res.text();
  if (isHtmlBotWall(body, contentType, "html")) {
    return null;
  }

  const trimmed = body.trim();
  if (
    contentType.includes("rss") ||
    contentType.includes("atom") ||
    contentType.includes("application/json") ||
    /^<(?:rss|feed|rdf:rdf)\b/i.test(trimmed) ||
    (/^<\?xml\b/i.test(trimmed) &&
      !/<(?:html|!doctype\s+html)\b/i.test(trimmed.slice(0, 500)))
  ) {
    return null;
  }

  return body;
}

export async function enrichShortTrustedFeedItems(
  items: FeedItem[],
  source: SourceRecord,
  options: AdapterOptions & { maxFetches?: number; timeoutMs?: number } = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const maxFetches = options.maxFetches ?? 6;
  const timeoutMs = options.timeoutMs ?? 8000;
  const isSocietySource = source.requires_primary_doi === true ||
    source.config?.requires_primary_doi === true;

  let detailFetches = 0;
  const enriched: FeedItem[] = [];

  for (const item of items) {
    const baseItem: FeedItem = isSocietySource
      ? {
        ...item,
        isPublicDomain: false,
        isOpenAccess: false,
        licenseTier: "restricted",
      }
      : item;

    let hostname = "";
    try {
      hostname = new URL(baseItem.url).hostname.toLowerCase();
    } catch {
      enriched.push(baseItem);
      continue;
    }

    if (!DETAIL_ENRICHABLE_HOSTS.has(hostname)) {
      enriched.push(baseItem);
      continue;
    }

    const generalFeed = isGeneralFeedItem({
      title: baseItem.title,
      url: baseItem.url,
      text: baseItem.text,
      sourceName: baseItem.sourceName ?? source.name,
      feedUrl: baseItem.feedUrl ?? source.feed_url,
      isGeneralFeed: baseItem.isGeneralFeed ?? source.is_general_feed,
    });
    const haystack = `${baseItem.title} ${baseItem.text}`;
    const passesRelevance = !generalFeed ||
      isSocietySource ||
      ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE.test(haystack) ||
      ONCOLOGY_DRUG_OR_SHORTAGE_RE.test(haystack);

    if (!passesRelevance) {
      enriched.push(baseItem);
      continue;
    }

    const wordCount = countSubstantiveWords(baseItem.text);
    const existingIds = extractStudyIds(stripNonPrimarySections(haystack));
    const needsWordEnrichment = wordCount < 65;
    const needsPrimaryDoi = isSocietySource && existingIds.doi === null;
    const needsDateEnrichment = !baseItem.publishedAt;

    if (
      (!needsWordEnrichment && !needsPrimaryDoi && !needsDateEnrichment) ||
      detailFetches >= maxFetches
    ) {
      enriched.push(baseItem);
      continue;
    }

    detailFetches += 1;
    try {
      const html = await fetchDetailHtml(baseItem.url, fetchImpl, timeoutMs);
      if (!html) {
        enriched.push(baseItem);
        continue;
      }

      const extracted = extractDetailPageContent(html, {
        allowProseDoiPmid: isSocietySource,
      });

      if (isSocietySource) {
        // Copyright guard: for society feeds (ESMO, MASCC), use fetched HTML
        // ONLY to extract primary study DOI/PMID/NCT identifiers and trial
        // title. Never persist full copyrighted society news prose.
        const metaBits: string[] = [];
        if (
          extracted.pageTitle &&
          !baseItem.title.toLowerCase().includes(
            extracted.pageTitle.toLowerCase(),
          )
        ) {
          metaBits.push(`Trial title: ${extracted.pageTitle}.`);
        }
        if (
          extracted.ids.doi &&
          !baseItem.text.toLowerCase().includes(extracted.ids.doi)
        ) {
          metaBits.push(`Primary DOI: ${extracted.ids.doi}.`);
        }
        if (
          extracted.ids.pmid &&
          !baseItem.text.includes(extracted.ids.pmid)
        ) {
          metaBits.push(`PMID: ${extracted.ids.pmid}.`);
        }
        if (extracted.ids.nct_ids.length > 0) {
          const upperText = baseItem.text.toUpperCase();
          const missingNcts = extracted.ids.nct_ids.filter((nct) =>
            !upperText.includes(nct)
          );
          if (missingNcts.length > 0) {
            metaBits.push(`ClinicalTrials.gov: ${missingNcts.join(", ")}.`);
          }
        }

        enriched.push({
          ...baseItem,
          text: [baseItem.text, ...metaBits].filter(Boolean).join(" ").trim(),
          publishedAt: baseItem.publishedAt ?? extracted.publishedAt ?? null,
          isPublicDomain: false,
          isOpenAccess: false,
          licenseTier: "restricted",
          extractedIds: extracted.ids,
        });
        continue;
      }

      const parts = [baseItem.text];
      if (
        extracted.prose &&
        !baseItem.text.includes(extracted.prose.slice(0, 80))
      ) {
        parts.push(extracted.prose);
      }
      const combinedLower = parts.join(" ").toLowerCase();
      const combinedUpper = parts.join(" ").toUpperCase();
      if (extracted.ids.doi && !combinedLower.includes(extracted.ids.doi)) {
        parts.push(`DOI: ${extracted.ids.doi}.`);
      }
      if (extracted.ids.pmid && !parts.join(" ").includes(extracted.ids.pmid)) {
        parts.push(`PMID: ${extracted.ids.pmid}.`);
      }
      if (extracted.ids.nct_ids.length > 0) {
        const missingNcts = extracted.ids.nct_ids.filter((nct) =>
          !combinedUpper.includes(nct)
        );
        if (missingNcts.length > 0) {
          parts.push(`ClinicalTrials.gov: ${missingNcts.join(", ")}.`);
        }
      }

      const enrichedText = parts.filter(Boolean).join(" ").trim();
      const resolvedPublishedAt = resolveEmaEparAuthorizationDate({
        url: baseItem.url,
        title: baseItem.title,
        text: enrichedText,
      }) ?? baseItem.publishedAt ?? extracted.publishedAt ?? null;
      const isPublicDomain = baseItem.isPublicDomain ??
        isPublicDomainUrl(baseItem.url);
      enriched.push({
        ...baseItem,
        text: enrichedText,
        publishedAt: resolvedPublishedAt,
        isPublicDomain,
        licenseTier: baseItem.licenseTier ??
          (isPublicDomain ? "public_domain" : "restricted"),
        extractedIds: {
          doi: existingIds.doi ?? extracted.ids.doi,
          pmid: existingIds.pmid ?? extracted.ids.pmid,
          nct_ids: [
            ...new Set([...existingIds.nct_ids, ...extracted.ids.nct_ids]),
          ],
        },
      });
    } catch (err) {
      if (err instanceof UnsafeUrlError) throw err;
      enriched.push(baseItem);
    }
  }

  return enriched;
}

interface GovUkSearchResult {
  title?: string;
  link?: string;
  description?: string;
  public_timestamp?: string;
  content_id?: string;
  _id?: string;
}

function isGovUkSearchApiSource(source: SourceRecord): boolean {
  if (source.source_kind === "gov_uk_search_api") return true;
  if (source.config?.adapter === "gov_uk_search_api") return true;
  try {
    const parsed = new URL(source.feed_url);
    return parsed.hostname.toLowerCase() === "www.gov.uk" &&
      parsed.pathname === "/api/search.json";
  } catch {
    return false;
  }
}

export function parseGovUkSearchResponse(
  jsonRaw: string,
  source: Pick<
    SourceRecord,
    "id" | "name" | "feed_url" | "source_kind" | "jurisdiction" | "is_general_feed"
  >,
): FeedItem[] {
  const parsed = JSON.parse(jsonRaw) as { results?: GovUkSearchResult[] };
  const items: FeedItem[] = [];
  const seenUrls = new Set<string>();

  for (const row of parsed.results ?? []) {
    const title = stripHtml(row.title ?? "");
    const rawLink = (row.link ?? "").trim();
    if (!title || !rawLink) continue;

    let resolvedUrl = "";
    try {
      const u = new URL(rawLink, "https://www.gov.uk");
      if (
        u.protocol === "http:" &&
        HTTPS_UPGRADEABLE_HOSTS.has(u.hostname.toLowerCase())
      ) {
        u.protocol = "https:";
      }
      if (u.protocol !== "https:") continue;
      const host = u.hostname.toLowerCase();
      if (host !== "www.gov.uk" && !host.endsWith(".gov.uk")) continue;
      resolvedUrl = u.toString();
    } catch {
      continue;
    }

    if (seenUrls.has(resolvedUrl)) continue;
    seenUrls.add(resolvedUrl);

    const description = stripHtml(row.description ?? "");
    const publishedAt = parseDateToIso(row.public_timestamp);

    items.push({
      title,
      url: resolvedUrl,
      text: description || title,
      publishedAt,
      externalId: row.content_id ?? row._id ?? resolvedUrl,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: "gov_uk_search_api",
      isGeneralFeed: source.is_general_feed ?? false,
      jurisdiction: source.jurisdiction ?? "UK_MHRA",
      isPublicDomain: true,
      isOpenAccess: false,
      licenseTier: "public_domain",
    });
  }

  return items;
}

export async function fetchGovUkSearchApi(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const raw = await fetchWithTimeout(source.feed_url, "json", fetchImpl);
  const parsed = parseGovUkSearchResponse(raw, source);
  return await enrichShortTrustedFeedItems(parsed, source, options);
}

function applySocietyPrimaryDoiPolicy(
  items: FeedItem[],
  source: SourceRecord,
): FeedItem[] {
  const requiresPrimaryDoi = source.requires_primary_doi === true ||
    source.config?.requires_primary_doi === true;
  if (!requiresPrimaryDoi) return items;

  const promoted: FeedItem[] = [];
  for (const item of items) {
    const ids = extractStudyIds(`${item.url} ${item.title} ${item.text}`);
    let promotedUrl = "";
    if (ids.doi) {
      promotedUrl = `https://doi.org/${ids.doi}`;
    } else if (ids.pmid) {
      promotedUrl = `https://pubmed.ncbi.nlm.nih.gov/${ids.pmid}/`;
    } else {
      // Skip society discovery items lacking a resolvable primary DOI or PMID.
      continue;
    }

    const updatedText = item.text.includes(item.url)
      ? item.text
      : `${item.text} Discovery link: ${item.url}.`.trim();

    const publicDomain = isPublicDomainUrl(promotedUrl);
    promoted.push({
      ...item,
      url: promotedUrl,
      text: updatedText,
      isPublicDomain: publicDomain,
      isOpenAccess: false,
      licenseTier: publicDomain ? "public_domain" : "restricted",
    });
  }
  return promoted;
}

export async function fetchFeedItems(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  if (source.source_kind === "reference") {
    return [];
  }

  const lowerUrl = source.feed_url.toLowerCase();
  const jurisdiction = source.jurisdiction ?? "GLOBAL_TRIAL";
  let items: FeedItem[];

  if (
    source.source_kind === "pmc_oa_query" ||
    source.config?.db === "pmc" ||
    source.config?.adapter === "pmc_oa_query"
  ) {
    items = await fetchPmcOaQuery(source, options);
  } else if (
    source.source_kind === "pubmed_query" ||
    (source.source_kind === "api" &&
      lowerUrl.includes("eutils.ncbi.nlm.nih.gov"))
  ) {
    items = await fetchPubmedQuery(source, options);
  } else if (
    source.source_kind === "europe_pmc_query" ||
    (source.source_kind === "api" && lowerUrl.includes("ebi.ac.uk/europepmc"))
  ) {
    items = await fetchEuropePmcQuery(source, options);
  } else if (
    source.source_kind === "gov_uk_search_api" ||
    (source.source_kind === "api" && isGovUkSearchApiSource(source))
  ) {
    items = await fetchGovUkSearchApi(source, options);
  } else if (
    source.source_kind === "api" &&
    lowerUrl.includes("api.fda.gov/drug/drugsfda.json")
  ) {
    items = await fetchOpenFdaApprovals(source, options);
  } else if (
    source.source_kind === "api" &&
    lowerUrl.includes("api.fda.gov/drug/shortages.json")
  ) {
    items = await fetchOpenFdaShortages(source, options);
  } else if (
    source.source_kind === "api" &&
    lowerUrl.includes("health-products.canada.ca/api/notice-of-compliance")
  ) {
    items = await fetchHealthCanadaNoc(source, options);
  } else if (
    source.source_kind === "api" &&
    lowerUrl.includes("clinicaltrials.gov/api/v2/studies")
  ) {
    items = await fetchClinicalTrialsResults(source, options);
  } else if (source.source_kind === "html" && lowerUrl.includes("fda.gov")) {
    items = await fetchFdaHtmlApprovals(source, options);
  } else if (
    source.source_kind === "html" && lowerUrl.includes("nice.org.uk")
  ) {
    items = await fetchNiceHtmlGuidance(source, options);
  } else {
    const xml = await fetchWithTimeout(
      source.feed_url,
      "xml",
      options.fetchImpl ?? fetch,
    );
    const parsedItems = parseFeedXml(xml).map((item) => {
      const publicDomain = isPublicDomainUrl(item.url);
      return {
        ...item,
        sourceId: source.id,
        sourceName: source.name,
        feedUrl: source.feed_url,
        sourceKind: source.source_kind,
        isGeneralFeed: source.is_general_feed,
        isGuideline: item.isGuideline ?? source.is_guideline,
        jurisdiction,
        isPublicDomain: publicDomain,
        licenseTier: (publicDomain ? "public_domain" : "restricted") as LicenseTier,
      };
    });
    items = await enrichShortTrustedFeedItems(parsedItems, source, options);
  }

  const normalized = items.map((item) => {
    const publicDomain = item.isPublicDomain ?? isPublicDomainUrl(item.url);
    const licenseTier = computeLicenseTier({
      ...item,
      isPublicDomain: publicDomain,
    });
    return {
      ...item,
      jurisdiction: item.jurisdiction ?? jurisdiction,
      isPublicDomain: publicDomain,
      licenseTier,
    };
  });

  return applySocietyPrimaryDoiPolicy(normalized, source);
}

export async function planIngestion(
  items: FeedItem[],
  options: { now?: Date } = {},
): Promise<{
  kept: KeptCandidate[];
  summary: IngestSummary;
}> {
  const preKept: Array<{
    item: FeedItem;
    dedupe: Awaited<ReturnType<typeof dedupeForCandidate>>;
    licenseTier: LicenseTier;
  }> = [];
  const dropReasons: Record<string, number> = {};
  let dropped = 0;

  for (const item of items) {
    const result = prefilter({
      title: item.title,
      url: item.url,
      text: item.text,
      sourceName: item.sourceName,
      feedUrl: item.feedUrl,
      isGeneralFeed: item.isGeneralFeed,
      publishedAt: item.publishedAt,
      requirePublishedAt: true,
      now: options.now,
      isGuideline: item.isGuideline,
    });
    if (!result.keep) {
      dropped += 1;
      for (const reason of result.reasons) {
        dropReasons[reason] = (dropReasons[reason] ?? 0) + 1;
      }
      continue;
    }

    const dedupe = await dedupeForCandidate({
      url: item.url,
      title: item.title,
      text: item.text,
      sourceName: item.sourceName,
      sourceKind: item.sourceKind,
    });
    const licenseTier = computeLicenseTier({
      ...item,
      url: dedupe.normalizedUrl,
    });
    preKept.push({ item, dedupe, licenseTier });
  }

  // Group by storyClusterKey and promote highest-authority source (breaking ties
  // by public_domain > open_access > restricted) so secondary summaries never
  // suppress US_FDA or peer-reviewed primary sources.
  const bestWinnerByCluster = new Map<
    string,
    { rank: number; licenseTier: LicenseTier; dedupeKey: string }
  >();
  for (const entry of preKept) {
    const existing = bestWinnerByCluster.get(entry.dedupe.storyClusterKey);
    if (
      !existing ||
      resolveClusterWinner(existing.rank, entry.dedupe.authorityRank, {
        existingLicenseTier: existing.licenseTier,
        incomingLicenseTier: entry.licenseTier,
      }) === "promote_incoming"
    ) {
      bestWinnerByCluster.set(entry.dedupe.storyClusterKey, {
        rank: entry.dedupe.authorityRank,
        licenseTier: entry.licenseTier,
        dedupeKey: entry.dedupe.dedupeKey,
      });
    }
  }

  const seenDedupeKeys = new Set<string>();
  const kept: KeptCandidate[] = [];
  let suppressedDuplicates = 0;

  for (const { item, dedupe, licenseTier } of preKept) {
    if (seenDedupeKeys.has(dedupe.dedupeKey)) {
      suppressedDuplicates += 1;
      continue;
    }
    seenDedupeKeys.add(dedupe.dedupeKey);

    const winnerKey = bestWinnerByCluster.get(dedupe.storyClusterKey)
      ?.dedupeKey;
    const suppressedByCluster = winnerKey !== undefined &&
      winnerKey !== dedupe.dedupeKey;
    if (suppressedByCluster) {
      suppressedDuplicates += 1;
    }

    kept.push({
      ...item,
      url: dedupe.normalizedUrl,
      dedupeKey: dedupe.dedupeKey,
      storyClusterKey: dedupe.storyClusterKey,
      extractedIds: dedupe.extractedIds,
      authorityTier: dedupe.authorityTier,
      authorityRank: dedupe.authorityRank,
      suppressedByCluster,
      licenseTier,
    });
  }

  // Sort winners before suppressed cluster duplicates.
  kept.sort((a, b) => {
    if (a.suppressedByCluster !== b.suppressedByCluster) {
      return a.suppressedByCluster ? 1 : -1;
    }
    return b.authorityRank - a.authorityRank;
  });

  return {
    kept,
    summary: {
      fetched: items.length,
      kept: kept.filter((k) => !k.suppressedByCluster).length,
      dropped,
      suppressedDuplicates,
      dropReasons,
    },
  };
}

export async function runWithConcurrency<T, R>(
  items: T[],
  concurrency: number,
  worker: (item: T) => Promise<R>,
): Promise<PromiseSettledResult<R>[]> {
  const limit = Math.max(1, Math.floor(concurrency));
  const results = new Array<PromiseSettledResult<R>>(items.length);
  let nextIndex = 0;

  const runners = Array.from(
    { length: Math.min(limit, items.length) },
    async () => {
      while (true) {
        const idx = nextIndex;
        nextIndex += 1;
        if (idx >= items.length) break;
        const [settled] = await Promise.allSettled([worker(items[idx])]);
        results[idx] = settled;
      }
    },
  );

  await Promise.all(runners);
  return results;
}

export const MAX_INGEST_WALL_CLOCK_MS = 105_000;
export const INGEST_QUERY_CHUNK_SIZE = 80;
export const INGEST_INSERT_BATCH_SIZE = 50;

function chunkArray<T>(items: T[], size: number): T[][] {
  if (items.length === 0) return [];
  const chunks: T[][] = [];
  for (let i = 0; i < items.length; i += size) {
    chunks.push(items.slice(i, i + size));
  }
  return chunks;
}

export function buildPostgrestInFilter(values: string[]): string {
  const quoted = values.map((v) =>
    `"${v.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`
  );
  return `in.(${quoted.join(",")})`;
}

export interface IngestDeps {
  cronSecret?: string | null;
  supabase?: SupabaseAdminClient;
  fetchImpl?: FetchLike;
  sleepFn?: (ms: number) => Promise<void>;
  ncbiRateLimiter?: NcbiRateLimiter;
  now?: Date;
  maxWallClockMs?: number;
}

export async function handleRequest(
  req: Request,
  deps: IngestDeps = {},
): Promise<Response> {
  const startedAtMs = Date.now();
  const auth = verifyCronRequest(req, deps.cronSecret);
  if (!auth.ok) return auth.response;

  const body = (await req.json().catch(() => ({}))) as {
    items?: FeedItem[];
    dryRun?: boolean;
    dry_run?: boolean;
    strict_source_health?: boolean;
  };
  const isDryRun = body.dry_run === true || body.dryRun === true;
  const maxWallClockMs = deps.maxWallClockMs ?? MAX_INGEST_WALL_CLOCK_MS;

  if (Array.isArray(body.items)) {
    const planned = await planIngestion(body.items, { now: deps.now });
    return jsonResponse({ ...planned, dryRun: isDryRun }, 200);
  }

  const supabase = deps.supabase ?? (() => {
    const cfg = getSupabaseConfigFromEnv();
    return cfg ? createSupabaseAdminClient(cfg, deps.fetchImpl) : null;
  })();

  if (!supabase) {
    return jsonResponse(
      { error: "Supabase configuration missing for live ingestion." },
      500,
    );
  }

  const sources = await supabase.select<SourceRecord>(
    "sources",
    "active=eq.true&source_kind=neq.reference",
  );

  const fetchedAtDate = deps.now ?? new Date();
  const nowIso = fetchedAtDate.toISOString();
  const ncbiRateLimiter = deps.ncbiRateLimiter ?? defaultNcbiRateLimiter;
  const allItems: FeedItem[] = [];
  const sourceErrors: Array<{
    sourceId: string;
    sourceName: string;
    error: string;
    consecutiveFailures: number;
  }> = [];
  const succeededSources: SourceRecord[] = [];
  const failedSources: Array<{ source: SourceRecord; error: string }> = [];

  const settledSources = await runWithConcurrency(
    sources,
    4,
    async (source) => {
      const items = await fetchFeedItems(source, {
        fetchImpl: deps.fetchImpl,
        sleepFn: deps.sleepFn,
        ncbiRateLimiter,
        now: fetchedAtDate,
      });
      return { source, items };
    },
  );

  for (let i = 0; i < settledSources.length; i += 1) {
    const outcome = settledSources[i];
    const source = sources[i];
    if (outcome.status === "fulfilled") {
      allItems.push(...outcome.value.items);
      succeededSources.push(source);
    } else {
      const errMsg = outcome.reason instanceof Error
        ? outcome.reason.message
        : String(outcome.reason);
      const nextFailures =
        (typeof source.consecutive_failures === "number" &&
            Number.isFinite(source.consecutive_failures)
          ? source.consecutive_failures
          : 0) + 1;
      sourceErrors.push({
        sourceId: source.id,
        sourceName: source.name,
        error: errMsg,
        consecutiveFailures: nextFailures,
      });
      failedSources.push({ source, error: errMsg });
    }
  }

  const planned = await planIngestion(allItems, { now: fetchedAtDate });
  let persisted = 0;
  let attempted = 0;
  let skippedExisting = 0;
  let promotedClusterWinners = 0;
  let haltedByWallClock = false;

  if (!isDryRun && planned.kept.length > 0) {
    // 1. Batch lookup existing dedupe_keys
    const existingDedupeKeys = new Set<string>();
    const allDedupeKeys = [...new Set(planned.kept.map((k) => k.dedupeKey))];
    for (const chunk of chunkArray(allDedupeKeys, INGEST_QUERY_CHUNK_SIZE)) {
      const existingRows = await supabase.select<{
        id: string;
        dedupe_key?: string;
      }>(
        "raw_candidates",
        `select=id,dedupe_key&dedupe_key=${encodeURIComponent(buildPostgrestInFilter(chunk))}`,
      );
      for (const row of existingRows) {
        if (typeof row.dedupe_key === "string" && row.dedupe_key) {
          existingDedupeKeys.add(row.dedupe_key);
        }
      }
    }

    const newCandidates = planned.kept.filter((c) =>
      !existingDedupeKeys.has(c.dedupeKey)
    );
    skippedExisting = planned.kept.length - newCandidates.length;

    // 2. Batch lookup existing non-URL cluster peers
    const clusterKeysToCheck = [
      ...new Set(
        newCandidates
          .filter((c) =>
            !c.suppressedByCluster &&
            !c.storyClusterKey.startsWith("cluster:url:") &&
            !c.storyClusterKey.startsWith("url:")
          )
          .map((c) => c.storyClusterKey),
      ),
    ];
    const peersByCluster = new Map<
      string,
      Array<{
        id: string;
        external_url: string;
        story_cluster_key?: string;
        ingest_status: string;
        status?: string | null;
        license_tier?: string | null;
      }>
    >();

    for (const chunk of chunkArray(clusterKeysToCheck, INGEST_QUERY_CHUNK_SIZE)) {
      const peerRows = await supabase.select<{
        id: string;
        external_url: string;
        story_cluster_key?: string;
        ingest_status: string;
        status?: string | null;
        license_tier?: string | null;
      }>(
        "raw_candidates",
        `select=id,external_url,story_cluster_key,ingest_status,status,license_tier&story_cluster_key=${encodeURIComponent(buildPostgrestInFilter(chunk))}`,
      );
      for (const peer of peerRows) {
        if (typeof peer.story_cluster_key === "string" && peer.story_cluster_key) {
          const list = peersByCluster.get(peer.story_cluster_key) ?? [];
          list.push(peer);
          peersByCluster.set(peer.story_cluster_key, list);
        }
      }
    }

    // 3. Resolve cluster winners vs existing DB peers and prepare chunked rows
    const peerIdsToDemote = new Set<string>();
    const rowsToInsert: Record<string, unknown>[] = [];

    for (const candidate of newCandidates) {
      let ingestStatus: "pending_vet" | "skipped_duplicate" =
        candidate.suppressedByCluster ? "skipped_duplicate" : "pending_vet";

      if (ingestStatus === "pending_vet") {
        const peers = peersByCluster.get(candidate.storyClusterKey) ?? [];
        for (const peer of peers) {
          const peerRank = classifySourceAuthority({ url: peer.external_url })
            .rank;
          const effectiveIngestStatus = peer.status === "vet_failed"
            ? "vet_failed"
            : peer.ingest_status;
          const decision = resolveClusterWinner(
            peerRank,
            candidate.authorityRank,
            {
              existingIngestStatus: effectiveIngestStatus,
              existingLicenseTier: peer.license_tier ?? null,
              incomingLicenseTier: candidate.licenseTier,
            },
          );
          if (decision === "promote_incoming") {
            if (peer.ingest_status === "pending_vet" && peer.id) {
              peerIdsToDemote.add(peer.id);
            }
          } else {
            ingestStatus = "skipped_duplicate";
            break;
          }
        }
      }

      const licenseTier = computeLicenseTier(candidate);
      rowsToInsert.push({
        source_id: candidate.sourceId ?? null,
        external_url: candidate.url,
        external_id: candidate.externalId ?? null,
        title: candidate.title,
        raw_text: candidate.text,
        dedupe_key: candidate.dedupeKey,
        story_cluster_key: candidate.storyClusterKey,
        extracted_ids: candidate.extractedIds,
        ingest_status: ingestStatus,
        status: "quarantined_auto",
        fetched_at: nowIso,
        source_published_at: candidate.publishedAt ?? null,
        license_tier: licenseTier,
        raw_text_purge_after: computeRawTextPurgeAfter(
          { ...candidate, licenseTier },
          fetchedAtDate,
        ),
      });
    }

    // 4. Batch demote displaced pending_vet cluster peers
    for (
      const idChunk of chunkArray([...peerIdsToDemote], INGEST_QUERY_CHUNK_SIZE)
    ) {
      await supabase.update(
        "raw_candidates",
        `id=${encodeURIComponent(buildPostgrestInFilter(idChunk))}&ingest_status=eq.pending_vet`,
        { ingest_status: "skipped_duplicate" },
      );
      promotedClusterWinners += idChunk.length;
    }

    // 5. Batch insert new raw_candidates with ignore-duplicates & wall-clock guard
    for (const batchRows of chunkArray(rowsToInsert, INGEST_INSERT_BATCH_SIZE)) {
      if (Date.now() - startedAtMs >= maxWallClockMs) {
        haltedByWallClock = true;
        break;
      }
      attempted += batchRows.length;
      await supabase.insert("raw_candidates", batchRows, {
        returning: false,
        onConflict: "dedupe_key",
        ignoreDuplicates: true,
      });
      persisted += batchRows.length;
    }
  }

  // Update public.sources health telemetry AFTER persistence completes so
  // failed or truncated runs never advance last_fetched_at.
  if (!isDryRun) {
    if (!haltedByWallClock) {
      for (const source of succeededSources) {
        await supabase.update(
          "sources",
          `id=eq.${encodeURIComponent(source.id)}`,
          {
            last_fetched_at: nowIso,
            last_attempted_at: nowIso,
            last_fetch_status: "ok",
            last_fetch_error: null,
            consecutive_failures: 0,
          },
        ).catch(() =>
          supabase.update(
            "sources",
            `id=eq.${encodeURIComponent(source.id)}`,
            { last_fetched_at: nowIso },
          ).catch(() => [])
        );
      }
    }

    for (const failed of failedSources) {
      const nextFailures =
        (typeof failed.source.consecutive_failures === "number" &&
            Number.isFinite(failed.source.consecutive_failures)
          ? failed.source.consecutive_failures
          : 0) + 1;
      await supabase.update(
        "sources",
        `id=eq.${encodeURIComponent(failed.source.id)}`,
        {
          last_attempted_at: nowIso,
          last_fetch_status: "error",
          last_fetch_error: failed.error.slice(0, 1000),
          consecutive_failures: nextFailures,
        },
      ).catch(() => []);
    }
  }

  const persistenceProgress = {
    totalKept: planned.kept.length,
    attempted: isDryRun ? 0 : attempted,
    persisted,
    skippedExisting,
    completed: isDryRun || !haltedByWallClock,
    haltedByWallClock,
  };
  const allSourcesFailed = sources.length > 0 &&
    sourceErrors.length === sources.length;
  const runStatus = allSourcesFailed
    ? "all_sources_failed"
    : !persistenceProgress.completed
    ? "incomplete_persistence"
    : sourceErrors.length > 0
    ? "partial_source_errors"
    : "ok";
  const httpStatus = (
    allSourcesFailed ||
    !persistenceProgress.completed ||
    (body.strict_source_health === true && sourceErrors.length > 0)
  )
    ? 502
    : 200;

  const maxConsecutiveSourceFailures = sourceErrors.reduce(
    (maxVal, err) => Math.max(maxVal, err.consecutiveFailures),
    0,
  );

  return jsonResponse({
    status: runStatus,
    sourceErrorCount: sourceErrors.length,
    sourceErrors,
    persistenceProgress,
    maxConsecutiveSourceFailures,
    dryRun: isDryRun,
    sourcesProcessed: sources.length,
    persisted,
    promotedClusterWinners,
    summary: planned.summary,
  }, httpStatus);
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
