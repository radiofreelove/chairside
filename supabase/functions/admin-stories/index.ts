// Chairside Human Editor Admin Edge Function (admin-stories).
//
// Verifies caller's Supabase Auth JWT (auth.getUser), server-side MFA aal2
// status (JWT aal claim + user.factors), and membership in
// public.editor_allowlist before servicing any request:
//   GET  ?view=auth_status | ?view=sources_health | ?status=...&limit=...&offset=...
//   POST list | auth_status | sources_health | edit | approve | edit_and_approve |
//        reject | archive | add_correction | rescue_quarantine |
//        confirm_retraction | clear_retraction_flag
//   PATCH edit (or explicit write action)
//
// Server-side invariants:
// - Strict exact-match CORS allowlist via ADMIN_ALLOWED_ORIGIN (never reflects
//   arbitrary Origin headers when unset or "*"). Rejects mismatched Origins on
//   state-changing requests with HTTP 403.
// - Enforces MFA aal2 for all write operations when the editor has any verified
//   MFA factor enrolled or when ADMIN_REQUIRE_MFA !== "false".
// - Always re-runs post_validator (validateDraft with editorGroundingNotes +
//   validateCorrectionNote) on edits, corrections, and approvals.
// - Delegates lifecycle transitions to the atomic public.admin_transition_story
//   PostgreSQL RPC with expected_updated_at optimistic concurrency (409 Conflict).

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
  clipRawTextForPrompt,
  FIELD_LIMITS,
  stripPromptTruncationMarker,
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
export const DEFAULT_LIST_LIMIT = 50;
export const MAX_LIST_LIMIT = 100;

export type AdminAction =
  | "list"
  | "auth_status"
  | "sources_health"
  | "edit"
  | "save_edits"
  | "approve"
  | "edit_and_approve"
  | "reject"
  | "archive"
  | "add_correction"
  | "rescue_quarantine"
  | "confirm_retraction"
  | "clear_retraction_flag"
  | "dismiss_all_quarantined"
  | "requeue_vet_failed";

const READ_ONLY_ACTIONS = new Set<string>([
  "list",
  "auth_status",
  "sources_health",
]);

export interface MfaFactor {
  id: string;
  factor_type?: string;
  status?: string;
  friendly_name?: string;
}

export type AuthUserWithFactors = AuthUser & {
  factors?: MfaFactor[];
};

export interface AdminAuthStatus {
  user_id: string;
  email: string | null;
  aal: "aal1" | "aal2";
  mfa_required: boolean;
  has_verified_mfa_factor: boolean;
  verified_factor_count: number;
  verified_totp_factor_ids: string[];
  needs_mfa_enrollment: boolean;
  needs_mfa_verification: boolean;
  can_write: boolean;
}

export interface RawCandidateRow {
  id: string;
  title: string;
  raw_text: string | null;
  external_url: string;
  fetched_at?: string | null;
  source_published_at?: string | null;
  vet_attempts?: number | null;
  last_vet_error?: string | null;
  extracted_ids?: Record<string, unknown> | null;
  license_tier?: string | null;
}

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
  retraction_checked_at?: string | null;
  correction_note: string | null;
  editor_grounding_notes?: string | null;
  created_at?: string;
  updated_at?: string | null;
  raw_candidates?: RawCandidateRow | RawCandidateRow[] | null;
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
  raw_llm_json?: { reasoning?: string } | Record<string, unknown> | null;
  event_type?: string;
  editorial_action?: string | null;
  actor_user_id?: string | null;
  audit_note?: string | null;
  previous_status?: string | null;
  new_status?: string | null;
  previous_retraction_status?: string | null;
  new_retraction_status?: string | null;
  created_at?: string;
}

export interface SourceHealthItem {
  id: string;
  name: string;
  source_kind: string;
  jurisdiction: string;
  requires_primary_doi: boolean;
  is_active: boolean;
  url: string | null;
  recent_candidates_7d: number;
  recent_candidates_30d: number;
  pending_vet_count: number;
  vetted_pass_count: number;
  vetted_fail_count: number;
  vet_failed_count: number;
  error_count: number;
  last_fetched_at: string | null;
  last_attempted_at: string | null;
  last_fetch_status: string | null;
  last_fetch_error: string | null;
  consecutive_failures: number;
  last_vet_error: string | null;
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
    supportiveCareReserveTarget: number;
    supportiveInReviewCount: number;
    effectiveSupportiveReserve: number;
    reservedSupportiveRemaining: number;
    generalSlotsRemaining: number;
  };
}

export class AdminDomainError extends Error {
  status: number;
  code: string;
  details?: Record<string, unknown>;

  constructor(
    status: number,
    code: string,
    message: string,
    details?: Record<string, unknown>,
  ) {
    super(message);
    this.name = "AdminDomainError";
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

export function parseAllowedOrigins(raw?: string | null): string[] {
  if (!raw) return [];
  const origins: string[] = [];
  for (const part of raw.split(",")) {
    const trimmed = part.trim();
    if (!trimmed || trimmed === "*" || trimmed.toLowerCase() === "null") {
      continue;
    }
    if (!origins.includes(trimmed)) {
      origins.push(trimmed);
    }
  }
  return origins;
}

export function evaluateCors(
  req: Request,
  allowedOrigin?: string | null,
): {
  headers: Record<string, string>;
  originMatched: boolean;
  requestOrigin: string | null;
} {
  const configured = allowedOrigin !== undefined
    ? allowedOrigin
    : readEnv("ADMIN_ALLOWED_ORIGIN");
  const allowlist = parseAllowedOrigins(configured);
  const reqOriginRaw = req.headers.get("origin");
  const reqOrigin = reqOriginRaw ? reqOriginRaw.trim() : null;

  const headers: Record<string, string> = {
    "Access-Control-Allow-Methods": "GET, POST, PATCH, OPTIONS",
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type",
    Vary: "Origin",
  };

  const originMatched = Boolean(
    reqOrigin && allowlist.includes(reqOrigin),
  );
  if (originMatched && reqOrigin) {
    headers["Access-Control-Allow-Origin"] = reqOrigin;
  }

  return {
    headers,
    originMatched,
    requestOrigin: reqOrigin,
  };
}

export function decodeJwtPayload(
  jwt: string,
): Record<string, unknown> | null {
  const parts = jwt.split(".");
  if (parts.length !== 3 || !parts[1]) return null;
  try {
    const normalized = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const padded = normalized.padEnd(
      normalized.length + ((4 - (normalized.length % 4)) % 4),
      "=",
    );
    const binary = atob(padded);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
      bytes[i] = binary.charCodeAt(i);
    }
    const json = new TextDecoder().decode(bytes);
    const parsed = JSON.parse(json);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return null;
    }
    return parsed as Record<string, unknown>;
  } catch {
    return null;
  }
}

export function buildAuthStatus(
  user: AuthUserWithFactors,
  jwt: string,
  requireMfa = readEnv("ADMIN_REQUIRE_MFA") !== "false",
): AdminAuthStatus {
  const claims = decodeJwtPayload(jwt);
  const aal: "aal1" | "aal2" =
    claims && claims.sub === user.id && claims.aal === "aal2"
      ? "aal2"
      : "aal1";

  const factors = Array.isArray(user.factors) ? user.factors : [];
  const verifiedFactors = factors.filter((f) => f && f.status === "verified");
  const verifiedTotpIds = verifiedFactors
    .filter((f) => !f.factor_type || f.factor_type === "totp")
    .map((f) => f.id)
    .filter((id): id is string => typeof id === "string" && id.length > 0);

  const mfaRequired = verifiedFactors.length > 0 || requireMfa;
  const canWrite = !mfaRequired || aal === "aal2";

  return {
    user_id: user.id,
    email: user.email ?? null,
    aal,
    mfa_required: mfaRequired,
    has_verified_mfa_factor: verifiedFactors.length > 0,
    verified_factor_count: verifiedFactors.length,
    verified_totp_factor_ids: verifiedTotpIds,
    needs_mfa_enrollment: mfaRequired && verifiedFactors.length === 0,
    needs_mfa_verification:
      mfaRequired && verifiedFactors.length > 0 && aal !== "aal2",
    can_write: canWrite,
  };
}

