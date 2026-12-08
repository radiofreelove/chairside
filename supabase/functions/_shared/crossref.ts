// Shared Crossref / Retraction Watch DOI integrity client.
//
// Used by both vet-candidates and check-retractions so Edge Function
// entrypoints never cross-import one another. Uses Crossref's polite pool
// (mailto query param + Contact User-Agent) and checks updated-by, update-to,
// and relation["is-retracted-by"].

import type { FetchLike } from "./supabase_client.ts";
import { safeFetch } from "./url_guard.ts";

export interface IntegrityCheckResult {
  compromised: boolean;
  reasons: string[];
  warnings: string[];
}

export const CROSSREF_MAILTO = "editorial@readchairside.com";
export const CROSSREF_USER_AGENT =
  "ChairsideEditorial/1.0 (https://readchairside.com; mailto:editorial@readchairside.com)";

const COMPROMISED_UPDATE_TYPE_RE =
  /retract|withdraw|expression.?of.?concern|removal/i;

export async function checkCrossrefIntegrity(
  doi: string,
  fetchImpl: FetchLike = fetch,
): Promise<IntegrityCheckResult> {
  const warnings: string[] = [];
  const reasons: string[] = [];
  const cleanDoi = doi.trim();
  if (!cleanDoi) {
    return { compromised: false, reasons, warnings };
  }

  try {
    const url =
      `https://api.crossref.org/works/${encodeURIComponent(cleanDoi)}?mailto=${encodeURIComponent(CROSSREF_MAILTO)}`;
    const res = await safeFetch(
      url,
      {
        method: "GET",
        headers: {
          Accept: "application/json",
          "User-Agent": CROSSREF_USER_AGENT,
        },
      },
      { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
    );

    if (res.status === 404) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`crossref_doi_not_found:${cleanDoi}`);
      return { compromised: false, reasons, warnings };
    }
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`crossref_http_${res.status}:${cleanDoi}`);
      return { compromised: false, reasons, warnings };
    }

    const data = (await res.json()) as {
      message?: {
        "updated-by"?: Array<{ type?: string; label?: string; DOI?: string }>;
        "update-to"?: Array<{ type?: string; label?: string; DOI?: string }>;
        relation?: {
          "is-retracted-by"?: Array<{
            id?: string;
            "id-type"?: string;
            "asserted-by"?: string;
          }>;
        };
      };
    };

    const updates = [
      ...(data.message?.["updated-by"] ?? []),
      ...(data.message?.["update-to"] ?? []),
    ];
    for (const item of updates) {
      const updateType = `${item.type ?? ""} ${item.label ?? ""}`.trim();
      if (COMPROMISED_UPDATE_TYPE_RE.test(updateType)) {
        reasons.push(
          `crossref_${(item.type ?? "compromised").toLowerCase().replace(/\s+/g, "_")}:${item.DOI ?? cleanDoi}`,
        );
      }
    }

    const retractedBy = data.message?.relation?.["is-retracted-by"] ?? [];
    for (const rel of retractedBy) {
      reasons.push(`crossref_retraction_relation:${rel.id ?? cleanDoi}`);
    }

    const dedupedReasons = [...new Set(reasons)];
    return {
      compromised: dedupedReasons.length > 0,
      reasons: dedupedReasons,
      warnings,
    };
  } catch (err) {
    warnings.push(
      `crossref_lookup_failed:${err instanceof Error ? err.message : String(err)}`,
    );
    return { compromised: false, reasons, warnings };
  }
}
