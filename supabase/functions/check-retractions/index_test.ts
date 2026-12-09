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
  FDA_WITHDRAWN_ACCELERATED_APPROVALS_URL,
  fetchFdaWithdrawnApprovals,
  handleRequest,
  parseFdaShortageUrl,
  parseFdaWithdrawnApprovalsHtml,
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
      return Promise.resolve(
        new Response(
          "<table><tr><td>Melphalan flufenamide</td><td>Multiple myeloma</td><td>02/26/2021</td><td>02/23/2024</td></tr></table>",
          { status: 200, headers: { "Content-Type": "text/html" } },
        ),
      );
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

Deno.test("check-retractions Item #3 fixes FDA URL, upgrades fda.gov http->https redirect, parses col-4 withdrawal date & archive links, and fails loudly HTTP 502 without advancing checked_at", async () => {
  assertEquals(
    FDA_WITHDRAWN_ACCELERATED_APPROVALS_URL,
    "https://www.fda.gov/drugs/cancer-approvals/withdrawn-cancer-accelerated-approvals",
  );

  const sample4ColHtml = `
    <table>
      <tr>
        <th>Drug Name</th>
        <th>Accelerated Approval (AA) Indication</th>
        <th>Accelerated Approval Date</th>
        <th>Withdrawal Date</th>
      </tr>
      <tr>
        <td>Tazemetostat (Tazverik)</td>
        <td>Relapsed follicular lymphoma</td>
        <td>01/23/2020</td>
        <td><a href="https://wayback.archive-it.org/7993/202501/https:/www.fda.gov/drugs/resources-information-approved-drugs/fda-grants-accelerated-approval-tazemetostat">07/15/2024</a></td>
      </tr>
    </table>
  `;

  // 1) Parse column 4 Withdrawal Date (not column 3) and unwrap archive-it URL
  const parsed = parseFdaWithdrawnApprovalsHtml(sample4ColHtml);
  assertEquals(parsed.length, 1);
  assertEquals(parsed[0].withdrawnDate, "07/15/2024");
  assert(
    parsed[0].urls.includes(
      "https://www.fda.gov/drugs/resources-information-approved-drugs/fda-grants-accelerated-approval-tazemetostat",
    ),
  );

  // 2) Same-host http://www.fda.gov redirect upgrade succeeds for withdrawn table
  let redirectHop = 0;
  const fdaFetch = await fetchFdaWithdrawnApprovals((input) => {
    const u = String(input);
    redirectHop += 1;
    if (redirectHop === 1) {
      assertEquals(u, FDA_WITHDRAWN_ACCELERATED_APPROVALS_URL);
      return Promise.resolve(
        new Response(null, {
          status: 302,
          headers: {
            Location: "http://www.fda.gov/drugs/cancer-approvals/withdrawn-cancer-accelerated-approvals-live",
          },
        }),
      );
    }
    assert(u.startsWith("https://www.fda.gov/"));
    return Promise.resolve(
      new Response(sample4ColHtml, { status: 200, headers: { "Content-Type": "text/html" } }),
    );
  });
  assertEquals(fdaFetch.ok, true);
  assertEquals(fdaFetch.entries.length, 1);

  // 3) Empty/broken FDA table returns HTTP 502 degraded & spares retraction_checked_at on accelerated FDA stories
  const storyUpdates: Array<{ query: string; patch: Record<string, unknown> }> = [];
  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select: <T>(table: string) => {
      if (table === "stories") {
        return Promise.resolve([
          {
            id: "fda-accel-story",
            headline: "FDA grants accelerated approval to therapy for myeloma",
            primary_source_url: "https://www.fda.gov/drugs/cancer-approvals/example-accel",
            jurisdiction: "US_FDA",
            approval_pathway: "accelerated",
            retraction_status: "clear",
          },
          {
            id: "pubmed-global-story",
            headline: "Phase III trial improves lung cancer survival",
            primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/48000001/",
            jurisdiction: "GLOBAL_TRIAL",
            approval_pathway: "not_applicable",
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
    insert: <T>() => Promise.resolve([] as T[]),
    upsert: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const degradedRes = await handleRequest(
    new Request("https://edge.local/check-retractions", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("withdrawn-cancer-accelerated-approvals")) {
          return Promise.resolve(new Response("Not found", { status: 404 }));
        }
        return Promise.resolve(new Response("ok", { status: 200 }));
      },
    },
  );
  assertEquals(degradedRes.status, 502);
  const body = await degradedRes.json() as {
    status: string;
    degraded: boolean;
    channelFailures: string[];
    skippedUnchecked: number;
    clear: number;
  };
  assertEquals(body.status, "degraded");
  assertEquals(body.degraded, true);
  assertEquals(body.skippedUnchecked, 1, "accelerated US_FDA story left unchecked");
  assertEquals(body.clear, 1, "unrelated PubMed story marked checked");
  assert(body.channelFailures.some((f) => f.includes("404")));
  assertEquals(storyUpdates.length, 1);
  assert(storyUpdates[0].query.includes("pubmed-global-story"));
});

Deno.test("check-retractions Pass 6 sends updated FDA headers, retries once on HTTP 401 and succeeds, and returns 502 degraded on double 401", async () => {
  const sampleHtml = `
    <table>
      <tr><th>Drug Name</th><th>Indication</th><th>AA Date</th><th>Withdrawal Date</th></tr>
      <tr>
        <td>Belantamab mafodotin</td>
        <td>Relapsed multiple myeloma</td>
        <td>08/05/2020</td>
        <td><a href="https://www.fda.gov/drugs/resources-information-approved-drugs/blenrep">02/06/2023</a></td>
      </tr>
    </table>
  `;

  let attempts = 0;
  const capturedHeaders: Array<{ acceptLang: string | null; cacheCtrl: string | null; ua: string | null }> = [];
  const retryOk = await fetchFdaWithdrawnApprovals((_input, init) => {
    attempts += 1;
    const h = new Headers(init?.headers);
    capturedHeaders.push({
      acceptLang: h.get("accept-language"),
      cacheCtrl: h.get("cache-control"),
      ua: h.get("user-agent"),
    });
    if (attempts === 1) {
      return Promise.resolve(new Response("Access Denied", { status: 401 }));
    }
    return Promise.resolve(
      new Response(sampleHtml, { status: 200, headers: { "Content-Type": "text/html" } }),
    );
  });

  assertEquals(attempts, 2);
  assertEquals(retryOk.ok, true);
  assertEquals(retryOk.entries.length, 1);
  assertEquals(capturedHeaders[0].acceptLang, "en-US,en;q=0.9");
  assertEquals(capturedHeaders[0].cacheCtrl, "no-cache");
  assertStringIncludes(capturedHeaders[0].ua ?? "", "Mozilla/5.0 (compatible; ChairsideEditorial/1.0");

  // Double 401 must still fail with fda_withdrawn_table_http_401 and HTTP 502 degraded
  let failAttempts = 0;
  const double401 = await fetchFdaWithdrawnApprovals(() => {
    failAttempts += 1;
    return Promise.resolve(new Response("Unauthorized", { status: 401 }));
  });
  assertEquals(failAttempts, 2);
  assertEquals(double401.ok, false);
  assertEquals(double401.error, "fda_withdrawn_table_http_401");

  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select: <T>() => Promise.resolve([] as T[]),
    update: <T>() => Promise.resolve([] as T[]),
    insert: <T>() => Promise.resolve([] as T[]),
    upsert: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const degradedRes = await handleRequest(
    new Request("https://edge.local/check-retractions", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      fetchImpl: () => Promise.resolve(new Response("Unauthorized", { status: 401 })),
    },
  );
  assertEquals(degradedRes.status, 502);
  const body = await degradedRes.json() as {
    status: string;
    degraded: boolean;
    channelFailures: string[];
  };
  assertEquals(body.status, "degraded");
  assertEquals(body.degraded, true);
  assert(body.channelFailures.includes("fda_withdrawn_table_http_401"));
});

