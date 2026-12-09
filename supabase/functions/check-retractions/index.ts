// Chairside published-story retraction and URL liveness sweep Edge Function.
//
// Protected by constant-time X-Chairside-Cron-Secret authentication (POST only).
// Sweeps up to 400 (default) published stories with retraction_status = 'clear'
// in a single weekly invocation (concurrency = 8 via Promise.allSettled) across
// all 4 primary retraction / withdrawal channels:
// (a) Primary HTTPS URL liveness (404, 410, 451, HTTP downgrade, SSRF/unsafe).
// (b) Crossref / Retraction Watch for DOIs (plus PubMed / Europe PMC DOI
//     resolution and raw_candidates.extracted_ids.doi backfill for DOI-less PMIDs).
// (c) Batch PubMed efetch/esummary checks for Retracted Publication,
//     Expression of Concern, Withdrawn, RetractionIn, and ExpressionOfConcernIn.
// (d) FDA Withdrawn Cancer Accelerated Approvals table matching (once per run)
//     and ClinicalTrials.gov v2 re-checks (WITHDRAWN, SUSPENDED, and
//     safety/futility/accrual TERMINATED while sparing positive-efficacy stops).

import { jsonResponse, readEnv, verifyCronRequest } from "../_shared/edge_auth.ts";
import {
  extractAllNctIds,
  extractDoi,
  extractPmid,
} from "../_shared/dedupe.ts";
import { isValidHttpsUrl } from "../_shared/post_validator.ts";
import {
  createSupabaseAdminClient,
  type FetchLike,
  getSupabaseConfigFromEnv,
  type SupabaseAdminClient,
} from "../_shared/supabase_client.ts";
import { checkCrossrefIntegrity } from "../_shared/crossref.ts";
import { checkClinicalTrialIntegrity } from "../_shared/clinical_trials.ts";
import {
  isPublicHttpsUrl,
  safeFetch,
  UnsafeUrlError,
  validatePublicHttpsUrl,
} from "../_shared/url_guard.ts";

export const DEFAULT_RETRACTION_BATCH_SIZE = 400;
export const MAX_RETRACTION_BATCH_SIZE = 500;
export const RETRACTION_CONCURRENCY = 8;
export const FDA_WITHDRAWN_ACCELERATED_APPROVALS_URL =
  "https://www.fda.gov/drugs/cancer-approvals/withdrawn-cancer-accelerated-approvals";

export interface StoryExtractedIds {
  doi?: string | null;
  pmid?: string | null;
  nct_id?: string | null;
  nct_ids?: string[] | null;
  [key: string]: unknown;
}

export interface PublishedStoryRow {
  id: string;
  raw_candidate_id?: string | null;
  headline: string;
  why_it_matters?: string | null;
  layer_two_body?: string | null;
  primary_source_url: string;
  study_context?: string | null;
  jurisdiction?: string | null;
  approval_pathway?: string | null;
  retraction_status: string;
  extracted_ids?: StoryExtractedIds | null;
}

export interface LivenessResult {
  alive: boolean;
  compromised: boolean;
  statusCode: number | null;
  reasons: string[];
  warnings: string[];
}

export interface PubmedRetractionInfo {
  pmid: string;
  doi: string | null;
  reasons: string[];
  warnings: string[];
}

export interface WithdrawnFdaApproval {
  drugRaw: string;
  drugTokens: string[];
  indicationRaw: string;
  indicationTokens: string[];
  urls: string[];
  withdrawnDate: string | null;
}

export interface RetractionSweepOutcome {
  storyId: string;
  compromised: boolean;
  reasons: string[];
  warnings: string[];
  diagnosticNotes?: string[];
  resolvedDoi: string | null;
  checkedAt: string;
}

const PUBMED_RETRACTED_TYPE_RE =
  /\b(?:retracted\s+publication|expression\s+of\s+concern|withdrawn)\b/i;

const DRUG_NOISE_TOKENS = new Set([
  "tablets",
  "tablet",
  "capsules",
  "capsule",
  "injection",
  "injectable",
  "solution",
  "hydrochloride",
  "sodium",
  "maleate",
  "acetate",
  "phosphate",
  "sulfate",
  "besylate",
  "mesylate",
  "tartrate",
  "citrate",
  "accelerated",
  "approval",
  "withdrawn",
  "plus",
  "drug",
  "cancer",
]);

const INDICATION_NOISE_TOKENS = new Set([
  "adult",
  "adults",
  "patient",
  "patients",
  "treatment",
  "indicated",
  "with",
  "from",
  "that",
  "have",
  "received",
  "prior",
  "line",
  "lines",
  "therapy",
  "therapies",
  "systemic",
  "relapsed",
  "refractory",
  "advanced",
  "metastatic",
  "locally",
  "unresectable",
  "cancer",
  "cancers",
  "carcinoma",
  "tumor",
  "tumors",
  "disease",
  "cell",
  "cells",
  "whose",
  "after",
  "following",
  "who",
  "are",
  "for",
  "and",
  "the",
]);

function decodeBasicHtmlEntities(text: string): string {
  return text
    .replace(/&nbsp;/gi, " ")
    .replace(/&amp;/gi, "&")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">")
    .replace(/&quot;/gi, '"')
    .replace(/&#39;|&apos;/gi, "'")
    .replace(/&ndash;|&mdash;/gi, "-")
    .replace(/&#(\d+);/g, (_m, dec) => {
      const code = Number.parseInt(dec, 10);
      return Number.isFinite(code) ? String.fromCharCode(code) : "";
    })
    .replace(/&#x([0-9a-f]+);/gi, (_m, hex) => {
      const code = Number.parseInt(hex, 16);
      return Number.isFinite(code) ? String.fromCharCode(code) : "";
    });
}

