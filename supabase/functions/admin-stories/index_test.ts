import {
  assertEquals,
  assertExists,
  assertStringIncludes,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import type { SupabaseAdminClient } from "../_shared/supabase_client.ts";
import { FREE_TIER_CT_GOV_GROUNDING_NOTE } from "../vet-candidates/index.ts";
import {
  type AdminRepository,
  type AuditLogRow,
  checkEditionCapacity,
  createSupabaseAdminRepository,
  handleRequest,
  mapRpcError,
  type RawCandidateRow,
  type StoryRow,
  type TransitionStoryParams,
} from "./index.ts";

function makeJwt(claims: Record<string, unknown>): string {
  const encodePart = (obj: Record<string, unknown>) => {
    const json = JSON.stringify(obj);
    const bytes = new TextEncoder().encode(json);
    let bin = "";
    for (const b of bytes) bin += String.fromCharCode(b);
    return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
  };
  return `${encodePart({ alg: "HS256", typ: "JWT" })}.${encodePart(claims)}.sig`;
}

function baseStory(overrides: Partial<StoryRow> = {}): StoryRow {
  return {
    id: "story-1",
    raw_candidate_id: "cand-1",
    badge: "Phase III Trial \u00B7 Breast Cancer",
    cancer_tag: "Breast",
    headline: "Oral therapy slows progression in advanced breast cancer trial",
    why_it_matters:
      "In a Phase III study of 320 patients, oral therapy lowered progression risk by 30% and extended median progression-free survival to 8.4 months compared with 5.2 months.",
    layer_two_body:
      "Patients took one tablet daily with routine blood count checks. Fatigue and mild nausea were the most common side effects.",
    study_context:
      "Study context and limits: Phase III randomized trial of 320 patients (8.4 months vs 5.2 months, HR 0.70).",
    primary_source_label: "PubMed record",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/39990001/",
    evidence_stage: "phase_3_trial",
    status: "in_review",
    published_at: null,
    source_name: "PubMed Clinical Oncology",
    edition_date: "2026-12-08",
    source_published_at: "2026-12-06T00:00:00.000Z",
    jurisdiction: "GLOBAL_TRIAL",
    approval_pathway: "not_applicable",
    is_supportive_care: false,
    reviewed_by: null,
    reviewed_at: null,
    archived_at: null,
    retraction_status: "clear",
    correction_note: null,
    editor_grounding_notes: null,
    created_at: "2026-12-08T08:00:00.000Z",
    updated_at: "2026-12-08T09:00:00.000Z",
    ...overrides,
  };
}

function baseCandidate(overrides: Partial<RawCandidateRow> = {}): RawCandidateRow {
  return {
    id: "cand-1",
    title: "Phase III oral therapy in advanced breast cancer",
    raw_text:
      "Phase III trial enrolled 320 patients. Median progression-free survival 8.4 months vs 5.2 months, HR 0.70 (30% reduction in progression risk).",
    external_url: "https://pubmed.ncbi.nlm.nih.gov/39990001/",
    fetched_at: "2026-12-08T07:00:00.000Z",
    source_published_at: "2026-12-06T00:00:00.000Z",
    vet_attempts: 1,
    last_vet_error: null,
    extracted_ids: { pmid: "39990001", doi: "10.1056/NEJMoa2400001" },
    ...overrides,
  };
}

function makeMockSupabase(
  userOverrides: Record<string, unknown> = {},
): SupabaseAdminClient {
  return {
    auth: {
      getUser: (jwt: string) => {
        if (jwt === "invalid") {
          return Promise.resolve({
            data: { user: null },
            error: { message: "Invalid JWT" },
          });
        }
        return Promise.resolve({
          data: {
            user: {
              id: "editor-1",
              email: "editor@readchairside.com",
              factors: [{ id: "factor-1", factor_type: "totp", status: "verified" }],
              ...userOverrides,
            },
          },
          error: null,
        });
      },
    },
    select: () => Promise.resolve([]),
    insert: () => Promise.resolve([]),
    update: () => Promise.resolve([]),
  } as unknown as SupabaseAdminClient;
}

function makeMockRepo(overrides: Partial<AdminRepository> = {}): AdminRepository {
  return {
    isAllowlisted: () => Promise.resolve(true),
    listStories: () => Promise.resolve({ stories: [], hasMore: false }),
    getStoryById: () => Promise.resolve(baseStory()),
    getRawCandidateById: () => Promise.resolve(baseCandidate()),
    listAuditLogsForStoryIds: () => Promise.resolve([]),
    listPublishedForEdition: () => Promise.resolve([]),
    countSupportiveInReview: () => Promise.resolve(0),
    updateStory: (_id, patch) =>
      Promise.resolve(
        baseStory({
          ...(patch as Partial<StoryRow>),
          updated_at: "2026-12-08T10:00:00.000Z",
        }),
      ),
    transitionStory: (params: TransitionStoryParams) =>
      Promise.resolve(
        baseStory({
          status: params.action === "approve"
            ? "published"
            : params.action === "reject"
            ? "rejected_human"
            : params.action === "archive"
            ? "archived"
            : params.action === "rescue_quarantine"
            ? "in_review"
            : params.action === "confirm_retraction"
            ? "archived"
            : "published",
          retraction_status: params.action === "confirm_retraction"
            ? (params.retractionOutcome ?? "retracted")
            : "clear",
          updated_at: "2026-12-08T10:05:00.000Z",
        }),
      ),
    insertAuditLog: () => Promise.resolve(),
    listSourcesHealth: () => Promise.resolve([]),
    ...overrides,
  };
}

Deno.test("admin-stories enforces strict CORS allowlist and never reflects arbitrary or unset Origin", async () => {
  const aal2Jwt = makeJwt({ sub: "editor-1", aal: "aal2" });
  const supabase = makeMockSupabase();
  const repo = makeMockRepo();

  // 1. Unset ADMIN_ALLOWED_ORIGIN: preflight omits Access-Control-Allow-Origin and POST with Origin returns 403
  const optUnset = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "OPTIONS",
      headers: { Origin: "https://evil.example" },
    }),
    { supabase, repo, allowedOrigin: null },
  );
  assertEquals(optUnset.status, 204);
  assertEquals(optUnset.headers.get("Access-Control-Allow-Origin"), null);

  const postUnset = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: {
        Origin: "https://evil.example",
        Authorization: `Bearer ${aal2Jwt}`,
      },
      body: JSON.stringify({ action: "list" }),
    }),
    { supabase, repo, allowedOrigin: "" },
  );
  assertEquals(postUnset.status, 403);
  assertEquals(postUnset.headers.get("Access-Control-Allow-Origin"), null);
  assertEquals((await postUnset.json()).code, "origin_not_allowed");

  // 2. Wildcard "*" is ignored and never reflected
  const patchWildcard = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "PATCH",
      headers: {
        Origin: "https://readchairside.com",
        Authorization: `Bearer ${aal2Jwt}`,
      },
      body: JSON.stringify({ action: "edit", storyId: "story-1" }),
    }),
    { supabase, repo, allowedOrigin: "*" },
  );
  assertEquals(patchWildcard.status, 403);
  assertEquals(patchWildcard.headers.get("Access-Control-Allow-Origin"), null);

  // 3. Comma-separated allowlist matches exact entries and rejects near-miss origins
  const allowlist = "https://readchairside.com, http://localhost:8788";
  const allowedProd = await handleRequest(
    new Request("https://fn.local/admin-stories?view=auth_status", {
      method: "GET",
      headers: {
        Origin: "https://readchairside.com",
        Authorization: `Bearer ${aal2Jwt}`,
      },
    }),
    { supabase, repo, allowedOrigin: allowlist },
  );
  assertEquals(allowedProd.status, 200);
  assertEquals(
    allowedProd.headers.get("Access-Control-Allow-Origin"),
    "https://readchairside.com",
  );
  assertEquals(allowedProd.headers.get("Vary"), "Origin");

  const allowedLocal = await handleRequest(
    new Request("https://fn.local/admin-stories?view=auth_status", {
      method: "GET",
      headers: {
        Origin: "http://localhost:8788",
        Authorization: `Bearer ${aal2Jwt}`,
      },
    }),
    { supabase, repo, allowedOrigin: allowlist },
  );
  assertEquals(allowedLocal.status, 200);
  assertEquals(
    allowedLocal.headers.get("Access-Control-Allow-Origin"),
    "http://localhost:8788",
  );

  const rejectedSubdomain = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: {
        Origin: "https://readchairside.com.attacker.test",
        Authorization: `Bearer ${aal2Jwt}`,
      },
      body: JSON.stringify({ action: "list" }),
    }),
    { supabase, repo, allowedOrigin: allowlist },
  );
  assertEquals(rejectedSubdomain.status, 403);
  assertEquals(
    rejectedSubdomain.headers.get("Access-Control-Allow-Origin"),
    null,
  );
});

