// Edge Function integration tests for ingest-feeds, vet-candidates,
// check-retractions, and admin-stories using injected mock fetch / mock repos.
// Run with: deno test supabase/functions/

import {
  assert,
  assertEquals,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  BotWallError,
  fetchEuropePmcQuery,
  fetchFeedItems,
  fetchPubmedQuery,
  handleRequest as ingestHandleRequest,
  parseAtomEntries,
  parseFeedXml,
  parseRdfItems,
  parseRssItems,
  planIngestion,
  type SourceRecord,
} from "../../ingest-feeds/index.ts";
import {
  handleRequest as vetHandleRequest,
  vetCandidate,
} from "../../vet-candidates/index.ts";
import {
  handleRequest as retractionHandleRequest,
  sweepPublishedStory,
} from "../../check-retractions/index.ts";
import {
  type AdminRepository,
  checkEditionCapacity,
  handleAdminAction,
  handleRequest as adminHandleRequest,
  type StoryRow,
} from "../../admin-stories/index.ts";
import type { SupabaseAdminClient } from "../supabase_client.ts";

// --- 1. ingest-feeds parser & adapter tests ---

Deno.test("ingest-feeds parses RSS 2.0 CDATA + HTML entities + pubDate", () => {
  const rss = `<?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0">
    <channel>
      <item>
        <title><![CDATA[FDA approves Drug X &amp; Drug Y for <i>breast</i> cancer]]></title>
        <link>https://www.fda.gov/drugs/cancer-approvals/drug-x</link>
        <description><![CDATA[Phase III trial in 500 patients &ndash; PFS 12.4 months.]]></description>
        <pubDate>Tue, 01 Dec 2026 14:00:00 GMT</pubDate>
      </item>
    </channel>
  </rss>`;

  const items = parseRssItems(rss);
  assertEquals(items.length, 1);
  assertEquals(items[0].title, "FDA approves Drug X & Drug Y for breast cancer");
  assertEquals(items[0].url, "https://www.fda.gov/drugs/cancer-approvals/drug-x");
  assert(items[0].text.includes("Phase III trial in 500 patients - PFS 12.4 months."));
  assertEquals(items[0].publishedAt, "2026-12-01T14:00:00.000Z");
});

Deno.test("ingest-feeds parses Atom 1.0 and RDF 1.0 feeds", () => {
  const atom = `<?xml version="1.0" encoding="utf-8"?>
  <feed xmlns="http://www.w3.org/2005/Atom">
    <entry>
      <title><![CDATA[ESMO guideline on chemotherapy-induced nausea &amp; vomiting]]></title>
      <link rel="self" href="https://www.esmo.org/api/entry/1" />
      <link rel="alternate" href="https://www.esmo.org/guidelines/antiemetics" />
      <id>urn:uuid:esmo-1</id>
      <updated>2026-11-28T08:30:00Z</updated>
      <summary>Updated clinical practice guideline for supportive care in 705 patients.</summary>
    </entry>
  </feed>`;
  const atomItems = parseFeedXml(atom);
  assertEquals(atomItems.length, 1);
  assertEquals(atomItems[0].url, "https://www.esmo.org/guidelines/antiemetics");
  assertEquals(atomItems[0].publishedAt, "2026-11-28T08:30:00.000Z");
  assertEquals(parseAtomEntries(atom).length, 1);

  const rdf = `<?xml version="1.0" encoding="utf-8"?>
  <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
           xmlns:dc="http://purl.org/dc/elements/1.1/">
    <item rdf:about="https://annalsofoncology.org/article/S0923-7534(26)00001-1">
      <title>Phase III colon cancer trial results</title>
      <description>Randomized study of 800 patients.</description>
      <dc:date>2026-12-03T00:00:00Z</dc:date>
      <dc:identifier>10.1016/j.annonc.2026.12.001</dc:identifier>
    </item>
  </rdf:RDF>`;
  const rdfItems = parseFeedXml(rdf);
  assertEquals(rdfItems.length, 1);
  assertEquals(
    rdfItems[0].url,
    "https://annalsofoncology.org/article/S0923-7534(26)00001-1",
  );
  assertEquals(rdfItems[0].publishedAt, "2026-12-03T00:00:00.000Z");
  assert(rdfItems[0].text.includes("10.1016/j.annonc.2026.12.001"));
  assertEquals(parseRdfItems(rdf).length, 1);
});

