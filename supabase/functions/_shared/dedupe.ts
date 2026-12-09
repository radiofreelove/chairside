// Canonical dedupe keys, study ID extraction, story clustering, and
// source-authority ranking for Chairside ingestion.
//
// - dedupe_key is strictly `url:<sha256(normalized_https_url)>`, matching
//   supabase/migrations/0002_hardening.sql.
// - extracted_ids captures all discovered { doi, pmid, nct_ids[] }.
// - story_cluster_key groups cross-outlet coverage of the same underlying study.
// - Authority ranking (US_FDA > Peer-Reviewed Journal > NCI/Society > Secondary)
//   prevents secondary summaries from suppressing primary regulatory or
//   peer-reviewed sources inside a cluster.

export type AuthorityTier =
  | "us_fda"
  | "peer_reviewed_journal"
  | "nci_society"
  | "secondary";

export const AUTHORITY_RANK: Record<AuthorityTier, number> = {
  us_fda: 100,
  peer_reviewed_journal: 80,
  nci_society: 60,
  secondary: 40,
};

export interface ExtractedStudyIds {
  doi: string | null;
  pmid: string | null;
  nct_ids: string[];
}

export interface DedupeResult {
  dedupeKey: string;
  storyClusterKey: string;
  identifierKind: "doi" | "nct" | "pmid" | "url";
  normalizedUrl: string;
  extractedIds: ExtractedStudyIds;
  authorityTier: AuthorityTier;
  authorityRank: number;
}

const TRACKING_PARAM_RE =
  /^(utm_|fbclid$|gclid$|ref$|mc_cid$|mc_eid$|ocid$|dclid$|igshid$|yclid$)/i;

const PEER_REVIEWED_HOST_SUFFIXES = [
  "pubmed.ncbi.nlm.nih.gov",
  "pmc.ncbi.nlm.nih.gov",
  "europepmc.org",
  "doi.org",
  "dx.doi.org",
  "nejm.org",
  "thelancet.com",
  "jamanetwork.com",
  "bmj.com",
  "ascopubs.org",
  "annalsofoncology.org",
  "ashpublications.org",
  "nature.com",
  "cochranelibrary.com",
];

const NCI_SOCIETY_HOST_SUFFIXES = [
  "cancer.gov",
  "esmo.org",
  "asco.org",
  "mascc.org",
  "nccn.org",
  "clinicaltrials.gov",
  "ema.europa.eu",
  "gov.uk",
  "nice.org.uk",
  "health-products.canada.ca",
  "recalls-rappels.canada.ca",
  "canada.ca",
];

function hostMatches(hostname: string, suffixes: string[]): boolean {
  return suffixes.some((s) => hostname === s || hostname.endsWith(`.${s}`));
}

export async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export function normalizeHttpsUrl(rawUrl: string): string {
  const trimmed = rawUrl.trim();
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol === "http:") {
      parsed.protocol = "https:";
    }
    parsed.hash = "";
    for (const key of [...parsed.searchParams.keys()]) {
      if (TRACKING_PARAM_RE.test(key)) {
        parsed.searchParams.delete(key);
      }
    }
    const entries = [...parsed.searchParams.entries()].sort(([a], [b]) =>
      a.localeCompare(b)
    );
    parsed.search = "";
    for (const [k, v] of entries) {
      parsed.searchParams.append(k, v);
    }
    parsed.hostname = parsed.hostname.toLowerCase();
    if (parsed.pathname.length > 1) {
      parsed.pathname = parsed.pathname.replace(/\/+$/, "");
    }
    return parsed.toString().replace(/\/$/, "");
  } catch {
    return trimmed
      .replace(/^http:\/\//i, "https://")
      .replace(/\/+$/, "")
      .toLowerCase();
  }
}

export function canonicalizeUrlForDedupe(rawUrl: string): string {
  const normalized = normalizeHttpsUrl(rawUrl);
  try {
    const parsed = new URL(normalized);
    parsed.hostname = parsed.hostname.toLowerCase().replace(/^www\./, "");
    return parsed.toString().replace(/\/$/, "");
  } catch {
    return normalized.replace(/^(https?:\/\/)www\./i, "$1");
  }
}

export function normalizeUrl(rawUrl: string): string {
  return normalizeHttpsUrl(rawUrl);
}

export function extractDoi(text: string): string | null {
  const match = text.match(/10\.\d{4,9}\/[-._;()/:A-Za-z0-9]+/);
  if (!match) return null;
  return match[0]
    .toLowerCase()
    .replace(/[.,;:)\]}>"']+$/, "");
}

