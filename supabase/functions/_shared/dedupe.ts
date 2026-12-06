// Canonical dedupe keys and story cluster keys for Chairside ingestion.
//
// A candidate dedupes on the strongest identifier it carries, in this
// order: DOI, NCT ID, PMID, then a SHA-256 hash of its normalized URL.
// Multi-outlet coverage of one study shares a story_cluster_key built
// from the same identifier, so one study becomes one story.

export async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export function extractDoi(text: string): string | null {
  const match = text.match(/10\.\d{4,9}\/[-._;()/:A-Za-z0-9]+/);
  return match ? match[0].toLowerCase().replace(/[.)]+$/, "") : null;
}

export function extractNctId(text: string): string | null {
  const match = text.match(/NCT\d{8}/i);
  return match ? match[0].toUpperCase() : null;
}

export function extractPmid(text: string): string | null {
  const match = text.match(/pubmed\.ncbi\.nlm\.nih\.gov\/(\d+)/i) ||
    text.match(/PMID:?\s*(\d{6,9})/i);
  return match ? match[1] : null;
}

export function normalizeUrl(rawUrl: string): string {
  try {
    const url = new URL(rawUrl);
    url.hash = "";
    for (const key of [...url.searchParams.keys()]) {
      if (/^(utm_|fbclid|gclid|ref$)/i.test(key)) url.searchParams.delete(key);
    }
    url.hostname = url.hostname.toLowerCase().replace(/^www\./, "");
    return url.toString().replace(/\/$/, "");
  } catch {
    return rawUrl.trim().toLowerCase();
  }
}

export interface DedupeResult {
  dedupeKey: string;
  storyClusterKey: string;
  identifierKind: "doi" | "nct" | "pmid" | "url";
}

export async function dedupeForCandidate(input: {
  url: string;
  title: string;
  text: string;
}): Promise<DedupeResult> {
  const haystack = `${input.url} ${input.title} ${input.text}`;
  const doi = extractDoi(haystack);
  if (doi) {
    return {
      dedupeKey: `doi:${doi}`,
      storyClusterKey: `cluster:doi:${doi}`,
      identifierKind: "doi",
    };
  }
  const nct = extractNctId(haystack);
  if (nct) {
    return {
      dedupeKey: `nct:${nct}`,
      storyClusterKey: `cluster:nct:${nct}`,
      identifierKind: "nct",
    };
  }
  const pmid = extractPmid(haystack);
  if (pmid) {
    return {
      dedupeKey: `pmid:${pmid}`,
      storyClusterKey: `cluster:pmid:${pmid}`,
      identifierKind: "pmid",
    };
  }
  const hash = await sha256Hex(normalizeUrl(input.url));
  return {
    dedupeKey: `url:${hash}`,
    storyClusterKey: `cluster:url:${hash}`,
    identifierKind: "url",
  };
}