Deno.test("ingest-feeds detects HTTP-200 HTML bot walls for XML and JSON", async () => {
  const botFetch: typeof fetch = () =>
    Promise.resolve(
      new Response("<!DOCTYPE html><html><title>Just a moment...</title></html>", {
        status: 200,
        headers: { "content-type": "text/html; charset=utf-8" },
      }),
    );

  const rssSource: SourceRecord = {
    id: "src-1",
    name: "ESMO RSS",
    feed_url: "https://www.esmo.org/rss/feed/esmo-news",
    source_kind: "rss",
  };

  let caughtXml = false;
  try {
    await fetchFeedItems(rssSource, { fetchImpl: botFetch });
  } catch (err) {
    caughtXml = err instanceof BotWallError;
  }
  assertEquals(caughtXml, true);

  const epmcSource: SourceRecord = {
    id: "src-2",
    name: "Europe PMC",
    feed_url: "https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=Neoplasms",
    source_kind: "europe_pmc_query",
  };
  let caughtJson = false;
  try {
    await fetchEuropePmcQuery(epmcSource, { fetchImpl: botFetch });
  } catch (err) {
    caughtJson = err instanceof BotWallError;
  }
  assertEquals(caughtJson, true);
});

Deno.test("ingest-feeds PubMed and Europe PMC adapters enforce query params and sorting", async () => {
  const requestedUrls: string[] = [];
  const sleepCalls: number[] = [];

  const mockFetch: typeof fetch = (input) => {
    const url = String(input);
    requestedUrls.push(url);

    if (url.includes("esearch.fcgi")) {
      return Promise.resolve(
        new Response(JSON.stringify({ esearchresult: { idlist: ["40111222"] } }), {
          status: 200,
          headers: { "content-type": "application/json" },
        }),
      );
    }
    if (url.includes("efetch.fcgi")) {
      const xml = `<?xml version="1.0" ?>
      <PubmedArticleSet>
        <PubmedArticle>
          <MedlineCitation>
            <PMID>40111222</PMID>
            <Article>
              <Journal><ISOAbbreviation>N Engl J Med</ISOAbbreviation></Journal>
              <ArticleTitle>Phase III trial of Drug Z in metastatic melanoma</ArticleTitle>
              <Abstract>
                <AbstractText Label="METHODS">450 patients randomized 1:1.</AbstractText>
                <AbstractText Label="RESULTS">Median OS 24.0 vs 16.0 months.</AbstractText>
              </Abstract>
              <PublicationTypeList>
                <PublicationType>Randomized Controlled Trial</PublicationType>
              </PublicationTypeList>
              <ArticleDate><Year>2026</Year><Month>12</Month><Day>02</Day></ArticleDate>
            </Article>
          </MedlineCitation>
          <PubmedData>
            <ArticleIdList>
              <ArticleId IdType="doi">10.1056/NEJMoa2600001</ArticleId>
            </ArticleIdList>
          </PubmedData>
        </PubmedArticle>
      </PubmedArticleSet>`;
      return Promise.resolve(
        new Response(xml, { status: 200, headers: { "content-type": "text/xml" } }),
      );
    }
    if (url.includes("europepmc/webservices/rest/search")) {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            resultList: {
              result: [
                {
                  pmid: "10000001",
                  title: "Older cancer trial in 200 patients",
                  firstPublicationDate: "2026-11-20",
                  abstractText: "Phase III trial in 200 patients.",
                },
                {
                  pmid: "10000002",
                  title: "Newer cancer trial in 300 patients",
                  firstPublicationDate: "2026-12-05",
                  abstractText: "Phase III trial in 300 patients.",
                },
              ],
            },
          }),
          { status: 200, headers: { "content-type": "application/json" } },
        ),
      );
    }
    return Promise.resolve(new Response("Not Found", { status: 404 }));
  };

  const pubmedItems = await fetchPubmedQuery(
    {
      id: "src-pm",
      name: "PubMed Oncology",
      feed_url: "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?term=Neoplasms",
      source_kind: "pubmed_query",
    },
    {
      fetchImpl: mockFetch,
      ncbiApiKey: "test-ncbi-key",
      ncbiEmail: "bot@readchairside.com",
      sleepFn: (ms) => {
        sleepCalls.push(ms);
        return Promise.resolve();
      },
    },
  );
  assertEquals(pubmedItems.length, 1);
  assertEquals(pubmedItems[0].externalId, "40111222");
  assert(requestedUrls[0].includes("tool=chairside"));
  assert(requestedUrls[0].includes("api_key=test-ncbi-key"));
  assert(requestedUrls[1].includes("efetch.fcgi"));
  assertEquals(sleepCalls.length, 1);

  const epmcItems = await fetchEuropePmcQuery(
    {
      id: "src-epmc",
      name: "Europe PMC Oncology",
      feed_url: "https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=Neoplasms",
      source_kind: "europe_pmc_query",
    },
    {
      fetchImpl: mockFetch,
      now: new Date("2026-12-07T00:00:00Z"),
    },
  );
  assertEquals(epmcItems.map((i) => i.externalId), ["10000002", "10000001"]);
  const epmcUrl = new URL(requestedUrls[2]);
  const epmcQuery = epmcUrl.searchParams.get("query") ?? "";
  assert(epmcQuery.includes("SRC:MED"));
  assert(epmcQuery.includes("FIRST_PDATE:[2026-11-07 TO 2026-12-07]"));
});

