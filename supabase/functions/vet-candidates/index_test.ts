import {
  DEFAULT_BATCH_SIZE,
  DEFAULT_LLM_MODEL,
  DEFAULT_LLM_PACE_DELAY_MS,
  FREE_TIER_CT_GOV_GROUNDING_NOTE,
  FREE_TIER_MANUAL_DRAFT_REASON,
  handleRequest,
  inferCancerTagHeuristic,
  isLlmPaidZeroRetentionEnabled,
  MAX_CANDIDATES_PER_RUN,
  normalizeLlmDraftTypography,
  prioritizeCandidatesByLicenseTier,
  resolveCandidateLicenseTier,
  resolveGeminiEndpointUrl,
  resolvePaceDelayMs,
  vetCandidate,
  type VetHandlerDeps,
} from "./index.ts";

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) {
    throw new Error(`Assertion failed: ${message}`);
  }
}

function assertEquals<T>(actual: T, expected: T, message: string): void {
  const actualJson = JSON.stringify(actual);
  const expectedJson = JSON.stringify(expected);
  if (actualJson !== expectedJson) {
    throw new Error(
      `Assertion failed (${message}): expected ${expectedJson}, got ${actualJson}`,
    );
  }
}

interface RecordedUpdate {
  table: string;
  filter: string;
  patch: Record<string, unknown>;
}

function createMockSupabase(candidates: unknown[]) {
  const selectQueries: string[] = [];
  const updates: RecordedUpdate[] = [];
  const upserts: Array<{ table: string; row: Record<string, unknown> }> = [];
  const inserts: Array<{ table: string; row: Record<string, unknown> }> = [];
  const rpcs: string[] = [];

  const client = {
    select: <T>(_table: string, query: string): Promise<T[]> => {
      selectQueries.push(query);
      return Promise.resolve(candidates as T[]);
    },
    update: (
      table: string,
      filter: string,
      patch: Record<string, unknown>,
    ): Promise<unknown[]> => {
      updates.push({ table, filter, patch });
      return Promise.resolve([]);
    },
    upsert: (
      table: string,
      row: Record<string, unknown>,
      _onConflict: string,
    ): Promise<Array<{ id: string }>> => {
      upserts.push({ table, row });
      return Promise.resolve([{ id: `story-${upserts.length}` }]);
    },
    insert: (
      table: string,
      row: Record<string, unknown>,
    ): Promise<unknown[]> => {
      inserts.push({ table, row });
      return Promise.resolve([]);
    },
    rpc: (fn: string): Promise<unknown> => {
      rpcs.push(fn);
      return Promise.resolve(null);
    },
  } as unknown as NonNullable<VetHandlerDeps["supabase"]>;

  return { client, selectQueries, updates, upserts, inserts, rpcs };
}

Deno.test("vet-candidates defaults target gemini-3.5-flash-lite, batch_size 4, MAX_CANDIDATES_PER_RUN 12, and test-safe pacing", () => {
  assertEquals(DEFAULT_LLM_MODEL, "gemini-3.5-flash-lite", "default model");
  assertEquals(DEFAULT_BATCH_SIZE, 4, "default batch size");
  assertEquals(MAX_CANDIDATES_PER_RUN, 12, "max candidates per run");
  assertEquals(DEFAULT_LLM_PACE_DELAY_MS, 12000, "default pace delay");
  assertEquals(
    isLlmPaidZeroRetentionEnabled(),
    false,
    "LLM_PAID_ZERO_RETENTION defaults to false",
  );

  const resolvedUrl = resolveGeminiEndpointUrl(
    "https://generativelanguage.googleapis.com/v1beta",
    DEFAULT_LLM_MODEL,
  );
  assertEquals(
    resolvedUrl,
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent",
    "resolved Gemini endpoint URL",
  );

  assertEquals(resolvePaceDelayMs({}, true), 12000, "prod main delay");
  assertEquals(
    resolvePaceDelayMs({ paceDelayMs: 0 }, true),
    0,
    "explicit zero override",
  );
  assertEquals(resolvePaceDelayMs({}, false), 0, "non-main test default");
  assertEquals(
    resolvePaceDelayMs({ paceDelayMs: 12000 }, false),
    12000,
    "explicit test override",
  );
});

