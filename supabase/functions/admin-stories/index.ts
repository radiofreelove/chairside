// Chairside Human Editor Admin Edge Function (admin-stories).
//
// Verifies the caller's Supabase Auth JWT (auth.getUser) AND membership in
// public.editor_allowlist before servicing any action:
//   list | approve | edit_and_approve | reject | archive | add_correction
//
// Server-side invariants:
// - Always re-runs post_validator (validateDraft + validateCorrectionNote) on
//   approve, edit_and_approve, and add_correction.
// - Enforces the 6-story daily edition cap while reserving up to 2 slots for
//   is_supportive_care = true stories when supportive-care candidates are
//   available in_review.

import { jsonResponse, readEnv } from "../_shared/edge_auth.ts";
import {
  APPROVAL_PATHWAYS,
  type ApprovalPathway,
  CANCER_TAGS,
  type CancerTag,
  EVIDENCE_STAGES,
  type EvidenceStage,
  JURISDICTIONS,
  type Jurisdiction,
} from "../_shared/science_editor_prompt.ts";
import {
  validateCorrectionNote,
  validateDraft,
} from "../_shared/post_validator.ts";
import {
  type AuthUser,
  createSupabaseAdminClient,
  type FetchLike,
  getSupabaseConfigFromEnv,
  type SupabaseAdminClient,
} from "../_shared/supabase_client.ts";

export const DAILY_EDITION_CAP = 6;
export const SUPPORTIVE_CARE_RESERVE = 2;

export type AdminAction =
  | "list"
  | "approve"
  | "edit_and_approve"
  | "reject"
  | "archive"
  | "add_correction";

export interface StoryRow {
  id: string;
  raw_candidate_id: string | null;
  badge: string;
  cancer_tag: CancerTag;
  headline: string;
  why_it_matters: string;
  layer_two_body: string;
  study_context: string;
  primary_source_label: string;
  primary_source_url: string;
  evidence_stage: EvidenceStage;
  status: string;
  nod_count?: number;
  published_at: string | null;
  source_name: string;
  edition_date: string | null;
  source_published_at: string | null;
  jurisdiction: Jurisdiction;
  approval_pathway: ApprovalPathway;
  is_supportive_care: boolean;
  reviewed_by: string | null;
  reviewed_at: string | null;
  archived_at: string | null;
  retraction_status: string;
  correction_note: string | null;
  created_at?: string;
}

export interface AuditLogRow {
  story_id: string | null;
  raw_candidate_id: string | null;
  evidence_stage_score: number;
  human_relevance_score: number;
  readability_score: number;
  constructive_hope_score: number;
  composite_score?: number;
  hard_fail_triggered: boolean;
  hard_fail_reasons: string[];
  validator_warnings: string[];
  raw_llm_json?: { reasoning?: string } | null;
  created_at?: string;
}

export interface RawCandidateRow {
  id: string;
  title: string;
  raw_text: string;
  external_url: string;
}

export interface EditionCapacityCheck {
  allowed: boolean;
  reason?: "edition_cap_reached" | "supportive_care_slots_reserved";
  message?: string;
  quota: {
    editionDate: string;
    cap: number;
    publishedTotal: number;
    publishedSupportiveCare: number;
    reservedSupportiveRemaining: number;
    generalSlotsRemaining: number;
  };
}

export function checkEditionCapacity(params: {
  editionDate: string;
  storyId: string;
  isSupportiveCare: boolean;
  publishedToday: Array<{ id: string; is_supportive_care: boolean }>;
  supportiveInReviewCount: number;
}): EditionCapacityCheck {
  const others = params.publishedToday.filter((s) => s.id !== params.storyId);
  const publishedTotal = others.length;
  const publishedSupportiveCare =
    others.filter((s) => s.is_supportive_care).length;

  const remainingSlots = Math.max(0, DAILY_EDITION_CAP - publishedTotal);
  const neededSupportive = Math.max(
    0,
    SUPPORTIVE_CARE_RESERVE - publishedSupportiveCare,
  );
  const reservedSupportiveRemaining = Math.min(
    neededSupportive,
    Math.max(0, params.supportiveInReviewCount),
  );
  const generalSlotsRemaining = Math.max(
    0,
    remainingSlots - reservedSupportiveRemaining,
  );

  const quota = {
    editionDate: params.editionDate,
    cap: DAILY_EDITION_CAP,
    publishedTotal,
    publishedSupportiveCare,
    reservedSupportiveRemaining,
    generalSlotsRemaining,
  };

  if (publishedTotal >= DAILY_EDITION_CAP) {
    return {
      allowed: false,
      reason: "edition_cap_reached",
      message:
        `Daily edition cap (${DAILY_EDITION_CAP}) reached for ${params.editionDate}. Archive an existing published story or schedule for another edition date.`,
      quota,
    };
  }

  if (!params.isSupportiveCare && remainingSlots - 1 < reservedSupportiveRemaining) {
    return {
      allowed: false,
      reason: "supportive_care_slots_reserved",
      message:
        `Slot reserved for supportive-care story (${reservedSupportiveRemaining} supportive-care slot(s) reserved out of ${remainingSlots} remaining for ${params.editionDate}).`,
      quota,
    };
  }

  return { allowed: true, quota };
}