Deno.test("admin-stories enforces MFA aal2 on writes while returning read-only auth_status guidance", async () => {
  const aal1Jwt = makeJwt({ sub: "editor-1", aal: "aal1" });
  const spoofedSubAal2Jwt = makeJwt({ sub: "other-user", aal: "aal2" });
  const aal2Jwt = makeJwt({ sub: "editor-1", aal: "aal2" });
  const repo = makeMockRepo();

  // Verified factor enrolled + aal1 => GET auth_status warns needs_mfa_verification, write fails 403 even if requireMfa=false
  const supabaseWithFactor = makeMockSupabase();
  const statusRes = await handleRequest(
    new Request("https://fn.local/admin-stories?view=auth_status", {
      method: "GET",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
    }),
    { supabase: supabaseWithFactor, repo, requireMfa: false, allowedOrigin: null },
  );
  assertEquals(statusRes.status, 200);
  const statusJson = await statusRes.json();
  assertEquals(statusJson.auth_status.aal, "aal1");
  assertEquals(statusJson.auth_status.needs_mfa_verification, true);
  assertEquals(statusJson.auth_status.can_write, false);
  assertEquals(statusJson.auth_status.verified_totp_factor_ids, ["factor-1"]);
  assertExists(statusJson.fieldLimits.headline);

  const writeBlockedAal1 = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
      body: JSON.stringify({
        action: "approve",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
      }),
    }),
    { supabase: supabaseWithFactor, repo, requireMfa: false, allowedOrigin: null },
  );
  assertEquals(writeBlockedAal1.status, 403);
  assertEquals((await writeBlockedAal1.json()).code, "mfa_aal2_required");

  // Spoofed sub claim in JWT cannot elevate to aal2
  const patchSpoofed = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "PATCH",
      headers: { Authorization: `Bearer ${spoofedSubAal2Jwt}` },
      body: JSON.stringify({
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        edits: { headline: "Updated headline" },
      }),
    }),
    { supabase: supabaseWithFactor, repo, requireMfa: true, allowedOrigin: null },
  );
  assertEquals(patchSpoofed.status, 403);
  assertEquals((await patchSpoofed.json()).code, "mfa_aal2_required");

  // Zero enrolled factors + prod requireMfa=true => needs_mfa_enrollment and blocks writes
  const supabaseNoFactors = makeMockSupabase({ factors: [] });
  const enrollStatus = await handleRequest(
    new Request("https://fn.local/admin-stories?view=auth_status", {
      method: "GET",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
    }),
    { supabase: supabaseNoFactors, repo, requireMfa: true, allowedOrigin: null },
  );
  assertEquals(enrollStatus.status, 200);
  const enrollJson = await enrollStatus.json();
  assertEquals(enrollJson.auth_status.needs_mfa_enrollment, true);
  assertEquals(enrollJson.auth_status.can_write, false);

  // Valid aal2 JWT permits writes
  const allowedWrite = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "approve",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
      }),
    }),
    { supabase: supabaseWithFactor, repo, requireMfa: true, allowedOrigin: null },
  );
  assertEquals(allowedWrite.status, 200);
});