Deno.test("vet-candidates HTTP 429 leaves vet_attempts unchanged and exits batch cleanly", async () => {
  const candidates = [
    {
      id: "cand-1",
      title: "Phase III Trial of Supportive Care Drug",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/12345678/",
      raw_text: "Human Phase III randomized trial with 240 patients.",
      license_tier: "open_access",
      vet_attempts: 2,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-2",
      title: "Second Trial",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/23456789/",
      raw_text: "Human Phase II randomized trial with 120 patients.",
      license_tier: "open_access",
      vet_attempts: 1,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-3",
      title: "Third Trial",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/34567890/",
      raw_text: "Human Phase II randomized trial with 90 patients.",
      license_tier: "open_access",
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
  ];
  const mockDb = createMockSupabase(candidates);
  const geminiUrls: string[] = [];

  const mockFetch: NonNullable<VetHandlerDeps["fetchImpl"]> = (input) => {
    const url = typeof input === "string"
      ? input
      : input instanceof URL
      ? input.toString()
      : input.url;
    geminiUrls.push(url);
    return Promise.resolve(
      new Response(
        JSON.stringify({
          error: {
            code: 429,
            status: "RESOURCE_EXHAUSTED",
            message: "Quota exceeded for quota metric",
          },
        }),
        { status: 429, headers: { "Content-Type": "application/json" } },
      ),
    );
  };

  const req = new Request("https://example.supabase.co/functions/v1/vet-candidates", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Chairside-Cron-Secret": "test-secret",
    },
    body: JSON.stringify({}),
  });

  const res = await handleRequest(req, {
    cronSecret: "test-secret",
    supabase: mockDb.client,
    fetchImpl: mockFetch,
    llmConfig: {
      apiUrl: "https://generativelanguage.googleapis.com/v1beta",
      apiKey: "test-key",
      model: DEFAULT_LLM_MODEL,
    },
    skipExternalIntegrityChecks: true,
  });

  assertEquals(res.status, 200, "HTTP 200 clean exit");
  assert(
    mockDb.selectQueries.length === 1 &&
      mockDb.selectQueries[0].includes("limit=48") &&
      mockDb.selectQueries[0].includes("order=fetched_at.asc") &&
      !mockDb.selectQueries[0].includes("order=license_tier.asc"),
    `expected fetchWindow limit=48 ordered by fetched_at.asc, got ${mockDb.selectQueries.join(", ")}`,
  );
  assertEquals(geminiUrls.length, 1, "only first candidate hits Gemini before breaking");
  assert(
    geminiUrls[0].includes("/models/gemini-3.5-flash-lite:generateContent"),
    `expected gemini-3.5-flash-lite URL, got ${geminiUrls[0]}`,
  );
  assertEquals(
    mockDb.updates.length,
    0,
    "429 must not update raw_candidates or increment vet_attempts",
  );
  assertEquals(mockDb.upserts.length, 0, "no stories upserted");
  assertEquals(mockDb.inserts.length, 0, "no audit logs inserted");

  const payload = await res.json() as Record<string, unknown>;
  assertEquals(payload.status, "rate_limited_429_deferred", "top-level summary status");
  assertEquals(payload.rateLimitedDeferred, 1, "deferred count");
  assertEquals(payload.vetFailed, 0, "no vet_failed strike");
  assertEquals(payload.processed, 0, "zero candidates completed");
  assertEquals(payload.deferredRemaining, 2, "two remaining candidates untouched");

  const results = payload.results as Array<Record<string, unknown>>;
  assertEquals(results.length, 1, "single deferred result recorded");
  assertEquals(results[0].candidateId, "cand-1", "deferred candidate ID");
  assertEquals(
    results[0].status,
    "rate_limited_429_deferred",
    "result status",
  );
  assertEquals(results[0].ingestStatus, "pending_vet", "remains pending_vet");
});

Deno.test("vet-candidates runs sequentially with 12000ms pacing, penalizes 500s, and defers mid-batch 429 cleanly", async () => {
  const candidates = [
    {
      id: "cand-a",
      title: "First Candidate",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/11111111/",
      raw_text: "Human Phase III randomized trial with 200 patients.",
      license_tier: "open_access",
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-b",
      title: "Second Candidate",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/22222222/",
      raw_text: "Human Phase III randomized trial with 300 patients.",
      license_tier: "open_access",
      vet_attempts: 2,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-c",
      title: "Third Candidate",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/33333333/",
      raw_text: "Human Phase III randomized trial with 400 patients.",
      license_tier: "open_access",
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
  ];
  const mockDb = createMockSupabase(candidates);
  const sleepCalls: number[] = [];
  let geminiCalls = 0;

  const mockFetch: NonNullable<VetHandlerDeps["fetchImpl"]> = () => {
    geminiCalls += 1;
    if (geminiCalls === 1) {
      return Promise.resolve(
        new Response("Upstream server error", { status: 500 }),
      );
    }
    if (geminiCalls === 2) {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            error: {
              code: 429,
              status: "RESOURCE_EXHAUSTED",
              message: "Rate limit exceeded",
            },
          }),
          { status: 429, headers: { "Content-Type": "application/json" } },
        ),
      );
    }
    throw new Error("Third candidate should never be called after 429");
  };

  const req = new Request("https://example.supabase.co/functions/v1/vet-candidates", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Chairside-Cron-Secret": "test-secret",
    },
    body: JSON.stringify({ batch_size: 4 }),
  });

  const res = await handleRequest(req, {
    cronSecret: "test-secret",
    supabase: mockDb.client,
    fetchImpl: mockFetch,
    llmConfig: {
      apiUrl: "https://generativelanguage.googleapis.com/v1beta",
      apiKey: "test-key",
      model: DEFAULT_LLM_MODEL,
    },
    skipExternalIntegrityChecks: true,
    paceDelayMs: 12000,
    sleepImpl: (ms: number) => {
      sleepCalls.push(ms);
      return Promise.resolve();
    },
  });

  assertEquals(res.status, 200, "HTTP 200 status");
  assert(
    mockDb.selectQueries.length === 1 &&
      mockDb.selectQueries[0].includes("limit=48"),
    `expected fetchWindow limit=48 query, got ${mockDb.selectQueries.join(", ")}`,
  );
  assertEquals(geminiCalls, 2, "sequential stop after 429 on 2nd candidate");
  assertEquals(sleepCalls, [12000], "12000ms sleep only between Gemini calls");
  assertEquals(mockDb.updates.length, 1, "only non-429 failure updated DB");
  assertEquals(mockDb.updates[0].filter, "id=eq.cand-a", "only cand-a updated");
  assertEquals(
    mockDb.updates[0].patch.vet_attempts,
    1,
    "cand-a vet_attempts incremented to 1",
  );

  const payload = await res.json() as Record<string, unknown>;
  assertEquals(payload.status, "rate_limited_429_deferred", "summary status");
  assertEquals(payload.rateLimitedDeferred, 1, "deferred count");
  assertEquals(payload.vetFailed, 0, "vetFailed count");
  assertEquals(payload.processed, 1, "one candidate processed before 429");
  assertEquals(payload.deferredRemaining, 1, "one remaining candidate untouched");

  const results = payload.results as Array<Record<string, unknown>>;
  assertEquals(results.length, 2, "two results recorded");
  assertEquals(results[0].status, "error", "first candidate non-429 error");
  assertEquals(
    results[1].status,
    "rate_limited_429_deferred",
    "second candidate deferred",
  );
  assertEquals(results[1].ingestStatus, "pending_vet", "remains pending_vet");
});