export interface AdminStoryEdits {
  headline?: string;
  badge?: string;
  layer1?: string;
  why_it_matters?: string;
  layer2?: string;
  layer_two_body?: string;
  study_context?: string;
  cancer_tag?: string;
  evidence_stage?: string;
  jurisdiction?: string;
  approval_pathway?: string;
  is_supportive_care?: boolean;
  correction_note?: string | null;
  edition_date?: string;
}

export interface AdminActionBody {
  action: AdminAction;
  status?: string;
  storyId?: string;
  editionDate?: string;
  edits?: AdminStoryEdits;
  correctionNote?: string;
}

export interface AdminRepository {
  isAllowlisted(userId: string): Promise<boolean>;
  listStories(status: string): Promise<StoryRow[]>;
  getStoryById(storyId: string): Promise<StoryRow | null>;
  getRawCandidateById(candidateId: string): Promise<RawCandidateRow | null>;
  listAuditLogsForStoryIds(storyIds: string[]): Promise<AuditLogRow[]>;
  listPublishedForEdition(
    editionDate: string,
  ): Promise<Array<{ id: string; is_supportive_care: boolean }>>;
  countSupportiveInReview(excludeStoryId?: string): Promise<number>;
  updateStory(
    storyId: string,
    patch: Record<string, unknown>,
  ): Promise<StoryRow>;
}

export function createSupabaseAdminRepository(
  supabase: SupabaseAdminClient,
): AdminRepository {
  return {
    async isAllowlisted(userId: string) {
      const rows = await supabase.select<{ user_id: string }>(
        "editor_allowlist",
        `select=user_id&user_id=eq.${encodeURIComponent(userId)}`,
      );
      return rows.length > 0;
    },

    async listStories(status: string) {
      return await supabase.select<StoryRow>(
        "stories",
        `status=eq.${encodeURIComponent(status)}&order=created_at.desc`,
      );
    },

    async getStoryById(storyId: string) {
      const rows = await supabase.select<StoryRow>(
        "stories",
        `id=eq.${encodeURIComponent(storyId)}&limit=1`,
      );
      return rows[0] ?? null;
    },

    async getRawCandidateById(candidateId: string) {
      const rows = await supabase.select<RawCandidateRow>(
        "raw_candidates",
        `select=id,title,raw_text,external_url&id=eq.${encodeURIComponent(candidateId)}&limit=1`,
      );
      return rows[0] ?? null;
    },

    async listAuditLogsForStoryIds(storyIds: string[]) {
      if (storyIds.length === 0) return [];
      const inList = storyIds.map((id) => encodeURIComponent(id)).join(",");
      return await supabase.select<AuditLogRow>(
        "curation_audit_logs",
        `story_id=in.(${inList})&order=created_at.desc`,
      );
    },

    async listPublishedForEdition(editionDate: string) {
      return await supabase.select<{ id: string; is_supportive_care: boolean }>(
        "stories",
        `select=id,is_supportive_care&status=eq.published&edition_date=eq.${encodeURIComponent(editionDate)}`,
      );
    },

    async countSupportiveInReview(excludeStoryId?: string) {
      const rows = await supabase.select<{ id: string }>(
        "stories",
        "select=id&status=eq.in_review&is_supportive_care=eq.true",
      );
      return rows.filter((r) => r.id !== excludeStoryId).length;
    },

    async updateStory(storyId: string, patch: Record<string, unknown>) {
      const rows = await supabase.update<StoryRow>(
        "stories",
        `id=eq.${encodeURIComponent(storyId)}`,
        patch,
      );
      if (!rows[0]) {
        throw new Error(`Story ${storyId} update returned no row.`);
      }
      return rows[0];
    },
  };
}