function stripCellHtml(html: string): string {
  return decodeBasicHtmlEntities(html.replace(/<[^>]+>/g, " "))
    .replace(/\s+/g, " ")
    .trim();
}

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function unwrapArchiveUrl(rawUrl: string): string {
  const trimmed = rawUrl.trim();
  const archiveMatch = trimmed.match(
    /^https?:\/\/(?:wayback\.archive-it\.org\/[^/]+\/[^/]+|web\.archive\.org\/web\/[^/]+)\/(https?:\/{1,2}[^\s"'<>]+)$/i,
  );
  if (!archiveMatch) return trimmed;
  return archiveMatch[1].replace(/^(https?):\/([^/])/i, "$1://$2");
}

function normalizeUrlForComparison(rawUrl: string): string | null {
  try {
    const unwrapped = unwrapArchiveUrl(rawUrl);
    const parsed = new URL(unwrapped, "https://www.fda.gov");
    if (
      parsed.protocol === "http:" &&
      parsed.hostname.toLowerCase().endsWith("fda.gov")
    ) {
      parsed.protocol = "https:";
    }
    const path = parsed.pathname.replace(/\/+$/, "") || "/";
    return `${parsed.protocol}//${parsed.hostname.toLowerCase()}${path}`;
  } catch {
    return null;
  }
}

export const FDA_SHORTAGE_RESOLVED_NOTE =
  "FDA openFDA now lists this drug shortage as Resolved; review and add a resolution update or archive.";

export interface FdaShortageUrlInfo {
  isShortageUrl: boolean;
  genericName: string | null;
  isActive: boolean;
  statusCode: string | null;
}

export interface FdaShortageResolutionResult {
  checked: boolean;
  resolved: boolean;
  genericName: string | null;
  reasons: string[];
  warnings: string[];
  diagnosticNote: string | null;
}

export function parseFdaShortageUrl(rawUrl: string): FdaShortageUrlInfo {
  try {
    const parsed = new URL(rawUrl.trim());
    const host = parsed.hostname.toLowerCase();
    const isAccessDataHost = host === "accessdata.fda.gov" ||
      host === "www.accessdata.fda.gov" ||
      host.endsWith(".accessdata.fda.gov");
    const isShortagePath = parsed.pathname.toLowerCase().includes(
      "/scripts/drugshortages/",
    );
    if (!isAccessDataHost || !isShortagePath) {
      return {
        isShortageUrl: false,
        genericName: null,
        isActive: false,
        statusCode: null,
      };
    }

    const aiParam = parsed.searchParams.get("AI")?.trim() ||
      parsed.searchParams.get("ai")?.trim() ||
      null;
    const stParam = parsed.searchParams.get("st")?.trim().toLowerCase() || null;

    return {
      isShortageUrl: true,
      genericName: aiParam && aiParam.length > 0 ? aiParam : null,
      isActive: stParam === "c",
      statusCode: stParam,
    };
  } catch {
    return {
      isShortageUrl: false,
      genericName: null,
      isActive: false,
      statusCode: null,
    };
  }
}

export async function checkFdaShortageResolution(
  rawUrl: string,
  fetchImpl: FetchLike = fetch,
): Promise<FdaShortageResolutionResult> {
  const parsed = parseFdaShortageUrl(rawUrl);
  if (!parsed.isShortageUrl || !parsed.isActive || !parsed.genericName) {
    return {
      checked: false,
      resolved: false,
      genericName: parsed.genericName,
      reasons: [],
      warnings: [],
      diagnosticNote: null,
    };
  }

  const cleanDrug = parsed.genericName
    .replace(/["\\]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  if (!cleanDrug) {
    return {
      checked: false,
      resolved: false,
      genericName: null,
      reasons: [],
      warnings: [],
      diagnosticNote: null,
    };
  }

  const apiUrl =
    `https://api.fda.gov/drug/shortages.json?search=generic_name:${
      encodeURIComponent(`"${cleanDrug}"`)
    }&sort=update_date:desc&limit=5`;

  try {
    const res = await safeFetch(
      apiUrl,
      {
        method: "GET",
        headers: {
          Accept: "application/json",
          "User-Agent":
            "ChairsideEditorial/1.0 (https://readchairside.com; mailto:editorial@readchairside.com)",
        },
      },
      { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
    );

    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      return {
        checked: true,
        resolved: false,
        genericName: cleanDrug,
        reasons: [],
        warnings: [`openfda_shortage_http_${res.status}:${cleanDrug}`],
        diagnosticNote: null,
      };
    }

    const json = (await res.json()) as {
      results?: Array<{
        status?: string;
        generic_name?: string;
        openfda?: { generic_name?: string[] };
      }>;
    };

    const allWithStatus = (Array.isArray(json.results) ? json.results : [])
      .filter((row) =>
        row && typeof row.status === "string" && row.status.trim().length > 0
      );

    if (allWithStatus.length === 0) {
      return {
        checked: true,
        resolved: false,
        genericName: cleanDrug,
        reasons: [],
        warnings: [],
        diagnosticNote: null,
      };
    }

    const targetLower = cleanDrug.toLowerCase();
    const exactIngredientRows = allWithStatus.filter((row) => {
      const names = [
        typeof row.generic_name === "string" ? row.generic_name : "",
        ...(Array.isArray(row.openfda?.generic_name)
          ? row.openfda.generic_name
          : []),
      ].map((n) => n.trim().toLowerCase()).filter(Boolean);
      return names.some((n) => n === targetLower || n.includes(targetLower));
    });

    const rowsToEvaluate = exactIngredientRows.length > 0
      ? exactIngredientRows
      : allWithStatus;

    const allResolved = rowsToEvaluate.every(
      (row) => row.status!.trim() === "Resolved",
    );

    if (allResolved) {
      return {
        checked: true,
        resolved: true,
        genericName: cleanDrug,
        reasons: [
          `fda_shortage_resolved:${cleanDrug}: ${FDA_SHORTAGE_RESOLVED_NOTE}`,
        ],
        warnings: [FDA_SHORTAGE_RESOLVED_NOTE],
        diagnosticNote: FDA_SHORTAGE_RESOLVED_NOTE,
      };
    }

    return {
      checked: true,
      resolved: false,
      genericName: cleanDrug,
      reasons: [],
      warnings: [],
      diagnosticNote: null,
    };
  } catch (err) {
    return {
      checked: true,
      resolved: false,
      genericName: cleanDrug,
      reasons: [],
      warnings: [
        `openfda_shortage_lookup_failed:${
          err instanceof Error ? err.message : String(err)
        }`,
      ],
      diagnosticNote: null,
    };
  }
}

export async function checkUrlHttpsLiveness(
  rawUrl: string,
  fetchImpl: FetchLike = fetch,
): Promise<LivenessResult> {
  if (!isValidHttpsUrl(rawUrl)) {
    return {
      alive: false,
      compromised: true,
      statusCode: null,
      reasons: ["primary_source_url_not_https"],
      warnings: [],
    };
  }

  if (!isPublicHttpsUrl(rawUrl)) {
    return {
      alive: false,
      compromised: true,
      statusCode: null,
      reasons: ["primary_source_url_unsafe_url"],
      warnings: [],
    };
  }

  const shortageInfo = parseFdaShortageUrl(rawUrl);

  const doProbe = async (method: "HEAD" | "GET", omitRange = false) => {
    const headers: Record<string, string> = {};
    if (method === "GET" && !omitRange) {
      headers.Range = "bytes=0-1023";
    }
    if (shortageInfo.isShortageUrl) {
      headers.Accept = "text/html,application/xhtml+xml";
      headers["User-Agent"] =
        "ChairsideEditorial/1.0 (https://readchairside.com; mailto:editorial@readchairside.com)";
    }
    const res = await safeFetch(
      rawUrl,
      {
        method,
        headers: Object.keys(headers).length > 0 ? headers : undefined,
      },
      { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
    );
    await res.body?.cancel?.().catch(() => {});
    return res;
  };

  try {
    let res: Response;
    if (shortageInfo.isShortageUrl) {
      // FDA accessdata ColdFusion (.cfm) shortage pages do not reliably support
      // HEAD or byte-range probes; issue a plain GET directly.
      res = await doProbe("GET", true);
    } else {
      res = await doProbe("HEAD");
      if (res.status === 405 || res.status === 403 || res.status === 501) {
        res = await doProbe("GET");
      }
    }

    if (res.url && !res.url.toLowerCase().startsWith("https://")) {
      return {
        alive: false,
        compromised: true,
        statusCode: res.status,
        reasons: ["primary_source_url_non_https_redirect"],
        warnings: [],
      };
    }

    if (res.status === 404 || res.status === 410 || res.status === 451) {
      return {
        alive: false,
        compromised: true,
        statusCode: res.status,
        reasons: [`primary_source_url_dead:${res.status}`],
        warnings: [],
      };
    }

    if (res.status >= 400) {
      return {
        alive: true,
        compromised: false,
        statusCode: res.status,
        reasons: [],
        warnings: [`primary_source_url_ambiguous_http_${res.status}`],
      };
    }

    return {
      alive: true,
      compromised: false,
      statusCode: res.status,
      reasons: [],
      warnings: [],
    };
  } catch (err) {
    if (err instanceof UnsafeUrlError) {
      const reason = /https/i.test(err.message)
        ? "primary_source_url_non_https_redirect"
        : `primary_source_url_unsafe_redirect:${err.message}`;
      return {
        alive: false,
        compromised: true,
        statusCode: null,
        reasons: [reason],
        warnings: [],
      };
    }
    return {
      alive: true,
      compromised: false,
      statusCode: null,
      reasons: [],
      warnings: [
        `primary_source_url_probe_error:${
          err instanceof Error ? err.message : String(err)
        }`,
      ],
    };
  }
}

export async function fetchPubmedRetractionStatuses(
  pmids: string[],
  fetchImpl: FetchLike = fetch,
): Promise<Map<string, PubmedRetractionInfo>> {
  const resultMap = new Map<string, PubmedRetractionInfo>();
  const uniquePmids = [
    ...new Set(
      pmids.map((p) => p.trim()).filter((p) => /^\d{4,10}$/.test(p)),
    ),
  ];
  if (uniquePmids.length === 0) return resultMap;

  const ensureEntry = (pmid: string): PubmedRetractionInfo => {
    let entry = resultMap.get(pmid);
    if (!entry) {
      entry = { pmid, doi: null, reasons: [], warnings: [] };
      resultMap.set(pmid, entry);
    }
    return entry;
  };

  const apiKey = readEnv("NCBI_API_KEY")?.trim();
  const email = encodeURIComponent("editorial@readchairside.com");

  for (let i = 0; i < uniquePmids.length; i += 100) {
    const chunk = uniquePmids.slice(i, i + 100);
    const url =
      `https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi?db=pubmed&id=${encodeURIComponent(chunk.join(","))}&retmode=xml&tool=chairside&email=${email}${
        apiKey ? `&api_key=${encodeURIComponent(apiKey)}` : ""
      }`;

    try {
      const res = await safeFetch(
        url,
        {
          method: "GET",
          headers: {
            Accept: "application/xml, text/xml, application/json",
          },
        },
        { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
      );

      if (!res.ok) {
        await res.body?.cancel?.().catch(() => {});
        for (const pmid of chunk) {
          ensureEntry(pmid).warnings.push(`pubmed_http_${res.status}:${pmid}`);
        }
        continue;
      }

      const raw = await res.text();
      if (raw.trimStart().startsWith("{")) {
        const json = JSON.parse(raw) as {
          result?: Record<
            string,
            {
              uid?: string;
              pubtype?: string[];
              articleids?: Array<{ idtype?: string; value?: string }>;
            }
          >;
        };
        for (const pmid of chunk) {
          const item = json.result?.[pmid];
          if (!item) continue;
          const entry = ensureEntry(pmid);
          for (const pt of item.pubtype ?? []) {
            if (PUBMED_RETRACTED_TYPE_RE.test(pt)) {
              const slug = pt.trim().toLowerCase().replace(/[^a-z0-9]+/g, "_");
              entry.reasons.push(`pubmed_${slug}:${pmid}`);
            }
          }
          const doiObj = (item.articleids ?? []).find(
            (a) => a.idtype?.toLowerCase() === "doi" && a.value,
          );
          if (doiObj?.value) {
            entry.doi = doiObj.value.trim().toLowerCase();
          }
          entry.reasons = [...new Set(entry.reasons)];
        }
        continue;
      }

      for (
        const articleMatch of raw.matchAll(
          /<PubmedArticle\b[^>]*>([\s\S]*?)<\/PubmedArticle>/gi,
        )
      ) {
        const articleXml = articleMatch[1];
        const medlineMatch = articleXml.match(
          /<MedlineCitation\b[^>]*>([\s\S]*?)<\/MedlineCitation>/i,
        );
        const medlineXml = medlineMatch?.[1] ?? articleXml;
        const pmidMatch = medlineXml.match(
          /<PMID(?:\s[^>]*)?>(\d+)<\/PMID>/i,
        );
        const pmid = pmidMatch?.[1]?.trim();
        if (!pmid) continue;

        const entry = ensureEntry(pmid);

        for (
          const ptMatch of medlineXml.matchAll(
            /<PublicationType\b[^>]*>([\s\S]*?)<\/PublicationType>/gi,
          )
        ) {
          const pt = stripCellHtml(ptMatch[1]);
          if (PUBMED_RETRACTED_TYPE_RE.test(pt)) {
            const slug = pt.toLowerCase().replace(/[^a-z0-9]+/g, "_");
            entry.reasons.push(`pubmed_${slug}:${pmid}`);
          }
        }

        for (
          const ccMatch of medlineXml.matchAll(
            /<CommentsCorrections\b([^>]*)>([\s\S]*?)<\/CommentsCorrections>/gi,
          )
        ) {
          const attrs = ccMatch[1] ?? "";
          const refTypeMatch = attrs.match(/\bRefType=["']([^"']+)["']/i);
          const refType = refTypeMatch?.[1]?.trim() ?? "";
          if (/^(?:RetractionIn|ExpressionOfConcernIn)$/i.test(refType)) {
            entry.reasons.push(`pubmed_${refType.toLowerCase()}:${pmid}`);
          }
        }

        const withoutRefs = articleXml.replace(
          /<ReferenceList\b[^>]*>[\s\S]*?<\/ReferenceList>/gi,
          " ",
        );
        const doiIdMatch =
          withoutRefs.match(
            /<ArticleId\b[^>]*IdType=["']doi["'][^>]*>([^<]+)<\/ArticleId>/i,
          ) ??
          withoutRefs.match(
            /<ELocationID\b[^>]*EIdType=["']doi["'][^>]*>([^<]+)<\/ELocationID>/i,
          );
        const rawDoi = doiIdMatch?.[1]?.trim();
        if (rawDoi) {
          entry.doi = rawDoi.toLowerCase();
        }
        entry.reasons = [...new Set(entry.reasons)];
      }
    } catch (err) {
      for (const pmid of chunk) {
        ensureEntry(pmid).warnings.push(
          `pubmed_lookup_failed:${
            err instanceof Error ? err.message : String(err)
          }`,
        );
      }
    }
  }

  return resultMap;
}

export async function resolveDoiAndStatusFromEuropePmc(
  pmid: string,
  fetchImpl: FetchLike = fetch,
): Promise<{ doi: string | null; reasons: string[]; warnings: string[] }> {
  const reasons: string[] = [];
  const warnings: string[] = [];
  let doi: string | null = null;

  try {
    const url =
      `https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=EXT_ID:${encodeURIComponent(pmid)}%20AND%20SRC:MED&format=json&resultType=core`;
    const res = await safeFetch(
      url,
      { method: "GET", headers: { Accept: "application/json" } },
      { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
    );
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`europepmc_http_${res.status}:${pmid}`);
      return { doi, reasons, warnings };
    }

    const json = (await res.json()) as {
      resultList?: {
        result?: Array<{
          pmid?: string;
          doi?: string;
          isRetracted?: string;
          pubTypeList?: { pubType?: string[] };
        }>;
      };
    };
    const records = json.resultList?.result ?? [];
    const rec = records.find((r) => r.pmid === pmid) ?? records[0];
    if (!rec) return { doi, reasons, warnings };

    if (typeof rec.doi === "string" && rec.doi.trim()) {
      doi = rec.doi.trim().toLowerCase();
    }
    if (rec.isRetracted === "Y") {
      reasons.push(`europepmc_retracted:${pmid}`);
    }
    for (const pt of rec.pubTypeList?.pubType ?? []) {
      if (PUBMED_RETRACTED_TYPE_RE.test(pt)) {
        const slug = pt.trim().toLowerCase().replace(/[^a-z0-9]+/g, "_");
        reasons.push(`europepmc_${slug}:${pmid}`);
      }
    }

    return { doi, reasons: [...new Set(reasons)], warnings };
  } catch (err) {
    warnings.push(
      `europepmc_lookup_failed:${
        err instanceof Error ? err.message : String(err)
      }`,
    );
    return { doi, reasons, warnings };
  }
}

export function parseFdaWithdrawnApprovalsHtml(
  html: string,
): WithdrawnFdaApproval[] {
  if (!html || !/<tr\b/i.test(html)) return [];

  const cleanedHtml = html
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, " ")
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, " ");

  const entries: WithdrawnFdaApproval[] = [];
  for (const rowMatch of cleanedHtml.matchAll(/<tr\b[^>]*>([\s\S]*?)<\/tr>/gi)) {
    const rowHtml = rowMatch[1];
    if (/<th\b/i.test(rowHtml)) continue;

    const cellMatches = [
      ...rowHtml.matchAll(/<td\b[^>]*>([\s\S]*?)<\/td>/gi),
    ];
    if (cellMatches.length < 2) continue;

    const cellTexts = cellMatches.map((m) => stripCellHtml(m[1]));
    const drugRaw = cellTexts[0];
    const indicationRaw = cellTexts[1];

    if (
      !drugRaw ||
      /^(?:drug(?:\s+name)?|product(?:\s+name)?|brand(?:\s+name)?|established\s+name)$/i
        .test(drugRaw)
    ) {
      continue;
    }

    const drugTokensSet = new Set<string>();
    for (
      const segment of drugRaw.split(/[,/()\[\];]+|\b(?:and|plus)\b/i)
    ) {
      const cleanedSeg = segment.trim().toLowerCase();
      if (cleanedSeg.length >= 4 && !DRUG_NOISE_TOKENS.has(cleanedSeg)) {
        drugTokensSet.add(cleanedSeg);
      }
      for (const word of cleanedSeg.split(/\s+/)) {
        const cleanWord = word.replace(/[^a-z0-9-]/g, "");
        if (cleanWord.length >= 4 && !DRUG_NOISE_TOKENS.has(cleanWord)) {
          drugTokensSet.add(cleanWord);
        }
      }
    }

    const indicationTokensSet = new Set<string>();
    for (const word of indicationRaw.toLowerCase().split(/[^a-z0-9-]+/)) {
      if (word.length >= 4 && !INDICATION_NOISE_TOKENS.has(word)) {
        indicationTokensSet.add(word);
      }
    }

    const urls: string[] = [];
    for (
      const hrefMatch of rowHtml.matchAll(
        /<a\b[^>]*href=["']([^"']+)["'][^>]*>/gi,
      )
    ) {
      const norm = normalizeUrlForComparison(hrefMatch[1]);
      if (norm) urls.push(norm);
    }

    const dateMatches = cellTexts
      .slice(2)
      .filter((t) =>
        /\b(?:\d{1,2}\/\d{1,2}\/\d{2,4}|\d{4}-\d{2}-\d{2})\b/.test(t)
      );
    const dateCandidate = dateMatches.length > 0
      ? dateMatches[dateMatches.length - 1]
      : null;

    if (drugTokensSet.size === 0 && urls.length === 0) continue;

    entries.push({
      drugRaw,
      drugTokens: [...drugTokensSet],
      indicationRaw,
      indicationTokens: [...indicationTokensSet],
      urls: [...new Set(urls)],
      withdrawnDate: dateCandidate,
    });
  }

  return entries;
}

const FDA_CHALLENGE_PAGE_RE =
  /\b(?:abuse-detection-apology|Access\s+Denied|Request\s+Rejected|Please\s+enable\s+cookies)\b/i;

function isTrustedFdaHost(hostname: string): boolean {
  const lower = hostname.toLowerCase();
  return lower === "fda.gov" || lower.endsWith(".fda.gov");
}

async function fetchTrustedFdaHtml(
  initialUrl: string,
  fetchImpl: FetchLike = fetch,
): Promise<Response> {
  let currentUrl = initialUrl;
  const maxRedirects = 5;

  for (let hop = 0; hop <= maxRedirects; hop += 1) {
    const validated = validatePublicHttpsUrl(currentUrl);
    if (!isTrustedFdaHost(validated.hostname)) {
      throw new UnsafeUrlError(
        `FDA withdrawn approvals fetch left fda.gov host: ${validated.hostname}`,
      );
    }

    const res = await fetchImpl(validated.toString(), {
      method: "GET",
      redirect: "manual",
      headers: {
        Accept:
          "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9",
        "Cache-Control": "no-cache",
        "User-Agent":
          "Mozilla/5.0 (compatible; ChairsideEditorial/1.0; +https://readchairside.com)",
      },
      signal: AbortSignal.timeout(15000),
    });

    if (res.status >= 300 && res.status < 400) {
      const location = res.headers?.get?.("location");
      await res.body?.cancel?.().catch(() => {});
      if (!location) {
        throw new Error(`Redirect (${res.status}) missing Location header`);
      }
      const nextUrl = new URL(location, validated);
      if (nextUrl.protocol === "http:" && isTrustedFdaHost(nextUrl.hostname)) {
        nextUrl.protocol = "https:";
      }
      currentUrl = nextUrl.toString();
      continue;
    }

    return res;
  }

  throw new UnsafeUrlError(`Too many redirects fetching ${initialUrl}`);
}

export async function fetchFdaWithdrawnApprovals(
  fetchImpl: FetchLike = fetch,
): Promise<{
  ok: boolean;
  error: string | null;
  entries: WithdrawnFdaApproval[];
  warnings: string[];
}> {
  const retryDelayMs = fetchImpl === fetch ? 1500 : 0;
  try {
    for (let attempt = 0; attempt < 2; attempt += 1) {
      const res = await fetchTrustedFdaHtml(
        FDA_WITHDRAWN_ACCELERATED_APPROVALS_URL,
        fetchImpl,
      );

      if (!res.ok) {
        await res.body?.cancel?.().catch(() => {});
        const retryableStatus =
          res.status === 401 ||
          res.status === 403 ||
          res.status === 429 ||
          res.status >= 500;
        if (attempt === 0 && retryableStatus) {
          if (retryDelayMs > 0) {
            await new Promise<void>((r) => setTimeout(r, retryDelayMs));
          }
          continue;
        }
        const code = `fda_withdrawn_table_http_${res.status}`;
        return {
          ok: false,
          error: code,
          entries: [],
          warnings: [code],
        };
      }

      const html = await res.text();
      if (FDA_CHALLENGE_PAGE_RE.test(html) && !/<table\b/i.test(html)) {
        if (attempt === 0) {
          if (retryDelayMs > 0) {
            await new Promise<void>((r) => setTimeout(r, retryDelayMs));
          }
          continue;
        }
        const code = "fda_withdrawn_table_blocked_by_waf";
        return {
          ok: false,
          error: code,
          entries: [],
          warnings: [code],
        };
      }

      const entries = parseFdaWithdrawnApprovalsHtml(html);
      if (entries.length === 0) {
        const code = "fda_withdrawn_table_zero_rows_parsed";
        return {
          ok: false,
          error: code,
          entries: [],
          warnings: [code],
        };
      }

      return { ok: true, error: null, entries, warnings: [] };
    }

    const fallbackCode = "fda_withdrawn_table_failed:exhausted_retries";
    return {
      ok: false,
      error: fallbackCode,
      entries: [],
      warnings: [fallbackCode],
    };
  } catch (err) {
    const code = `fda_withdrawn_table_failed:${
      err instanceof Error ? err.message : String(err)
    }`;
    return {
      ok: false,
      error: code,
      entries: [],
      warnings: [code],
    };
  }
}

export function matchFdaWithdrawnApproval(
  story: PublishedStoryRow,
  entries: WithdrawnFdaApproval[],
): WithdrawnFdaApproval | null {
  if (entries.length === 0) return null;
  if (story.jurisdiction && story.jurisdiction !== "US_FDA") return null;

  const storyText = [
    story.headline,
    story.why_it_matters ?? "",
    story.layer_two_body ?? "",
    story.study_context ?? "",
  ].join(" ");

  if (
    story.approval_pathway &&
    story.approval_pathway !== "accelerated"
  ) {
    return null;
  }
  if (
    !story.approval_pathway &&
    !/accelerated\s+approval/i.test(storyText)
  ) {
    return null;
  }

  const storyUrlNorm = normalizeUrlForComparison(story.primary_source_url);
  const storyHasNsclc =
    /\b(?:non[\s-]+small[\s-]+cell\s+lung|nsclc)\b/i.test(storyText);
  const storyHasSclc =
    /(?<!non[\s-])\bsmall[\s-]+cell\s+lung|\bsclc\b/i.test(storyText);

  for (const entry of entries) {
    if (storyUrlNorm && entry.urls.includes(storyUrlNorm)) {
      return entry;
    }

    const drugMatched = entry.drugTokens.some((token) =>
      new RegExp(`\\b${escapeRegExp(token)}\\b`, "i").test(storyText)
    );
    if (!drugMatched) continue;

    const entryHasNsclc =
      /\b(?:non[\s-]+small[\s-]+cell\s+lung|nsclc)\b/i.test(entry.indicationRaw);
    const entryHasSclc =
      /(?<!non[\s-])\bsmall[\s-]+cell\s+lung|\bsclc\b/i.test(
        entry.indicationRaw,
      );

    if (entryHasSclc && !entryHasNsclc && !storyHasSclc) {
      continue;
    }
    if (entryHasNsclc && !entryHasSclc && !storyHasNsclc) {
      continue;
    }

    if (entry.indicationTokens.length > 0) {
      const indicationMatched = entry.indicationTokens.some((token) =>
        new RegExp(`\\b${escapeRegExp(token)}\\b`, "i").test(storyText)
      );
      if (!indicationMatched) continue;
    }

    return entry;
  }

  return null;
}

export interface SweepStoryContext {
  pubmedByPmid?: Map<string, PubmedRetractionInfo>;
  fdaWithdrawn?: WithdrawnFdaApproval[];
  fdaWarnings?: string[];
}

export async function sweepPublishedStory(
  story: PublishedStoryRow,
  fetchImpl: FetchLike = fetch,
  now = new Date(),
  context: SweepStoryContext = {},
): Promise<RetractionSweepOutcome> {
  const reasons: string[] = [];
  const warnings: string[] = [...(context.fdaWarnings ?? [])];

  const textContext = `${story.primary_source_url} ${story.study_context ?? ""}`;
  let doi = story.extracted_ids?.doi?.trim().toLowerCase() ||
    extractDoi(textContext);
  const pmid = story.extracted_ids?.pmid?.trim() || extractPmid(textContext);
  let resolvedDoi: string | null = null;

  // Channel (a): HTTP liveness via url_guard
  const liveness = await checkUrlHttpsLiveness(
    story.primary_source_url,
    fetchImpl,
  );
  reasons.push(...liveness.reasons);
  warnings.push(...liveness.warnings);

  // Channel (c) + DOI lookup for DOI-less PMID stories
  if (pmid) {
    let pmInfo = context.pubmedByPmid?.get(pmid);
    if (!context.pubmedByPmid) {
      const singleMap = await fetchPubmedRetractionStatuses([pmid], fetchImpl);
      pmInfo = singleMap.get(pmid);
    }
    if (pmInfo) {
      reasons.push(...pmInfo.reasons);
      warnings.push(...pmInfo.warnings);
      if (!doi && pmInfo.doi) {
        doi = pmInfo.doi;
        resolvedDoi = pmInfo.doi;
      }
    }

    if (!doi) {
      const epmc = await resolveDoiAndStatusFromEuropePmc(pmid, fetchImpl);
      reasons.push(...epmc.reasons);
      warnings.push(...epmc.warnings);
      if (epmc.doi) {
        doi = epmc.doi;
        resolvedDoi = epmc.doi;
      }
    }
  }

  // Channel (b): Crossref / Retraction Watch whenever DOI is known or resolved
  if (doi) {
    const crossref = await checkCrossrefIntegrity(doi, fetchImpl);
    reasons.push(...crossref.reasons);
    warnings.push(...crossref.warnings);
  }

  // Channel (d): FDA Withdrawn Accelerated Approvals + openFDA Drug Shortages + ClinicalTrials.gov v2 status
  if (context.fdaWithdrawn && context.fdaWithdrawn.length > 0) {
    const matchedWithdrawn = matchFdaWithdrawnApproval(
      story,
      context.fdaWithdrawn,
    );
    if (matchedWithdrawn) {
      reasons.push(
        `fda_accelerated_approval_withdrawn:${matchedWithdrawn.drugRaw}`,
      );
    }
  }

  const diagnosticNotes: string[] = [];
  const shortageCheck = await checkFdaShortageResolution(
    story.primary_source_url,
    fetchImpl,
  );
  reasons.push(...shortageCheck.reasons);
  warnings.push(...shortageCheck.warnings);
  if (shortageCheck.diagnosticNote) {
    diagnosticNotes.push(shortageCheck.diagnosticNote);
  }

  const nctSet = new Set<string>([
    ...(story.extracted_ids?.nct_ids ?? []),
    ...(story.extracted_ids?.nct_id ? [story.extracted_ids.nct_id] : []),
    ...extractAllNctIds(textContext),
  ]);
  for (const nctId of nctSet) {
    const trial = await checkClinicalTrialIntegrity(nctId, fetchImpl);
    reasons.push(...trial.reasons);
    warnings.push(...trial.warnings);
  }

  const dedupedReasons = [...new Set(reasons)];
  const dedupedWarnings = [...new Set(warnings)];
  const dedupedDiagnostics = [...new Set(diagnosticNotes)];

  return {
    storyId: story.id,
    compromised: dedupedReasons.length > 0,
    reasons: dedupedReasons,
    warnings: dedupedWarnings,
    ...(dedupedDiagnostics.length > 0
      ? { diagnosticNotes: dedupedDiagnostics }
      : {}),
    resolvedDoi,
    checkedAt: now.toISOString(),
  };
}

export interface CheckRetractionsDeps {
  cronSecret?: string | null;
  supabase?: SupabaseAdminClient;
  fetchImpl?: FetchLike;
  now?: Date;
}

export async function handleRequest(
  req: Request,
  deps: CheckRetractionsDeps = {},
): Promise<Response> {
  const auth = verifyCronRequest(req, deps.cronSecret);
  if (!auth.ok) return auth.response;

  const body = (await req.json().catch(() => ({}))) as {
    batchSize?: number;
    dry_run?: boolean;
  };
  const batchSize = Math.min(
    Math.max(
      Number(body.batchSize ?? DEFAULT_RETRACTION_BATCH_SIZE) ||
        DEFAULT_RETRACTION_BATCH_SIZE,
      1,
    ),
    MAX_RETRACTION_BATCH_SIZE,
  );
  const dryRun = body.dry_run === true;
  const now = deps.now ?? new Date();

  const supabase = deps.supabase ?? (() => {
    const cfg = getSupabaseConfigFromEnv();
    return cfg ? createSupabaseAdminClient(cfg, deps.fetchImpl) : null;
  })();

  if (!supabase) {
    return jsonResponse(
      { error: "Supabase configuration missing for check-retractions." },
      500,
    );
  }

  const stories = await supabase.select<PublishedStoryRow>(
    "stories",
    `status=eq.published&retraction_status=eq.clear&order=retraction_checked_at.asc.nullsfirst&limit=${batchSize}`,
  );

  // Batch-hydrate extracted_ids from raw_candidates for stories missing them
  const candidateIdsToHydrate = [
    ...new Set(
      stories
        .filter((s) => !s.extracted_ids && s.raw_candidate_id)
        .map((s) => s.raw_candidate_id as string),
    ),
  ];
  const candidateExtractedMap = new Map<string, StoryExtractedIds>();

  for (let i = 0; i < candidateIdsToHydrate.length; i += 100) {
    const chunk = candidateIdsToHydrate.slice(i, i + 100);
    const rows = await supabase.select<{
      id?: string;
      extracted_ids?: StoryExtractedIds | null;
    }>(
      "raw_candidates",
      `select=id,extracted_ids&id=in.(${chunk.map(encodeURIComponent).join(",")})`,
    ).catch(() => []);
    for (const row of rows) {
      if (row.extracted_ids) {
        if (row.id) {
          candidateExtractedMap.set(row.id, row.extracted_ids);
        } else if (rows.length === 1 && chunk.length === 1) {
          candidateExtractedMap.set(chunk[0], row.extracted_ids);
        }
      }
    }
  }

  const enrichedStories = stories.map((story) => {
    if (!story.extracted_ids && story.raw_candidate_id) {
      const hydrated = candidateExtractedMap.get(story.raw_candidate_id);
      if (hydrated) {
        return { ...story, extracted_ids: hydrated };
      }
    }
    return story;
  });

  // Collect all PMIDs once for batch PubMed retraction/DOI lookup
  const allPmids = [
    ...new Set(
      enrichedStories
        .map((story) =>
          story.extracted_ids?.pmid?.trim() ||
          extractPmid(
            `${story.primary_source_url} ${story.study_context ?? ""}`,
          )
        )
        .filter((pmid): pmid is string => Boolean(pmid)),
    ),
  ];
  const pubmedByPmid = await fetchPubmedRetractionStatuses(
    allPmids,
    deps.fetchImpl,
  );

  // Fetch FDA Withdrawn Cancer Accelerated Approvals table once per invocation
  const fdaResult = await fetchFdaWithdrawnApprovals(deps.fetchImpl);
  const channelFailures: string[] = [];
  if (!fdaResult.ok) {
    channelFailures.push(fdaResult.error ?? "fda_withdrawn_approvals_unavailable");
  }

  const outcomes: RetractionSweepOutcome[] = [];
  for (let i = 0; i < enrichedStories.length; i += RETRACTION_CONCURRENCY) {
    const slice = enrichedStories.slice(i, i + RETRACTION_CONCURRENCY);
    const settled = await Promise.allSettled(
      slice.map((story) =>
        sweepPublishedStory(story, deps.fetchImpl, now, {
          pubmedByPmid,
          fdaWithdrawn: fdaResult.entries,
          fdaWarnings: fdaResult.warnings,
        })
      ),
    );
    for (let j = 0; j < settled.length; j += 1) {
      const res = settled[j];
      const story = slice[j];
      if (res.status === "fulfilled") {
        outcomes.push(res.value);
      } else {
        outcomes.push({
          storyId: story.id,
          compromised: false,
          reasons: [],
          warnings: [
            `sweep_error:${
              res.reason instanceof Error
                ? res.reason.message
                : String(res.reason)
            }`,
          ],
          resolvedDoi: null,
          checkedAt: now.toISOString(),
        });
      }
    }
  }

  let flaggedCount = 0;
  let clearCount = 0;
  let skippedUncheckedCount = 0;
  let backfilledDois = 0;

  for (let i = 0; i < enrichedStories.length; i += 1) {
    const story = enrichedStories[i];
    const outcome = outcomes[i];

    if (!dryRun && outcome.resolvedDoi && story.raw_candidate_id) {
      await supabase.update(
        "raw_candidates",
        `id=eq.${encodeURIComponent(story.raw_candidate_id)}`,
        {
          extracted_ids: {
            ...(story.extracted_ids ?? {}),
            doi: outcome.resolvedDoi,
          },
        },
      ).then(() => {
        backfilledDois += 1;
      }).catch(() => {});
    }

    if (outcome.compromised) {
      flaggedCount += 1;
      if (!dryRun) {
        await supabase.update(
          "stories",
          `id=eq.${encodeURIComponent(story.id)}`,
          {
            retraction_status: "flagged",
            retraction_checked_at: outcome.checkedAt,
          },
        );
        await supabase.insert(
          "curation_audit_logs",
          {
            raw_candidate_id: story.raw_candidate_id ?? null,
            story_id: story.id,
            evidence_stage_score: 0,
            human_relevance_score: 0,
            readability_score: 0,
            constructive_hope_score: 0,
            hard_fail_triggered: true,
            hard_fail_reasons: outcome.reasons,
            validator_warnings: outcome.warnings,
            raw_llm_json: {
              sweep: "check-retractions",
              checked_at: outcome.checkedAt,
              reasons: outcome.reasons,
              resolved_doi: outcome.resolvedDoi,
              ...(outcome.diagnosticNotes && outcome.diagnosticNotes.length > 0
                ? {
                  diagnostic_notes: outcome.diagnosticNotes,
                  reasoning: outcome.diagnosticNotes.join(" "),
                }
                : {}),
            },
          },
          { returning: false },
        );
      }
    } else {
      const storyRequiresFdaWithdrawnChannel =
        story.approval_pathway === "accelerated" ||
        ((story.jurisdiction === "US_FDA" ||
          /fda\.gov/i.test(story.primary_source_url)) &&
          (!story.approval_pathway || story.approval_pathway === "accelerated"));

      if (!fdaResult.ok && storyRequiresFdaWithdrawnChannel) {
        skippedUncheckedCount += 1;
      } else {
        clearCount += 1;
        if (!dryRun) {
          await supabase.update(
            "stories",
            `id=eq.${encodeURIComponent(story.id)}`,
            {
              retraction_checked_at: outcome.checkedAt,
            },
          );
        }
      }
    }
  }

  const degraded = channelFailures.length > 0;
  return jsonResponse({
    status: degraded ? "degraded" : "ok",
    degraded,
    channelFailures,
    fdaWithdrawnCount: fdaResult.entries.length,
    fdaWarnings: fdaResult.warnings,
    dryRun,
    swept: stories.length,
    flagged: flaggedCount,
    clear: clearCount,
    skippedUnchecked: skippedUncheckedCount,
    backfilledDois,
    outcomes,
  }, degraded ? 502 : 200);
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