Deno.test("vet-candidates license_tier inference and prioritization place public_domain and open_access ahead of restricted", () => {
  assertEquals(
    resolveCandidateLicenseTier({
      id: "c1",
      external_url: "https://www.fda.gov/drugs/example",
      raw_text: "FDA approval",
    }),
    "public_domain",
    "FDA URL infers public_domain",
  );
  assertEquals(
    resolveCandidateLicenseTier({
      id: "c2",
      external_url: "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Cisplatin&st=c",
      raw_text: "FDA shortage",
    }),
    "public_domain",
    "accessdata.fda.gov infers public_domain",
  );
  assertEquals(
    resolveCandidateLicenseTier({
      id: "c3",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/39991111/",
      raw_text: "Open access trial",
      raw_text_purge_after: null,
    }),
    "open_access",
    "raw_text_purge_after === null infers open_access",
  );
  assertEquals(
    resolveCandidateLicenseTier({
      id: "c4",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/39992222/",
      raw_text: "Closed access abstract",
      raw_text_purge_after: "2026-12-22T00:00:00.000Z",
    }),
    "restricted",
    "PubMed with purge_after infers restricted",
  );
  assertEquals(
    resolveCandidateLicenseTier({
      id: "c5",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/39993333/",
      raw_text: "Explicit restricted",
      license_tier: "restricted",
      raw_text_purge_after: null,
    }),
    "restricted",
    "explicit license_tier wins over fallback",
  );
  assertEquals(
    resolveCandidateLicenseTier({
      id: "c6",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC11666888/",
      raw_text: "CC BY-NC-ND PMC article",
      raw_text_purge_after: "2026-12-22T00:00:00.000Z",
    }),
    "restricted",
    "PMC URL with non-null raw_text_purge_after must resolve to restricted",
  );
  assertEquals(
    resolveCandidateLicenseTier({
      id: "c7",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC11666777/",
      raw_text: "CC BY PMC article",
      raw_text_purge_after: null,
    }),
    "open_access",
    "PMC URL with null raw_text_purge_after resolves to open_access",
  );

  const prioritized = prioritizeCandidatesByLicenseTier([
    {
      id: "r1",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/1/",
      raw_text: "r1",
      license_tier: "restricted",
    },
    {
      id: "oa1",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC1/",
      raw_text: "oa1",
      license_tier: "open_access",
    },
    {
      id: "pd1",
      external_url: "https://www.fda.gov/drugs/1",
      raw_text: "pd1",
      license_tier: "public_domain",
    },
    {
      id: "oa2",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC2/",
      raw_text: "oa2",
      license_tier: "open_access",
    },
  ]);
  assertEquals(
    prioritized.map((c) => c.id),
    ["pd1", "oa1", "oa2", "r1"],
    "prioritizes public_domain then open_access then restricted",
  );

  assertEquals(
    inferCancerTagHeuristic("Phase III trial in HER2-positive breast cancer").cancerTag,
    "Breast",
    "breast tag heuristic",
  );
  assertEquals(
    inferCancerTagHeuristic("Cooling gloves reduce chemotherapy-induced peripheral neuropathy").cancerTag,
    "Supportive Care",
    "supportive care heuristic",
  );
});