function serializeStoryForAdmin(
  story: StoryRow,
  audit: AuditLogRow | null,
  rawCandidate: RawCandidateRow | null,
) {
  const scores = audit
    ? {
      evidence_stage: audit.evidence_stage_score,
      human_relevance: audit.human_relevance_score,
      readability: audit.readability_score,
      constructive_hope: audit.constructive_hope_score,
    }
    : null;
  const compositeScore = audit
    ? (audit.composite_score ??
      (audit.evidence_stage_score +
        audit.human_relevance_score +
        audit.readability_score +
        audit.constructive_hope_score))
    : null;

  return {
    ...story,
    layer1: story.why_it_matters,
    layer2: story.layer_two_body,
    scores,
    composite_score: compositeScore,
    hard_fail_reasons: audit?.hard_fail_reasons ?? [],
    validator_warnings: audit?.validator_warnings ?? [],
    reasoning: audit?.raw_llm_json?.reasoning ?? null,
    raw_source: rawCandidate?.raw_text ?? null,
    raw_title: rawCandidate?.title ?? null,
  };
}

function resolveCorrectionNote(
  body: AdminActionBody,
  fallback: string | null,
): string | null | undefined {
  if (body.correctionNote !== undefined) {
    return body.correctionNote;
  }
  if (body.edits?.correction_note !== undefined) {
    return body.edits.correction_note;
  }
  return fallback;
}

