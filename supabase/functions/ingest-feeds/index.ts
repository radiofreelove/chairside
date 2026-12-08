// Chairside feed ingestion Edge Function.
//
// Protected by constant-time X-Chairside-Cron-Secret authentication (POST only).
// Implements RSS 2.0, Atom 1.0, RDF 1.0, PubMed E-utilities (esearch -> efetch
// XML with NCBI_API_KEY, tool=chairside, email, rate throttle), Europe PMC
// (SRC:MED + FIRST_PDATE range, sorted in code), and openFDA adapters.
// Detects HTTP-200-HTML bot walls, enforces AbortSignal.timeout(15000),
// isolates per-source errors, runs prefilter + dedupe/authority clustering,
// and writes raw_candidates rows with ingest_status = 'pending_vet'.

import { readEnv, jsonResponse, verifyCronRequest } from "../_shared/edge_auth.ts";
import {
  classifySourceAuthority,
  dedupeForCandidate,
  type ExtractedStudyIds,
  resolveClusterWinner,
} from "../_shared/dedupe.ts";
import { prefilter } from "../_shared/prefilter.ts";
import {
  createSupabaseAdminClient,
  type FetchLike,
  getSupabaseConfigFromEnv,
  type SupabaseAdminClient,
} from "../_shared/supabase_client.ts";

export interface SourceRecord {
  id: string;
  name: string;
  feed_url: string;
  source_kind:
    | "api"
    | "rss"
    | "reference"
    | "pubmed_query"
    | "europe_pmc_query";
  active?: boolean;
  is_general_feed?: boolean;
  is_guideline?: boolean;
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
}

export interface KeptCandidate extends FeedItem {
  dedupeKey: string;
  storyClusterKey: string;
  extractedIds: ExtractedStudyIds;
  authorityTier: string;
  authorityRank: number;
  suppressedByCluster: boolean;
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

const NAMED_ENTITIES: Record<string, string> = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
  nbsp: " ",
  ndash: "-",
  mdash: "-",
  lsquo: "'",
  rsquo: "'",
  ldquo: '"',
  rdquo: '"',
};