Deno.test("vet-candidates free-tier guard drafts restricted item from public ClinicalTrials.gov v2 outcomes only without transmitting publisher prose", async () => {
  const copyrightedSentinel = "COPYRIGHTED_NEJM_PROSE_NEVER_TRANSMIT_TO_FREE_TIER";
  let capturedPromptText = "";
  let modelCalls = 0;

  const ctStudyResponse = {
    hasResults: true,
    protocolSection: {
      identificationModule: {
        nctId: "NCT05551234",
        briefTitle: "Phase 3 Randomized Trial of Oral Targeted Therapy in Advanced Lung Cancer",
        officialTitle: "A Phase 3 Randomized Study of Oral Inhibitor Versus Standard Chemotherapy in Stage IV Non-Small Cell Lung Cancer",
      },
      statusModule: {
        overallStatus: "COMPLETED",
        resultsFirstPostDateStruct: { date: "2026-11-20" },
      },
      designModule: {
        phases: ["PHASE3"],
        enrollmentInfo: { count: 520 },
      },
      conditionsModule: {
        conditions: ["Non-Small Cell Lung Cancer"],
      },
      armsInterventionsModule: {
        interventions: [
          {
            type: "DRUG",
            name: "Oral targeted tablet",
            description: "Taken once daily by mouth in 28-day treatment cycles",
          },
        ],
      },
      descriptionModule: {
        briefSummary:
          "This randomized Phase 3 clinical trial evaluated a daily oral targeted tablet compared with standard intravenous chemotherapy among 520 adults with advanced non-small cell lung cancer.",
      },
      outcomesModule: {
        primaryOutcomes: [
          {
            measure: "Overall Survival",
            timeFrame: "Up to 36 months",
            description: "Time from randomization to death from any cause.",
          },
        ],
      },
    },
    resultsSection: {
      outcomeMeasuresModule: {
        outcomeMeasures: [
          {
            type: "PRIMARY",
            title: "Median Overall Survival",
            timeFrame: "36 months",
            unitOfMeasure: "months",
            groups: [
              { id: "G1", title: "Oral Targeted Tablet" },
              { id: "G2", title: "Standard Chemotherapy" },
            ],
            classes: [
              {
                categories: [
                  {
                    measurements: [
                      { groupId: "G1", value: "24.8" },
                      { groupId: "G2", value: "17.4" },
                    ],
                  },
                ],
              },
            ],
            analyses: [
              {
                paramType: "Hazard Ratio",
                paramValue: "0.68",
                ciPctValue: "95",
                ciLowerLimit: "0.55",
                ciUpperLimit: "0.84",
                pValue: "0.0004",
              },
            ],
          },
        ],
      },
      adverseEventsModule: {
        otherEvents: [
          { term: "Fatigue" },
          { term: "Diarrhea" },
        ],
      },
    },
  };

  const outcome = await vetCandidate(
    {
      id: "cand-restricted-ct",
      title: "Oral targeted therapy improves survival in advanced non-small cell lung cancer",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/40123456/",
      raw_text: `Journal: N Engl J Med | NCT05551234. ${copyrightedSentinel} Secret journal prose 99.9%.`,
      license_tier: "restricted",
      extracted_ids: { pmid: "40123456", doi: "10.1056/NEJMoa2601234", nct_ids: ["NCT05551234"] },
      sources: { name: "PubMed Clinical Oncology", config: null },
    },
    {
      llmPaidZeroRetention: false,
      fetchImpl: (input) => {
        const url = String(input);
        if (url.includes("api.crossref.org")) {
          return Promise.resolve(new Response(JSON.stringify({ message: {} }), { status: 200 }));
        }
        if (url.includes("clinicaltrials.gov/api/v2/studies/NCT05551234")) {
          return Promise.resolve(new Response(JSON.stringify(ctStudyResponse), { status: 200 }));
        }
        return Promise.resolve(new Response("Not found", { status: 404 }));
      },
      callModel: (_cand, promptInput) => {
        modelCalls += 1;
        capturedPromptText = promptInput.raw_text;
        return Promise.resolve({
          headline: "Daily oral targeted therapy extended survival in advanced lung cancer trial",
          badge: "Phase III Trial · Lung Cancer",
          layer1:
            "In a Phase 3 study of 520 adults with non-small cell lung cancer, a daily oral tablet extended median overall survival to 24.8 months compared with 17.4 months on standard chemotherapy (HR 0.68).",
          layer2:
            "Participants took the oral targeted tablet once daily in 28-day cycles. Posted trial records noted fatigue and diarrhea as common side effects.",
          study_context:
            "Study context and limits: Randomized Phase 3 trial NCT05551234 enrolling 520 adults; median overall survival 24.8 vs 17.4 months (HR 0.68, p = 0.0004) over 36 months.",
          primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40123456/",
          cancer_tag: "Lung",
          evidence_stage: "phase_3_trial",
          jurisdiction: "GLOBAL_TRIAL",
          approval_pathway: "not_applicable",
          is_supportive_care: false,
          evidence_stage_score: 23,
          human_relevance_score: 22,
          readability_score: 21,
          constructive_hope_score: 22,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          reasoning: "Drafted strictly from posted ClinicalTrials.gov v2 survival outcomes.",
        });
      },
    },
  );

  assertEquals(modelCalls, 1, "Gemini called once using public CT.gov record");
  assert(
    !capturedPromptText.includes(copyrightedSentinel),
    "copyrighted publisher raw_text must NEVER appear in Gemini prompt",
  );
  assert(
    !capturedPromptText.includes("99.9%"),
    "numbers from withheld publisher abstract must NEVER appear in Gemini prompt",
  );
  assert(
    capturedPromptText.includes("NCT05551234") &&
      capturedPromptText.includes("24.8") &&
      capturedPromptText.includes("17.4"),
    "prompt must contain public ClinicalTrials.gov facts",
  );
  assertEquals(outcome.status, "in_review", "CT.gov-grounded draft passes to in_review");
  assertEquals(outcome.usedClinicalTrialsOnlyPrompt, true, "marked CT.gov-only prompt");
  assertEquals(
    outcome.editorGroundingNotes,
    FREE_TIER_CT_GOV_GROUNDING_NOTE,
    "exact free-tier CT.gov editor_grounding_notes reminder attached",
  );
});