export async function handleAdminAction(
  body: AdminActionBody,
  user: AuthUser,
  repo: AdminRepository,
  now = new Date(),
): Promise<{ status: number; payload: unknown }> {
  const todayEdition = now.toISOString().slice(0, 10);
  const action = body.action;

  if (action === "list") {
    const requestedStatus = body.status ?? "in_review";
    const allowedStatuses = new Set([
      "in_review",
      "published",
      "archived",
      "rejected_human",
      "quarantined_auto",
    ]);
    if (!allowedStatuses.has(requestedStatus)) {
      return {
        status: 400,
        payload: { error: `Unsupported status filter: ${requestedStatus}` },
      };
    }

    const stories = await repo.listStories(requestedStatus);
    const audits = await repo.listAuditLogsForStoryIds(
      stories.map((s) => s.id),
    );
    const latestAuditByStory = new Map<string, AuditLogRow>();
    for (const log of audits) {
      if (log.story_id && !latestAuditByStory.has(log.story_id)) {
        latestAuditByStory.set(log.story_id, log);
      }
    }

    const enriched = [];
    for (const story of stories) {
      const rawCandidate = story.raw_candidate_id
        ? await repo.getRawCandidateById(story.raw_candidate_id)
        : null;
      enriched.push(
        serializeStoryForAdmin(
          story,
          latestAuditByStory.get(story.id) ?? null,
          rawCandidate,
        ),
      );
    }

    const editionDate = body.editionDate ?? todayEdition;
    const publishedToday = await repo.listPublishedForEdition(editionDate);
    const supportiveInReviewCount = await repo.countSupportiveInReview();
    const capacity = checkEditionCapacity({
      editionDate,
      storyId: "",
      isSupportiveCare: false,
      publishedToday,
      supportiveInReviewCount,
    });

    return {
      status: 200,
      payload: {
        stories: enriched,
        editionQuota: capacity.quota,
      },
    };
  }

  if (!body.storyId) {
    return { status: 400, payload: { error: "storyId is required." } };
  }

  const story = await repo.getStoryById(body.storyId);
  if (!story) {
    return { status: 404, payload: { error: "Story not found." } };
  }

  const nowIso = now.toISOString();

  if (action === "reject") {
    const updated = await repo.updateStory(story.id, {
      status: "rejected_human",
      reviewed_by: user.id,
      reviewed_at: nowIso,
    });
    return { status: 200, payload: { story: updated } };
  }

  if (action === "archive") {
    const updated = await repo.updateStory(story.id, {
      status: "archived",
      archived_at: nowIso,
      reviewed_by: user.id,
      reviewed_at: nowIso,
    });
    return { status: 200, payload: { story: updated } };
  }

  const rawCandidate = story.raw_candidate_id
    ? await repo.getRawCandidateById(story.raw_candidate_id)
    : null;

  const edits = body.edits ?? {};
  const merged = {
    badge: edits.badge ?? story.badge,
    headline: edits.headline ?? story.headline,
    layer1: edits.layer1 ?? edits.why_it_matters ?? story.why_it_matters,
    layer2: edits.layer2 ?? edits.layer_two_body ?? story.layer_two_body,
    study_context: edits.study_context ?? story.study_context,
    primary_source_url: story.primary_source_url,
    cancer_tag: edits.cancer_tag ?? story.cancer_tag,
    evidence_stage: edits.evidence_stage ?? story.evidence_stage,
    jurisdiction: edits.jurisdiction ?? story.jurisdiction,
    approval_pathway: edits.approval_pathway ?? story.approval_pathway,
    is_supportive_care: edits.is_supportive_care ?? story.is_supportive_care,
  };

  const validation = validateDraft(
    merged,
    rawCandidate
      ? {
        title: rawCandidate.title,
        raw_text: rawCandidate.raw_text,
        external_url: story.primary_source_url,
      }
      : "",
    story.primary_source_url,
    { skipNumberGrounding: rawCandidate === null },
  );

  if (!validation.valid) {
    return {
      status: 422,
      payload: {
        error: "Editorial validation failed.",
        errors: validation.errors,
        warnings: validation.warnings,
      },
    };
  }

  const noteInput = resolveCorrectionNote(body, story.correction_note);
  let normalizedNote: string | null = story.correction_note ?? null;
  if (action === "add_correction") {
    if (typeof noteInput !== "string" || noteInput.trim().length === 0) {
      return {
        status: 422,
        payload: {
          error: "A non-empty correctionNote is required.",
          errors: ["correction_note:empty_required_field"],
        },
      };
    }
    const noteErrors = validateCorrectionNote(noteInput);
    if (noteErrors.length > 0) {
      return {
        status: 422,
        payload: {
          error: "Correction note failed editorial validation.",
          errors: noteErrors,
        },
      };
    }
    normalizedNote = noteInput.trim();
  } else if (typeof noteInput === "string" && noteInput.trim().length > 0) {
    const noteErrors = validateCorrectionNote(noteInput);
    if (noteErrors.length > 0) {
      return {
        status: 422,
        payload: {
          error: "Correction note failed editorial validation.",
          errors: noteErrors,
        },
      };
    }
    normalizedNote = noteInput.trim();
  } else if (noteInput === null) {
    normalizedNote = null;
  }

  if (action === "add_correction") {
    const updated = await repo.updateStory(story.id, {
      badge: validation.draft.badge,
      headline: validation.draft.headline,
      why_it_matters: validation.draft.layer1,
      layer_two_body: validation.draft.layer2,
      study_context: validation.draft.study_context,
      cancer_tag: validation.draft.cancer_tag as CancerTag,
      evidence_stage: validation.draft.evidence_stage as EvidenceStage,
      jurisdiction: validation.draft.jurisdiction as Jurisdiction,
      approval_pathway: validation.draft.approval_pathway as ApprovalPathway,
      is_supportive_care: Boolean(validation.draft.is_supportive_care),
      correction_note: normalizedNote,
      reviewed_by: user.id,
      reviewed_at: nowIso,
    });
    return {
      status: 200,
      payload: { story: updated, warnings: validation.warnings },
    };
  }

  if (action === "approve" || action === "edit_and_approve") {
    const editionDate = edits.edition_date ?? body.editionDate ??
      story.edition_date ?? todayEdition;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(editionDate)) {
      return {
        status: 400,
        payload: { error: "editionDate must be formatted YYYY-MM-DD." },
      };
    }

    const publishedToday = await repo.listPublishedForEdition(editionDate);
    const supportiveInReviewCount = await repo.countSupportiveInReview(
      story.id,
    );
    const capacity = checkEditionCapacity({
      editionDate,
      storyId: story.id,
      isSupportiveCare: Boolean(validation.draft.is_supportive_care),
      publishedToday,
      supportiveInReviewCount,
    });

    if (!capacity.allowed) {
      return {
        status: 409,
        payload: {
          error: capacity.message,
          reason: capacity.reason,
          editionQuota: capacity.quota,
        },
      };
    }

    const updated = await repo.updateStory(story.id, {
      badge: validation.draft.badge,
      headline: validation.draft.headline,
      why_it_matters: validation.draft.layer1,
      layer_two_body: validation.draft.layer2,
      study_context: validation.draft.study_context,
      cancer_tag: validation.draft.cancer_tag as CancerTag,
      evidence_stage: validation.draft.evidence_stage as EvidenceStage,
      jurisdiction: validation.draft.jurisdiction as Jurisdiction,
      approval_pathway: validation.draft.approval_pathway as ApprovalPathway,
      is_supportive_care: Boolean(validation.draft.is_supportive_care),
      correction_note: normalizedNote,
      status: "published",
      published_at: story.published_at ?? nowIso,
      edition_date: editionDate,
      retraction_status: "clear",
      reviewed_by: user.id,
      reviewed_at: nowIso,
    });

    return {
      status: 200,
      payload: {
        story: updated,
        warnings: validation.warnings,
        editionQuota: capacity.quota,
      },
    };
  }

  return {
    status: 400,
    payload: { error: `Unknown admin action: ${String(action)}` },
  };
}