export function extractAllNctIds(text: string): string[] {
  const matches = text.match(/\bNCT\d{8}\b/gi) ?? [];
  const unique = new Set(matches.map((m) => m.toUpperCase()));
  return [...unique].sort();
}

export function extractNctId(text: string): string | null {
  const all = extractAllNctIds(text);
  return all.length > 0 ? all[0] : null;
}

export function extractPmid(text: string): string | null {
  const urlMatch = text.match(
    /(?:pubmed\.ncbi\.nlm\.nih\.gov|ncbi\.nlm\.nih\.gov\/pubmed)\/(\d{5,10})/i,
  );
  if (urlMatch) return urlMatch[1];

  const europePmcMatch = text.match(/europepmc\.org\/article\/MED\/(\d{5,10})/i);
  if (europePmcMatch) return europePmcMatch[1];

  const labelMatch = text.match(/\bPMID\s*:?\s*(\d{5,10})\b/i);
  return labelMatch ? labelMatch[1] : null;
}

export function extractStudyIds(text: string): ExtractedStudyIds {
  return {
    doi: extractDoi(text),
    pmid: extractPmid(text),
    nct_ids: extractAllNctIds(text),
  };
}

export function classifySourceAuthority(input: {
  url: string;
  sourceName?: string;
  sourceKind?: string;
}): { tier: AuthorityTier; rank: number } {
  let hostname = "";
  try {
    hostname = new URL(normalizeHttpsUrl(input.url)).hostname
      .toLowerCase()
      .replace(/^www\./, "");
  } catch {
    hostname = "";
  }

  const sourceName = input.sourceName ?? "";
  const sourceKind = input.sourceKind ?? "";

  if (
    hostname === "fda.gov" ||
    hostname.endsWith(".fda.gov") ||
    /\b(?:u\.?s\.?\s*)?fda\b/i.test(sourceName)
  ) {
    return { tier: "us_fda", rank: AUTHORITY_RANK.us_fda };
  }

  if (
    sourceKind === "pubmed_query" ||
    sourceKind === "europe_pmc_query" ||
    hostMatches(hostname, PEER_REVIEWED_HOST_SUFFIXES) ||
    /\b(pubmed|europe\s*pmc|cochrane|nejm|lancet|jama|bmj|nature|annals\s+of\s+oncology|journal\s+of\s+clinical\s+oncology)\b/i
      .test(sourceName)
  ) {
    return {
      tier: "peer_reviewed_journal",
      rank: AUTHORITY_RANK.peer_reviewed_journal,
    };
  }

  if (
    hostMatches(hostname, NCI_SOCIETY_HOST_SUFFIXES) ||
    /\b(nci|esmo|asco|mascc|nccn|clinicaltrials\.gov|ema|mhra|nice|health\s+canada)\b/i
      .test(sourceName)
  ) {
    return { tier: "nci_society", rank: AUTHORITY_RANK.nci_society };
  }

  return { tier: "secondary", rank: AUTHORITY_RANK.secondary };
}

export function resolveClusterWinner(
  existingRank: number,
  incomingRank: number,
): "promote_incoming" | "keep_existing" {
  return incomingRank > existingRank ? "promote_incoming" : "keep_existing";
}

export async function dedupeForCandidate(input: {
  url: string;
  title: string;
  text: string;
  sourceName?: string;
  sourceKind?: string;
}): Promise<DedupeResult> {
  const normalizedUrl = normalizeHttpsUrl(input.url);
  const dedupeTarget = canonicalizeUrlForDedupe(normalizedUrl);
  const urlHash = await sha256Hex(dedupeTarget);
  const dedupeKey = `url:${urlHash}`;

  const haystack = `${input.url} ${input.title} ${input.text}`;
  const extractedIds = extractStudyIds(haystack);

  let storyClusterKey = `cluster:url:${urlHash}`;
  let identifierKind: DedupeResult["identifierKind"] = "url";

  if (extractedIds.doi) {
    storyClusterKey = `cluster:doi:${extractedIds.doi}`;
    identifierKind = "doi";
  } else if (extractedIds.nct_ids.length > 0) {
    storyClusterKey = `cluster:nct:${extractedIds.nct_ids[0]}`;
    identifierKind = "nct";
  } else if (extractedIds.pmid) {
    storyClusterKey = `cluster:pmid:${extractedIds.pmid}`;
    identifierKind = "pmid";
  }

  const authority = classifySourceAuthority({
    url: input.url,
    sourceName: input.sourceName,
    sourceKind: input.sourceKind,
  });

  return {
    dedupeKey,
    storyClusterKey,
    identifierKind,
    normalizedUrl,
    extractedIds,
    authorityTier: authority.tier,
    authorityRank: authority.rank,
  };
}