Deno.test("vet-candidates free-tier guard quarantines closed-access item without CT.gov results at $0 LLM cost and persists deterministic manual draft", async () => {
  let modelCalls = 0;
  const mockDb = createMockSupabase([
    {
      id: "cand-closed-no-ct",
      title: "Phase III trial of adjuvant therapy in triple-negative breast cancer",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/40998877/",
      raw_text: "Journal: J Clin Oncol | Closed-access publisher abstract that must never reach Gemini Free Tier. DOI: 10.1200/JCO.2026.998877",
      license_tier: "restricted",
      raw_text_purge_after: "2026-12-22T00:00:00.000Z",
      extracted_ids: { pmid: "40998877", doi: "10.1200/JCO.2026.998877" },
      sources: { name: "PubMed Clinical Oncology", config: null },
      fetched_at: "2026-12-08T06:00:00.000Z",
      source_published_at: "2026-12-06T00:00:00.000Z",
      vet_attempts: 0,
    },
  ]);

  const req = new Request("https://example.supabase.co/functions/v1/vet-candidates", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Chairside-Cron-Secret": "test-secret",
    },
    body: JSON.stringify({ batch_size: 20 }),
  });

  const res = await handleRequest(req, {
    cronSecret: "test-secret",
    supabase: mockDb.client,
    skipExternalIntegrityChecks: true,
    llmPaidZeroRetention: false,
    callModel: () => {
      modelCalls += 1;
      throw new Error("Gemini must NOT be called for closed-access candidate without CT.gov results");
    },
  });

  assertEquals(res.status, 200, "HTTP 200");
  assertEquals(modelCalls, 0, "zero Gemini API calls spent");
  assert(
    mockDb.selectQueries[0].includes("limit=60") &&
      mockDb.selectQueries[0].includes("order=fetched_at.asc"),
    `batch_size 20 clamped to MAX_CANDIDATES_PER_RUN (${MAX_CANDIDATES_PER_RUN}) yields fetchWindow limit=60, got ${mockDb.selectQueries[0]}`,
  );

  const payload = await res.json() as Record<string, unknown>;
  assertEquals(payload.quarantined, 1, "1 story quarantined");
  assertEquals(payload.inReview, 0, "0 stories in_review");

  assertEquals(
    mockDb.upserts.length,
    0,
    "closed-access manual draft must NOT pollute public.stories",
  );

  assertEquals(mockDb.inserts.length, 1, "audit log recorded");
  const auditRow = mockDb.inserts[0].row;
  assertEquals(auditRow.story_id, null, "audit log story_id is null");
  assertEquals(
    auditRow.hard_fail_reasons,
    [FREE_TIER_MANUAL_DRAFT_REASON],
    "exact free_tier_closed_access_manual_draft hard_fail_reason",
  );
  const rawAuditOut = auditRow.raw_llm_json as Record<string, unknown>;
  assertEquals(rawAuditOut.cancer_tag, "Breast", "heuristic cancer_tag preserved in audit log");
  assert(
    String(rawAuditOut.layer1).includes("[Manual draft required]"),
    "placeholder note recorded in audit log",
  );
  assert(
    String(rawAuditOut.study_context).includes("PMID 40998877") &&
      String(rawAuditOut.study_context).includes("DOI 10.1200/JCO.2026.998877"),
    "study_context metadata preserved in audit log",
  );

  assertEquals(mockDb.updates.length, 1, "raw_candidates marked processed");
  assertEquals(
    mockDb.updates[0].patch.ingest_status,
    "vetted_fail",
    "raw_candidates ingest_status vetted_fail",
  );
  assertEquals(
    mockDb.updates[0].patch.status,
    "quarantined_auto",
    "raw_candidates status quarantined_auto",
  );
});

Deno.test("vet-candidates allows restricted raw_text when LLM_PAID_ZERO_RETENTION is true", async () => {
  let receivedRaw = "";
  const outcome = await vetCandidate(
    {
      id: "cand-paid-zdr",
      title: "Phase III trial in 300 prostate cancer patients",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/40555666/",
      raw_text: "Phase III trial enrolled 300 patients. Median overall survival was 31.2 months vs 24.0 months (HR 0.74). Daily oral pill caused mild fatigue.",
      license_tier: "restricted",
    },
    {
      skipExternalIntegrityChecks: true,
      llmPaidZeroRetention: true,
      callModel: (_cand, promptInput) => {
        receivedRaw = promptInput.raw_text;
        return Promise.resolve({
          headline: "Oral hormone therapy extended survival in advanced prostate cancer study",
          badge: "Phase III Trial · Prostate Cancer",
          layer1:
            "In a Phase 3 study of 300 patients, daily oral therapy extended median overall survival to 31.2 months compared with 24.0 months (HR 0.74).",
          layer2: "Patients took a daily oral pill. Mild fatigue was the most common side effect.",
          study_context:
            "Study context and limits: Phase 3 trial in 300 patients; median overall survival 31.2 vs 24.0 months (HR 0.74).",
          primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40555666/",
          cancer_tag: "Prostate",
          evidence_stage: "phase_3_trial",
          jurisdiction: "GLOBAL_TRIAL",
          approval_pathway: "not_applicable",
          is_supportive_care: false,
          evidence_stage_score: 23,
          human_relevance_score: 22,
          readability_score: 21,
          constructive_hope_score: 22,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          reasoning: "Paid ZDR enabled full abstract vetting.",
        });
      },
    },
  );

  assert(receivedRaw.includes("31.2 months"), "raw_text passed when paid ZDR is true");
  assertEquals(outcome.status, "in_review", "passes to in_review under paid ZDR");
});

