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

export function extractAllDois(text: string): string[] {
  const matches = text.match(/10\.\d{4,9}\/[-._;()/:A-Za-z0-9]+/g) ?? [];
  const unique = new Set<string>();
  for (const raw of matches) {
    const cleaned = raw.toLowerCase().replace(/[.,;:)\]}>"']+$/, "");
    if (cleaned) unique.add(cleaned);
  }
  return [...unique];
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

export function stripNonPrimarySections(text: string): string {
  if (!text) return "";
  let cleaned = text
    .replace(
      /<(?:ref-list|ReferenceList|Ref|back|bibliography)\b[^>]*>[\s\S]*?<\/(?:ref-list|ReferenceList|Ref|back|bibliography)>/gi,
      " ",
    )
    .replace(
      /<(?:section|div|aside)\b[^>]*\b(?:id|class)\s*=\s*["'][^"']*\b(?:references|bibliography|footnotes|related-articles|related-trials|citation-list)\b[^"']*["'][^>]*>[\s\S]*?<\/(?:section|div|aside)>/gi,
      " ",
    );

  const sectionStopRe =
    /(?:(?:\r?\n)\s*(?:#{1,6}\s*)?(?:Discussion|References|Bibliography|Selected\s+References|Further\s+Reading|Acknowledgements?|Supplementary(?:\s+Material)?|Related\s+(?:Trials|Articles|Resources|Links)|Footnotes)\b\s*(?:\r?\n|:|$)|<h[1-6]\b[^>]*>\s*(?:Discussion|References|Bibliography|Selected\s+References|Further\s+Reading|Acknowledgements?|Supplementary(?:\s+Material)?|Related\s+(?:Trials|Articles|Resources|Links)|Footnotes)\b[\s\S]{0,40}?<\/h[1-6]>|(?:\.\s+|\s)(?:Selected\s+References|References|Bibliography|Further\s+Reading|Related\s+(?:Trials|Articles|Resources|Links)|Footnotes)\s*:)/gi;

  for (const match of cleaned.matchAll(sectionStopRe)) {
    if ((match.index ?? 0) >= 40) {
      cleaned = cleaned.slice(0, match.index);
      break;
    }
  }

  return cleaned;
}

const STRUCTURED_METADATA_LINE_RE =
  /(?:^|[\r\n|]|\.\s+)(?:Primary\s+DOI|DOI|PMID|PMCID|Trial\s+Registration|ClinicalTrials\.gov(?:\s+Identifier)?|Registry)\s*:\s*([^\r\n|]+?)(?=\.\s+[A-Za-z]|\.\s*$|\r?\n|\||$)/gi;

const COMPARATIVE_CITATION_CLAUSE_RE =
  /\b(?:building\s+on|unlike|prior\s+to|previously\s+(?:reported|shown)\s+in|in\s+an?\s+(?:earlier|previous|prior|historical)|following\s+(?:the\s+)?(?:earlier|previous|prior)|compared\s+with\s+(?:the\s+)?(?:historical|earlier|previous|prior))\s+[^.;\n]{0,160}/gi;

export function extractStudyIds(text: string): ExtractedStudyIds {
  return {
    doi: extractDoi(text),
    pmid: extractPmid(text),
    nct_ids: extractAllNctIds(text),
  };
}

export interface PrimaryStudyIdsResult extends ExtractedStudyIds {
  ambiguousMultiNctProse: boolean;
}

export function extractPrimaryStudyIds(input: {
  url: string;
  title: string;
  text: string;
  sourceKind?: string;
}): PrimaryStudyIdsResult {
  const strippedText = stripNonPrimarySections(input.text ?? "");
  const structuredParts: string[] = [];
  for (const match of strippedText.matchAll(STRUCTURED_METADATA_LINE_RE)) {
    if (match[0]) {
      structuredParts.push(match[0].trim());
    }
  }

  const structuredContext = [
    input.url ?? "",
    input.title ?? "",
    ...structuredParts,
  ]
    .filter(Boolean)
    .join(" ");

  const leadText = strippedText
    .slice(0, 2500)
    .replace(COMPARATIVE_CITATION_CLAUSE_RE, " ");

  const structuredDois = extractAllDois(structuredContext);
  let doi: string | null = null;
  if (structuredDois.length > 0) {
    doi = structuredDois[0];
  } else {
    const leadDois = extractAllDois(leadText);
    if (leadDois.length === 1) {
      doi = leadDois[0];
    }
  }

  const pmid = extractPmid(structuredContext) ?? extractPmid(leadText);

  const structuredNcts = extractAllNctIds(structuredContext);
  let nctIds = structuredNcts;
  let ambiguousMultiNctProse = false;
  if (nctIds.length === 0) {
    const leadNcts = extractAllNctIds(leadText);
    nctIds = leadNcts;
    if (leadNcts.length >= 2) {
      ambiguousMultiNctProse = true;
    }
  }

  return {
    doi,
    pmid,
    nct_ids: nctIds,
    ambiguousMultiNctProse,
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
    sourceKind === "pmc_oa_query" ||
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

const LICENSE_TIER_RANK: Record<string, number> = {
  public_domain: 3,
  open_access: 2,
  restricted: 1,
};

const NON_SUPPRESSING_PEER_INGEST_STATUSES = new Set([
  "vetted_fail",
  "vet_failed",
  "rejected_prefilter",
  "skipped_duplicate",
]);

export interface ResolveClusterWinnerOptions {
  existingIngestStatus?: string | null;
  existingLicenseTier?: string | null;
  incomingLicenseTier?: string | null;
}

export function resolveClusterWinner(
  existingRank: number,
  incomingRank: number,
  options?: ResolveClusterWinnerOptions,
): "promote_incoming" | "keep_existing" {
  if (
    options?.existingIngestStatus &&
    NON_SUPPRESSING_PEER_INGEST_STATUSES.has(options.existingIngestStatus)
  ) {
    return "promote_incoming";
  }
  if (incomingRank > existingRank) {
    return "promote_incoming";
  }
  if (incomingRank === existingRank && options) {
    const existingLic = LICENSE_TIER_RANK[options.existingLicenseTier ?? ""] ?? 0;
    const incomingLic = LICENSE_TIER_RANK[options.incomingLicenseTier ?? ""] ?? 0;
    if (incomingLic > existingLic) {
      return "promote_incoming";
    }
  }
  return "keep_existing";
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

  const primary = extractPrimaryStudyIds({
    url: input.url,
    title: input.title,
    text: input.text,
    sourceKind: input.sourceKind,
  });
  const extractedIds: ExtractedStudyIds = {
    doi: primary.doi,
    pmid: primary.pmid,
    nct_ids: primary.nct_ids,
  };

  const authority = classifySourceAuthority({
    url: input.url,
    sourceName: input.sourceName,
    sourceKind: input.sourceKind,
  });

  let storyClusterKey = `cluster:url:${urlHash}`;
  let identifierKind: DedupeResult["identifierKind"] = "url";

  if (extractedIds.doi) {
    storyClusterKey = `cluster:doi:${extractedIds.doi}`;
    identifierKind = "doi";
  } else if (
    extractedIds.nct_ids.length > 0 &&
    !(primary.ambiguousMultiNctProse &&
      (authority.tier === "secondary" || authority.tier === "nci_society"))
  ) {
    storyClusterKey = `cluster:nct:${extractedIds.nct_ids[0]}`;
    identifierKind = "nct";
  } else if (extractedIds.pmid) {
    storyClusterKey = `cluster:pmid:${extractedIds.pmid}`;
    identifierKind = "pmid";
  }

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
