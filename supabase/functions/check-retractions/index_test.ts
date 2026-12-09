import {
  assert,
  assertEquals,
  assertStringIncludes,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import type { SupabaseAdminClient } from "../_shared/supabase_client.ts";
import {
  checkFdaShortageResolution,
  checkUrlHttpsLiveness,
  FDA_SHORTAGE_RESOLVED_NOTE,
  handleRequest,
  parseFdaShortageUrl,
  sweepPublishedStory,
} from "./index.ts";

Deno.test("check-retractions parses accessdata.fda.gov shortage URLs and probes them cleanly with plain GET", async () => {
  const activeUrl =
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Cisplatin%20Injection&st=c&tab=tabs-1";
  const resolvedUrl =
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Carboplatin%20Injection&st=r&tab=tabs-1";

  const parsedActive = parseFdaShortageUrl(activeUrl);
  assertEquals(parsedActive.isShortageUrl, true);
  assertEquals(parsedActive.genericName, "Cisplatin Injection");
  assertEquals(parsedActive.isActive, true);
  assertEquals(parsedActive.statusCode, "c");

  const parsedResolved = parseFdaShortageUrl(resolvedUrl);
  assertEquals(parsedResolved.isShortageUrl, true);
  assertEquals(parsedResolved.genericName, "Carboplatin Injection");
  assertEquals(parsedResolved.isActive, false);
  assertEquals(parsedResolved.statusCode, "r");

  assertEquals(
    parseFdaShortageUrl("https://www.fda.gov/drugs/example").isShortageUrl,
    false,
  );

  const seenCalls: Array<{ method: string; hasRange: boolean }> = [];
  const liveness = await checkUrlHttpsLiveness(activeUrl, (_input, init) => {
    const method = (init?.method ?? "GET").toUpperCase();
    const headers = new Headers(init?.headers);
    seenCalls.push({ method, hasRange: headers.has("range") });
    if (method === "HEAD") {
      return Promise.resolve(new Response(null, { status: 404 }));
    }
    return Promise.resolve(new Response("<html>Shortage details</html>", { status: 200 }));
  });

  assertEquals(liveness.alive, true);
  assertEquals(liveness.compromised, false);
  assertEquals(liveness.statusCode, 200);
  assertEquals(seenCalls, [{ method: "GET", hasRange: false }]);
});

Deno.test("check-retractions flags active accessdata.fda.gov shortage when openFDA reports all latest entries Resolved, spares Current/st=r/network errors", async () => {
  const activeCisplatinUrl =
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Cisplatin%20Injection&st=c&tab=tabs-1";
  const activeMethotrexateUrl =
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Methotrexate%20Sodium&st=c&tab=tabs-1";
  const resolvedCarboplatinUrl =
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Carboplatin%20Injection&st=r&tab=tabs-1";
  const activeNetworkErrUrl =
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Fluorouracil%20Injection&st=c&tab=tabs-1";

  const queriedUrls: string[] = [];

  const mockFetch: typeof fetch = (input) => {
    const url = String(input);
    queriedUrls.push(url);
    if (url.includes("withdrawn-cancer-accelerated-approvals")) {
      return Promise.resolve(new Response("<table></table>", { status: 200 }));
    }
    if (url.includes("api.fda.gov/drug/shortages.json")) {
      const parsed = new URL(url);
      const search = parsed.searchParams.get("search") ?? "";
      assertEquals(parsed.searchParams.get("sort"), "update_date:desc");
      assertEquals(parsed.searchParams.get("limit"), "5");

      if (search.includes("Cisplatin Injection")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({
              results: [
                { generic_name: "Cisplatin Injection", status: "Resolved", update_date: "12/05/2026" },
                { generic_name: "Cisplatin Injection", status: "Resolved", update_date: "12/01/2026" },
              ],
            }),
            { status: 200, headers: { "Content-Type": "application/json" } },
          ),
        );
      }
      if (search.includes("Methotrexate Sodium")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({
              results: [
                { generic_name: "Methotrexate Sodium", status: "Resolved", update_date: "12/05/2026" },
                { generic_name: "Methotrexate Sodium", status: "Current", update_date: "12/04/2026" },
              ],
            }),
            { status: 200, headers: { "Content-Type": "application/json" } },
          ),
        );
      }
      if (search.includes("Fluorouracil Injection")) {
        return Promise.reject(new Error("Simulated openFDA timeout"));
      }
    }
    return Promise.resolve(new Response("<html>ok</html>", { status: 200 }));
  };

  // Direct unit checks
  const resolvedRes = await checkFdaShortageResolution(activeCisplatinUrl, mockFetch);
  assertEquals(resolvedRes.checked, true);
  assertEquals(resolvedRes.resolved, true);
  assertEquals(resolvedRes.diagnosticNote, FDA_SHORTAGE_RESOLVED_NOTE);
  assert(resolvedRes.warnings.includes(FDA_SHORTAGE_RESOLVED_NOTE));

  const stillCurrentRes = await checkFdaShortageResolution(activeMethotrexateUrl, mockFetch);
  assertEquals(stillCurrentRes.checked, true);
  assertEquals(stillCurrentRes.resolved, false);
  assertEquals(stillCurrentRes.reasons.length, 0);

  const alreadyResolvedStory = await checkFdaShortageResolution(resolvedCarboplatinUrl, mockFetch);
  assertEquals(alreadyResolvedStory.checked, false);
  assertEquals(alreadyResolvedStory.resolved, false);

  const netErrRes = await checkFdaShortageResolution(activeNetworkErrUrl, mockFetch);
  assertEquals(netErrRes.checked, true);
  assertEquals(netErrRes.resolved, false);
  assertEquals(netErrRes.reasons.length, 0);
  assert(netErrRes.warnings.some((w) => w.includes("openfda_shortage_lookup_failed")));

  // Full handleRequest sweep verifies DB flag + audit diagnostic note
  const storyUpdates: Array<{ query: string; patch: Record<string, unknown> }> = [];
  const auditInserts: Array<Record<string, unknown>> = [];

  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select: <T>(table: string) => {
      if (table === "stories") {
        return Promise.resolve([
          {
            id: "story-shortage-resolved",
            raw_candidate_id: "cand-shortage-1",
            headline: "FDA active drug shortage update for oncology drug Cisplatin Injection",
            primary_source_url: activeCisplatinUrl,
            retraction_status: "clear",
          },
          {
            id: "story-shortage-current",
            raw_candidate_id: "cand-shortage-2",
            headline: "FDA active drug shortage update for oncology drug Methotrexate Sodium",
            primary_source_url: activeMethotrexateUrl,
            retraction_status: "clear",
          },
          {
            id: "story-shortage-already-resolved",
            raw_candidate_id: "cand-shortage-3",
            headline: "FDA drug shortage resolved for oncology drug Carboplatin Injection",
            primary_source_url: resolvedCarboplatinUrl,
            retraction_status: "clear",
          },
          {
            id: "story-shortage-neterr",
            raw_candidate_id: "cand-shortage-4",
            headline: "FDA active drug shortage update for oncology drug Fluorouracil Injection",
            primary_source_url: activeNetworkErrUrl,
            retraction_status: "clear",
          },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    update: <T>(_table: string, query: string, patch: Record<string, unknown>) => {
      storyUpdates.push({ query, patch });
      return Promise.resolve([] as T[]);
    },
    insert: <T>(_table: string, row: Record<string, unknown>) => {
      auditInserts.push(row);
      return Promise.resolve([] as T[]);
    },
    upsert: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const sweepRes = await handleRequest(
    new Request("https://edge.local/check-retractions", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      fetchImpl: mockFetch,
    },
  );

  assertEquals(sweepRes.status, 200);
  const body = await sweepRes.json();
  assertEquals(body.swept, 4);
  assertEquals(body.flagged, 1);
  assertEquals(body.clear, 3);

  const flaggedUpdate = storyUpdates.find((u) =>
    u.query.includes("story-shortage-resolved")
  );
  assert(flaggedUpdate !== undefined);
  assertEquals(flaggedUpdate.patch.retraction_status, "flagged");

  assertEquals(auditInserts.length, 1);
  const audit = auditInserts[0];
  assertEquals(audit.story_id, "story-shortage-resolved");
  assert(
    (audit.validator_warnings as string[]).includes(FDA_SHORTAGE_RESOLVED_NOTE),
  );
  assertStringIncludes(
    String((audit.raw_llm_json as { reasoning?: string }).reasoning ?? ""),
    FDA_SHORTAGE_RESOLVED_NOTE,
  );

  // Verify sweepPublishedStory also returns the diagnostic note directly
  const single = await sweepPublishedStory(
    {
      id: "story-single",
      headline: "Cisplatin active shortage",
      primary_source_url: activeCisplatinUrl,
      retraction_status: "clear",
    },
    mockFetch,
  );
  assertEquals(single.compromised, true);
  assertEquals(single.diagnosticNotes, [FDA_SHORTAGE_RESOLVED_NOTE]);
});