Deno.test("ingest-feeds isolates per-source errors, enforces auth, and promotes primary authority", async () => {
  const unauthRes = await ingestHandleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { Authorization: "Bearer anon-only" },
    }),
    { cronSecret: "cron-secret" },
  );
  assertEquals(unauthRes.status, 403);

  // In-batch authority clustering: secondary STAT summary + primary FDA release sharing NCT05555555
  const plan = await planIngestion([
    {
      title: "STAT report on NCT05555555 Phase III lung cancer trial",
      url: "https://www.statnews.com/2026/12/lung-trial",
      text: "Phase III trial NCT05555555 enrolled 600 lung cancer patients.",
      sourceName: "STAT News",
    },
    {
      title: "FDA approves therapy from NCT05555555 for lung cancer",
      url: "https://www.fda.gov/drugs/cancer-approvals/lung-therapy",
      text: "FDA approval based on Phase III trial NCT05555555 in 600 patients.",
      sourceName: "FDA Press Releases RSS",
    },
  ]);
  assertEquals(plan.summary.kept, 1);
  assertEquals(plan.summary.suppressedDuplicates, 1);
  assertEquals(plan.kept[0].suppressedByCluster, false);
  assertEquals(plan.kept[0].authorityTier, "us_fda");
  assertEquals(plan.kept[1].suppressedByCluster, true);

  // Live handler source error isolation
  const insertedRows: unknown[] = [];
  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select<T>(table: string) {
      if (table === "sources") {
        return Promise.resolve([
          {
            id: "bad-src",
            name: "Broken RSS",
            feed_url: "https://broken.example.org/rss",
            source_kind: "rss",
          },
          {
            id: "good-src",
            name: "FDA Biologics RSS",
            feed_url: "https://www.fda.gov/rss/biologics.xml",
            source_kind: "rss",
          },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    insert<T>(_table: string, rows: unknown) {
      insertedRows.push(rows);
      return Promise.resolve([] as T[]);
    },
    upsert: <T>() => Promise.resolve([] as T[]),
    update: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const liveRes = await ingestHandleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      now: new Date("2026-12-07T00:00:00Z"),
      fetchImpl: (input) => {
        const url = String(input);
        if (url.includes("broken.example.org")) {
          return Promise.resolve(
            new Response("<html>Cloudflare challenge</html>", {
              status: 200,
              headers: { "content-type": "text/html" },
            }),
          );
        }
        return Promise.resolve(
          new Response(
            `<rss><channel><item>
              <title>FDA approves CAR-T therapy for lymphoma</title>
              <link>https://www.fda.gov/drugs/cancer-approvals/cart-lymphoma</link>
              <description>Phase II trial in 120 lymphoma patients.</description>
              <pubDate>Wed, 02 Dec 2026 12:00:00 GMT</pubDate>
            </item></channel></rss>`,
            { status: 200, headers: { "content-type": "application/rss+xml" } },
          ),
        );
      },
    },
  );

  assertEquals(liveRes.status, 200);
  const body = await liveRes.json();
  assertEquals(body.sourceErrors.length, 1);
  assertEquals(body.persisted, 1);
  assertEquals(insertedRows.length, 1);
});