function corsHeaders(
  req: Request,
  allowedOrigin?: string | null,
): Record<string, string> {
  const configured = allowedOrigin ?? readEnv("ADMIN_ALLOWED_ORIGIN");
  const reqOrigin = req.headers.get("origin");
  const origin = configured && configured !== "*"
    ? configured
    : (reqOrigin ?? "");

  const headers: Record<string, string> = {
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type",
    Vary: "Origin",
  };
  if (origin) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
}

export interface AdminHandlerDeps {
  supabase?: SupabaseAdminClient;
  repo?: AdminRepository;
  fetchImpl?: FetchLike;
  allowedOrigin?: string | null;
  now?: Date;
}

export async function handleRequest(
  req: Request,
  deps: AdminHandlerDeps = {},
): Promise<Response> {
  const cors = corsHeaders(req, deps.allowedOrigin);

  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: cors });
  }

  if (req.method !== "POST") {
    return jsonResponse(
      { error: "Method not allowed. POST required." },
      405,
      { ...cors, Allow: "POST, OPTIONS" },
    );
  }

  const authHeader = req.headers.get("authorization") ?? "";
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  const jwt = match?.[1]?.trim() ?? "";
  if (!jwt) {
    return jsonResponse(
      { error: "Unauthorized: Bearer JWT required." },
      401,
      cors,
    );
  }

  const supabase = deps.supabase ?? (() => {
    const cfg = getSupabaseConfigFromEnv();
    return cfg ? createSupabaseAdminClient(cfg, deps.fetchImpl) : null;
  })();

  if (!supabase) {
    return jsonResponse(
      { error: "Supabase configuration missing for admin-stories." },
      500,
      cors,
    );
  }

  const authResult = await supabase.auth.getUser(jwt);
  if (authResult.error || !authResult.data.user) {
    return jsonResponse(
      { error: "Unauthorized: invalid or expired Supabase Auth token." },
      401,
      cors,
    );
  }

  const repo = deps.repo ?? createSupabaseAdminRepository(supabase);
  const allowlisted = await repo.isAllowlisted(authResult.data.user.id);
  if (!allowlisted) {
    return jsonResponse(
      { error: "Forbidden: caller is not in public.editor_allowlist." },
      403,
      cors,
    );
  }

  const body = (await req.json().catch(() => null)) as AdminActionBody | null;
  if (!body || !body.action) {
    return jsonResponse(
      { error: "Request body with valid action is required." },
      400,
      cors,
    );
  }

  // Keep references to enum lists active for callers importing schema constants.
  void CANCER_TAGS;
  void EVIDENCE_STAGES;
  void JURISDICTIONS;
  void APPROVAL_PATHWAYS;

  try {
    const result = await handleAdminAction(
      body,
      authResult.data.user,
      repo,
      deps.now ?? new Date(),
    );
    return jsonResponse(result.payload, result.status, cors);
  } catch (err) {
    return jsonResponse(
      {
        error: err instanceof Error ? err.message : "Internal server error.",
      },
      500,
      cors,
    );
  }
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