Deno.test("checkEditionCapacity clamps reservedSupportiveRemaining when remainingSlots < neededSupportive and excludes retraction_status=flagged", () => {
  // 5 non-supportive clear published + 2 flagged published (must be ignored!) => remainingSlots = 1, neededSupportive = 2
  const publishedToday = [
    { id: "p1", is_supportive_care: false, retraction_status: "clear" },
    { id: "p2", is_supportive_care: false, retraction_status: "clear" },
    { id: "p3", is_supportive_care: false, retraction_status: "clear" },
    { id: "p4", is_supportive_care: false, retraction_status: "clear" },
    { id: "p5", is_supportive_care: false, retraction_status: "clear" },
    { id: "p-flagged-1", is_supportive_care: false, retraction_status: "flagged" },
    { id: "p-flagged-2", is_supportive_care: true, retraction_status: "flagged" },
  ];

  // Non-supportive story cannot take the last slot when 2 supportive-care stories are in review
  const nonSuppCheck = checkEditionCapacity({
    editionDate: "2026-12-08",
    storyId: "cand-non-supp",
    isSupportiveCare: false,
    publishedToday,
    supportiveInReviewCount: 2,
  });
  assertEquals(nonSuppCheck.allowed, false);
  assertEquals(nonSuppCheck.reason, "supportive_care_slots_reserved");
  assertEquals(nonSuppCheck.quota.publishedTotal, 5);
  assertEquals(nonSuppCheck.quota.publishedSupportiveCare, 0);
  assertEquals(nonSuppCheck.quota.supportiveCareReserveTarget, 2);
  assertEquals(nonSuppCheck.quota.supportiveInReviewCount, 2);
  assertEquals(nonSuppCheck.quota.effectiveSupportiveReserve, 1);
  assertEquals(nonSuppCheck.quota.reservedSupportiveRemaining, 1);
  assertEquals(nonSuppCheck.quota.generalSlotsRemaining, 0);

  // 4 non-supportive published + 0 supportive in review => effectiveSupportiveReserve = 0, all remaining slots open
  const zeroQueueCheck = checkEditionCapacity({
    editionDate: "2026-12-08",
    storyId: "cand-open-slot",
    isSupportiveCare: false,
    publishedToday: publishedToday.slice(0, 4),
    supportiveInReviewCount: 0,
  });
  assertEquals(zeroQueueCheck.allowed, true);
  assertEquals(zeroQueueCheck.quota.supportiveInReviewCount, 0);
  assertEquals(zeroQueueCheck.quota.effectiveSupportiveReserve, 0);
  assertEquals(zeroQueueCheck.quota.reservedSupportiveRemaining, 0);
  assertEquals(zeroQueueCheck.quota.generalSlotsRemaining, 2);

  // 4 non-supportive published + 1 supportive in review => effectiveSupportiveReserve = 1, 1 general slot still open
  const oneQueueCheck = checkEditionCapacity({
    editionDate: "2026-12-08",
    storyId: "cand-open-slot-2",
    isSupportiveCare: false,
    publishedToday: publishedToday.slice(0, 4),
    supportiveInReviewCount: 1,
  });
  assertEquals(oneQueueCheck.allowed, true);
  assertEquals(oneQueueCheck.quota.supportiveInReviewCount, 1);
  assertEquals(oneQueueCheck.quota.effectiveSupportiveReserve, 1);
  assertEquals(oneQueueCheck.quota.generalSlotsRemaining, 1);

  // Supportive-care story IS allowed to take that final 6th slot
  const suppCheck = checkEditionCapacity({
    editionDate: "2026-12-08",
    storyId: "cand-supp",
    isSupportiveCare: true,
    publishedToday,
    supportiveInReviewCount: 1,
  });
  assertEquals(suppCheck.allowed, true);
  assertEquals(suppCheck.quota.effectiveSupportiveReserve, 1);
  assertEquals(suppCheck.quota.reservedSupportiveRemaining, 1);

  // When 6 clear stories are published, remainingSlots = 0 and reservedSupportiveRemaining = 0
  const fullCheck = checkEditionCapacity({
    editionDate: "2026-12-08",
    storyId: "cand-extra",
    isSupportiveCare: true,
    publishedToday: [
      ...publishedToday,
      { id: "p6", is_supportive_care: true, retraction_status: "clear" },
    ],
    supportiveInReviewCount: 1,
  });
  assertEquals(fullCheck.allowed, false);
  assertEquals(fullCheck.reason, "edition_cap_reached");
  assertEquals(fullCheck.quota.effectiveSupportiveReserve, 0);
  assertEquals(fullCheck.quota.reservedSupportiveRemaining, 0);
  assertEquals(fullCheck.quota.generalSlotsRemaining, 0);
});

Deno.test("admin-stories enforces optimistic concurrency (409), retraction-flag guard, editor_grounding_notes, and atomic RPC chaining", async () => {
  const aal2Jwt = makeJwt({ sub: "editor-1", aal: "aal2" });
  const supabase = makeMockSupabase();
  const calls: { updated: unknown[]; transitioned: TransitionStoryParams[]; audits: unknown[] } = {
    updated: [],
    transitioned: [],
    audits: [],
  };

  // 1. Missing expected_updated_at => 400; stale expected_updated_at => 409 Conflict
  const repoNormal = makeMockRepo({
    updateStory: (id, patch) => {
      calls.updated.push({ id, patch });
      return Promise.resolve(
        baseStory({
          ...(patch as Partial<StoryRow>),
          updated_at: "2026-12-08T11:22:33.000Z",
        }),
      );
    },
    transitionStory: (params) => {
      calls.transitioned.push(params);
      return Promise.resolve(
        baseStory({ status: "published", updated_at: "2026-12-08T11:22:34.000Z" }),
      );
    },
    insertAuditLog: (entry) => {
      calls.audits.push(entry);
      return Promise.resolve();
    },
  });

  const missingTokenRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({ action: "approve", storyId: "story-1" }),
    }),
    { supabase, repo: repoNormal, allowedOrigin: null },
  );
  assertEquals(missingTokenRes.status, 400);
  assertEquals((await missingTokenRes.json()).code, "expected_updated_at_required");

  const staleTokenRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "approve",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T08:00:00.000Z",
      }),
    }),
    { supabase, repo: repoNormal, allowedOrigin: null },
  );
  assertEquals(staleTokenRes.status, 409);
  assertEquals((await staleTokenRes.json()).code, "conflict");
  assertEquals(calls.transitioned.length, 0);

  // 2. edit_and_approve with full-paper figure (11.4 months) grounded ONLY in editor_grounding_notes
  const groundedApproveRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "edit_and_approve",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        edits: {
          headline: "Oral therapy slows progression in advanced breast cancer trial",
          layer1:
            "In a Phase III study of 320 patients, oral therapy lowered progression risk by 30% and extended median progression-free survival to 11.4 months compared with 5.2 months.",
          editor_grounding_notes:
            "Full-paper Table 3 reports updated median PFS 11.4 months in central review.",
          source_name: "NEJM / PubMed",
          source_published_at: "2026-12-06",
          edition_date: "2026-12-08",
        },
      }),
    }),
    { supabase, repo: repoNormal, allowedOrigin: null },
  );
  assertEquals(groundedApproveRes.status, 200);
  assertEquals(calls.updated.length, 1);
  assertEquals(calls.audits.length, 1);
  assertEquals(calls.transitioned.length, 1);
  // RPC receives the refreshed updated_at returned by updateStory!
  assertEquals(
    calls.transitioned[0].expectedUpdatedAt,
    "2026-12-08T11:22:33.000Z",
  );
  assertEquals(calls.transitioned[0].action, "approve");

  // 3. Flagged story protections
  const flaggedRepo = makeMockRepo({
    getStoryById: () =>
      Promise.resolve(
        baseStory({
          status: "published",
          retraction_status: "flagged",
          updated_at: "2026-12-08T09:00:00.000Z",
        }),
      ),
    transitionStory: (params) => {
      calls.transitioned.push(params);
      return Promise.resolve(
        baseStory({
          status: params.action === "confirm_retraction" ? "archived" : "published",
          retraction_status: params.action === "confirm_retraction"
            ? (params.retractionOutcome ?? "retracted")
            : "clear",
        }),
      );
    },
  });

  // Block accidental retraction_status: "clear" in edits
  const sneakReset = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "PATCH",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        edits: { retraction_status: "clear" },
      }),
    }),
    { supabase, repo: flaggedRepo, allowedOrigin: null },
  );
  assertEquals(sneakReset.status, 409);
  assertEquals((await sneakReset.json()).code, "retraction_status_protected");

  // Block approve on flagged story without explicitRetractionResolution + auditNote
  const approveFlagged = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "approve",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
      }),
    }),
    { supabase, repo: flaggedRepo, allowedOrigin: null },
  );
  assertEquals(approveFlagged.status, 409);
  assertEquals((await approveFlagged.json()).code, "retraction_flagged");

  // clear_retraction_flag requires auditNote
  const clearMissingNote = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "clear_retraction_flag",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
      }),
    }),
    { supabase, repo: flaggedRepo, allowedOrigin: null },
  );
  assertEquals(clearMissingNote.status, 422);

  const clearOk = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "clear_retraction_flag",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        auditNote: "Verified publisher erratum affects author middle initial only.",
      }),
    }),
    { supabase, repo: flaggedRepo, allowedOrigin: null },
  );
  assertEquals(clearOk.status, 200);
  assertEquals((await clearOk.json()).story.retraction_status, "clear");

  // 4. rescue_quarantine delegates to RPC
  const quarRepo = makeMockRepo({
    getStoryById: () => Promise.resolve(baseStory({ status: "quarantined_auto" })),
    transitionStory: (params) => {
      calls.transitioned.push(params);
      return Promise.resolve(baseStory({ status: "in_review" }));
    },
  });
  const rescueRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "rescue_quarantine",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        auditNote: "Confirmed endpoint in full-text PDF.",
      }),
    }),
    { supabase, repo: quarRepo, allowedOrigin: null },
  );
  assertEquals(rescueRes.status, 200);
  assertEquals((await rescueRes.json()).story.status, "in_review");
});