// --- 2. vet-candidates tests ---

Deno.test("vet-candidates auto-quarantines Crossref retractions and TERMINATED trials, and injects primaryOutcomes", async () => {
  // Retracted DOI via Crossref -> skips LLM
  let llmCalled = false;
  const retracted = await vetCandidate(
    {
      id: "cand-retracted",
      title: "Trial report",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/55555555/",
      raw_text: "DOI 10.1000/retracted.2026 Phase III 300 patients.",
    },
    {
      callModel: () => {
        llmCalled = true;
        throw new Error("Should not invoke LLM on retracted study");
      },
      fetchImpl: () =>
        Promise.resolve(
          new Response(
            JSON.stringify({
              message: {
                "updated-by": [{ type: "retraction", DOI: "10.1000/retract-note" }],
              },
            }),
            { status: 200 },
          ),
        ),
    },
  );
  assertEquals(llmCalled, false);
  assertEquals(retracted.status, "quarantined_auto");
  assert(retracted.hardFailReasons[0].includes("crossref_retraction"));

  // PMID -> NCT via Europe PMC Annotations -> ClinicalTrials.gov TERMINATED -> skips LLM
  const terminated = await vetCandidate(
    {
      id: "cand-term",
      title: "Study in lung cancer",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/66666666/",
      raw_text: "PMID: 66666666 Phase II study of 50 patients.",
    },
    {
      callModel: () => {
        throw new Error("Should not invoke LLM on terminated trial");
      },
      fetchImpl: (input) => {
        const url = String(input);
        if (url.includes("annotationsByArticleIds")) {
          return Promise.resolve(
            new Response(
              JSON.stringify([{ annotations: [{ exact: "NCT04999999" }] }]),
              { status: 200 },
            ),
          );
        }
        return Promise.resolve(
          new Response(
            JSON.stringify({
              protocolSection: {
                statusModule: { overallStatus: "TERMINATED", whyStopped: "Lack of efficacy" },
              },
            }),
            { status: 200 },
          ),
        );
      },
    },
  );
  assertEquals(terminated.status, "quarantined_auto");
  assert(terminated.hardFailReasons[0].includes("clinicaltrials_terminated:NCT04999999"));

  // Active/completed trial passes registered primaryOutcomes into prompt and moves to in_review
  let capturedOutcomes: string[] = [];
  const passed = await vetCandidate(
    {
      id: "cand-ok",
      title: "Phase III trial NCT01234567 in 400 breast cancer patients",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/77777777/",
      raw_text:
        "Phase III trial NCT01234567 enrolled 400 patients. Median overall survival was 24.5 months vs 18.2 months (HR 0.72). Oral tablet caused mild fatigue.",
    },
    {
      fetchImpl: () =>
        Promise.resolve(
          new Response(
            JSON.stringify({
              protocolSection: {
                statusModule: { overallStatus: "COMPLETED" },
                outcomesModule: {
                  primaryOutcomes: [
                    {
                      measure: "Overall Survival (OS)",
                      timeFrame: "Up to 36 months",
                    },
                  ],
                },
              },
            }),
            { status: 200 },
          ),
        ),
      callModel: (_cand, promptInput) => {
        capturedOutcomes = promptInput.registered_primary_outcomes ?? [];
        return Promise.resolve({
          headline: "Oral targeted therapy improved survival in breast cancer",
          badge: "Phase III Trial · Breast Cancer",
          layer1:
            "In a Phase 3 study of 400 patients, the oral tablet extended median overall survival to 24.5 months compared with 18.2 months (HR 0.72).",
          layer2:
            "Patients took the medicine as an oral tablet. Mild fatigue was the most common side effect noted in the trial.",
          study_context:
            "Study context and limits: Phase 3 trial NCT01234567 in 400 patients; overall survival 24.5 vs 18.2 months (HR 0.72).",
          primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/77777777/",
          cancer_tag: "Breast",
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
          reasoning: "Strong overall survival benefit in Phase III trial.",
        });
      },
    },
  );

  assertEquals(passed.status, "in_review");
  assertEquals(passed.ingestStatus, "vetted_pass");
  assertEquals(capturedOutcomes.length, 1);
  assert(capturedOutcomes[0].includes("Overall Survival (OS)"));

  const unauthVet = await vetHandleRequest(
    new Request("https://edge.local/vet-candidates", { method: "POST" }),
    { cronSecret: "cron-secret" },
  );
  assertEquals(unauthVet.status, 401);
});

