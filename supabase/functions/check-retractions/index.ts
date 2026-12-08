// Chairside published-story retraction and URL liveness sweep Edge Function.
//
// Protected by constant-time X-Chairside-Cron-Secret authentication (POST only).
// Sweeps published stories with retraction_status = 'clear' against Crossref
// Retraction Watch (for DOIs) and primary_source_url HTTPS liveness, flagging
// compromised rows (retraction_status = 'flagged') and logging audit entries
// to curation_audit_logs.

import { jsonResponse, verifyCronRequest } from "../_shared/edge_auth.ts";
import { extractDoi } from "../_shared/dedupe.ts";
import { isValidHttpsUrl } from "../_shared/post_validator.ts";
import {
  createSupabaseAdminClient,
  type FetchLike,
  getSupabaseConfigFromEnv,
  type SupabaseAdminClient,
} from "../_shared/supabase_client.ts";
import { checkCrossrefIntegrity } from "../vet-candidates/index.ts";

export interface PublishedStoryRow {
  id: string;
  raw_candidate_id?: string | null;
  headline: string;
  primary_source_url: string;
  study_context?: string;
  retraction_status: string;
  extracted_ids?: { doi?: string | null } | null;
}

export interface LivenessResult {
  alive: boolean;
  compromised: boolean;
  statusCode: number | null;
  reasons: string[];
  warnings: string[];
}

export interface RetractionSweepOutcome {
  storyId: string;
  compromised: boolean;
  reasons: string[];
  warnings: string[];
  checkedAt: string;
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

  const doProbe = async (method: "HEAD" | "GET") => {
    const res = await fetchImpl(rawUrl, {
      method,
      redirect: "follow",
      headers: method === "GET" ? { Range: "bytes=0-1023" } : undefined,
      signal: AbortSignal.timeout(15000),
    });
    await res.body?.cancel?.().catch(() => {});
    return res;
  };

  try {
    let res = await doProbe("HEAD");
    if (res.status === 405 || res.status === 403 || res.status === 501) {
      res = await doProbe("GET");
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

export async function sweepPublishedStory(
  story: PublishedStoryRow,
  fetchImpl: FetchLike = fetch,
  now = new Date(),
): Promise<RetractionSweepOutcome> {
  const reasons: string[] = [];
  const warnings: string[] = [];

  const doi = story.extracted_ids?.doi ??
    extractDoi(`${story.primary_source_url} ${story.study_context ?? ""}`);

  if (doi) {
    const crossref = await checkCrossrefIntegrity(doi, fetchImpl);
    reasons.push(...crossref.reasons);
    warnings.push(...crossref.warnings);
  }

  const liveness = await checkUrlHttpsLiveness(
    story.primary_source_url,
    fetchImpl,
  );
  reasons.push(...liveness.reasons);
  warnings.push(...liveness.warnings);

  return {
    storyId: story.id,
    compromised: reasons.length > 0,
    reasons,
    warnings,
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
  };
  const batchSize = Math.min(Math.max(Number(body.batchSize ?? 50) || 50, 1), 100);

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

  let flaggedCount = 0;
  let clearCount = 0;
  const outcomes: RetractionSweepOutcome[] = [];

  for (const story of stories) {
    let enrichedStory = story;
    if (!story.extracted_ids?.doi && story.raw_candidate_id) {
      const candidates = await supabase.select<{
        extracted_ids?: { doi?: string | null } | null;
      }>(
        "raw_candidates",
        `select=extracted_ids&id=eq.${encodeURIComponent(story.raw_candidate_id)}`,
      ).catch(() => []);
      if (candidates[0]?.extracted_ids) {
        enrichedStory = {
          ...story,
          extracted_ids: candidates[0].extracted_ids,
        };
      }
    }

    const outcome = await sweepPublishedStory(
      enrichedStory,
      deps.fetchImpl,
      deps.now ?? new Date(),
    );
    outcomes.push(outcome);

    if (outcome.compromised) {
      flaggedCount += 1;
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
          },
        },
        { returning: false },
      );
    } else {
      clearCount += 1;
      await supabase.update(
        "stories",
        `id=eq.${encodeURIComponent(story.id)}`,
        {
          retraction_checked_at: outcome.checkedAt,
        },
      );
    }
  }

  return jsonResponse({
    swept: stories.length,
    flagged: flaggedCount,
    clear: clearCount,
    outcomes,
  }, 200);
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