Deno.test("admin-stories uses single joined query for list (zero N+1), aggregates sources_health, and maps RPC errors", async () => {
  const aal1Jwt = makeJwt({ sub: "editor-1", aal: "aal1" });
  const selectQueries: Array<{ table: string; query: string }> = [];

  const now = new Date("2026-12-08T12:00:00.000Z");
  const joinedRow = baseStory({
    raw_candidates: baseCandidate({
      vet_attempts: 2,
      last_vet_error: "prior timeout",
      license_tier: "open_access",
    }),
  });

  const mockSupabase = {
    auth: makeMockSupabase().auth,
    select: (table: string, query: string) => {
      selectQueries.push({ table, query });
      if (table === "editor_allowlist") {
        return Promise.resolve([{ user_id: "editor-1" }]);
      }
      if (table === "stories") {
        if (query.includes("edition_date=eq.")) return Promise.resolve([]);
        if (query.includes("is_supportive_care.eq.true")) return Promise.resolve([]);
        return Promise.resolve([joinedRow]);
      }
      if (table === "curation_audit_logs") {
        const logs: AuditLogRow[] = [
          {
            story_id: "story-1",
            raw_candidate_id: "cand-1",
            evidence_stage_score: 0,
            human_relevance_score: 0,
            readability_score: 0,
            constructive_hope_score: 0,
            hard_fail_triggered: false,
            hard_fail_reasons: [],
            validator_warnings: [],
            event_type: "editorial_transition",
            editorial_action: "edit",
            audit_note: "Clarified dosage",
            created_at: "2026-12-08T11:00:00.000Z",
          },
          {
            story_id: "story-1",
            raw_candidate_id: "cand-1",
            evidence_stage_score: 21,
            human_relevance_score: 22,
            readability_score: 20,
            constructive_hope_score: 20,
            hard_fail_triggered: false,
            hard_fail_reasons: [],
            validator_warnings: [],
            raw_llm_json: { reasoning: "Strong Phase III absolute survival metric." },
            event_type: "ai_vet",
            created_at: "2026-12-08T08:00:00.000Z",
          },
        ];
        return Promise.resolve(logs);
      }
      if (table === "sources") {
        return Promise.resolve([
          {
            id: "src-1",
            name: "PubMed Clinical Oncology",
            source_kind: "pubmed_query",
            jurisdiction: "GLOBAL_TRIAL",
            requires_primary_doi: true,
            active: true,
            feed_url: "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/",
            last_fetched_at: "2026-12-08T06:00:00.000Z",
          },
        ]);
      }
      if (table === "raw_candidates") {
        return Promise.resolve([
          {
            source_id: "src-1",
            ingest_status: "vetted_pass",
            fetched_at: "2026-12-07T06:00:00.000Z",
            vet_attempts: 1,
            last_vet_error: null,
          },
          {
            source_id: "src-1",
            ingest_status: "vet_failed",
            fetched_at: "2026-11-20T06:00:00.000Z",
            vet_attempts: 3,
            last_vet_error: "LLM timeout",
          },
        ]);
      }
      return Promise.resolve([]);
    },
    insert: () => Promise.resolve([]),
    update: () => Promise.resolve([]),
  } as unknown as SupabaseAdminClient;

  const repo = createSupabaseAdminRepository(mockSupabase);
  const listRes = await handleRequest(
    new Request(
      "https://fn.local/admin-stories?status=pending_review&limit=25&offset=10",
      {
        method: "GET",
        headers: { Authorization: `Bearer ${aal1Jwt}` },
      },
    ),
    { supabase: mockSupabase, repo, now, allowedOrigin: null },
  );
  assertEquals(listRes.status, 200);
  const listJson = await listRes.json();
  assertEquals(listJson.stories.length, 1);
  // Verified zero N+1 raw_candidates select calls during list!
  assertEquals(
    selectQueries.filter((q) => q.table === "raw_candidates").length,
    0,
  );
  const storiesQuery = selectQueries.find(
    (q) => q.table === "stories" && q.query.includes("raw_candidates("),
  );
  assertExists(storiesQuery);
  assertStringIncludes(storiesQuery.query, "status=eq.in_review");
  assertStringIncludes(storiesQuery.query, "limit=26&offset=10");

  const supportiveCountQuery = selectQueries.find(
    (q) => q.table === "stories" && q.query.includes("is_supportive_care.eq.true"),
  );
  assertExists(supportiveCountQuery);
  assertEquals(
    supportiveCountQuery.query,
    "select=id&status=eq.in_review&retraction_status=eq.clear&or=(is_supportive_care.eq.true,cancer_tag.eq.Supportive%20Care)",
  );

  // AI vet log preserved despite newer editorial_transition audit log
  assertEquals(listJson.stories[0].composite_score, 83);
  assertEquals(
    listJson.stories[0].reasoning,
    "Strong Phase III absolute survival metric.",
  );
  assertEquals(listJson.stories[0].editorial_transitions.length, 1);
  assertEquals(listJson.stories[0].vet_attempts, 2);
  assertEquals(listJson.stories[0].last_vet_error, "prior timeout");
  assertEquals(listJson.stories[0].license_tier, "open_access");
  assertEquals(listJson.editionQuota.effectiveSupportiveReserve, 0);
  assertEquals(listJson.editionQuota.supportiveInReviewCount, 0);

  // Sources health view
  const healthRes = await handleRequest(
    new Request("https://fn.local/admin-stories?view=sources_health", {
      method: "GET",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
    }),
    { supabase: mockSupabase, repo, now, allowedOrigin: null },
  );
  assertEquals(healthRes.status, 200);
  const healthJson = await healthRes.json();
  assertEquals(healthJson.sources.length, 1);
  assertEquals(healthJson.sources[0].recent_candidates_7d, 1);
  assertEquals(healthJson.sources[0].recent_candidates_30d, 2);
  assertEquals(healthJson.sources[0].vetted_pass_count, 1);
  assertEquals(healthJson.sources[0].vet_failed_count, 1);
  assertEquals(healthJson.sources[0].error_count, 1);
  assertEquals(healthJson.sources[0].last_vet_error, "LLM timeout");

  // RPC error mapping checks
  assertEquals(mapRpcError("CONFLICT: stale row").status, 409);
  assertEquals(mapRpcError("EDITION_CAP_REACHED: full").code, "edition_cap_reached");
  assertEquals(mapRpcError("RETRACTION_FLAGGED: needs note").status, 409);
  assertEquals(mapRpcError("NOT_FOUND: missing").status, 404);
  assertEquals(mapRpcError("VALIDATION_ERROR: empty").status, 422);
});