// --- 3. check-retractions tests ---

Deno.test("check-retractions flags dead URLs and Crossref retractions, handles HEAD 405 -> GET fallback", async () => {
  const retractedOutcome = await sweepPublishedStory(
    {
      id: "story-1",
      headline: "Sample story",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/12345678/",
      retraction_status: "clear",
      extracted_ids: { doi: "10.1000/bad.doi" },
    },
    (input, init) => {
      const url = String(input);
      if (url.includes("api.crossref.org")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({
              message: {
                "updated-by": [{ type: "retraction", DOI: "10.1000/ret" }],
              },
            }),
            { status: 200 },
          ),
        );
      }
      if (init?.method === "HEAD") {
        return Promise.resolve(new Response(null, { status: 405 }));
      }
      return Promise.resolve(new Response("Not Found", { status: 404 }));
    },
  );
  assertEquals(retractedOutcome.compromised, true);
  assert(retractedOutcome.reasons.some((r) => r.includes("crossref_retraction")));
  assert(retractedOutcome.reasons.some((r) => r.includes("primary_source_url_dead:404")));

  const updates: Array<Record<string, unknown>> = [];
  const auditInserts: unknown[] = [];
  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select: <T>(table: string) => {
      if (table === "stories") {
        return Promise.resolve([
          {
            id: "story-dead",
            raw_candidate_id: null,
            headline: "Dead FDA page",
            primary_source_url: "https://www.fda.gov/drugs/deleted-page",
            retraction_status: "clear",
          },
          {
            id: "story-ok",
            raw_candidate_id: null,
            headline: "Live FDA page",
            primary_source_url: "https://www.fda.gov/drugs/live-page",
            retraction_status: "clear",
          },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    update: <T>(_table: string, _query: string, patch: Record<string, unknown>) => {
      updates.push(patch);
      return Promise.resolve([] as T[]);
    },
    insert: <T>(_table: string, row: unknown) => {
      auditInserts.push(row);
      return Promise.resolve([] as T[]);
    },
    upsert: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const sweepRes = await retractionHandleRequest(
    new Request("https://edge.local/check-retractions", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      fetchImpl: (input, init) => {
        const url = String(input);
        if (url.includes("deleted-page")) {
          return Promise.resolve(new Response(null, { status: 410 }));
        }
        if (init?.method === "HEAD") {
          return Promise.resolve(new Response(null, { status: 405 }));
        }
        return Promise.resolve(new Response("ok", { status: 200 }));
      },
    },
  );
  assertEquals(sweepRes.status, 200);
  const sweepBody = await sweepRes.json();
  assertEquals(sweepBody.flagged, 1);
  assertEquals(sweepBody.clear, 1);
  assertEquals(updates[0].retraction_status, "flagged");
  assertEquals(auditInserts.length, 1);
});

// --- 4. admin-stories tests ---

Deno.test("admin-stories enforces JWT + allowlist, edition cap with 2 supportive-care reserve slots, and server-side post_validator", async () => {
  // Capacity rules:
  // 1) 0 published, 2 supportive in_review -> general story allowed (remaining=6, need reserve=2, 6-1=5 >= 2)
  assertEquals(
    checkEditionCapacity({
      editionDate: "2026-12-07",
      storyId: "g1",
      isSupportiveCare: false,
      publishedToday: [],
      supportiveInReviewCount: 2,
    }).allowed,
    true,
  );
  // 2) 4 general published, 0 supportive published, 2 supportive in_review -> non-supportive blocked!
  const reservedBlock = checkEditionCapacity({
    editionDate: "2026-12-07",
    storyId: "g5",
    isSupportiveCare: false,
    publishedToday: [
      { id: "1", is_supportive_care: false },
      { id: "2", is_supportive_care: false },
      { id: "3", is_supportive_care: false },
      { id: "4", is_supportive_care: false },
    ],
    supportiveInReviewCount: 2,
  });
  assertEquals(reservedBlock.allowed, false);
  assertEquals(reservedBlock.reason, "supportive_care_slots_reserved");

  // 3) Same scenario, approving supportive-care story IS allowed!
  assertEquals(
    checkEditionCapacity({
      editionDate: "2026-12-07",
      storyId: "s1",
      isSupportiveCare: true,
      publishedToday: [
        { id: "1", is_supportive_care: false },
        { id: "2", is_supportive_care: false },
        { id: "3", is_supportive_care: false },
        { id: "4", is_supportive_care: false },
      ],
      supportiveInReviewCount: 1,
    }).allowed,
    true,
  );

  // 4) 4 general published, 0 supportive in_review -> non-supportive IS allowed!
  assertEquals(
    checkEditionCapacity({
      editionDate: "2026-12-07",
      storyId: "g5",
      isSupportiveCare: false,
      publishedToday: [
        { id: "1", is_supportive_care: false },
        { id: "2", is_supportive_care: false },
        { id: "3", is_supportive_care: false },
        { id: "4", is_supportive_care: false },
      ],
      supportiveInReviewCount: 0,
    }).allowed,
    true,
  );

  // 5) 6 published -> total edition cap blocks any 7th story
  const fullCap = checkEditionCapacity({
    editionDate: "2026-12-07",
    storyId: "s7",
    isSupportiveCare: true,
    publishedToday: [
      { id: "1", is_supportive_care: false },
      { id: "2", is_supportive_care: false },
      { id: "3", is_supportive_care: false },
      { id: "4", is_supportive_care: false },
      { id: "5", is_supportive_care: true },
      { id: "6", is_supportive_care: true },
    ],
    supportiveInReviewCount: 1,
  });
  assertEquals(fullCap.allowed, false);
  assertEquals(fullCap.reason, "edition_cap_reached");

  const sampleStory: StoryRow = {
    id: "story-abc",
    raw_candidate_id: "cand-abc",
    badge: "Phase III Trial · Breast Cancer",
    cancer_tag: "Breast",
    headline: "Oral therapy slowed cancer growth in breast cancer study",
    why_it_matters:
      "In a Phase 3 study of 500 patients, the therapy extended median progression-free survival to 12.4 months compared with 8.1 months.",
    layer_two_body:
      "Patients took daily oral tablets. Common side effects included mild fatigue and nausea.",
    study_context:
      "Study context and limits: Phase 3 study of 500 patients; median PFS 12.4 vs 8.1 months.",
    primary_source_label: "Read the primary source",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/88888888/",
    evidence_stage: "phase_3_trial",
    status: "in_review",
    published_at: null,
    source_name: "NEJM",
    edition_date: null,
    source_published_at: "2026-12-01T00:00:00Z",
    jurisdiction: "GLOBAL_TRIAL",
    approval_pathway: "not_applicable",
    is_supportive_care: false,
    reviewed_by: null,
    reviewed_at: null,
    archived_at: null,
    retraction_status: "clear",
    correction_note: null,
  };

  let currentStory = { ...sampleStory };
  const repo: AdminRepository = {
    isAllowlisted: (uid) => Promise.resolve(uid === "editor-1"),
    listStories: (status) =>
      Promise.resolve(currentStory.status === status ? [currentStory] : []),
    getStoryById: (id) =>
      Promise.resolve(id === currentStory.id ? currentStory : null),
    getRawCandidateById: () =>
      Promise.resolve({
        id: "cand-abc",
        title: "Phase III trial in 500 breast cancer patients",
        raw_text: "Median PFS 12.4 vs 8.1 months in 500 patients.",
        external_url: "https://pubmed.ncbi.nlm.nih.gov/88888888/",
      }),
    listAuditLogsForStoryIds: () => Promise.resolve([]),
    listPublishedForEdition: () => Promise.resolve([]),
    countSupportiveInReview: () => Promise.resolve(0),
    updateStory: (_id, patch) => {
      currentStory = { ...currentStory, ...patch } as StoryRow;
      return Promise.resolve(currentStory);
    },
  };

  const mockAuthSupabase = (uid: string | null) =>
    ({
      auth: {
        getUser: () =>
          uid
            ? Promise.resolve({
              data: { user: { id: uid, email: `${uid}@readchairside.com` } },
              error: null,
            })
            : Promise.resolve({
              data: { user: null },
              error: "Invalid token",
            }),
      },
    }) as unknown as SupabaseAdminClient;

  // Missing/invalid JWT -> 401
  const res401 = await adminHandleRequest(
    new Request("https://edge.local/admin-stories", {
      method: "POST",
      body: JSON.stringify({ action: "list" }),
    }),
    { supabase: mockAuthSupabase(null), repo },
  );
  assertEquals(res401.status, 401);

  // Valid JWT not on editor_allowlist -> 403
  const res403 = await adminHandleRequest(
    new Request("https://edge.local/admin-stories", {
      method: "POST",
      headers: { Authorization: "Bearer valid-non-editor" },
      body: JSON.stringify({ action: "list" }),
    }),
    { supabase: mockAuthSupabase("intruder-99"), repo },
  );
  assertEquals(res403.status, 403);

  // Server-side post_validator blocks bad human edits (ungrounded number + banned word) -> 422
  const badEdit = await handleAdminAction(
    {
      action: "edit_and_approve",
      storyId: "story-abc",
      edits: {
        headline: "A miracle therapy cures breast cancer",
        layer1: "Helped 99% of patients.",
      },
    },
    { id: "editor-1", email: "editor@readchairside.com" },
    repo,
    new Date("2026-12-07T12:00:00Z"),
  );
  assertEquals(badEdit.status, 422);

  // Clean edit_and_approve succeeds and publishes
  const goodEdit = await handleAdminAction(
    {
      action: "edit_and_approve",
      storyId: "story-abc",
      edits: {
        headline: "Daily oral therapy slowed breast cancer growth in Phase 3 study",
        cancer_tag: "Breast",
      },
    },
    { id: "editor-1", email: "editor@readchairside.com" },
    repo,
    new Date("2026-12-07T12:00:00Z"),
  );
  assertEquals(goodEdit.status, 200);
  assertEquals(currentStory.status, "published");

  // add_correction validates note and saves
  const corrRes = await handleAdminAction(
    {
      action: "add_correction",
      storyId: "story-abc",
      correctionNote: "Clarified oral dosing schedule after label check.",
    },
    { id: "editor-1", email: "editor@readchairside.com" },
    repo,
  );
  assertEquals(corrRes.status, 200);
  assertEquals(
    currentStory.correction_note,
    "Clarified oral dosing schedule after label check.",
  );

  // archive updates status to archived
  const archRes = await handleAdminAction(
    { action: "archive", storyId: "story-abc" },
    { id: "editor-1", email: "editor@readchairside.com" },
    repo,
  );
  assertEquals(archRes.status, 200);
  assertEquals(currentStory.status, "archived");
});
