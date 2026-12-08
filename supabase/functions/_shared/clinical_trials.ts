// Shared ClinicalTrials.gov v2 study integrity client.
//
// Used by both vet-candidates and check-retractions so Edge Function
// entrypoints never cross-import one another. Evaluates WITHDRAWN, SUSPENDED,
// and TERMINATED trials (distinguishing adverse/futility/safety/accrual/sponsor
// stops from DSMB early stops for overwhelming positive efficacy) and extracts
// registered primaryOutcomes.

import type { FetchLike } from "./supabase_client.ts";
import type { IntegrityCheckResult } from "./crossref.ts";
import { safeFetch } from "./url_guard.ts";

export interface ClinicalTrialCheckResult extends IntegrityCheckResult {
  nctId: string;
  overallStatus: string | null;
  whyStopped: string | null;
  primaryOutcomes: string[];
  positiveEfficacyTermination: boolean;
}

const ADVERSE_OR_ABANDONED_WHY_STOPPED_RE =
  /\b(?:lack\s+of\s+efficacy|no\s+efficacy|insufficient\s+efficacy|poor\s+efficacy|futility|futile|did\s+not\s+meet|failed\s+to\s+meet|unlikely\s+to\s+(?:meet|demonstrate|show)|inferior(?:ity)?|safety|toxicit(?:y|ies)|adverse|harm|clinical\s+hold|fda\s+hold|regulatory\s+hold|accrual|enrollment|enrolment|recruitment|funding|financial|business\s+decision|strategic\s+decision|sponsor\s+decision|discontinued\s+development|commercial|administrative|supply|shortage)\b/i;

const POSITIVE_EFFICACY_WHY_STOPPED_RE =
  /\b(?:overwhelming\s+(?:positive\s+)?(?:efficacy|benefit)|superior\s+efficacy|superiority\s+(?:boundary|achieved|demonstrated|met|established|crossed)|positive\s+(?:efficacy|interim\s+(?:analysis|results?))|met\s+(?:its\s+|the\s+)?primary\s+(?:efficacy\s+)?endpoint|primary\s+endpoint\s+(?:was\s+)?met|efficacy\s+(?:boundary|criterion|criteria|threshold|endpoint)\s+(?:was\s+)?(?:crossed|met|reached|exceeded)|stopped\s+early\s+(?:for|due\s+to)\s+(?:positive\s+|overwhelming\s+|superior\s+)?(?:efficacy|benefit)|(?:dsmb|idmc|dmc)\s+recommended\s+(?:early\s+)?(?:stopping|termination|closure)\s+(?:for|due\s+to)\s+(?:positive\s+|overwhelming\s+|superior\s+)?(?:efficacy|benefit|superiority))\b/i;

export function isPositiveEfficacyTermination(
  whyStopped: string | null | undefined,
): boolean {
  if (!whyStopped || !whyStopped.trim()) return false;
  const cleaned = whyStopped.replace(
    /\b(?:no|without)\s+(?:new\s+)?safety\s+(?:concerns?|issues?|signals?)\b/gi,
    " ",
  );
  if (ADVERSE_OR_ABANDONED_WHY_STOPPED_RE.test(cleaned)) {
    return false;
  }
  return POSITIVE_EFFICACY_WHY_STOPPED_RE.test(cleaned);
}

export async function checkClinicalTrialIntegrity(
  nctId: string,
  fetchImpl: FetchLike = fetch,
): Promise<ClinicalTrialCheckResult> {
  const warnings: string[] = [];
  const reasons: string[] = [];
  const primaryOutcomes: string[] = [];
  let overallStatus: string | null = null;
  let whyStopped: string | null = null;
  let positiveEfficacyTermination = false;

  try {
    const res = await safeFetch(
      `https://clinicaltrials.gov/api/v2/studies/${encodeURIComponent(nctId)}`,
      {
        method: "GET",
        headers: { Accept: "application/json" },
      },
      { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
    );
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`clinicaltrials_http_${res.status}:${nctId}`);
      return {
        nctId,
        overallStatus,
        whyStopped,
        primaryOutcomes,
        positiveEfficacyTermination,
        compromised: false,
        reasons,
        warnings,
      };
    }

    const json = (await res.json()) as {
      protocolSection?: {
        statusModule?: { overallStatus?: string; whyStopped?: string };
        outcomesModule?: {
          primaryOutcomes?: Array<{
            measure?: string;
            description?: string;
            timeFrame?: string;
          }>;
        };
      };
    };

    overallStatus = json.protocolSection?.statusModule?.overallStatus ?? null;
    whyStopped = json.protocolSection?.statusModule?.whyStopped?.trim() || null;

    if (overallStatus === "WITHDRAWN") {
      reasons.push(
        `clinicaltrials_withdrawn:${nctId}${whyStopped ? ` (${whyStopped})` : ""}`,
      );
    } else if (overallStatus === "SUSPENDED") {
      reasons.push(
        `clinicaltrials_suspended:${nctId}${whyStopped ? ` (${whyStopped})` : ""}`,
      );
    } else if (overallStatus === "TERMINATED") {
      if (isPositiveEfficacyTermination(whyStopped)) {
        positiveEfficacyTermination = true;
        warnings.push(
          `clinicaltrials_terminated_positive_efficacy:${nctId} (${whyStopped})`,
        );
      } else {
        reasons.push(
          `clinicaltrials_terminated:${nctId}${whyStopped ? ` (${whyStopped})` : ""}`,
        );
      }
    }

    for (
      const outcome of json.protocolSection?.outcomesModule?.primaryOutcomes ?? []
    ) {
      const line = [
        outcome.measure?.trim() ?? "",
        outcome.timeFrame ? `[Time Frame: ${outcome.timeFrame.trim()}]` : "",
        outcome.description?.trim() ?? "",
      ]
        .filter(Boolean)
        .join(" ");
      if (line) primaryOutcomes.push(line);
    }

    return {
      nctId,
      overallStatus,
      whyStopped,
      primaryOutcomes,
      positiveEfficacyTermination,
      compromised: reasons.length > 0,
      reasons,
      warnings,
    };
  } catch (err) {
    warnings.push(
      `clinicaltrials_lookup_failed:${
        err instanceof Error ? err.message : String(err)
      }`,
    );
    return {
      nctId,
      overallStatus,
      whyStopped,
      primaryOutcomes,
      positiveEfficacyTermination,
      compromised: false,
      reasons,
      warnings,
    };
  }
}