Deno.test("admin-stories blocks rescue_quarantine on unedited [Manual draft required] cards and supports post-purge corrections with strict new-number grounding", async () => {
  const aal2Jwt = makeJwt({ sub: "editor-1", aal: "aal2" });
  const supabase = makeMockSupabase();

  // 1. rescue_quarantine with empty/omitted edits rejects unedited [Manual draft required] story with 422
  let transitionCalls = 0;
  let updateCalls = 0;
  const manualDraftStory = baseStory({
    status: "quarantined_auto",
    badge: "Manual Draft Required \u00B7 Breast",
    why_it_matters:
      "[Manual draft required] Closed-access citation held by the free-tier license guard.",
    layer_two_body:
      "[Manual draft required] Summarize treatment delivery and side effects from the primary publication.",
    study_context:
      "Study context and limits: [Manual draft required] Source: J Clin Oncol.",
  });
  const manualDraftRepo = makeMockRepo({
    getStoryById: () => Promise.resolve(manualDraftStory),
    getRawCandidateById: () => Promise.resolve(baseCandidate()),
    updateStory: () => {
      updateCalls += 1;
      return Promise.resolve(manualDraftStory);
    },
    transitionStory: () => {
      transitionCalls += 1;
      return Promise.resolve(baseStory({ status: "in_review" }));
    },
  });

  const rescueEmptyEdits = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "rescue_quarantine",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        edits: {},
      }),
    }),
    { supabase, repo: manualDraftRepo, allowedOrigin: null },
  );
  assertEquals(rescueEmptyEdits.status, 422);
  const rescueEmptyJson = await rescueEmptyEdits.json() as {
    error: string;
    errors: string[];
  };
  assertEquals(rescueEmptyJson.error, "Editorial validation failed.");
  assertEquals(
    rescueEmptyJson.errors.includes("badge:unreplaced_manual_draft_placeholder"),
    true,
  );
  assertEquals(
    rescueEmptyJson.errors.includes("layer1:unreplaced_manual_draft_placeholder"),
    true,
  );
  assertEquals(transitionCalls, 0);
  assertEquals(updateCalls, 0);

  // Also rejects when edits is omitted completely
  const rescueOmittedEdits = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "rescue_quarantine",
        storyId: "story-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
      }),
    }),
    { supabase, repo: manualDraftRepo, allowedOrigin: null },
  );
  assertEquals(rescueOmittedEdits.status, 422);
  assertEquals(transitionCalls, 0);

  // 2. Post-14-day purged raw_candidates.raw_text ("" and null): add_correction succeeds without failing existing numbers,
  //    while rejecting brand-new ungrounded numbers unless documented in editor_grounding_notes.
  for (const purgedRawText of ["", null, "[purged post-editorial-decision per TDM retention policy]"]) {
    const publishedStory = baseStory({
      status: "published",
      published_at: "2026-11-15T12:00:00.000Z",
      raw_candidates: baseCandidate({ raw_text: purgedRawText }),
    });
    const purgedRepo = makeMockRepo({
      getStoryById: () => Promise.resolve(publishedStory),
      getRawCandidateById: () =>
        Promise.resolve(baseCandidate({ raw_text: purgedRawText })),
    });

    const correctionOk = await handleRequest(
      new Request("https://fn.local/admin-stories", {
        method: "POST",
        headers: { Authorization: `Bearer ${aal2Jwt}` },
        body: JSON.stringify({
          action: "add_correction",
          storyId: "story-1",
          expected_updated_at: "2026-12-08T09:00:00.000Z",
          correctionNote: "Clarified dosing schedule per publisher erratum.",
        }),
      }),
      { supabase, repo: purgedRepo, allowedOrigin: null },
    );
    assertEquals(correctionOk.status, 200);

    // Introducing a brand-new number (19.5 months) without editor_grounding_notes must fail 422
    const ungroundedNewNumber = await handleRequest(
      new Request("https://fn.local/admin-stories", {
        method: "POST",
        headers: { Authorization: `Bearer ${aal2Jwt}` },
        body: JSON.stringify({
          action: "add_correction",
          storyId: "story-1",
          expected_updated_at: "2026-12-08T09:00:00.000Z",
          correctionNote: "Updated survival figure per erratum.",
          edits: {
            layer1:
              "In a Phase III study of 320 patients, oral therapy lowered progression risk by 30% and extended median progression-free survival to 19.5 months compared with 5.2 months.",
          },
        }),
      }),
      { supabase, repo: purgedRepo, allowedOrigin: null },
    );
    assertEquals(ungroundedNewNumber.status, 422);
    const ungroundedJson = await ungroundedNewNumber.json() as {
      errors: string[];
    };
    assertEquals(
      ungroundedJson.errors.includes("layer1:ungrounded_number:19.5"),
      true,
    );

    // Same new number succeeds when explicitly grounded in editor_grounding_notes
    const groundedNewNumber = await handleRequest(
      new Request("https://fn.local/admin-stories", {
        method: "POST",
        headers: { Authorization: `Bearer ${aal2Jwt}` },
        body: JSON.stringify({
          action: "add_correction",
          storyId: "story-1",
          expected_updated_at: "2026-12-08T09:00:00.000Z",
          correctionNote: "Updated median PFS per publisher erratum.",
          edits: {
            layer1:
              "In a Phase III study of 320 patients, oral therapy lowered progression risk by 30% and extended median progression-free survival to 19.5 months compared with 5.2 months.",
            editor_grounding_notes:
              "Publisher erratum corrected median PFS to 19.5 months.",
          },
        }),
      }),
      { supabase, repo: purgedRepo, allowedOrigin: null },
    );
    assertEquals(groundedNewNumber.status, 200);
  }
});