Deno.test("vet-candidates prioritizes public_domain FDA items ahead of open_access without SQL limit starvation and keeps $0 manual drafts off the LLM budget", async () => {
  const pendingCandidates = [
    // 5 earlier open_access items
    ...Array.from({ length: 5 }, (_, idx) => ({
      id: `oa-${idx + 1}`,
      title: `Open access Phase III lung cancer study ${idx + 1}`,
      external_url: `https://pmc.ncbi.nlm.nih.gov/articles/PMC99000${idx + 1}/`,
      raw_text:
        "Phase III randomized trial enrolled 400 patients. Median overall survival was 24.0 months vs 16.0 months (HR 0.68). Daily oral pill caused mild fatigue.",
      license_tier: "open_access",
      raw_text_purge_after: null,
      fetched_at: `2026-12-08T01:0${idx}:00.000Z`,
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    })),
    // 4 restricted items without NCT outcomes ($0 deterministic manual-draft fast path)
    ...Array.from({ length: 4 }, (_, idx) => ({
      id: `restricted-${idx + 1}`,
      title: `Closed-access breast cancer trial ${idx + 1}`,
      external_url: `https://pubmed.ncbi.nlm.nih.gov/4100000${idx + 1}/`,
      raw_text: "Journal: J Clin Oncol | Closed-access publisher abstract.",
      license_tier: "restricted",
      raw_text_purge_after: "2026-12-22T00:00:00.000Z",
      fetched_at: `2026-12-08T02:0${idx}:00.000Z`,
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    })),
    // 2 later public_domain FDA items (must be vetted FIRST ahead of open_access!)
    {
      id: "fda-1",
      title: "FDA approves targeted therapy alpha for lung cancer",
      external_url: "https://www.fda.gov/drugs/cancer-approvals/alpha-lung",
      raw_text:
        "Phase III randomized trial enrolled 400 patients. Median overall survival was 24.0 months vs 16.0 months (HR 0.68). Daily oral pill caused mild fatigue.",
      license_tier: "public_domain",
      raw_text_purge_after: null,
      fetched_at: "2026-12-08T03:00:00.000Z",
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "fda-2",
      title: "FDA approves targeted therapy beta for lung cancer",
      external_url: "https://www.fda.gov/drugs/cancer-approvals/beta-lung",
      raw_text:
        "Phase III randomized trial enrolled 400 patients. Median overall survival was 24.0 months vs 16.0 months (HR 0.68). Daily oral pill caused mild fatigue.",
      license_tier: "public_domain",
      raw_text_purge_after: null,
      fetched_at: "2026-12-08T03:05:00.000Z",
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
  ];

  const mockDb = createMockSupabase(pendingCandidates);
  const llmCalledIds: string[] = [];

  const req = new Request("https://example.supabase.co/functions/v1/vet-candidates", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Chairside-Cron-Secret": "test-secret",
    },
    body: JSON.stringify({ batch_size: 4 }),
  });

  const res = await handleRequest(req, {
    cronSecret: "test-secret",
    supabase: mockDb.client,
    skipExternalIntegrityChecks: true,
    llmPaidZeroRetention: false,
    callModel: (cand) => {
      llmCalledIds.push(cand.id);
      return Promise.resolve({
        headline: "Daily oral targeted therapy extended survival in lung cancer study",
        badge: "Phase III Trial \u00B7 Lung Cancer",
        layer1:
          "In a Phase 3 study of 400 patients, daily oral therapy extended median overall survival to 24.0 months compared with 16.0 months (HR 0.68).",
        layer2: "Patients took a daily oral pill. Mild fatigue was the most common side effect.",
        study_context:
          "Study context and limits: Phase 3 trial in 400 patients; median overall survival 24.0 vs 16.0 months (HR 0.68).",
        primary_source_url: cand.external_url,
        cancer_tag: "Lung",
        evidence_stage: "phase_3_trial",
        jurisdiction: cand.id.startsWith("fda-") ? "US_FDA" : "GLOBAL_TRIAL",
        approval_pathway: cand.id.startsWith("fda-") ? "regular" : "not_applicable",
        is_supportive_care: false,
        evidence_stage_score: 23,
        human_relevance_score: 22,
        readability_score: 21,
        constructive_hope_score: 22,
        hard_fail_triggered: false,
        hard_fail_reasons: [],
        reasoning: "Clinically meaningful survival gain.",
      });
    },
  });

  assertEquals(res.status, 200, "HTTP 200");
  assert(
    mockDb.selectQueries[0].includes("order=fetched_at.asc&limit=48") &&
      !mockDb.selectQueries[0].includes("order=license_tier.asc"),
    `expected wider fetchWindow ordered by fetched_at.asc, got ${mockDb.selectQueries[0]}`,
  );

  // 2 public_domain FDA items vetted FIRST, then first 2 open_access items (exact 4 LLM calls)
  assertEquals(
    llmCalledIds,
    ["fda-1", "fda-2", "oa-1", "oa-2"],
    "FDA public_domain items vetted ahead of open_access and LLM calls capped at batch_size=4",
  );

  const payload = await res.json() as {
    processed: number;
    inReview: number;
    quarantined: number;
    results: Array<{ candidateId: string; status: string }>;
  };
  // 4 LLM-vetted (in_review) + 4 $0 deterministic manual drafts (quarantined_auto) = 8 processed
  assertEquals(payload.inReview, 4, "all 4 LLM budget slots produced in_review stories");
  assertEquals(payload.quarantined, 4, "all 4 $0 manual-draft items processed without consuming LLM budget");
  assertEquals(payload.processed, 8, "8 total candidates processed within maxTotalProcessed=12");
  assertEquals(
    payload.results.map((r) => r.candidateId),
    [
      "fda-1",
      "fda-2",
      "oa-1",
      "oa-2",
      "restricted-1",
      "restricted-2",
      "restricted-3",
      "restricted-4",
    ],
    "remaining 3 open_access items (oa-3..oa-5) skipped cleanly without DB updates",
  );
  assertEquals(
    mockDb.updates.some((u) =>
      u.filter.includes("oa-3") || u.filter.includes("oa-4") || u.filter.includes("oa-5")
    ),
    false,
    "unvetted open_access items left untouched in pending_vet",
  );
});

