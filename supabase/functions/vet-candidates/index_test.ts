import {
  DEFAULT_BATCH_SIZE,
  DEFAULT_LLM_MODEL,
  DEFAULT_LLM_PACE_DELAY_MS,
  handleRequest,
  resolveGeminiEndpointUrl,
  resolvePaceDelayMs,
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
  const upserts: unknown[] = [];
  const inserts: unknown[] = [];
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
      return Promise.resolve([{ id: "story-1" }]);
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

Deno.test("vet-candidates defaults target gemini-3.5-flash-lite, batch_size 4, and test-safe pacing", () => {
  assertEquals(DEFAULT_LLM_MODEL, "gemini-3.5-flash-lite", "default model");
  assertEquals(DEFAULT_BATCH_SIZE, 4, "default batch size");
  assertEquals(DEFAULT_LLM_PACE_DELAY_MS, 12000, "default pace delay");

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
      vet_attempts: 2,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-2",
      title: "Second Trial",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/23456789/",
      raw_text: "Human Phase II randomized trial with 120 patients.",
      vet_attempts: 1,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-3",
      title: "Third Trial",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/34567890/",
      raw_text: "Human Phase II randomized trial with 90 patients.",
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
      mockDb.selectQueries[0].includes("limit=4"),
    `expected default limit=4 query, got ${mockDb.selectQueries.join(", ")}`,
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
      vet_attempts: 0,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-b",
      title: "Second Candidate",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/22222222/",
      raw_text: "Human Phase III randomized trial with 300 patients.",
      vet_attempts: 2,
      ingest_status: "pending_vet",
      status: "pending_vet",
    },
    {
      id: "cand-c",
      title: "Third Candidate",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/33333333/",
      raw_text: "Human Phase III randomized trial with 400 patients.",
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
      mockDb.selectQueries[0].includes("limit=4"),
    `expected limit=4 query, got ${mockDb.selectQueries.join(", ")}`,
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