Deno.test("admin-stories sorts pending_review by composite_score descending (nulls last, created_at desc) and handles dismiss_all_quarantined with MFA aal2", async () => {
  const aal1Jwt = makeJwt({ sub: "editor-1", aal: "aal1" });
  const aal2Jwt = makeJwt({ sub: "editor-1", aal: "aal2" });
  const now = new Date("2026-12-08T14:00:00.000Z");

  // 1. pending_review sorting: score 92 -> 84 (newer created_at) -> 84 (older created_at) -> null
  const pendingStories: StoryRow[] = [
    baseStory({ id: "s-null", created_at: "2026-12-08T12:00:00.000Z" }),
    baseStory({ id: "s-84-old", created_at: "2026-12-08T08:00:00.000Z" }),
    baseStory({ id: "s-92", created_at: "2026-12-08T06:00:00.000Z" }),
    baseStory({ id: "s-84-new", created_at: "2026-12-08T11:00:00.000Z" }),
  ];
  const sortRepo = makeMockRepo({
    listStories: () => Promise.resolve({ stories: pendingStories, hasMore: false }),
    listAuditLogsForStoryIds: () =>
      Promise.resolve([
        {
          story_id: "s-84-old",
          raw_candidate_id: null,
          evidence_stage_score: 21,
          human_relevance_score: 21,
          readability_score: 21,
          constructive_hope_score: 21,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          validator_warnings: [],
          event_type: "ai_vet",
        },
        {
          story_id: "s-92",
          raw_candidate_id: null,
          evidence_stage_score: 24,
          human_relevance_score: 23,
          readability_score: 23,
          constructive_hope_score: 22,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          validator_warnings: [],
          event_type: "ai_vet",
        },
        {
          story_id: "s-84-new",
          raw_candidate_id: null,
          evidence_stage_score: 22,
          human_relevance_score: 21,
          readability_score: 21,
          constructive_hope_score: 20,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          validator_warnings: [],
          event_type: "ai_vet",
        },
      ]),
  });

  const sortedRes = await handleRequest(
    new Request("https://fn.local/admin-stories?status=pending_review", {
      method: "GET",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
    }),
    { supabase: makeMockSupabase(), repo: sortRepo, now, allowedOrigin: null },
  );
  assertEquals(sortedRes.status, 200);
  const sortedJson = await sortedRes.json() as {
    stories: Array<{ id: string; composite_score: number | null }>;
  };
  assertEquals(
    sortedJson.stories.map((s) => s.id),
    ["s-92", "s-84-new", "s-84-old", "s-null"],
  );
  assertEquals(sortedJson.stories.map((s) => s.composite_score), [92, 84, 84, null]);

  // 2. dismiss_all_quarantined enforces aal2, rejects PATCH with 405, and updates all quarantined_auto rows
  const updates: Array<{ table: string; query: string; patch: Record<string, unknown> }> = [];
  const auditInserts: Array<{ table: string; row: Record<string, unknown> }> = [];
  const liveMockSupabase = {
    auth: makeMockSupabase().auth,
    select: (table: string) => {
      if (table === "editor_allowlist") {
        return Promise.resolve([{ user_id: "editor-1" }]);
      }
      return Promise.resolve([]);
    },
    update: (table: string, query: string, patch: Record<string, unknown>) => {
      updates.push({ table, query, patch });
      return Promise.resolve([
        baseStory({ id: "q-1", status: "rejected_human" }),
        baseStory({ id: "q-2", status: "rejected_human" }),
        baseStory({ id: "q-3", status: "rejected_human" }),
      ]);
    },
    insert: (table: string, row: Record<string, unknown>) => {
      auditInserts.push({ table, row });
      return Promise.resolve([]);
    },
  } as unknown as SupabaseAdminClient;

  const liveRepo = createSupabaseAdminRepository(liveMockSupabase);

  const aal1Dismiss = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
      body: JSON.stringify({ action: "dismiss_all_quarantined" }),
    }),
    { supabase: liveMockSupabase, repo: liveRepo, now, allowedOrigin: null },
  );
  assertEquals(aal1Dismiss.status, 403);
  assertEquals((await aal1Dismiss.json()).code, "mfa_aal2_required");

  const patchDismiss = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "PATCH",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({ action: "dismiss_all_quarantined" }),
    }),
    { supabase: liveMockSupabase, repo: liveRepo, now, allowedOrigin: null },
  );
  assertEquals(patchDismiss.status, 405);
  assertEquals(updates.length, 0);

  const aal2Dismiss = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({ action: "dismiss_all_quarantined" }),
    }),
    { supabase: liveMockSupabase, repo: liveRepo, now, allowedOrigin: null },
  );
  assertEquals(aal2Dismiss.status, 200);
  assertEquals((await aal2Dismiss.json()).dismissedCount, 3);

  assertEquals(updates.length, 1);
  assertEquals(updates[0].table, "stories");
  assertEquals(updates[0].query, "status=eq.quarantined_auto");
  assertEquals(updates[0].patch, {
    status: "rejected_human",
    reviewed_by: "editor-1",
    reviewed_at: "2026-12-08T14:00:00.000Z",
  });

  assertEquals(auditInserts.length, 1);
  assertEquals(auditInserts[0].table, "curation_audit_logs");
  assertEquals(auditInserts[0].row.event_type, "editorial_transition");
  assertEquals(auditInserts[0].row.editorial_action, "dismiss_all_quarantined");
  assertEquals(auditInserts[0].row.actor_user_id, "editor-1");
  assertEquals(auditInserts[0].row.previous_status, "quarantined_auto");
  assertEquals(auditInserts[0].row.new_status, "rejected_human");
});