Deno.test("vet-candidates normalizeLlmDraftTypography + published_at grounding pass clean LLM drafts to in_review", async () => {
  const normalized = normalizeLlmDraftTypography({
    headline: "Oral therapy\u2014tested in 2026\u2014slowed lung cancer\u2019s growth!",
    badge: "Phase\u00A0III Trial \u00B7 Lung\u2013Cancer",
    layer1: "\u201CPatients lived longer,\u201D researchers noted! Survival reached 24.5\u201326.0 months.",
    layer2: "Taken once\u2032 daily\u2033 with \u22122 grade toxicity.! Follow-up continued.",
    study_context: "Study context and limits: Published in 2026.! HR 0.68.",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/45000001/",
    cancer_tag: "Lung",
    evidence_stage: "phase_3_trial",
    jurisdiction: "GLOBAL_TRIAL",
    approval_pathway: "not_applicable",
    is_supportive_care: false,
    evidence_stage_score: 22,
    human_relevance_score: 21,
    readability_score: 21,
    constructive_hope_score: 21,
    hard_fail_triggered: false,
    hard_fail_reasons: [],
    reasoning: "Strong trial.",
  });

  assertEquals(
    normalized.headline,
    "Oral therapy - tested in 2026 - slowed lung cancer's growth.",
    "em dashes, curly apostrophe, and exclamation normalized in headline",
  );
  assertEquals(
    normalized.badge,
    "Phase III Trial \u00B7 Lung-Cancer",
    "NBSP and en dash normalized in badge",
  );
  assertEquals(
    normalized.layer1,
    '"Patients lived longer," researchers noted. Survival reached 24.5-26.0 months.',
    "curly quotes, exclamation, and en dash normalized in layer1",
  );
  assertEquals(
    normalized.layer2,
    "Taken once' daily\" with -2 grade toxicity. Follow-up continued.",
    "prime, double-prime, minus sign, and .! normalized in layer2",
  );
  assertEquals(
    normalized.study_context,
    "Study context and limits: Published in 2026. HR 0.68.",
    ".! normalized in study_context",
  );

  const outcome = await vetCandidate(
    {
      id: "cand-typo-year",
      title: "Phase III trial in lung cancer",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/45000002/",
      raw_text:
        "Randomized Phase III study enrolled 400 patients. Median overall survival was 24.0 months vs 16.0 months (HR 0.68). Oral tablet caused fatigue.",
      license_tier: "open_access",
      source_published_at: "2026-12-03T00:00:00.000Z",
    },
    {
      skipExternalIntegrityChecks: true,
      callModel: () =>
        Promise.resolve({
          headline:
            "Oral therapy\u2014reported in 2026\u2014extended lung cancer survival!",
          badge: "Phase\u00A0III Trial \u00B7 Lung Cancer",
          layer1:
            "\u201CIn 400 patients,\u201D median survival reached 24.0\u201324.0 months compared with 16.0 months (HR 0.68)!",
          layer2:
            "Patients took daily tablets\u2019 once each day. Fatigue was the main side effect.",
          study_context:
            "Study context and limits: Published in 2026; Phase 3 trial in 400 patients (24.0 vs 16.0 months, HR 0.68).",
          primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/45000002/",
          cancer_tag: "Lung",
          evidence_stage: "phase_3_trial",
          jurisdiction: "GLOBAL_TRIAL",
          approval_pathway: "not_applicable",
          is_supportive_care: false,
          evidence_stage_score: 23,
          human_relevance_score: 22,
          readability_score: 21,
          constructive_hope_score: 21,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          reasoning: "Strong overall survival gain.",
        }),
    },
  );

  assertEquals(
    outcome.status,
    "in_review",
    `Expected in_review after typography normalization & 2026 grounding, got errors: ${outcome.validatorErrors.join(", ")}`,
  );
  assertEquals(outcome.validatorErrors.length, 0, "no validator errors");
});