export function checkEditionCapacity(params: {
  editionDate: string;
  storyId: string;
  isSupportiveCare: boolean;
  publishedToday: Array<{
    id: string;
    is_supportive_care: boolean;
    cancer_tag?: string | null;
    retraction_status?: string | null;
  }>;
  supportiveInReviewCount: number;
}): EditionCapacityCheck {
  const others = params.publishedToday.filter((s) => {
    if (s.id === params.storyId) return false;
    if (s.retraction_status && s.retraction_status !== "clear") return false;
    return true;
  });
  const publishedTotal = others.length;
  const publishedSupportiveCare = others.filter(
    (s) => s.is_supportive_care || s.cancer_tag === "Supportive Care",
  ).length;

  const remainingSlots = Math.max(0, DAILY_EDITION_CAP - publishedTotal);
  const neededSupportive = Math.max(
    0,
    SUPPORTIVE_CARE_RESERVE - publishedSupportiveCare,
  );
  const supportiveInReviewCount = Math.max(0, params.supportiveInReviewCount);
  const effectiveSupportiveReserve = Math.min(
    remainingSlots,
    neededSupportive,
    supportiveInReviewCount,
  );
  const reservedSupportiveRemaining = effectiveSupportiveReserve;
  const generalSlotsRemaining = Math.max(
    0,
    remainingSlots - effectiveSupportiveReserve,
  );

  const quota = {
    editionDate: params.editionDate,
    cap: DAILY_EDITION_CAP,
    publishedTotal,
    publishedSupportiveCare,
    supportiveCareReserveTarget: SUPPORTIVE_CARE_RESERVE,
    supportiveInReviewCount,
    effectiveSupportiveReserve,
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

  if (
    !params.isSupportiveCare &&
    remainingSlots <= effectiveSupportiveReserve &&
    effectiveSupportiveReserve > 0
  ) {
    return {
      allowed: false,
      reason: "supportive_care_slots_reserved",
      message:
        `Slot reserved for supportive-care story (${effectiveSupportiveReserve} supportive-care slot(s) reserved out of ${remainingSlots} remaining for ${params.editionDate}).`,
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
  edition_date?: string | null;
  source_name?: string;
  source_published_at?: string | null;
  editor_grounding_notes?: string | null;
  retraction_status?: string;
  status?: string;
}

export interface AdminActionBody {
  action: AdminAction;
  status?: string;
  limit?: number;
  offset?: number;
  storyId?: string;
  editionDate?: string;
  maxAgeDays?: number;
  max_age_days?: number;
  expected_updated_at?: string;
  expectedUpdatedAt?: string;
  edits?: AdminStoryEdits;
  correctionNote?: string;
  auditNote?: string;
  audit_note?: string;
  explicitRetractionResolution?: boolean;
  explicit_retraction_resolution?: boolean;
  retractionOutcome?: "retracted" | "withdrawn" | string;
  retraction_outcome?: "retracted" | "withdrawn" | string;
}

export interface TransitionStoryParams {
  storyId: string;
  action:
    | "approve"
    | "reject"
    | "archive"
    | "rescue_quarantine"
    | "confirm_retraction"
    | "clear_retraction_flag";
  actorUserId: string;
  expectedUpdatedAt: string;
  editionDate?: string | null;
  auditNote?: string | null;
  explicitRetractionResolution?: boolean;
  correctionNote?: string | null;
  retractionOutcome?: "retracted" | "withdrawn";
}

export interface ListStoriesResult {
  stories: StoryRow[];
  hasMore: boolean;
}

export interface AdminRepository {
  isAllowlisted(userId: string): Promise<boolean>;
  listStories(
    status: string,
    pagination?: { limit: number; offset: number },
  ): Promise<StoryRow[] | ListStoriesResult>;
  getStoryById(storyId: string): Promise<StoryRow | null>;
  getRawCandidateById?(candidateId: string): Promise<RawCandidateRow | null>;
  listAuditLogsForStoryIds(
    storyIds: string[],
    rawCandidateIds?: string[],
  ): Promise<AuditLogRow[]>;
  listPublishedForEdition(
    editionDate: string,
  ): Promise<
    Array<{
      id: string;
      is_supportive_care: boolean;
      cancer_tag?: string | null;
      retraction_status?: string | null;
    }>
  >;
  countSupportiveInReview(excludeStoryId?: string): Promise<number>;
  updateStory(
    storyId: string,
    patch: Record<string, unknown>,
    expectedUpdatedAt?: string,
  ): Promise<StoryRow>;
  transitionStory?(params: TransitionStoryParams): Promise<StoryRow>;
  dismissAllQuarantined?(params: {
    actorUserId: string;
    reviewedAt: string;
  }): Promise<{ dismissedCount: number; storyIds: string[] }>;
  requeueVetFailed?(params: {
    maxAgeDays: number;
    now: Date;
  }): Promise<{ requeuedCount: number; candidateIds: string[] }>;
  insertAuditLog?(entry: Record<string, unknown>): Promise<void>;
  listSourcesHealth?(now?: Date): Promise<SourceHealthItem[]>;
}

export function normalizeStatusFilter(raw?: string | null): {
  canonical: string;
  postgrestFilter: string;
} | null {
  const value = (raw ?? "pending_review").trim();
  switch (value) {
    case "pending_review":
    case "in_review":
      return {
        canonical: "pending_review",
        postgrestFilter: "status=eq.in_review",
      };
    case "quarantined_auto":
      return {
        canonical: "quarantined_auto",
        postgrestFilter: "status=eq.quarantined_auto",
      };
    case "published":
      return {
        canonical: "published",
        postgrestFilter: "status=eq.published",
      };
    case "retraction_flagged":
      return {
        canonical: "retraction_flagged",
        postgrestFilter: "retraction_status=eq.flagged",
      };
    case "rejected":
    case "rejected_human":
      return {
        canonical: "rejected",
        postgrestFilter: "status=eq.rejected_human",
      };
    case "archived":
      return {
        canonical: "archived",
        postgrestFilter: "status=eq.archived",
      };
    default:
      return null;
  }
}

export function mapRpcError(rawMessage: string, statusCode = 400): AdminDomainError {
  if (
    rawMessage.includes("CONFLICT:") ||
    rawMessage.includes("40001")
  ) {
    return new AdminDomainError(
      409,
      "conflict",
      "Story was modified concurrently; refresh and retry.",
    );
  }
  if (rawMessage.includes("EDITION_CAP_REACHED:")) {
    return new AdminDomainError(
      409,
      "edition_cap_reached",
      rawMessage,
    );
  }
  if (rawMessage.includes("SUPPORTIVE_CARE_RESERVED:")) {
    return new AdminDomainError(
      409,
      "supportive_care_slots_reserved",
      rawMessage,
    );
  }
  if (rawMessage.includes("RETRACTION_FLAGGED:")) {
    return new AdminDomainError(
      409,
      "retraction_flagged",
      rawMessage,
    );
  }
  if (rawMessage.includes("INVALID_TRANSITION:")) {
    return new AdminDomainError(
      409,
      "invalid_transition",
      rawMessage,
    );
  }
  if (
    rawMessage.includes("NOT_FOUND:") ||
    rawMessage.includes("P0002")
  ) {
    return new AdminDomainError(404, "not_found", rawMessage);
  }
  if (
    rawMessage.includes("VALIDATION_ERROR:") ||
    rawMessage.includes("22023")
  ) {
    return new AdminDomainError(422, "validation_error", rawMessage);
  }
  return new AdminDomainError(
    statusCode >= 400 && statusCode < 600 ? statusCode : 500,
    "rpc_error",
    rawMessage,
  );
}

const RAW_CANDIDATE_JOIN =
  "raw_candidates(id,title,raw_text,external_url,fetched_at,source_published_at,vet_attempts,last_vet_error,extracted_ids,license_tier)";

export function createSupabaseAdminRepository(
  supabase: SupabaseAdminClient,
  fetchImpl: FetchLike = fetch,
): AdminRepository {
  return {
    async isAllowlisted(userId: string) {
      const rows = await supabase.select<{ user_id: string }>(
        "editor_allowlist",
        `select=user_id&user_id=eq.${encodeURIComponent(userId)}`,
      );
      return rows.length > 0;
    },

    async listStories(
      status: string,
      pagination = { limit: DEFAULT_LIST_LIMIT, offset: 0 },
    ) {
      const filter = normalizeStatusFilter(status);
      if (!filter) {
        throw new AdminDomainError(
          400,
          "invalid_status",
          `Unsupported status filter: ${status}`,
        );
      }
      const limit = Math.min(
        MAX_LIST_LIMIT,
        Math.max(1, Math.floor(pagination.limit)),
      );
      const offset = Math.max(0, Math.floor(pagination.offset));
      const rows = await supabase.select<StoryRow>(
        "stories",
        `select=*,${RAW_CANDIDATE_JOIN}&${filter.postgrestFilter}&order=created_at.desc&limit=${
          limit + 1
        }&offset=${offset}`,
      );
      return {
        stories: rows.slice(0, limit),
        hasMore: rows.length > limit,
      };
    },

    async getStoryById(storyId: string) {
      const rows = await supabase.select<StoryRow>(
        "stories",
        `select=*,${RAW_CANDIDATE_JOIN}&id=eq.${encodeURIComponent(storyId)}&limit=1`,
      );
      return rows[0] ?? null;
    },

    async getRawCandidateById(candidateId: string) {
      const rows = await supabase.select<RawCandidateRow>(
        "raw_candidates",
        `select=id,title,raw_text,external_url,fetched_at,source_published_at,vet_attempts,last_vet_error,extracted_ids,license_tier&id=eq.${encodeURIComponent(candidateId)}&limit=1`,
      );
      return rows[0] ?? null;
    },

    async listAuditLogsForStoryIds(
      storyIds: string[],
      rawCandidateIds: string[] = [],
    ) {
      const cleanStoryIds = Array.from(
        new Set(storyIds.filter((id) => Boolean(id))),
      );
      const cleanCandIds = Array.from(
        new Set(rawCandidateIds.filter((id) => Boolean(id))),
      );
      if (cleanStoryIds.length === 0 && cleanCandIds.length === 0) return [];

      const sIn = cleanStoryIds.map((id) => encodeURIComponent(id)).join(",");
      const cIn = cleanCandIds.map((id) => encodeURIComponent(id)).join(",");

      let filter = "";
      if (cleanStoryIds.length > 0 && cleanCandIds.length > 0) {
        filter = `or=(story_id.in.(${sIn}),raw_candidate_id.in.(${cIn}))`;
      } else if (cleanStoryIds.length > 0) {
        filter = `story_id=in.(${sIn})`;
      } else {
        filter = `raw_candidate_id=in.(${cIn})`;
      }

      return await supabase.select<AuditLogRow>(
        "curation_audit_logs",
        `${filter}&order=created_at.desc`,
      );
    },

    async listPublishedForEdition(editionDate: string) {
      return await supabase.select<{
        id: string;
        is_supportive_care: boolean;
        cancer_tag?: string | null;
        retraction_status?: string | null;
      }>(
        "stories",
        `select=id,is_supportive_care,cancer_tag,retraction_status&status=eq.published&retraction_status=eq.clear&edition_date=eq.${encodeURIComponent(editionDate)}`,
      );
    },

    async countSupportiveInReview(excludeStoryId?: string) {
      const rows = await supabase.select<{ id: string }>(
        "stories",
        "select=id&status=eq.in_review&retraction_status=eq.clear&or=(is_supportive_care.eq.true,cancer_tag.eq.Supportive%20Care)",
      );
      return rows.filter((r) => r.id !== excludeStoryId).length;
    },

    async updateStory(
      storyId: string,
      patch: Record<string, unknown>,
      expectedUpdatedAt?: string,
    ) {
      const filter = expectedUpdatedAt
        ? `id=eq.${encodeURIComponent(storyId)}&updated_at=eq.${
          encodeURIComponent(expectedUpdatedAt)
        }`
        : `id=eq.${encodeURIComponent(storyId)}`;
      const rows = await supabase.update<StoryRow>("stories", filter, patch);
      if (!rows[0]) {
        if (expectedUpdatedAt) {
          throw new AdminDomainError(
            409,
            "conflict",
            "Story was modified concurrently; refresh and retry.",
          );
        }
        throw new AdminDomainError(
          404,
          "not_found",
          `Story ${storyId} update returned no row.`,
        );
      }
      return rows[0];
    },

    async transitionStory(params: TransitionStoryParams): Promise<StoryRow> {
      const rpcBody = {
        p_story_id: params.storyId,
        p_action: params.action,
        p_actor_user_id: params.actorUserId,
        p_expected_updated_at: params.expectedUpdatedAt,
        p_edition_date: params.editionDate ?? null,
        p_audit_note: params.auditNote ?? null,
        p_explicit_retraction_resolution: Boolean(
          params.explicitRetractionResolution,
        ),
        p_correction_note: params.correctionNote ?? null,
        p_retraction_outcome: params.retractionOutcome ?? "retracted",
      };

      const maybeRpcClient = supabase as unknown as {
        rpc?: <T>(fn: string, args: Record<string, unknown>) => Promise<T>;
      };
      if (typeof maybeRpcClient.rpc === "function") {
        try {
          const res = await maybeRpcClient.rpc<StoryRow | StoryRow[]>(
            "admin_transition_story",
            rpcBody,
          );
          const row = Array.isArray(res) ? res[0] : res;
          if (!row) {
            throw new AdminDomainError(
              500,
              "rpc_empty",
              "admin_transition_story returned empty result.",
            );
          }
          return row;
        } catch (err) {
          if (err instanceof AdminDomainError) throw err;
          throw mapRpcError(err instanceof Error ? err.message : String(err));
        }
      }

      const cfg = getSupabaseConfigFromEnv();
      if (!cfg?.url || !cfg?.serviceRoleKey) {
        throw new AdminDomainError(
          500,
          "missing_config",
          "Supabase RPC configuration missing for admin_transition_story.",
        );
      }

      const res = await fetchImpl(
        `${cfg.url.replace(/\/+$/, "")}/rest/v1/rpc/admin_transition_story`,
        {
          method: "POST",
          headers: {
            apikey: cfg.serviceRoleKey,
            Authorization: `Bearer ${cfg.serviceRoleKey}`,
            "Content-Type": "application/json",
            Accept: "application/json",
          },
          body: JSON.stringify(rpcBody),
        },
      );

      const text = await res.text();
      let parsed: unknown = null;
      try {
        parsed = text ? JSON.parse(text) : null;
      } catch {
        parsed = null;
      }

      if (!res.ok) {
        const msg =
          parsed && typeof parsed === "object" && "message" in parsed &&
            typeof (parsed as { message?: unknown }).message === "string"
            ? (parsed as { message: string }).message
            : (text || `RPC HTTP ${res.status}`);
        throw mapRpcError(msg, res.status);
      }

      const row = Array.isArray(parsed) ? parsed[0] : parsed;
      if (!row || typeof row !== "object") {
        throw new AdminDomainError(
          500,
          "rpc_empty",
          "admin_transition_story returned empty row.",
        );
      }
      return row as StoryRow;
    },

    async dismissAllQuarantined(params: {
      actorUserId: string;
      reviewedAt: string;
    }) {
      const rows = await supabase.update<StoryRow>(
        "stories",
        "status=eq.quarantined_auto",
        {
          status: "rejected_human",
          reviewed_by: params.actorUserId,
          reviewed_at: params.reviewedAt,
        },
      );
      return {
        dismissedCount: rows.length,
        storyIds: rows.map((r) => r.id).filter(Boolean),
      };
    },

    async requeueVetFailed(params: {
      maxAgeDays: number;
      now: Date;
    }) {
      const days = Math.min(Math.max(Math.round(params.maxAgeDays), 1), 90);
      const cutoffIso = new Date(params.now.getTime() - days * 86_400_000)
        .toISOString();
      const encodedCutoff = encodeURIComponent(cutoffIso);
      const rows = await supabase.update<{ id?: string }>(
        "raw_candidates",
        `and=(or(status.eq.vet_failed,ingest_status.eq.vet_failed,and(ingest_status.eq.vetted_fail,vet_attempts.gte.3)),or(source_published_at.gte.${encodedCutoff},and(source_published_at.is.null,fetched_at.gte.${encodedCutoff})))`,
        {
          ingest_status: "pending_vet",
          status: "quarantined_auto",
          vet_attempts: 0,
          last_vet_error: null,
        },
      );
      return {
        requeuedCount: rows.length,
        candidateIds: rows.map((r) => String(r.id ?? "")).filter(Boolean),
      };
    },

    async insertAuditLog(entry: Record<string, unknown>) {
      await supabase.insert("curation_audit_logs", entry);
    },

    async listSourcesHealth(now = new Date()): Promise<SourceHealthItem[]> {
      const since30d = new Date(
        now.getTime() - 30 * 24 * 60 * 60 * 1000,
      ).toISOString();
      const since7dMs = now.getTime() - 7 * 24 * 60 * 60 * 1000;

      const [sources, candidates] = await Promise.all([
        supabase.select<Record<string, unknown>>(
          "sources",
          "select=*&order=name.asc",
        ),
        supabase.select<Record<string, unknown>>(
          "raw_candidates",
          `select=source_id,ingest_status,status,fetched_at,vet_attempts,last_vet_error&fetched_at=gte.${encodeURIComponent(since30d)}&order=fetched_at.desc&limit=1000`,
        ),
      ]);

      const aggBySource = new Map<
        string,
        {
          count7d: number;
          count30d: number;
          pendingVet: number;
          vettedPass: number;
          vettedFail: number;
          vetFailed: number;
          errorCount: number;
          lastFetchedAt: string | null;
          lastVetError: string | null;
        }
      >();

      for (const c of candidates) {
        const sid = typeof c.source_id === "string" ? c.source_id : "";
        if (!sid) continue;
        let bucket = aggBySource.get(sid);
        if (!bucket) {
          bucket = {
            count7d: 0,
            count30d: 0,
            pendingVet: 0,
            vettedPass: 0,
            vettedFail: 0,
            vetFailed: 0,
            errorCount: 0,
            lastFetchedAt: null,
            lastVetError: null,
          };
          aggBySource.set(sid, bucket);
        }

        bucket.count30d += 1;
        const fetchedAt = typeof c.fetched_at === "string"
          ? c.fetched_at
          : null;
        if (fetchedAt) {
          const ms = Date.parse(fetchedAt);
          if (!Number.isNaN(ms) && ms >= since7dMs) {
            bucket.count7d += 1;
          }
          if (!bucket.lastFetchedAt || fetchedAt > bucket.lastFetchedAt) {
            bucket.lastFetchedAt = fetchedAt;
          }
        }

        const ingestStatus = typeof c.ingest_status === "string"
          ? c.ingest_status
          : "";
        const editorialStatus = typeof c.status === "string" ? c.status : "";
        const isVetFailed = ingestStatus === "vet_failed" ||
          editorialStatus === "vet_failed" ||
          (ingestStatus === "vetted_fail" && Number(c.vet_attempts ?? 0) >= 3);

        if (ingestStatus === "pending_vet") bucket.pendingVet += 1;
        else if (ingestStatus === "vetted_pass" || ingestStatus === "vetted") {
          bucket.vettedPass += 1;
        } else if (isVetFailed) {
          bucket.vetFailed += 1;
        } else if (ingestStatus === "vetted_fail") {
          bucket.vettedFail += 1;
        }

        const err = typeof c.last_vet_error === "string" &&
            c.last_vet_error.trim().length > 0
          ? c.last_vet_error.trim()
          : null;
        if (err || isVetFailed) {
          bucket.errorCount += 1;
        }
        if (err && !bucket.lastVetError) {
          bucket.lastVetError = err;
        }
      }

      const items: SourceHealthItem[] = sources.map((src) => {
        const id = String(src.id ?? "");
        const bucket = aggBySource.get(id);
        const sourceLastFetched = typeof src.last_fetched_at === "string"
          ? src.last_fetched_at
          : null;
        const bestFetched = bucket?.lastFetchedAt && sourceLastFetched
          ? (bucket.lastFetchedAt > sourceLastFetched
            ? bucket.lastFetchedAt
            : sourceLastFetched)
          : (bucket?.lastFetchedAt ?? sourceLastFetched ?? null);

        const lastAttemptedAt = typeof src.last_attempted_at === "string"
          ? src.last_attempted_at
          : null;
        const lastFetchStatus = typeof src.last_fetch_status === "string"
          ? src.last_fetch_status
          : null;
        const lastFetchError = typeof src.last_fetch_error === "string" &&
            src.last_fetch_error.trim().length > 0
          ? src.last_fetch_error.trim()
          : null;
        const consecutiveFailures =
          typeof src.consecutive_failures === "number" &&
            Number.isFinite(src.consecutive_failures)
            ? src.consecutive_failures
            : 0;

        return {
          id,
          name: String(src.name ?? "Unnamed source"),
          source_kind: String(src.source_kind ?? "unknown"),
          jurisdiction: String(src.jurisdiction ?? "GLOBAL_TRIAL"),
          requires_primary_doi: Boolean(src.requires_primary_doi),
          is_active: Boolean(
            src.active !== undefined
              ? src.active
              : (src.is_active !== undefined ? src.is_active : true),
          ),
          url: typeof src.feed_url === "string"
            ? src.feed_url
            : (typeof src.url === "string" ? src.url : null),
          recent_candidates_7d: bucket?.count7d ?? 0,
          recent_candidates_30d: bucket?.count30d ?? 0,
          pending_vet_count: bucket?.pendingVet ?? 0,
          vetted_pass_count: bucket?.vettedPass ?? 0,
          vetted_fail_count: bucket?.vettedFail ?? 0,
          vet_failed_count: bucket?.vetFailed ?? 0,
          error_count: bucket?.errorCount ?? 0,
          last_fetched_at: bestFetched,
          last_attempted_at: lastAttemptedAt,
          last_fetch_status: lastFetchStatus,
          last_fetch_error: lastFetchError,
          consecutive_failures: consecutiveFailures,
          last_vet_error: bucket?.lastVetError ?? null,
        };
      });

      items.sort((a, b) => {
        const aFailing = a.is_active &&
          (a.consecutive_failures > 0 || a.last_fetch_status === "error");
        const bFailing = b.is_active &&
          (b.consecutive_failures > 0 || b.last_fetch_status === "error");
        if (aFailing !== bFailing) return aFailing ? -1 : 1;
        if (aFailing && bFailing && a.consecutive_failures !== b.consecutive_failures) {
          return b.consecutive_failures - a.consecutive_failures;
        }
        if (a.is_active !== b.is_active) return a.is_active ? -1 : 1;
        return a.name.localeCompare(b.name);
      });

      return items;
    },
  };
}

function unwrapJoinedCandidate(
  joined: RawCandidateRow | RawCandidateRow[] | null | undefined,
): RawCandidateRow | null {
  if (!joined) return null;
  if (Array.isArray(joined)) return joined[0] ?? null;
  return joined;
}

function serializeStoryForAdmin(
  story: StoryRow,
  aiAudit: AuditLogRow | null,
  rawCandidate: RawCandidateRow | null,
  transitions: AuditLogRow[],
) {
  const { raw_candidates: _ignoredJoin, ...storyBase } = story;
  const scores = aiAudit
    ? {
      evidence_stage: aiAudit.evidence_stage_score,
      human_relevance: aiAudit.human_relevance_score,
      readability: aiAudit.readability_score,
      constructive_hope: aiAudit.constructive_hope_score,
    }
    : null;
  const compositeScore = aiAudit
    ? (aiAudit.composite_score ??
      (aiAudit.evidence_stage_score +
        aiAudit.human_relevance_score +
        aiAudit.readability_score +
        aiAudit.constructive_hope_score))
    : null;

  const llmJson =
    aiAudit?.raw_llm_json &&
      typeof aiAudit.raw_llm_json === "object" &&
      !Array.isArray(aiAudit.raw_llm_json)
      ? (aiAudit.raw_llm_json as Record<string, unknown>)
      : null;
  const codeScores =
    llmJson?.code_scores &&
      typeof llmJson.code_scores === "object" &&
      !Array.isArray(llmJson.code_scores)
      ? llmJson.code_scores
      : null;
  const modelSelfScores =
    llmJson?.model_self_scores &&
      typeof llmJson.model_self_scores === "object" &&
      !Array.isArray(llmJson.model_self_scores)
      ? llmJson.model_self_scores
      : null;

  return {
    ...storyBase,
    updated_at: story.updated_at ?? null,
    editor_grounding_notes: story.editor_grounding_notes ?? null,
    retraction_checked_at: story.retraction_checked_at ?? null,
    layer1: story.why_it_matters,
    layer2: story.layer_two_body,
    scores,
    composite_score: compositeScore,
    code_scores: codeScores,
    model_self_scores: modelSelfScores,
    hard_fail_triggered: aiAudit?.hard_fail_triggered ?? false,
    hard_fail_reasons: aiAudit?.hard_fail_reasons ?? [],
    validator_warnings: aiAudit?.validator_warnings ?? [],
    reasoning: typeof llmJson?.reasoning === "string"
      ? llmJson.reasoning
      : null,
    raw_source: rawCandidate?.raw_text ?? null,
    raw_title: rawCandidate?.title ?? null,
    raw_external_url: rawCandidate?.external_url ?? null,
    raw_fetched_at: rawCandidate?.fetched_at ?? null,
    raw_source_published_at: rawCandidate?.source_published_at ?? null,
    vet_attempts: rawCandidate?.vet_attempts ?? 0,
    last_vet_error: rawCandidate?.last_vet_error ?? null,
    extracted_ids: rawCandidate?.extracted_ids ?? null,
    license_tier: rawCandidate?.license_tier ?? null,
    editorial_transitions: transitions.slice(0, 5).map((t) => ({
      editorial_action: t.editorial_action ?? null,
      actor_user_id: t.actor_user_id ?? null,
      audit_note: t.audit_note ?? null,
      previous_status: t.previous_status ?? null,
      new_status: t.new_status ?? null,
      previous_retraction_status: t.previous_retraction_status ?? null,
      new_retraction_status: t.new_retraction_status ?? null,
      created_at: t.created_at ?? null,
    })),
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

function resolveAuditNote(body: AdminActionBody): string | null {
  const raw = body.auditNote ?? body.audit_note;
  if (typeof raw !== "string") return null;
  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function resolveExpectedUpdatedAt(body: AdminActionBody): string | null {
  const raw = body.expected_updated_at ?? body.expectedUpdatedAt;
  if (typeof raw !== "string") return null;
  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function timestampsMatch(expected: string, actual: string | null | undefined): boolean {
  if (!actual) return true;
  if (expected === actual) return true;
  const expectedMs = Date.parse(expected);
  const actualMs = Date.parse(actual);
  if (Number.isNaN(expectedMs) || Number.isNaN(actualMs)) {
    return false;
  }
  if (expectedMs !== actualMs) return false;
  const expectedSub = expected.match(/\.(\d+)/)?.[1] ?? "";
  const actualSub = actual.match(/\.(\d+)/)?.[1] ?? "";
  return expectedSub.padEnd(6, "0") === actualSub.padEnd(6, "0");
}

function normalizeOptionalTimestamp(
  value: unknown,
): { ok: true; value: string | null } | { ok: false; error: string } {
  if (value === null || value === undefined) return { ok: true, value: null };
  if (typeof value !== "string") {
    return {
      ok: false,
      error: "source_published_at must be an ISO date/timestamp string or null.",
    };
  }
  const trimmed = value.trim();
  if (!trimmed) return { ok: true, value: null };
  if (/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) {
    const parsed = new Date(`${trimmed}T00:00:00.000Z`);
    if (
      Number.isNaN(parsed.getTime()) ||
      parsed.toISOString().slice(0, 10) !== trimmed
    ) {
      return {
        ok: false,
        error: `Invalid source_published_at calendar date: ${trimmed}`,
      };
    }
    return { ok: true, value: `${trimmed}T00:00:00.000Z` };
  }
  const ms = Date.parse(trimmed);
  if (Number.isNaN(ms)) {
    return {
      ok: false,
      error: `Invalid source_published_at timestamp: ${trimmed}`,
    };
  }
  return { ok: true, value: new Date(ms).toISOString() };
}

function normalizeOptionalDate(
  value: unknown,
): { ok: true; value: string | null } | { ok: false; error: string } {
  if (value === null || value === undefined) return { ok: true, value: null };
  if (typeof value !== "string") {
    return { ok: false, error: "edition_date must be YYYY-MM-DD or null." };
  }
  const trimmed = value.trim();
  if (!trimmed) return { ok: true, value: null };
  if (!/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) {
    return { ok: false, error: "editionDate must be formatted YYYY-MM-DD." };
  }
  const parsed = new Date(`${trimmed}T00:00:00.000Z`);
  if (
    Number.isNaN(parsed.getTime()) ||
    parsed.toISOString().slice(0, 10) !== trimmed
  ) {
    return { ok: false, error: `Invalid edition_date: ${trimmed}` };
  }
  return { ok: true, value: trimmed };
}

function normalizeOptionalText(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function parsePagination(
  rawLimit: unknown,
  rawOffset: unknown,
): { ok: true; limit: number; offset: number } | { ok: false; error: string } {
  let limit = DEFAULT_LIST_LIMIT;
  if (rawLimit !== undefined && rawLimit !== null && rawLimit !== "") {
    const parsed = typeof rawLimit === "number"
      ? rawLimit
      : Number(String(rawLimit));
    if (!Number.isFinite(parsed) || !Number.isInteger(parsed) || parsed < 1) {
      return { ok: false, error: "limit must be a positive integer." };
    }
    limit = Math.min(MAX_LIST_LIMIT, parsed);
  }

  let offset = 0;
  if (rawOffset !== undefined && rawOffset !== null && rawOffset !== "") {
    const parsed = typeof rawOffset === "number"
      ? rawOffset
      : Number(String(rawOffset));
    if (!Number.isFinite(parsed) || !Number.isInteger(parsed) || parsed < 0) {
      return { ok: false, error: "offset must be a non-negative integer." };
    }
    offset = parsed;
  }

  return { ok: true, limit, offset };
}

async function recordEditorialAudit(
  repo: AdminRepository,
  story: StoryRow,
  updated: StoryRow,
  aiAudit: AuditLogRow | null,
  params: {
    action: string;
    actorUserId: string;
    auditNote: string | null;
    warnings: string[];
    expectedUpdatedAt: string;
  },
) {
  if (!repo.insertAuditLog) return;
  await repo.insertAuditLog({
    raw_candidate_id: story.raw_candidate_id,
    story_id: updated.id,
    evidence_stage_score: aiAudit?.evidence_stage_score ?? 0,
    human_relevance_score: aiAudit?.human_relevance_score ?? 0,
    readability_score: aiAudit?.readability_score ?? 0,
    constructive_hope_score: aiAudit?.constructive_hope_score ?? 0,
    hard_fail_triggered: false,
    hard_fail_reasons: [],
    validator_warnings: params.warnings,
    raw_llm_json: {
      action: params.action,
      actor_user_id: params.actorUserId,
      expected_updated_at: params.expectedUpdatedAt,
      edition_date: updated.edition_date,
      previous_status: story.status,
      new_status: updated.status,
      previous_retraction_status: story.retraction_status,
      new_retraction_status: updated.retraction_status,
      audit_note: params.auditNote,
    },
    event_type: "editorial_transition",
    editorial_action: params.action,
    actor_user_id: params.actorUserId,
    audit_note: params.auditNote,
    previous_status: story.status,
    new_status: updated.status,
    previous_retraction_status: story.retraction_status,
    new_retraction_status: updated.retraction_status,
  });
}

async function resolveStoryCandidateAndAudit(
  repo: AdminRepository,
  story: StoryRow,
): Promise<{ rawCandidate: RawCandidateRow | null; aiAudit: AuditLogRow | null }> {
  let rawCandidate: RawCandidateRow | null = null;
  if (story.raw_candidates !== undefined) {
    rawCandidate = unwrapJoinedCandidate(story.raw_candidates);
  } else if (story.raw_candidate_id && repo.getRawCandidateById) {
    rawCandidate = await repo.getRawCandidateById(story.raw_candidate_id);
  }

  const audits = await repo.listAuditLogsForStoryIds(
    [story.id],
    story.raw_candidate_id ? [story.raw_candidate_id] : [],
  );
  const aiAudit = audits.find(
    (log) =>
      (!log.event_type || log.event_type === "ai_vet") &&
      (log.story_id === story.id ||
        (story.raw_candidate_id &&
          log.raw_candidate_id === story.raw_candidate_id)),
  ) ?? null;

  return { rawCandidate, aiAudit };
}

export async function handleAdminAction(
  body: AdminActionBody,
  user: AuthUserWithFactors,
  repo: AdminRepository,
  now = new Date(),
  authStatus?: AdminAuthStatus,
): Promise<{ status: number; payload: unknown }> {
  const todayEdition = now.toISOString().slice(0, 10);
  const action = body.action;

  if (action === "auth_status") {
    return {
      status: 200,
      payload: {
        auth_status: authStatus ?? null,
        fieldLimits: FIELD_LIMITS,
      },
    };
  }

  if (action === "sources_health") {
    if (!repo.listSourcesHealth) {
      return {
        status: 501,
        payload: { error: "sources_health is not implemented on repository." },
      };
    }
    const sources = await repo.listSourcesHealth(now);
    return {
      status: 200,
      payload: {
        sources,
        auth_status: authStatus ?? null,
      },
    };
  }

  if (action === "list") {
    const statusFilter = normalizeStatusFilter(body.status);
    if (!statusFilter) {
      return {
        status: 400,
        payload: { error: `Unsupported status filter: ${body.status}` },
      };
    }

    const page = parsePagination(body.limit, body.offset);
    if (!page.ok) {
      return { status: 400, payload: { error: page.error } };
    }

    const editionDateCheck = normalizeOptionalDate(
      body.editionDate ?? todayEdition,
    );
    if (!editionDateCheck.ok || !editionDateCheck.value) {
      return {
        status: 400,
        payload: {
          error: editionDateCheck.ok
            ? "editionDate must be formatted YYYY-MM-DD."
            : editionDateCheck.error,
        },
      };
    }
    const editionDate = editionDateCheck.value;

    const listResult = await repo.listStories(statusFilter.canonical, {
      limit: page.limit,
      offset: page.offset,
    });
    const rawStories = Array.isArray(listResult)
      ? listResult.slice(page.offset, page.offset + page.limit)
      : listResult.stories;
    const hasMore = Array.isArray(listResult)
      ? listResult.length > page.offset + page.limit
      : listResult.hasMore;

    const storyIds = rawStories.map((s) => s.id);
    const rawCandidateIds = rawStories
      .map((s) => s.raw_candidate_id)
      .filter((id): id is string => Boolean(id));

    const audits = await repo.listAuditLogsForStoryIds(
      storyIds,
      rawCandidateIds,
    );

    const latestAiByStoryId = new Map<string, AuditLogRow>();
    const latestAiByCandidateId = new Map<string, AuditLogRow>();
    const transitionsByStoryId = new Map<string, AuditLogRow[]>();

    for (const log of audits) {
      if (log.event_type === "editorial_transition") {
        if (log.story_id) {
          const list = transitionsByStoryId.get(log.story_id) ?? [];
          list.push(log);
          transitionsByStoryId.set(log.story_id, list);
        }
        continue;
      }

      if (log.story_id && !latestAiByStoryId.has(log.story_id)) {
        latestAiByStoryId.set(log.story_id, log);
      }
      if (
        log.raw_candidate_id &&
        !latestAiByCandidateId.has(log.raw_candidate_id)
      ) {
        latestAiByCandidateId.set(log.raw_candidate_id, log);
      }
    }

    const enriched = [];
    for (const story of rawStories) {
      let rawCandidate: RawCandidateRow | null = null;
      if (story.raw_candidates !== undefined) {
        rawCandidate = unwrapJoinedCandidate(story.raw_candidates);
      } else if (story.raw_candidate_id && repo.getRawCandidateById) {
        rawCandidate = await repo.getRawCandidateById(story.raw_candidate_id);
      }

      const aiAudit = latestAiByStoryId.get(story.id) ??
        (story.raw_candidate_id
          ? latestAiByCandidateId.get(story.raw_candidate_id)
          : undefined) ??
        null;

      enriched.push(
        serializeStoryForAdmin(
          story,
          aiAudit,
          rawCandidate,
          transitionsByStoryId.get(story.id) ?? [],
        ),
      );
    }

    if (statusFilter.canonical === "pending_review") {
      enriched.sort((a, b) => {
        const scoreA = typeof a.composite_score === "number" &&
            Number.isFinite(a.composite_score)
          ? a.composite_score
          : null;
        const scoreB = typeof b.composite_score === "number" &&
            Number.isFinite(b.composite_score)
          ? b.composite_score
          : null;
        if (scoreA !== null && scoreB !== null) {
          if (scoreB !== scoreA) return scoreB - scoreA;
        } else if (scoreA !== null) {
          return -1;
        } else if (scoreB !== null) {
          return 1;
        }
        const createdA = a.created_at ?? "";
        const createdB = b.created_at ?? "";
        if (createdA !== createdB) return createdB.localeCompare(createdA);
        return 0;
      });
    }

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
        status: statusFilter.canonical,
        stories: enriched,
        pagination: {
          limit: page.limit,
          offset: page.offset,
          returned: enriched.length,
          hasMore,
        },
        editionQuota: capacity.quota,
        auth_status: authStatus ?? null,
        fieldLimits: FIELD_LIMITS,
      },
    };
  }

  // All remaining actions mutate state: enforce write gate even if called directly.
  if (authStatus && !authStatus.can_write) {
    return {
      status: 403,
      payload: {
        error: "mfa_aal2_required",
        code: "mfa_aal2_required",
        message:
          "Two-factor authentication (TOTP aal2) is required for editorial write actions.",
        auth_status: authStatus,
      },
    };
  }

  if (action === "dismiss_all_quarantined") {
    const nowIso = now.toISOString();
    const auditNote = resolveAuditNote(body);
    let dismissedCount = 0;
    let storyIds: string[] = [];

    if (repo.dismissAllQuarantined) {
      const dismissed = await repo.dismissAllQuarantined({
        actorUserId: user.id,
        reviewedAt: nowIso,
      });
      dismissedCount = dismissed.dismissedCount;
      storyIds = dismissed.storyIds;
    } else {
      const listRes = await repo.listStories("quarantined_auto", {
        limit: MAX_LIST_LIMIT,
        offset: 0,
      });
      const rows = Array.isArray(listRes) ? listRes : listRes.stories;
      for (const row of rows) {
        await repo.updateStory(
          row.id,
          {
            status: "rejected_human",
            reviewed_by: user.id,
            reviewed_at: nowIso,
          },
          row.updated_at ?? undefined,
        );
        storyIds.push(row.id);
      }
      dismissedCount = storyIds.length;
    }

    if (repo.insertAuditLog) {
      await repo.insertAuditLog({
        raw_candidate_id: null,
        story_id: storyIds.length === 1 ? storyIds[0] : null,
        evidence_stage_score: 0,
        human_relevance_score: 0,
        readability_score: 0,
        constructive_hope_score: 0,
        hard_fail_triggered: false,
        hard_fail_reasons: [],
        validator_warnings: [],
        raw_llm_json: {
          action: "dismiss_all_quarantined",
          actor_user_id: user.id,
          dismissed_count: dismissedCount,
          dismissed_story_ids: storyIds,
          audit_note: auditNote,
        },
        event_type: "editorial_transition",
        editorial_action: "dismiss_all_quarantined",
        actor_user_id: user.id,
        audit_note: auditNote ??
          `Bulk rejected ${dismissedCount} auto-quarantined stories.`,
        previous_status: "quarantined_auto",
        new_status: "rejected_human",
      });
    }

    return {
      status: 200,
      payload: { dismissedCount },
    };
  }

  if (action === "requeue_vet_failed") {
    if (!repo.requeueVetFailed) {
      throw new AdminDomainError(
        500,
        "missing_rpc",
        "requeueVetFailed is not configured on repository.",
      );
    }
    const maxAgeDays = Math.min(
      Math.max(
        Number(body.maxAgeDays ?? body.max_age_days) || 30,
        1,
      ),
      90,
    );
    const auditNote = resolveAuditNote(body);
    const requeued = await repo.requeueVetFailed({ maxAgeDays, now });

    if (repo.insertAuditLog) {
      await repo.insertAuditLog({
        raw_candidate_id: requeued.candidateIds.length === 1
          ? requeued.candidateIds[0]
          : null,
        story_id: null,
        evidence_stage_score: 0,
        human_relevance_score: 0,
        readability_score: 0,
        constructive_hope_score: 0,
        hard_fail_triggered: false,
        hard_fail_reasons: [],
        validator_warnings: [],
        raw_llm_json: {
          action: "requeue_vet_failed",
          actor_user_id: user.id,
          requeued_count: requeued.requeuedCount,
          candidate_ids: requeued.candidateIds,
          max_age_days: maxAgeDays,
          audit_note: auditNote,
        },
        event_type: "editorial_transition",
        editorial_action: "requeue_vet_failed",
        actor_user_id: user.id,
        audit_note: auditNote ??
          `Requeued ${requeued.requeuedCount} vet_failed candidate(s) within ${maxAgeDays}d.`,
        previous_status: "quarantined_auto",
        new_status: "quarantined_auto",
      });
    }

    return {
      status: 200,
      payload: {
        ok: true,
        requeuedCount: requeued.requeuedCount,
        candidateIds: requeued.candidateIds,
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

  const expectedUpdatedAt = resolveExpectedUpdatedAt(body);
  const requireConcurrencyToken = authStatus !== undefined ||
    (story.updated_at !== undefined && story.updated_at !== null);
  if (requireConcurrencyToken && !expectedUpdatedAt) {
    return {
      status: 400,
      payload: {
        error: "expected_updated_at is required for optimistic concurrency.",
        code: "expected_updated_at_required",
      },
    };
  }

  if (expectedUpdatedAt && !timestampsMatch(expectedUpdatedAt, story.updated_at)) {
    return {
      status: 409,
      payload: {
        error: "Story was modified concurrently; refresh and retry.",
        code: "conflict",
        current_updated_at: story.updated_at ?? null,
      },
    };
  }

  const nowIso = now.toISOString();
  const effectiveUpdatedAt = expectedUpdatedAt ?? story.updated_at ?? nowIso;
  const auditNote = resolveAuditNote(body);
  const explicitResolution = Boolean(
    body.explicitRetractionResolution ?? body.explicit_retraction_resolution,
  );
  const edits = body.edits;

  if (edits && typeof edits === "object") {
    if (
      edits.retraction_status !== undefined &&
      (story.retraction_status === "flagged" ||
        edits.retraction_status !== story.retraction_status)
    ) {
      return {
        status: 409,
        payload: {
          error:
            "retraction_status cannot be reset via edits. Use confirm_retraction or clear_retraction_flag with an audit note.",
          code: "retraction_status_protected",
        },
      };
    }
    if (edits.status !== undefined && edits.status !== story.status) {
      return {
        status: 409,
        payload: {
          error:
            "Story status cannot be mutated directly via edits; use an explicit editorial transition action.",
          code: "status_transition_protected",
        },
      };
    }
  }

  if (action === "reject" || action === "archive" || action === "rescue_quarantine") {
    const mustUseRpc = authStatus !== undefined || action === "rescue_quarantine";
    if (mustUseRpc && !repo.transitionStory) {
      throw new AdminDomainError(
        500,
        "missing_rpc",
        "admin_transition_story RPC is not configured on repository.",
      );
    }

    let currentUpdatedAt = story.updated_at ?? effectiveUpdatedAt;
    let warnings: string[] = [];

    if (action === "rescue_quarantine") {
      const prepared = await validateAndBuildStoryPatch(
        repo,
        story,
        body,
        nowIso,
        false,
      );
      if (!prepared.ok) {
        return { status: prepared.status, payload: prepared.payload };
      }
      warnings = prepared.warnings;
      if (edits && Object.keys(edits).length > 0) {
        const saved = await repo.updateStory(
          story.id,
          prepared.patch,
          expectedUpdatedAt ?? story.updated_at ?? undefined,
        );
        currentUpdatedAt = saved.updated_at ?? currentUpdatedAt;
        await recordEditorialAudit(repo, story, saved, prepared.aiAudit, {
          action: "edit",
          actorUserId: user.id,
          auditNote: auditNote ?? "Edited while rescuing from auto-quarantine",
          warnings,
          expectedUpdatedAt: story.updated_at ?? effectiveUpdatedAt,
        });
      }
    }

    if (repo.transitionStory) {
      const updated = await repo.transitionStory({
        storyId: story.id,
        action,
        actorUserId: user.id,
        expectedUpdatedAt: currentUpdatedAt,
        auditNote,
      });
      return { status: 200, payload: { story: updated, warnings } };
    }

    const fallbackPatch = action === "reject"
      ? { status: "rejected_human", reviewed_by: user.id, reviewed_at: nowIso }
      : {
        status: "archived",
        archived_at: nowIso,
        reviewed_by: user.id,
        reviewed_at: nowIso,
      };
    const updated = await repo.updateStory(
      story.id,
      fallbackPatch,
      expectedUpdatedAt ?? story.updated_at ?? undefined,
    );
    return { status: 200, payload: { story: updated, warnings } };
  }

  if (action === "confirm_retraction") {
    if (!repo.transitionStory) {
      throw new AdminDomainError(
        500,
        "missing_rpc",
        "admin_transition_story RPC is not configured on repository.",
      );
    }
    const rawOutcome = body.retractionOutcome ?? body.retraction_outcome ??
      "retracted";
    if (rawOutcome !== "retracted" && rawOutcome !== "withdrawn") {
      return {
        status: 422,
        payload: {
          error: "retractionOutcome must be 'retracted' or 'withdrawn'.",
          code: "validation_error",
        },
      };
    }
    const rawCorr = resolveCorrectionNote(body, null);
    const noteToUse = auditNote ?? (typeof rawCorr === "string" ? rawCorr.trim() : "");
    if (!noteToUse) {
      return {
        status: 422,
        payload: {
          error:
            "confirm_retraction requires a non-empty auditNote or correctionNote.",
          code: "validation_error",
        },
      };
    }
    if (typeof rawCorr === "string" && rawCorr.trim().length > 0) {
      const noteErrors = validateCorrectionNote(rawCorr);
      if (noteErrors.length > 0) {
        return {
          status: 422,
          payload: {
            error: "Correction note failed editorial validation.",
            errors: noteErrors,
          },
        };
      }
    }

    const updated = await repo.transitionStory({
      storyId: story.id,
      action: "confirm_retraction",
      actorUserId: user.id,
      expectedUpdatedAt: story.updated_at ?? effectiveUpdatedAt,
      auditNote: auditNote ?? noteToUse,
      correctionNote: typeof rawCorr === "string" && rawCorr.trim().length > 0
        ? rawCorr.trim()
        : noteToUse,
      retractionOutcome: rawOutcome,
    });
    return { status: 200, payload: { story: updated } };
  }

  if (action === "clear_retraction_flag") {
    if (!repo.transitionStory) {
      throw new AdminDomainError(
        500,
        "missing_rpc",
        "admin_transition_story RPC is not configured on repository.",
      );
    }
    if (story.retraction_status !== "flagged") {
      return {
        status: 409,
        payload: {
          error:
            `clear_retraction_flag requires retraction_status 'flagged', got '${story.retraction_status}'.`,
          code: "invalid_transition",
        },
      };
    }
    if (!auditNote) {
      return {
        status: 422,
        payload: {
          error: "clear_retraction_flag requires a non-empty auditNote.",
          code: "validation_error",
        },
      };
    }
    const rawCorr = resolveCorrectionNote(body, null);
    if (typeof rawCorr === "string" && rawCorr.trim().length > 0) {
      const noteErrors = validateCorrectionNote(rawCorr);
      if (noteErrors.length > 0) {
        return {
          status: 422,
          payload: {
            error: "Correction note failed editorial validation.",
            errors: noteErrors,
          },
        };
      }
    }

    const updated = await repo.transitionStory({
      storyId: story.id,
      action: "clear_retraction_flag",
      actorUserId: user.id,
      expectedUpdatedAt: story.updated_at ?? effectiveUpdatedAt,
      auditNote,
      correctionNote: typeof rawCorr === "string" && rawCorr.trim().length > 0
        ? rawCorr.trim()
        : null,
    });
    return { status: 200, payload: { story: updated } };
  }

  if (
    action === "edit" ||
    action === "save_edits" ||
    action === "add_correction"
  ) {
    const requireCorrection = action === "add_correction";
    const prepared = await validateAndBuildStoryPatch(
      repo,
      story,
      body,
      nowIso,
      requireCorrection,
    );
    if (!prepared.ok) {
      return { status: prepared.status, payload: prepared.payload };
    }

    const patch = {
      ...prepared.patch,
      reviewed_by: user.id,
      reviewed_at: nowIso,
    };
    const updated = await repo.updateStory(
      story.id,
      patch,
      expectedUpdatedAt ?? story.updated_at ?? undefined,
    );
    await recordEditorialAudit(repo, story, updated, prepared.aiAudit, {
      action: action === "add_correction" ? "add_correction" : "edit",
      actorUserId: user.id,
      auditNote: auditNote ??
        (action === "add_correction" ? prepared.normalizedNote : null),
      warnings: prepared.warnings,
      expectedUpdatedAt: story.updated_at ?? effectiveUpdatedAt,
    });
    return {
      status: 200,
      payload: { story: updated, warnings: prepared.warnings },
    };
  }

  if (action === "approve" || action === "edit_and_approve") {
    if (authStatus !== undefined && !repo.transitionStory) {
      throw new AdminDomainError(
        500,
        "missing_rpc",
        "admin_transition_story RPC is not configured on repository.",
      );
    }

    if (
      story.retraction_status === "retracted" ||
      story.retraction_status === "withdrawn"
    ) {
      return {
        status: 409,
        payload: {
          error:
            `Cannot approve story with retraction_status '${story.retraction_status}'.`,
          code: "invalid_transition",
        },
      };
    }

    if (
      story.retraction_status === "flagged" &&
      (!explicitResolution || !auditNote)
    ) {
      return {
        status: 409,
        payload: {
          error:
            "Story has retraction_status 'flagged'. Explicit resolution (explicitRetractionResolution=true) and non-empty auditNote are required before approving.",
          code: "retraction_flagged",
        },
      };
    }

    const editionDateCheck = normalizeOptionalDate(
      edits?.edition_date ?? body.editionDate ?? story.edition_date ??
        todayEdition,
    );
    if (!editionDateCheck.ok || !editionDateCheck.value) {
      return {
        status: 400,
        payload: {
          error: editionDateCheck.ok
            ? "editionDate must be formatted YYYY-MM-DD."
            : editionDateCheck.error,
        },
      };
    }
    const editionDate = editionDateCheck.value;

    const prepared = await validateAndBuildStoryPatch(
      repo,
      story,
      body,
      nowIso,
      false,
    );
    if (!prepared.ok) {
      return { status: prepared.status, payload: prepared.payload };
    }

    const publishedToday = await repo.listPublishedForEdition(editionDate);
    const supportiveInReviewCount = await repo.countSupportiveInReview(
      story.id,
    );
    const capacity = checkEditionCapacity({
      editionDate,
      storyId: story.id,
      isSupportiveCare: Boolean(prepared.isSupportiveCare) ||
        prepared.cancerTag === "Supportive Care",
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

    if (!repo.transitionStory) {
      const updated = await repo.updateStory(
        story.id,
        {
          ...prepared.patch,
          status: "published",
          published_at: story.published_at ?? nowIso,
          edition_date: editionDate,
          retraction_status: "clear",
          reviewed_by: user.id,
          reviewed_at: nowIso,
        },
        expectedUpdatedAt ?? story.updated_at ?? undefined,
      );
      return {
        status: 200,
        payload: {
          story: updated,
          warnings: prepared.warnings,
          editionQuota: capacity.quota,
        },
      };
    }

    let currentUpdatedAt = story.updated_at ?? effectiveUpdatedAt;
    const hasEditsPayload = Boolean(edits && Object.keys(edits).length > 0);

    if (hasEditsPayload) {
      const saved = await repo.updateStory(
        story.id,
        {
          ...prepared.patch,
          reviewed_by: user.id,
          reviewed_at: nowIso,
        },
        expectedUpdatedAt ?? story.updated_at ?? undefined,
      );
      currentUpdatedAt = saved.updated_at ?? currentUpdatedAt;
      await recordEditorialAudit(repo, story, saved, prepared.aiAudit, {
        action: "edit",
        actorUserId: user.id,
        auditNote: auditNote ?? "Edited prior to approval",
        warnings: prepared.warnings,
        expectedUpdatedAt: story.updated_at ?? effectiveUpdatedAt,
      });
    }

    const transitioned = await repo.transitionStory({
      storyId: story.id,
      action: "approve",
      actorUserId: user.id,
      expectedUpdatedAt: currentUpdatedAt,
      editionDate,
      auditNote,
      explicitRetractionResolution: explicitResolution,
      correctionNote: prepared.normalizedNote,
    });

    return {
      status: 200,
      payload: {
        story: transitioned,
        warnings: prepared.warnings,
        editionQuota: capacity.quota,
      },
    };
  }

  return {
    status: 400,
    payload: { error: `Unknown admin action: ${String(action)}` },
  };
}

async function validateAndBuildStoryPatch(
  repo: AdminRepository,
  story: StoryRow,
  body: AdminActionBody,
  _nowIso: string,
  requireCorrectionNote: boolean,
): Promise<
  | {
    ok: true;
    patch: Record<string, unknown>;
    warnings: string[];
    normalizedNote: string | null;
    isSupportiveCare: boolean;
    cancerTag: string;
    aiAudit: AuditLogRow | null;
  }
  | { ok: false; status: number; payload: unknown }
> {
  const { rawCandidate, aiAudit } = await resolveStoryCandidateAndAudit(
    repo,
    story,
  );
  const edits = body.edits ?? {};

  const hasSourceNameEdit = edits.source_name !== undefined;
  const sourceName = hasSourceNameEdit
    ? String(edits.source_name).trim()
    : story.source_name;
  if (hasSourceNameEdit && !sourceName) {
    return {
      ok: false,
      status: 422,
      payload: {
        error: "source_name cannot be empty.",
        errors: ["source_name:empty_required_field"],
      },
    };
  }

  const sourcePublishedCheck = edits.source_published_at !== undefined
    ? normalizeOptionalTimestamp(edits.source_published_at)
    : { ok: true as const, value: story.source_published_at };
  if (!sourcePublishedCheck.ok) {
    return {
      ok: false,
      status: 422,
      payload: {
        error: sourcePublishedCheck.error,
        errors: ["source_published_at:invalid_timestamp"],
      },
    };
  }

  const editionDateCheck = edits.edition_date !== undefined
    ? normalizeOptionalDate(edits.edition_date)
    : { ok: true as const, value: story.edition_date };
  if (!editionDateCheck.ok) {
    return {
      ok: false,
      status: 422,
      payload: {
        error: editionDateCheck.error,
        errors: ["edition_date:invalid_format"],
      },
    };
  }

  const editorGroundingNotes = edits.editor_grounding_notes !== undefined
    ? normalizeOptionalText(edits.editor_grounding_notes)
    : (story.editor_grounding_notes ?? null);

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

  const rawCandidateText = (rawCandidate?.raw_text ?? "").trim();
  const isPurgedCandidate = rawCandidate !== null && (
    rawCandidateText.length === 0 ||
    /^\[purged\b/i.test(rawCandidateText)
  );
  const persistedStoryBaseline = [
    story.badge,
    story.headline,
    story.why_it_matters,
    story.layer_two_body,
    story.study_context,
  ]
    .filter((part) => typeof part === "string" && part.trim().length > 0)
    .join(" ");

  const rawLlmObj =
    aiAudit?.raw_llm_json &&
      typeof aiAudit.raw_llm_json === "object" &&
      !Array.isArray(aiAudit.raw_llm_json)
      ? (aiAudit.raw_llm_json as Record<string, unknown>)
      : null;
  const ctGovGroundingText =
    typeof rawLlmObj?.ct_gov_grounding_text === "string" &&
      rawLlmObj.ct_gov_grounding_text.trim().length > 0
      ? rawLlmObj.ct_gov_grounding_text.trim()
      : null;
  const registeredPrimaryOutcomes = Array.isArray(
    rawLlmObj?.registered_primary_outcomes,
  )
    ? rawLlmObj.registered_primary_outcomes.filter(
      (v): v is string => typeof v === "string" && v.trim().length > 0,
    )
    : undefined;

  const effectiveSourceRawText = ctGovGroundingText !== null
    ? ctGovGroundingText
    : isPurgedCandidate
    ? persistedStoryBaseline
    : stripPromptTruncationMarker(clipRawTextForPrompt(rawCandidateText));

  const hasSourceCorpus = rawCandidate !== null || ctGovGroundingText !== null;
  const validation = validateDraft(
    merged,
    hasSourceCorpus
      ? {
        title: rawCandidate?.title ?? story.headline,
        raw_text: effectiveSourceRawText,
        external_url: story.primary_source_url,
        published_at: sourcePublishedCheck.value ??
          rawCandidate?.source_published_at ??
          rawCandidate?.fetched_at ??
          story.source_published_at ??
          null,
        ...(registeredPrimaryOutcomes && registeredPrimaryOutcomes.length > 0
          ? { registered_primary_outcomes: registeredPrimaryOutcomes }
          : {}),
      }
      : persistedStoryBaseline,
    story.primary_source_url,
    {
      skipNumberGrounding: !hasSourceCorpus,
      editorGroundingNotes: editorGroundingNotes ?? undefined,
    },
  );

  if (!validation.valid) {
    return {
      ok: false,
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
  if (requireCorrectionNote) {
    if (typeof noteInput !== "string" || noteInput.trim().length === 0) {
      return {
        ok: false,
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
        ok: false,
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
        ok: false,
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

  const patch: Record<string, unknown> = {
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
    source_name: sourceName,
    source_published_at: sourcePublishedCheck.value,
    edition_date: editionDateCheck.value,
    editor_grounding_notes: editorGroundingNotes,
  };

  return {
    ok: true,
    patch,
    warnings: validation.warnings,
    normalizedNote,
    isSupportiveCare: Boolean(validation.draft.is_supportive_care),
    cancerTag: validation.draft.cancer_tag ?? String(merged.cancer_tag),
    aiAudit,
  };
}

export interface AdminHandlerDeps {
  supabase?: SupabaseAdminClient;
  repo?: AdminRepository;
  fetchImpl?: FetchLike;
  allowedOrigin?: string | null;
  requireMfa?: boolean;
  now?: Date;
}

export async function handleRequest(
  req: Request,
  deps: AdminHandlerDeps = {},
): Promise<Response> {
  const { headers: cors, originMatched, requestOrigin } = evaluateCors(
    req,
    deps.allowedOrigin,
  );

  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: cors });
  }

  const isStateChanging = req.method === "POST" || req.method === "PATCH" ||
    req.method === "PUT" || req.method === "DELETE";

  if (isStateChanging && requestOrigin && !originMatched) {
    return jsonResponse(
      {
        error: "Forbidden: Origin is not allowed.",
        code: "origin_not_allowed",
      },
      403,
      cors,
    );
  }

  if (req.method !== "GET" && req.method !== "POST" && req.method !== "PATCH") {
    return jsonResponse(
      { error: "Method not allowed. GET, POST, or PATCH required." },
      405,
      { ...cors, Allow: "GET, POST, PATCH, OPTIONS" },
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

  const user = authResult.data.user as AuthUserWithFactors;
  const repo = deps.repo ?? createSupabaseAdminRepository(
    supabase,
    deps.fetchImpl,
  );
  const allowlisted = await repo.isAllowlisted(user.id);
  if (!allowlisted) {
    return jsonResponse(
      { error: "Forbidden: caller is not in public.editor_allowlist." },
      403,
      cors,
    );
  }

  const requireMfa = deps.requireMfa ??
    (readEnv("ADMIN_REQUIRE_MFA") !== "false");
  const authStatus = buildAuthStatus(user, jwt, requireMfa);

  let body: AdminActionBody | null = null;
  if (req.method === "GET") {
    const url = new URL(req.url);
    const view = url.searchParams.get("view")?.trim();
    if (view === "auth_status") {
      body = { action: "auth_status" };
    } else if (view === "sources_health") {
      body = { action: "sources_health" };
    } else {
      const limitParam = url.searchParams.get("limit");
      const offsetParam = url.searchParams.get("offset");
      body = {
        action: "list",
        status: url.searchParams.get("status") ?? "pending_review",
        editionDate: url.searchParams.get("editionDate") ?? undefined,
        limit: limitParam !== null ? Number(limitParam) : undefined,
        offset: offsetParam !== null ? Number(offsetParam) : undefined,
      };
    }
  } else {
    const rawBody = (await req.json().catch(() => null)) as
      | Partial<AdminActionBody>
      | null;
    if (!rawBody || typeof rawBody !== "object") {
      if (req.method === "PATCH" && !authStatus.can_write) {
        return jsonResponse(
          {
            error: "mfa_aal2_required",
            code: "mfa_aal2_required",
            message:
              "Two-factor authentication (TOTP aal2) is required for editorial write actions.",
            auth_status: authStatus,
          },
          403,
          cors,
        );
      }
      return jsonResponse(
        { error: "Request body with valid JSON is required." },
        400,
        cors,
      );
    }

    if (req.method === "PATCH") {
      const patchAction = rawBody.action ?? "edit";
      if (READ_ONLY_ACTIONS.has(String(patchAction))) {
        return jsonResponse(
          { error: "PATCH cannot be used for read-only actions." },
          405,
          { ...cors, Allow: "GET, POST, PATCH, OPTIONS" },
        );
      }
      if (
        patchAction === "dismiss_all_quarantined" ||
        patchAction === "requeue_vet_failed"
      ) {
        return jsonResponse(
          { error: `POST required for ${patchAction}.` },
          405,
          { ...cors, Allow: "GET, POST, PATCH, OPTIONS" },
        );
      }
      body = {
        ...(rawBody as AdminActionBody),
        action: patchAction as AdminAction,
      };
    } else {
      if (!rawBody.action) {
        return jsonResponse(
          { error: "Request body with valid action is required." },
          400,
          cors,
        );
      }
      body = rawBody as AdminActionBody;
    }

    if (!READ_ONLY_ACTIONS.has(String(body.action)) && !authStatus.can_write) {
      return jsonResponse(
        {
          error: "mfa_aal2_required",
          code: "mfa_aal2_required",
          message:
            "Two-factor authentication (TOTP aal2) is required for editorial write actions.",
          auth_status: authStatus,
        },
        403,
        cors,
      );
    }
  }

  // Keep references to enum lists active for callers importing schema constants.
  void CANCER_TAGS;
  void EVIDENCE_STAGES;
  void JURISDICTIONS;
  void APPROVAL_PATHWAYS;

  try {
    const result = await handleAdminAction(
      body,
      user,
      repo,
      deps.now ?? new Date(),
      authStatus,
    );
    return jsonResponse(result.payload, result.status, cors);
  } catch (err) {
    if (err instanceof AdminDomainError) {
      return jsonResponse(
        {
          error: err.message,
          code: err.code,
          ...(err.details ?? {}),
        },
        err.status,
        cors,
      );
    }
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