Deno.test("admin-stories requeue_vet_failed enforces MFA aal2 and POST, resets failed backlog, and sorts failing sources first in sources_health", async () => {
  const aal1Jwt = makeJwt({ sub: "editor-1", aal: "aal1" });
  const aal2Jwt = makeJwt({ sub: "editor-1", aal: "aal2" });
  const now = new Date("2026-12-08T14:00:00.000Z");

  const updates: Array<{ table: string; query: string; patch: Record<string, unknown> }> = [];
  const auditInserts: Array<{ table: string; row: Record<string, unknown> }> = [];

  const mockSupabase = {
    auth: makeMockSupabase().auth,
    select: (table: string) => {
      if (table === "editor_allowlist") {
        return Promise.resolve([{ user_id: "editor-1" }]);
      }
      if (table === "sources") {
        return Promise.resolve([
          {
            id: "src-healthy",
            name: "AAA Healthy Source",
            feed_url: "https://www.fda.gov/rss/ok.xml",
            source_kind: "rss",
            active: true,
            last_fetched_at: "2026-12-08T06:00:00.000Z",
            last_attempted_at: "2026-12-08T06:00:00.000Z",
            last_fetch_status: "ok",
            last_fetch_error: null,
            consecutive_failures: 0,
          },
          {
            id: "src-failing",
            name: "ZZZ Failing Source",
            feed_url: "https://www.ebi.ac.uk/europepmc/webservices/rest/search",
            source_kind: "europe_pmc_query",
            active: true,
            last_fetched_at: "2026-12-06T06:00:00.000Z",
            last_attempted_at: "2026-12-08T06:00:00.000Z",
            last_fetch_status: "error",
            last_fetch_error: "Europe PMC timed out (TimeoutError)",
            consecutive_failures: 3,
          },
        ]);
      }
      if (table === "raw_candidates") {
        return Promise.resolve([]);
      }
      return Promise.resolve([]);
    },
    update: (table: string, query: string, patch: Record<string, unknown>) => {
      updates.push({ table, query, patch });
      return Promise.resolve([{ id: "cand-fail-1" }, { id: "cand-fail-2" }]);
    },
    insert: (table: string, row: Record<string, unknown>) => {
      auditInserts.push({ table, row });
      return Promise.resolve([]);
    },
  } as unknown as SupabaseAdminClient;

  const repo = createSupabaseAdminRepository(mockSupabase);

  // 1. sources_health puts failing active source first and exposes last_fetch_error
  const healthRes = await handleRequest(
    new Request("https://fn.local/admin-stories?view=sources_health", {
      method: "GET",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
    }),
    { supabase: mockSupabase, repo, now, allowedOrigin: null },
  );
  assertEquals(healthRes.status, 200);
  const healthJson = await healthRes.json() as {
    sources: Array<{
      id: string;
      last_fetch_status: string | null;
      last_fetch_error: string | null;
      consecutive_failures: number;
    }>;
  };
  assertEquals(healthJson.sources[0].id, "src-failing");
  assertEquals(healthJson.sources[0].last_fetch_status, "error");
  assertEquals(healthJson.sources[0].consecutive_failures, 3);
  assertEquals(
    healthJson.sources[0].last_fetch_error,
    "Europe PMC timed out (TimeoutError)",
  );

  // 2. requeue_vet_failed requires aal2 and rejects PATCH
  const aal1Res = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
      body: JSON.stringify({ action: "requeue_vet_failed", maxAgeDays: 30 }),
    }),
    { supabase: mockSupabase, repo, now, allowedOrigin: null },
  );
  assertEquals(aal1Res.status, 403);

  const patchRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "PATCH",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({ action: "requeue_vet_failed" }),
    }),
    { supabase: mockSupabase, repo, now, allowedOrigin: null },
  );
  assertEquals(patchRes.status, 405);

  const aal2Res = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({ action: "requeue_vet_failed", maxAgeDays: 30 }),
    }),
    { supabase: mockSupabase, repo, now, allowedOrigin: null },
  );
  assertEquals(aal2Res.status, 200);
  const requeueJson = await aal2Res.json() as {
    ok: boolean;
    requeuedCount: number;
    candidateIds: string[];
  };
  assertEquals(requeueJson.ok, true);
  assertEquals(requeueJson.requeuedCount, 2);
  assertEquals(requeueJson.candidateIds, ["cand-fail-1", "cand-fail-2"]);
  assertEquals(updates.length, 1);
  assertEquals(updates[0].table, "raw_candidates");
  assertEquals(updates[0].patch, {
    ingest_status: "pending_vet",
    status: "quarantined_auto",
    vet_attempts: 0,
    last_vet_error: null,
  });
  assertEquals(auditInserts.length, 1);
  assertEquals(auditInserts[0].row.editorial_action, "requeue_vet_failed");
});