Deno.test("vet-candidates upserts high-score post_validator quarantines to stories while keeping low-score/hard-fail/pre-LLM rejects out of stories", async () => {
  const candidates = [
    {
      id: "cand-high-score-validator-quar",
      title: "High-score Phase III trial in lung cancer",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC8800001/",
      raw_text: "Phase III trial in 400 patients. Median OS 24.0 vs 16.0 months.",
      license_tier: "open_access",
      raw_text_purge_after: null,
      fetched_at: "2026-12-08T01:00:00.000Z",
      vet_attempts: 0,
    },
    {
      id: "cand-low-score-reject",
      title: "Low-score Phase I case series",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC8800002/",
      raw_text: "Small Phase I series in 12 patients.",
      license_tier: "open_access",
      raw_text_purge_after: null,
      fetched_at: "2026-12-08T02:00:00.000Z",
      vet_attempts: 0,
    },
    {
      id: "cand-llm-hard-fail",
      title: "Preclinical mouse study",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC8800003/",
      raw_text: "Xenograft mouse model study.",
      license_tier: "open_access",
      raw_text_purge_after: null,
      fetched_at: "2026-12-08T03:00:00.000Z",
      vet_attempts: 0,
    },
    {
      id: "cand-prellm-retracted",
      title: "Retracted Phase III study",
      external_url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC8800004/",
      raw_text: "DOI: 10.1000/retracted.paper Phase III trial in 300 patients.",
      license_tier: "open_access",
      raw_text_purge_after: null,
      extracted_ids: { doi: "10.1000/retracted.paper" },
      fetched_at: "2026-12-08T04:00:00.000Z",
      vet_attempts: 0,
    },
  ];

  const mockDb = createMockSupabase(candidates);

  const req = new Request("https://example.supabase.co/functions/v1/vet-candidates", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Chairside-Cron-Secret": "test-secret",
    },
    body: JSON.stringify({ batch_size: 4 }),
  });

  const res = await handleRequest(req, {
    cronSecret: "test-secret",
    supabase: mockDb.client,
    skipExternalIntegrityChecks: false,
    fetchImpl: (input) => {
      const u = String(input);
      if (u.includes("api.crossref.org/works/10.1000%2Fretracted.paper")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({
              message: {
                "updated-by": [{ type: "retraction", DOI: "10.1000/retract" }],
              },
            }),
            { status: 200 },
          ),
        );
      }
      return Promise.resolve(new Response(JSON.stringify({ message: {} }), { status: 200 }));
    },
    callModel: (cand) => {
      if (cand.id === "cand-high-score-validator-quar") {
        // Passes rubric (>= 76, 15/18, hard_fail_triggered=false) but fails post_validator (ungrounded 99%)
        return Promise.resolve({
          headline: "High-score therapy with minor ungrounded percentage",
          badge: "Phase III Trial \u00B7 Lung Cancer",
          layer1: "In 400 patients, response rate reached 99% and OS was 24.0 vs 16.0 months.",
          layer2: "Given as a daily oral tablet.",
          study_context: "Study context and limits: Phase 3 study in 400 patients.",
          primary_source_url: cand.external_url,
          cancer_tag: "Lung",
          evidence_stage: "phase_3_trial",
          jurisdiction: "GLOBAL_TRIAL",
          approval_pathway: "not_applicable",
          is_supportive_care: false,
          evidence_stage_score: 22,
          human_relevance_score: 20,
          readability_score: 20,
          constructive_hope_score: 20,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          reasoning: "Strong trial but cited 99% from supplement.",
        });
      }
      if (cand.id === "cand-low-score-reject") {
        return Promise.resolve({
          headline: "Early phase case series",
          badge: "Phase I Trial \u00B7 Other & Multi-Cancer",
          layer1: "Observed 12 patients.",
          layer2: "Experimental infusion.",
          study_context: "Study context and limits: 12 patients.",
          primary_source_url: cand.external_url,
          cancer_tag: "Other & Multi-Cancer",
          evidence_stage: "phase_1_trial",
          jurisdiction: "GLOBAL_TRIAL",
          approval_pathway: "not_applicable",
          is_supportive_care: false,
          evidence_stage_score: 10,
          human_relevance_score: 12,
          readability_score: 18,
          constructive_hope_score: 12,
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          reasoning: "Too early and small.",
        });
      }
      return Promise.resolve({
        headline: "Preclinical mouse xenograft model",
        badge: "Other",
        layer1: "Tested in mice.",
        layer2: "Not tested in humans.",
        study_context: "Study context and limits: Preclinical.",
        primary_source_url: cand.external_url,
        cancer_tag: "Other & Multi-Cancer",
        evidence_stage: "phase_1_trial",
        jurisdiction: "GLOBAL_TRIAL",
        approval_pathway: "not_applicable",
        is_supportive_care: false,
        evidence_stage_score: 5,
        human_relevance_score: 5,
        readability_score: 18,
        constructive_hope_score: 5,
        hard_fail_triggered: true,
        hard_fail_reasons: ["preclinical_animal_study"],
        reasoning: "Preclinical xenograft work.",
      });
    },
  });

  assertEquals(res.status, 200, "HTTP 200");
  const body = await res.json() as { processed: number; quarantined: number };
  assertEquals(body.processed, 4, "all 4 candidates processed");
  assertEquals(body.quarantined, 4, "all 4 quarantined");

  // ONLY the high-score gatePassed=true candidate is upserted into public.stories!
  assertEquals(mockDb.upserts.length, 1, "only 1 high-score candidate upserted to stories");
  assertEquals(
    mockDb.upserts[0].row.raw_candidate_id,
    "cand-high-score-validator-quar",
    "high-score validator-quarantined candidate persisted for editor rescue",
  );
  assertEquals(
    mockDb.upserts[0].row.status,
    "quarantined_auto",
    "high-score validator-quarantined story keeps quarantined_auto status",
  );

  // All 4 still get audit logs and raw_candidates marked vetted_fail/quarantined_auto
  assertEquals(mockDb.inserts.length, 4, "4 audit logs inserted");
  const auditByCand = new Map(
    mockDb.inserts.map((i) => [String(i.row.raw_candidate_id), i.row]),
  );
  assertEquals(
    auditByCand.get("cand-high-score-validator-quar")?.story_id,
    "story-1",
    "high-score candidate audit links to upserted story",
  );
  assertEquals(
    auditByCand.get("cand-low-score-reject")?.story_id,
    null,
    "low-score reject has story_id=null",
  );
  assertEquals(
    auditByCand.get("cand-llm-hard-fail")?.story_id,
    null,
    "LLM hard-fail has story_id=null",
  );
  assertEquals(
    auditByCand.get("cand-prellm-retracted")?.story_id,
    null,
    "pre-LLM retraction hard-fail has story_id=null",
  );

  assertEquals(mockDb.updates.length, 4, "all 4 raw_candidates marked processed");
  for (const upd of mockDb.updates) {
    assertEquals(upd.patch.ingest_status, "vetted_fail", `${upd.filter} vetted_fail`);
    assertEquals(upd.patch.status, "quarantined_auto", `${upd.filter} quarantined_auto`);
  }
});