export function decodeHtmlEntities(input: string): string {
  // Decode character references in a single pass, including double-escaped
  // entities common in RSS feeds (e.g. &amp;amp; -> &).
  let current = input;
  for (let pass = 0; pass < 2; pass += 1) {
    const next = current.replace(
      /&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);/g,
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

export function stripHtml(input: string): string {
  return decodeHtmlEntities(unwrapCdata(input))
    .replace(/<script[\s\S]*?<\/script>/gi, " ")
    .replace(/<style[\s\S]*?<\/style>/gi, " ")
    .replace(/<[^>]+>/g, " ")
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
      `<${escaped}(?:\\s[^>]*)?>([\\s\\S]*?)<\\/${escaped}>`,
      "i",
    );
    const match = block.match(re);
    if (match && match[1]) {
      return match[1];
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

export function isHtmlBotWall(
  body: string,
  contentType: string | null,
  expected: "xml" | "json",
): boolean {
  const ct = (contentType ?? "").toLowerCase();
  const trimmed = body.trim();
  const head = trimmed.slice(0, 800).toLowerCase();

  if (expected === "json") {
    if (ct.includes("text/html") || ct.includes("application/xhtml+xml")) {
      return true;
    }
    if (
      head.startsWith("<!doctype html") ||
      head.startsWith("<html") ||
      head.startsWith("<head")
    ) {
      return true;
    }
    if (!trimmed.startsWith("{") && !trimmed.startsWith("[")) {
      return /<html|cloudflare|cf-browser-verification|just a moment/i.test(
        head,
      );
    }
    return false;
  }

  // expected === "xml"
  const looksLikeFeedOrXml =
    /^<\?xml\b|^<(?:rss|feed|rdf:rdf|pubmedarticleset|esearchresult)\b/i.test(
      trimmed,
    );
  if (
    (ct.includes("text/html") || ct.includes("application/xhtml+xml")) &&
    !looksLikeFeedOrXml
  ) {
    return true;
  }
  if (
    head.startsWith("<!doctype html") ||
    head.startsWith("<html") ||
    (!looksLikeFeedOrXml &&
      /(?:<html\b|cf-browser-verification|just a moment\.\.\.|access denied|verify you are human)/i
        .test(head))
  ) {
    return true;
  }
  return false;
}

export function parseRssItems(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const blocks = xml.split(/<item(?:\s[^>]*)?>/i).slice(1);
  for (const rawBlock of blocks) {
    const block = rawBlock.split(/<\/item>/i)[0] ?? rawBlock;
    const title = stripHtml(extractTagValue(block, ["title"]));
    const linkRaw = extractTagValue(block, ["link", "guid"]);
    const url = decodeHtmlEntities(unwrapCdata(linkRaw)).trim();
    const desc = stripHtml(
      extractTagValue(block, ["content:encoded", "description", "summary"]),
    );
    const pubDate = parseDateToIso(
      extractTagValue(block, ["pubDate", "dc:date", "published", "updated"]),
    );
    const guid = stripHtml(extractTagValue(block, ["guid"])) || null;

    if (title && url) {
      items.push({
        title,
        url,
        text: desc || title,
        publishedAt: pubDate,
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
      if (href && rel === "alternate") {
        url = decodeHtmlEntities(href).trim();
        break;
      }
      if (href && !url) {
        url = decodeHtmlEntities(href).trim();
      }
    }
    if (!url) {
      url = decodeHtmlEntities(unwrapCdata(extractTagValue(block, ["link"])))
        .trim();
    }

    const text = stripHtml(extractTagValue(block, ["content", "summary"]));
    const publishedAt = parseDateToIso(
      extractTagValue(block, ["updated", "published", "dc:date"]),
    );
    const entryId = stripHtml(extractTagValue(block, ["id"])) || null;

    if (title && url) {
      items.push({
        title,
        url,
        text: text || title,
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
    const url = linkValue || rdfAbout;
    const description = stripHtml(
      extractTagValue(block, ["description", "content:encoded"]),
    );
    const dcIdentifier = stripHtml(
      extractTagValue(block, ["dc:identifier", "prism:doi"]),
    );
    const combinedText = [description, dcIdentifier].filter(Boolean).join(" ")
      .trim();
    const publishedAt = parseDateToIso(
      extractTagValue(block, ["dc:date", "prism:publicationDate", "pubDate"]),
    );

    if (title && url) {
      items.push({
        title,
        url,
        text: combinedText || title,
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

function parsePubmedDate(articleXml: string): string | null {
  const articleDate = articleXml.match(
    /<ArticleDate[^>]*>[\s\S]*?<Year>(\d{4})<\/Year>[\s\S]*?<Month>(\d{1,2})<\/Month>[\s\S]*?<Day>(\d{1,2})<\/Day>/i,
  );
  if (articleDate) {
    const [, y, m, d] = articleDate;
    return `${y}-${m.padStart(2, "0")}-${d.padStart(2, "0")}T00:00:00.000Z`;
  }
  const pubDate = articleXml.match(
    /<PubDate>[\s\S]*?<Year>(\d{4})<\/Year>(?:[\s\S]*?<Month>([^<]+)<\/Month>)?(?:[\s\S]*?<Day>(\d{1,2})<\/Day>)?/i,
  );
  if (pubDate) {
    const y = pubDate[1];
    const mRaw = (pubDate[2] ?? "01").trim().toLowerCase();
    const m = /^\d+$/.test(mRaw)
      ? mRaw.padStart(2, "0")
      : (MONTH_MAP[mRaw.slice(0, 3)] ?? "01");
    const d = (pubDate[3] ?? "01").padStart(2, "0");
    return `${y}-${m}-${d}T00:00:00.000Z`;
  }
  return null;
}

export function parsePubmedEfetchXml(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const articles = xml.split(/<PubmedArticle(?:\s[^>]*)?>/i).slice(1);
  for (const rawArticle of articles) {
    const article = rawArticle.split(/<\/PubmedArticle>/i)[0] ?? rawArticle;
    const pmid = stripHtml(
      article.match(/<PMID[^>]*>(\d+)<\/PMID>/i)?.[1] ?? "",
    );
    const title = stripHtml(extractTagValue(article, ["ArticleTitle"]));
    if (!pmid || !title) continue;

    const abstractParts: string[] = [];
    for (
      const match of article.matchAll(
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
      extractTagValue(article, ["ISOAbbreviation", "Title"]),
    );
    const doi = stripHtml(
      article.match(/<ArticleId\s+IdType="doi"[^>]*>([\s\S]*?)<\/ArticleId>/i)
        ?.[1] ?? "",
    );
    const pubTypes = [
      ...article.matchAll(/<PublicationType[^>]*>([\s\S]*?)<\/PublicationType>/gi),
    ].map((m) => stripHtml(m[1] ?? ""));
    const ncts = [
      ...article.matchAll(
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
      publishedAt: parsePubmedDate(article),
      externalId: pmid,
      isGuideline,
    });
  }
  return items;
}

export interface AdapterOptions {
  fetchImpl?: FetchLike;
  ncbiApiKey?: string;
  ncbiEmail?: string;
  sleepFn?: (ms: number) => Promise<void>;
  now?: Date;
}

const defaultSleep = (ms: number) =>
  new Promise<void>((resolve) => setTimeout(resolve, ms));

export async function fetchWithTimeout(
  url: string,
  expected: "xml" | "json",
  fetchImpl: FetchLike = fetch,
): Promise<string> {
  const res = await fetchImpl(url, {
    method: "GET",
    headers: {
      Accept: expected === "json"
        ? "application/json, text/plain;q=0.9"
        : "application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9",
      "User-Agent": "ChairsideIngest/1.0 (+https://readchairside.com)",
    },
    signal: AbortSignal.timeout(15000),
  });

  if (!res.ok) {
    throw new Error(`HTTP ${res.status} fetching ${url}`);
  }

  const body = await res.text();
  if (isHtmlBotWall(body, res.headers.get("content-type"), expected)) {
    throw new BotWallError(url, "Received HTML instead of expected payload");
  }
  return body;
}

export async function fetchPubmedQuery(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const sleepFn = options.sleepFn ?? defaultSleep;
  const apiKey = options.ncbiApiKey ?? readEnv("NCBI_API_KEY");
  const email = options.ncbiEmail ?? readEnv("NCBI_CONTACT_EMAIL") ??
    "editorial@readchairside.com";

  const esearchUrl = new URL(source.feed_url);
  esearchUrl.searchParams.set("db", "pubmed");
  esearchUrl.searchParams.set("retmode", "json");
  if (!esearchUrl.searchParams.has("sort")) {
    esearchUrl.searchParams.set("sort", "pub_date");
  }
  if (!esearchUrl.searchParams.has("retmax")) {
    esearchUrl.searchParams.set("retmax", "25");
  }
  esearchUrl.searchParams.set("tool", "chairside");
  esearchUrl.searchParams.set("email", email);
  if (apiKey) {
    esearchUrl.searchParams.set("api_key", apiKey);
  }

  const searchJsonRaw = await fetchWithTimeout(
    esearchUrl.toString(),
    "json",
    fetchImpl,
  );
  const searchJson = JSON.parse(searchJsonRaw) as {
    esearchresult?: { idlist?: string[] };
  };
  const ids = (searchJson.esearchresult?.idlist ?? []).filter((id) =>
    /^\d+$/.test(id)
  );
  if (ids.length === 0) return [];

  // Respect NCBI rate limits: <= 10 req/s with API key, <= 3 req/s without.
  await sleepFn(apiKey ? 120 : 350);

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

  const efetchXml = await fetchWithTimeout(
    efetchUrl.toString(),
    "xml",
    fetchImpl,
  );
  return parsePubmedEfetchXml(efetchXml).map((item) => ({
    ...item,
    sourceId: source.id,
    sourceName: source.name,
    feedUrl: source.feed_url,
    sourceKind: source.source_kind,
  }));
}

interface EuropePmcRecord {
  pmid?: string;
  doi?: string;
  title?: string;
  abstractText?: string;
  journalTitle?: string;
  firstPublicationDate?: string;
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
    const title = stripHtml(rec.title ?? "");
    if (!title || (!pmid && !rec.doi)) continue;

    const url = pmid
      ? `https://pubmed.ncbi.nlm.nih.gov/${pmid}/`
      : `https://doi.org/${rec.doi}`;
    const pubTypes = rec.pubTypeList?.pubType ?? [];
    const text = [
      stripHtml(rec.abstractText ?? ""),
      rec.journalTitle ? `Journal: ${rec.journalTitle}.` : "",
      pubTypes.length ? `Publication type: ${pubTypes.join(", ")}.` : "",
      pmid ? `PMID: ${pmid}.` : "",
      rec.doi ? `DOI: ${rec.doi}.` : "",
    ]
      .filter(Boolean)
      .join(" ")
      .trim();

    items.push({
      title,
      url,
      text: text || title,
      publishedAt: parseDateToIso(rec.firstPublicationDate),
      externalId: pmid ?? rec.doi ?? null,
      isGuideline: pubTypes.some((pt) => /guideline/i.test(pt)),
    });
  }
  return items;
}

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
  let query = url.searchParams.get("query") ?? "Neoplasms";
  if (!/\bSRC:MED\b/i.test(query)) {
    query = `(${query}) AND SRC:MED`;
  }
  if (!/\bFIRST_PDATE:/i.test(query)) {
    query = `${query} AND FIRST_PDATE:[${startDate} TO ${endDate}]`;
  }
  url.searchParams.set("query", query);
  url.searchParams.set("format", "json");
  url.searchParams.set("resultType", "core");
  if (!url.searchParams.has("pageSize")) {
    url.searchParams.set("pageSize", "25");
  }

  const raw = await fetchWithTimeout(url.toString(), "json", fetchImpl);
  return parseEuropePmcResponse(raw).map((item) => ({
    ...item,
    sourceId: source.id,
    sourceName: source.name,
    feedUrl: source.feed_url,
    sourceKind: source.source_kind,
  }));
}

export async function fetchOpenFdaApprovals(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const url = new URL(source.feed_url);
  if (!url.searchParams.has("search")) {
    url.searchParams.set("search", 'submissions.submission_status:"AP"');
  }
  if (!url.searchParams.has("sort")) {
    url.searchParams.set("sort", "submissions.submission_status_date:desc");
  }
  if (!url.searchParams.has("limit")) {
    url.searchParams.set("limit", "25");
  }

  const raw = await fetchWithTimeout(url.toString(), "json", fetchImpl);
  const json = JSON.parse(raw) as {
    results?: Array<{
      application_number?: string;
      sponsor_name?: string;
      openfda?: {
        brand_name?: string[];
        generic_name?: string[];
        indication_and_usage?: string[];
      };
      products?: Array<{
        brand_name?: string;
        active_ingredients?: Array<{ name?: string }>;
      }>;
      submissions?: Array<{
        submission_type?: string;
        submission_number?: string;
        submission_status?: string;
        submission_status_date?: string;
        submission_class_code_description?: string;
      }>;
    }>;
  };

  const items: FeedItem[] = [];
  for (const row of json.results ?? []) {
    const appNo = row.application_number?.trim() ?? "";
    const approvedSubs = (row.submissions ?? [])
      .filter((s) => s.submission_status === "AP" && s.submission_status_date)
      .sort((a, b) =>
        (b.submission_status_date ?? "").localeCompare(
          a.submission_status_date ?? "",
        )
      );
    const latest = approvedSubs[0];
    if (!appNo || !latest?.submission_status_date) continue;

    const rawDate = latest.submission_status_date;
    const isoDate = /^\d{8}$/.test(rawDate)
      ? `${rawDate.slice(0, 4)}-${rawDate.slice(4, 6)}-${rawDate.slice(6, 8)}T00:00:00.000Z`
      : parseDateToIso(rawDate);

    const drugNames = [
      ...(row.openfda?.generic_name ?? []),
      ...(row.openfda?.brand_name ?? []),
      ...(row.products?.map((p) => p.brand_name ?? "") ?? []),
    ].filter(Boolean);
    const primaryDrug = drugNames[0] ?? appNo;
    const indication = (row.openfda?.indication_and_usage ?? []).join(" ");
    const numericApp = appNo.replace(/^[A-Za-z]+/, "");

    items.push({
      title: `FDA approves ${primaryDrug} (${appNo})`,
      url: `https://www.accessdata.fda.gov/scripts/cder/daf/index.cfm?event=overview.process&ApplNo=${encodeURIComponent(numericApp || appNo)}`,
      text: [
        `FDA approval ${appNo} for ${drugNames.join(", ") || primaryDrug}.`,
        row.sponsor_name ? `Sponsor: ${row.sponsor_name}.` : "",
        latest.submission_class_code_description
          ? `Submission class: ${latest.submission_class_code_description}.`
          : "",
        indication,
      ].filter(Boolean).join(" "),
      publishedAt: isoDate,
      externalId: `${appNo}-${latest.submission_type ?? "SUB"}-${latest.submission_number ?? rawDate}`,
      sourceId: source.id,
      sourceName: source.name,
      feedUrl: source.feed_url,
      sourceKind: source.source_kind,
      isGeneralFeed: true,
    });
  }
  return items;
}

export async function fetchFeedItems(
  source: SourceRecord,
  options: AdapterOptions = {},
): Promise<FeedItem[]> {
  if (source.source_kind === "reference") {
    return [];
  }

  const lowerUrl = source.feed_url.toLowerCase();
  if (
    source.source_kind === "pubmed_query" ||
    (source.source_kind === "api" &&
      lowerUrl.includes("eutils.ncbi.nlm.nih.gov"))
  ) {
    return await fetchPubmedQuery(source, options);
  }

  if (
    source.source_kind === "europe_pmc_query" ||
    (source.source_kind === "api" && lowerUrl.includes("ebi.ac.uk/europepmc"))
  ) {
    return await fetchEuropePmcQuery(source, options);
  }

  if (
    source.source_kind === "api" &&
    lowerUrl.includes("api.fda.gov/drug/drugsfda.json")
  ) {
    return await fetchOpenFdaApprovals(source, options);
  }

  const xml = await fetchWithTimeout(
    source.feed_url,
    "xml",
    options.fetchImpl ?? fetch,
  );
  return parseFeedXml(xml).map((item) => ({
    ...item,
    sourceId: source.id,
    sourceName: source.name,
    feedUrl: source.feed_url,
    sourceKind: source.source_kind,
    isGeneralFeed: source.is_general_feed,
    isGuideline: item.isGuideline ?? source.is_guideline,
  }));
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
    preKept.push({ item, dedupe });
  }

  // Group by storyClusterKey and promote highest-authority source so secondary
  // summaries never suppress US_FDA or peer-reviewed primary sources.
  const bestRankByCluster = new Map<string, number>();
  const bestDedupeKeyByCluster = new Map<string, string>();
  for (const entry of preKept) {
    const currentBest = bestRankByCluster.get(entry.dedupe.storyClusterKey) ??
      -1;
    if (entry.dedupe.authorityRank > currentBest) {
      bestRankByCluster.set(
        entry.dedupe.storyClusterKey,
        entry.dedupe.authorityRank,
      );
      bestDedupeKeyByCluster.set(
        entry.dedupe.storyClusterKey,
        entry.dedupe.dedupeKey,
      );
    }
  }

  const seenDedupeKeys = new Set<string>();
  const kept: KeptCandidate[] = [];
  let suppressedDuplicates = 0;

  for (const { item, dedupe } of preKept) {
    if (seenDedupeKeys.has(dedupe.dedupeKey)) {
      suppressedDuplicates += 1;
      continue;
    }
    seenDedupeKeys.add(dedupe.dedupeKey);

    const winnerKey = bestDedupeKeyByCluster.get(dedupe.storyClusterKey);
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

export interface IngestDeps {
  cronSecret?: string | null;
  supabase?: SupabaseAdminClient;
  fetchImpl?: FetchLike;
  sleepFn?: (ms: number) => Promise<void>;
  now?: Date;
}

export async function handleRequest(
  req: Request,
  deps: IngestDeps = {},
): Promise<Response> {
  const auth = verifyCronRequest(req, deps.cronSecret);
  if (!auth.ok) return auth.response;

  const body = (await req.json().catch(() => ({}))) as {
    items?: FeedItem[];
    dryRun?: boolean;
  };

  if (Array.isArray(body.items)) {
    const planned = await planIngestion(body.items, { now: deps.now });
    return jsonResponse(planned, 200);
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

  const allItems: FeedItem[] = [];
  const sourceErrors: Array<{
    sourceId: string;
    sourceName: string;
    error: string;
  }> = [];

  for (const source of sources) {
    try {
      const items = await fetchFeedItems(source, {
        fetchImpl: deps.fetchImpl,
        sleepFn: deps.sleepFn,
        now: deps.now,
      });
      allItems.push(...items);
      await supabase.update(
        "sources",
        `id=eq.${encodeURIComponent(source.id)}`,
        { last_fetched_at: (deps.now ?? new Date()).toISOString() },
      );
    } catch (err) {
      sourceErrors.push({
        sourceId: source.id,
        sourceName: source.name,
        error: err instanceof Error ? err.message : String(err),
      });
    }
  }

  const planned = await planIngestion(allItems, { now: deps.now });
  let persisted = 0;
  let promotedClusterWinners = 0;

  if (!body.dryRun) {
    for (const candidate of planned.kept) {
      const existingByUrl = await supabase.select<{ id: string }>(
        "raw_candidates",
        `select=id&dedupe_key=eq.${encodeURIComponent(candidate.dedupeKey)}`,
      );
      if (existingByUrl.length > 0) continue;

      let ingestStatus: "pending_vet" | "skipped_duplicate" =
        candidate.suppressedByCluster ? "skipped_duplicate" : "pending_vet";

      if (ingestStatus === "pending_vet") {
        const existingClusterPeers = await supabase.select<{
          id: string;
          external_url: string;
          ingest_status: string;
        }>(
          "raw_candidates",
          `select=id,external_url,ingest_status&story_cluster_key=eq.${encodeURIComponent(candidate.storyClusterKey)}`,
        );

        for (const peer of existingClusterPeers) {
          if (peer.ingest_status === "skipped_duplicate") continue;
          const peerRank = classifySourceAuthority({ url: peer.external_url })
            .rank;
          const decision = resolveClusterWinner(
            peerRank,
            candidate.authorityRank,
          );
          if (decision === "promote_incoming") {
            if (peer.ingest_status === "pending_vet") {
              await supabase.update(
                "raw_candidates",
                `id=eq.${encodeURIComponent(peer.id)}`,
                { ingest_status: "skipped_duplicate" },
              );
              promotedClusterWinners += 1;
            }
          } else {
            ingestStatus = "skipped_duplicate";
            break;
          }
        }
      }

      await supabase.insert("raw_candidates", {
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
        fetched_at: (deps.now ?? new Date()).toISOString(),
      }, { returning: false });
      persisted += 1;
    }
  }

  return jsonResponse({
    sourcesProcessed: sources.length,
    sourceErrors,
    persisted,
    promotedClusterWinners,
    summary: planned.summary,
  }, 200);
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