Deno.test("admin-stories Pass 6 exposes code_scores/model_self_scores, approves CT.gov-grounded stories before & after purge + registered outcomes, and uses null-date fallback in requeue_vet_failed", async () => {
  const aal1Jwt = makeJwt({ sub: "editor-1", aal: "aal1" });
  const aal2Jwt = makeJwt({ sub: "editor-1", aal: "aal2" });
  const now = new Date("2026-12-08T14:00:00.000Z");

  const ctGroundingText = [
    "ClinicalTrials.gov record NCT05551234: Phase 3 Trial in Advanced Lung Cancer.",
    "Enrollment: 520 participants.",
    "PRIMARY Outcome: Median Overall Survival (36 months). Results: Oral Tablet: 24.8 months vs Chemotherapy: 17.4 months. Statistics: Hazard Ratio 0.68, p = 0.0004.",
  ].join("\n");

  const ctStory = baseStory({
    id: "story-ct-1",
    raw_candidate_id: "cand-ct-1",
    headline: "Oral targeted therapy extended survival in advanced lung cancer trial",
    badge: "Phase III Trial \u00B7 Lung Cancer",
    why_it_matters:
      "In 520 adults with lung cancer, median overall survival reached 24.8 months vs 17.4 months (HR 0.68).",
    layer_two_body:
      "Participants took an oral tablet once daily with 36 months of primary follow-up.",
    study_context:
      "Study context and limits: Phase 3 trial in 520 adults; overall survival 24.8 vs 17.4 months (HR 0.68).",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/49600001/",
    cancer_tag: "Lung",
    editor_grounding_notes: FREE_TIER_CT_GOV_GROUNDING_NOTE,
    raw_candidates: baseCandidate({
      id: "cand-ct-1",
      raw_text: "Journal: N Engl J Med | Closed-access publisher abstract withheld.",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/49600001/",
    }),
  });

  const ctAudit: AuditLogRow = {
    story_id: "story-ct-1",
    raw_candidate_id: "cand-ct-1",
    evidence_stage_score: 25,
    human_relevance_score: 22,
    readability_score: 24,
    constructive_hope_score: 14,
    hard_fail_triggered: false,
    hard_fail_reasons: [],
    validator_warnings: ["marginal_surrogate_magnitude_cap"],
    event_type: "ai_vet",
    raw_llm_json: {
      reasoning: "Model scored 90. [Deterministic audit: scores clamped 90 -> 85]",
      code_scores: {
        evidence_stage_score: 25,
        human_relevance_score: 22,
        readability_score: 24,
        constructive_hope_score: 14,
        composite_score: 85,
      },
      model_self_scores: {
        evidence_stage_score: 25,
        human_relevance_score: 22,
        readability_score: 24,
        constructive_hope_score: 19,
        composite_score: 90,
      },
      ct_gov_grounding_text: ctGroundingText,
      registered_primary_outcomes: ["Overall Survival [Time Frame: 60 months]"],
    },
  };

  const savedPatches: Array<Record<string, unknown>> = [];
  let candidateRawText =
    "Journal: N Engl J Med | Closed-access publisher abstract withheld.";

  const ctRepo = makeMockRepo({
    listStories: () => Promise.resolve({ stories: [ctStory], hasMore: false }),
    getStoryById: () => Promise.resolve(ctStory),
    getRawCandidateById: () =>
      Promise.resolve(
        baseCandidate({
          id: "cand-ct-1",
          raw_text: candidateRawText,
          external_url: "https://pubmed.ncbi.nlm.nih.gov/49600001/",
        }),
      ),
    listAuditLogsForStoryIds: () => Promise.resolve([ctAudit]),
    updateStory: (_id, patch) => {
      savedPatches.push(patch);
      return Promise.resolve(
        baseStory({
          ...ctStory,
          ...(patch as Partial<StoryRow>),
          updated_at: "2026-12-08T10:00:00.000Z",
        }),
      );
    },
  });

  // 1) list exposes code_scores and model_self_scores
  const listRes = await handleRequest(
    new Request("https://fn.local/admin-stories?status=in_review", {
      method: "GET",
      headers: { Authorization: `Bearer ${aal1Jwt}` },
    }),
    { supabase: makeMockSupabase(), repo: ctRepo, now, allowedOrigin: null },
  );
  assertEquals(listRes.status, 200);
  const listJson = await listRes.json() as {
    stories: Array<{
      code_scores: { composite_score: number } | null;
      model_self_scores: { composite_score: number } | null;
    }>;
  };
  assertEquals(listJson.stories[0].code_scores?.composite_score, 85);
  assertEquals(listJson.stories[0].model_self_scores?.composite_score, 90);

  // 2) approve succeeds against ct_gov_grounding_text even though raw_candidates.raw_text lacks posted numbers
  const approveRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "approve",
        storyId: "story-ct-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
      }),
    }),
    { supabase: makeMockSupabase(), repo: ctRepo, now, allowedOrigin: null },
  );
  assertEquals(approveRes.status, 200);

  // 3) edit_and_approve after 14-day purge citing registered_primary_outcomes timeframe (60 months) succeeds & preserves editor_grounding_notes
  candidateRawText = "[purged after 14 days]";
  ctStory.raw_candidates = baseCandidate({
    id: "cand-ct-1",
    raw_text: candidateRawText,
    external_url: "https://pubmed.ncbi.nlm.nih.gov/49600001/",
  });
  const editApproveRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "edit_and_approve",
        storyId: "story-ct-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        edits: {
          study_context:
            "Study context and limits: Phase 3 trial in 520 adults; primary outcome tracked up to 60 months (24.8 vs 17.4 months, HR 0.68).",
        },
      }),
    }),
    { supabase: makeMockSupabase(), repo: ctRepo, now, allowedOrigin: null },
  );
  assertEquals(editApproveRes.status, 200);
  assertEquals(
    savedPatches[0].editor_grounding_notes,
    FREE_TIER_CT_GOV_GROUNDING_NOTE,
  );

  // 4) Unfounded number (99.5%) still fails 422
  const badEditRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({
        action: "edit_and_approve",
        storyId: "story-ct-1",
        expected_updated_at: "2026-12-08T09:00:00.000Z",
        edits: {
          layer2: "Oral tablets achieved 99.5% adherence.",
        },
      }),
    }),
    { supabase: makeMockSupabase(), repo: ctRepo, now, allowedOrigin: null },
  );
  assertEquals(badEditRes.status, 422);

  // 5) requeue_vet_failed uses null-published-date fallback PostgREST filter
  const reqUpdates: Array<{ query: string }> = [];
  const reqSupabase = {
    auth: makeMockSupabase().auth,
    select: (table: string) =>
      table === "editor_allowlist"
        ? Promise.resolve([{ user_id: "editor-1" }])
        : Promise.resolve([]),
    update: (_table: string, query: string) => {
      reqUpdates.push({ query });
      return Promise.resolve([{ id: "cand-null-date" }]);
    },
    insert: () => Promise.resolve([]),
  } as unknown as SupabaseAdminClient;

  const reqRepo = createSupabaseAdminRepository(reqSupabase);
  const reqRes = await handleRequest(
    new Request("https://fn.local/admin-stories", {
      method: "POST",
      headers: { Authorization: `Bearer ${aal2Jwt}` },
      body: JSON.stringify({ action: "requeue_vet_failed", maxAgeDays: 30 }),
    }),
    { supabase: reqSupabase, repo: reqRepo, now, allowedOrigin: null },
  );
  assertEquals(reqRes.status, 200);
  assertEquals(reqUpdates.length, 1);
  assertEquals(reqUpdates[0].query.startsWith("and=("), true);
  assertStringIncludes(
    reqUpdates[0].query,
    "or(source_published_at.gte.",
  );
  assertStringIncludes(
    reqUpdates[0].query,
    ",and(source_published_at.is.null,fetched_at.gte.",
  );
  assertStringIncludes(
    reqUpdates[0].query,
    "ingest_status.eq.vet_failed",
  );
});


