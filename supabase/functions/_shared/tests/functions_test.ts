// Edge Function integration tests for ingest-feeds, vet-candidates,
// check-retractions, and admin-stories using injected mock fetch / mock repos.
// Run with: deno test supabase/functions/

import {
  assert,
  assertEquals,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  BotWallError,
  computeRawTextPurgeAfter,
  createNcbiRateLimiter,
  fetchEuropePmcQuery,
  fetchFeedItems,
  fetchOpenFdaApprovals,
  fetchPubmedQuery,
  handleRequest as ingestHandleRequest,
  isHtmlBotWall,
  parseAtomEntries,
  parseClinicalTrialsResponse,
  parseFdaApprovalHtml,
  parseFeedXml,
  parseHealthCanadaNocResponse,
  parseNiceGuidanceHtml,
  parseOpenFdaShortagesResponse,
  parsePubmedDate,
  parsePubmedEfetchXml,
  parseRdfItems,
  parseRssItems,
  planIngestion,
  runWithConcurrency,
  type SourceRecord,
  stripHtml,
} from "../../ingest-feeds/index.ts";
import {
  callScienceEditorLlm,
  clipRawTextForPrompt,
  DEFAULT_LLM_MODEL,
  handleRequest as vetHandleRequest,
  isPositiveEfficacyTermination,
  resolveGeminiEndpointUrl,
  resolveNctIdsFromPmid,
  vetCandidate,
} from "../../vet-candidates/index.ts";
import {
  DEFAULT_RETRACTION_BATCH_SIZE,
  fetchFdaWithdrawnApprovals,
  fetchPubmedRetractionStatuses,
  handleRequest as retractionHandleRequest,
  matchFdaWithdrawnApproval,
  parseFdaWithdrawnApprovalsHtml,
  RETRACTION_CONCURRENCY,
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
import {
  extractPhasesAndNumbers,
  FIELD_LIMITS,
  validateDraft,
} from "../post_validator.ts";

const CLINICAL_TEXT_PADDING =
  "Eligible adult patients were randomized across multicenter academic oncology clinics and evaluated prospectively for overall survival, progression-free survival, objective response rate, health-related quality of life measures, dose reductions, laboratory safety monitoring, and graded treatment-emergent adverse events throughout longitudinal clinical follow-up.";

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

Deno.test("ingest-feeds stripHtml strips tags before decoding entities and preserves inequalities & clinical symbols", () => {
  const html =
    `<div class="abstract"><script>alert(1)</script><style>.x{color:red}</style><p>Median PFS improved in 600 patients (p &lt; 0.0001) among adults aged &gt;= 65 years, including benefit &ge; 6.5 months and hazard ratio &le; 0.72. Dose was 50 &plusmn; 5 mg/m&sup2; (2 &times; 10 &micro;g &alpha;/&beta; &ndash; &mdash;&nbsp;details &#x2265; &#65;).</p></div>`;
  const cleaned = stripHtml(html);
  assert(!cleaned.includes("alert(1)"));
  assert(!cleaned.includes("color:red"));
  assert(cleaned.includes("p < 0.0001"));
  assert(cleaned.includes("among adults aged >= 65 years"));
  assert(cleaned.includes(">= 6.5 months"));
  assert(cleaned.includes("<= 0.72"));
  assert(cleaned.includes("50 ± 5 mg/m²"));
  assert(cleaned.includes("2 × 10 µg α/β - - details ≥ A"));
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

Deno.test("ingest-feeds RSS ignores guid isPermaLink=false, handles empty CDATA, and Atom prefers published over updated", () => {
  const rss = `<?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0">
    <channel>
      <item>
        <title>Should be ignored without valid link</title>
        <link/>
        <guid isPermaLink="false">https://fake.example.org/non-permalink-guid</guid>
        <description>No real link here.</description>
      </item>
      <item>
        <title>Valid guid permalink item</title>
        <guid isPermaLink="true">https://www.fda.gov/drugs/cancer-approvals/guid-ok</guid>
        <content:encoded><![CDATA[]]></content:encoded>
        <description><![CDATA[Fallback description survives empty CDATA block.]]></description>
        <pubDate>Thu, 03 Dec 2026 10:00:00 GMT</pubDate>
      </item>
    </channel>
  </rss>`;
  const rssItems = parseRssItems(rss);
  assertEquals(rssItems.length, 1);
  assertEquals(
    rssItems[0].url,
    "https://www.fda.gov/drugs/cancer-approvals/guid-ok",
  );
  assertEquals(
    rssItems[0].text,
    "Fallback description survives empty CDATA block.",
  );

  const atom = `<?xml version="1.0" encoding="utf-8"?>
  <feed xmlns="http://www.w3.org/2005/Atom">
    <entry>
      <title>UK MHRA safety update</title>
      <link rel="alternate" href="https://www.gov.uk/drug-safety-update/example" />
      <published>2026-12-01T09:00:00Z</published>
      <updated>2026-12-06T18:00:00Z</updated>
      <summary>Safety update text.</summary>
    </entry>
  </feed>`;
  const atomItems = parseAtomEntries(atom);
  assertEquals(atomItems[0].publishedAt, "2026-12-01T09:00:00.000Z");
});

Deno.test("ingest-feeds detects HTTP-200 HTML and XHTML Cloudflare/Akamai bot walls for XML, JSON, and HTML", async () => {
  const xhtmlCf =
    `<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE html><html xmlns="http://www.w3.org/1999/xhtml"><head><title>Just a moment...</title></head><body><div class="cf-browser-verification">Checking your browser</div></body></html>`;
  assertEquals(isHtmlBotWall(xhtmlCf, "application/xhtml+xml", "xml"), true);
  assertEquals(isHtmlBotWall(xhtmlCf, "text/xml", "xml"), true);

  const akamaiBlock =
    `<html><head><title>Attention Required! | Cloudflare</title></head><body>Please wait...</body></html>`;
  assertEquals(isHtmlBotWall(akamaiBlock, "text/html", "html"), true);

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

Deno.test("ingest-feeds PubMed bounds dates within blocks, ignores ReferenceList DOIs, and falls back to Europe PMC on 429/5xx", async () => {
  const boundedDateXml = `
    <PubmedArticle>
      <MedlineCitation>
        <Article>
          <ArticleDate DateType="Electronic"><Year>2026</Year><Month>11</Month></ArticleDate>
        </Article>
      </MedlineCitation>
      <PubmedData>
        <History>
          <PubMedPubDate PubStatus="pubmed"><Year>2024</Year><Month>03</Month><Day>19</Day></PubMedPubDate>
        </History>
      </PubmedData>
    </PubmedArticle>`;
  assertEquals(parsePubmedDate(boundedDateXml), "2026-11-01T00:00:00.000Z");

  const refListXml = `<PubmedArticleSet>
    <PubmedArticle>
      <MedlineCitation>
        <PMID>40999888</PMID>
        <Article>
          <Journal><ISOAbbreviation>Lancet Oncol</ISOAbbreviation></Journal>
          <ArticleTitle>Phase III lung cancer study</ArticleTitle>
          <Abstract><AbstractText>Enrolled 520 patients in randomized trial.</AbstractText></Abstract>
          <ArticleDate><Year>2026</Year><Month>12</Month><Day>04</Day></ArticleDate>
        </Article>
      </MedlineCitation>
      <PubmedData>
        <ReferenceList>
          <Reference>
            <Citation>Earlier study.</Citation>
            <ArticleIdList>
              <ArticleId IdType="doi">10.9999/cited-reference-not-paper</ArticleId>
            </ArticleIdList>
          </Reference>
        </ReferenceList>
        <ArticleIdList>
          <ArticleId IdType="pubmed">40999888</ArticleId>
          <ArticleId IdType="doi">10.1016/S1470-2045(26)00999-1</ArticleId>
        </ArticleIdList>
      </PubmedData>
    </PubmedArticle>
  </PubmedArticleSet>`;

  const parsedPm = parsePubmedEfetchXml(refListXml);
  assertEquals(parsedPm.length, 1);
  assert(parsedPm[0].text.includes("10.1016/S1470-2045(26)00999-1"));
  assert(!parsedPm[0].text.includes("10.9999/cited-reference-not-paper"));

  // Automatic Europe PMC fallback when PubMed returns 429 or 503
  let fallbackCalled = false;
  const fallbackItems = await fetchPubmedQuery(
    {
      id: "src-pm-429",
      name: "PubMed Tier 1B",
      feed_url:
        'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?term=("Lancet%20Oncol"[ta])%20AND%20"Neoplasms"[MeSH]',
      source_kind: "pubmed_query",
      jurisdiction: "GLOBAL_TRIAL",
    },
    {
      now: new Date("2026-12-07T00:00:00Z"),
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("eutils.ncbi.nlm.nih.gov")) {
          return Promise.resolve(new Response("Rate limit", { status: 429 }));
        }
        if (u.includes("ebi.ac.uk/europepmc")) {
          fallbackCalled = true;
          return Promise.resolve(
            new Response(
              JSON.stringify({
                resultList: {
                  result: [
                    {
                      pmid: "41000001",
                      doi: "10.1016/j.lanepe.2026.001",
                      title: "Fallback Phase III study in 400 breast cancer patients",
                      abstractText: `Phase III randomized trial. ${CLINICAL_TEXT_PADDING}`,
                      firstPublicationDate: "2026-12-04",
                      isOpenAccess: "Y",
                      license: "cc by",
                    },
                  ],
                },
              }),
              { status: 200, headers: { "content-type": "application/json" } },
            ),
          );
        }
        return Promise.resolve(new Response("Not found", { status: 404 }));
      },
    },
  );
  assertEquals(fallbackCalled, true);
  assertEquals(fallbackItems.length, 1);
  assertEquals(fallbackItems[0].externalId, "41000001");
  assertEquals(fallbackItems[0].sourceKind, "pubmed_query");
  assertEquals(fallbackItems[0].isOpenAccess, true);
  assertEquals(fallbackItems[0].licenseTier, "open_access");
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
                  isOpenAccess: "Y",
                  license: "cc by",
                },
                {
                  pmid: "10000002",
                  title: "Newer cancer trial in 300 patients",
                  firstPublicationDate: "2026-12-05",
                  abstractText: "Phase III trial in 300 patients.",
                  isOpenAccess: "Y",
                  license: "cc by",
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
      ncbiRateLimiter: createNcbiRateLimiter(),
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
      name: "Europe PMC Open Access Oncology API",
      feed_url: "https://www.ebi.ac.uk/europepmc/webservices/rest/search",
      source_kind: "europe_pmc_query",
      config: {
        open_access_only: true,
        query_filter: "OPEN_ACCESS:Y",
        result_type: "core",
        page_size: 25,
      },
    },
    {
      fetchImpl: mockFetch,
      now: new Date("2026-12-07T00:00:00Z"),
    },
  );
  assertEquals(epmcItems.map((i) => i.externalId), ["10000002", "10000001"]);
  assertEquals(epmcItems[0].isOpenAccess, true);
  assertEquals(epmcItems[0].licenseTier, "open_access");
  assert(requestedUrls[2].includes("europepmc/webservices/rest/search"));
  assert(requestedUrls[2].includes("EXT_ID%3A40111222"));
  const epmcUrl = new URL(requestedUrls[3]);
  const epmcQuery = epmcUrl.searchParams.get("query") ?? "";
  assertEquals(epmcUrl.searchParams.get("synonym"), "FALSE");
  assert(epmcQuery.includes("SRC:MED"));
  assert(epmcQuery.includes("OPEN_ACCESS:Y"));
  assert(epmcQuery.includes("FIRST_PDATE:[2026-11-07 TO 2026-12-07]"));
});

Deno.test("ingest-feeds openFDA approvals enriches via /drug/label.json plural fields, filters oncology, and dedupes by submission", async () => {
  const fdaItems = await fetchOpenFdaApprovals(
    {
      id: "src-openfda",
      name: "openFDA Drug Approvals API",
      feed_url: "https://api.fda.gov/drug/drugsfda.json",
      source_kind: "api",
      jurisdiction: "US_FDA",
      config: {
        application_prefixes: ["NDA", "BLA"],
        submission_types: ["ORIG", "SUPPL"],
        submission_status: "AP",
        exclude_submission_class_codes: ["LABELING", "MANUFACTURING (CMC)", "REMS"],
        enrichment_endpoint: "https://api.fda.gov/drug/label.json",
      },
    },
    {
      now: new Date("2026-12-07T00:00:00Z"),
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("/drug/drugsfda.json")) {
          return Promise.resolve(
            new Response(
              JSON.stringify({
                results: [
                  {
                    application_number: "BLA125514",
                    sponsor_name: "Merck Sharp & Dohme",
                    openfda: {
                      brand_name: ["KEYTRUDA"],
                      generic_name: ["pembrolizumab"],
                    },
                    submissions: [
                      {
                        submission_type: "SUPPL",
                        submission_number: "152",
                        submission_status: "AP",
                        submission_status_date: "20261204",
                        submission_class_code: "EFFICACY",
                        submission_class_code_description: "Efficacy",
                      },
                      {
                        submission_type: "SUPPL",
                        submission_number: "151",
                        submission_status: "AP",
                        submission_status_date: "20261125",
                        submission_class_code: "NEW_INDICATION",
                        submission_class_code_description: "New Indication",
                      },
                      {
                        submission_type: "SUPPL",
                        submission_number: "150",
                        submission_status: "AP",
                        submission_status_date: "20261205",
                        submission_class_code: "LABELING",
                        submission_class_code_description: "Labeling",
                      },
                    ],
                  },
                  {
                    application_number: "NDA021000",
                    sponsor_name: "Diabetes Co",
                    openfda: {
                      brand_name: ["GLUCOPHARM"],
                      generic_name: ["metformin"],
                    },
                    submissions: [
                      {
                        submission_type: "ORIG",
                        submission_number: "1",
                        submission_status: "AP",
                        submission_status_date: "20261205",
                      },
                    ],
                  },
                ],
              }),
              { status: 200, headers: { "content-type": "application/json" } },
            ),
          );
        }
        if (u.includes("/drug/label.json")) {
          if (u.includes("BLA125514")) {
            return Promise.resolve(
              new Response(
                JSON.stringify({
                  results: [
                    {
                      indications_and_usage: [
                        "KEYTRUDA is indicated for the treatment of adult patients with resectable non-small cell lung cancer and endometrial carcinoma.",
                      ],
                      clinical_studies: [
                        "In KEYNOTE-671 (797 patients), median overall survival was not reached vs 52.4 months (HR 0.72; p = 0.00517).",
                      ],
                      boxed_warning: ["Monitor for immune-mediated pneumonitis."],
                      adverse_reactions: [
                        "Common adverse reactions included fatigue, nausea, and rash.",
                      ],
                    },
                  ],
                }),
                { status: 200, headers: { "content-type": "application/json" } },
              ),
            );
          }
          return Promise.resolve(
            new Response(
              JSON.stringify({
                results: [
                  {
                    indications_and_usage: [
                      "Indicated as an adjunct to diet and exercise to improve glycemic control in adults with type 2 diabetes mellitus.",
                    ],
                  },
                ],
              }),
              { status: 200, headers: { "content-type": "application/json" } },
            ),
          );
        }
        return Promise.resolve(new Response("Not found", { status: 404 }));
      },
    },
  );

  assertEquals(fdaItems.length, 2);
  assertEquals(fdaItems[0].externalId, "BLA125514-SUPPL-152");
  assertEquals(fdaItems[1].externalId, "BLA125514-SUPPL-151");
  assert(fdaItems[0].url.includes("SubmissionType=SUPPL"));
  assert(fdaItems[0].url.includes("SubmissionNo=152"));
  assert(fdaItems[1].url.includes("SubmissionNo=151"));
  assertEquals(fdaItems[0].isGeneralFeed, false);
  assertEquals(fdaItems[0].jurisdiction, "US_FDA");
  assert(fdaItems[0].text.includes("KEYNOTE-671"));
  assert(fdaItems[0].text.includes("immune-mediated pneumonitis"));

  const plan = await planIngestion(fdaItems, {
    now: new Date("2026-12-07T00:00:00Z"),
  });
  assertEquals(plan.summary.kept, 2);
  assert(plan.kept[0].dedupeKey !== plan.kept[1].dedupeKey);
});

Deno.test("ingest-feeds parses FDA HTML approvals, openFDA shortages, Health Canada NOC, ClinicalTrials.gov v2, NICE HTML, and requires_primary_doi", async () => {
  const fdaHtml = `<html><body><table>
    <tr>
      <td><a href="/drugs/resources-information-approved-drugs/fda-approves-drug-alpha-lung-cancer">FDA approves drug alpha for metastatic lung cancer</a></td>
      <td>Non-small cell lung cancer in 500 patients</td>
      <td>12/03/2026</td>
    </tr>
  </table></body></html>`;
  const fdaHtmlItems = parseFdaApprovalHtml(
    fdaHtml,
    "https://www.fda.gov/drugs/cancer-approvals/oncology-cancerhematologic-malignancies-approval-notifications",
    {
      id: "src-fda-html",
      name: "FDA Oncology Approvals",
      feed_url:
        "https://www.fda.gov/drugs/cancer-approvals/oncology-cancerhematologic-malignancies-approval-notifications",
      source_kind: "html",
      jurisdiction: "US_FDA",
    },
  );
  assertEquals(fdaHtmlItems.length, 1);
  assertEquals(
    fdaHtmlItems[0].url,
    "https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-drug-alpha-lung-cancer",
  );
  assertEquals(fdaHtmlItems[0].jurisdiction, "US_FDA");
  assertEquals(fdaHtmlItems[0].publishedAt, "2026-12-03T00:00:00.000Z");

  const shortageItems = parseOpenFdaShortagesResponse(
    JSON.stringify({
      results: [
        {
          generic_name: "Cisplatin",
          status: "Current",
          therapeutic_category: "Oncology",
          dosage_form: "Injection, Solution",
          shortage_reason: "Demand increase for the drug",
          availability: "Limited supply",
          update_date: "2026-12-02",
        },
        {
          generic_name: "Amoxicillin",
          status: "Current",
          therapeutic_category: "Anti-Infective",
          dosage_form: "Capsule",
          update_date: "2026-12-02",
        },
      ],
    }),
    {
      id: "src-shortage",
      name: "openFDA Drug Shortages API",
      feed_url: "https://api.fda.gov/drug/shortages.json",
      source_kind: "api",
      jurisdiction: "US_FDA",
    },
  );
  assertEquals(shortageItems.length, 1);
  assert(shortageItems[0].title.includes("Cisplatin"));
  assertEquals(shortageItems[0].isGeneralFeed, false);

  const hcItems = parseHealthCanadaNocResponse(
    JSON.stringify([
      {
        noc_number: "291001",
        noc_date: "2026-12-01",
        noc_br_brandname: "TECENTRIQ",
        noc_ingredient_name: "atezolizumab",
        noc_therapeutic_class: "Antineoplastic Agent",
        noc_reason_filing: "New indication for hepatocellular carcinoma",
        noc_status_with_conditions: "Y",
        noc_manufacturer_name: "Hoffmann-La Roche Limited",
        noc_vet_flag: "N",
      },
      {
        noc_number: "291002",
        noc_date: "2026-12-01",
        noc_br_brandname: "VETMED",
        noc_therapeutic_class: "Antineoplastic",
        noc_vet_flag: "Y",
      },
    ]),
    {
      id: "src-hc",
      name: "Health Canada NOC API",
      feed_url: "https://health-products.canada.ca/api/notice-of-compliance/noticeofcompliancemain/?lang=en&type=json",
      source_kind: "api",
      jurisdiction: "HEALTH_CANADA",
    },
  );
  assertEquals(hcItems.length, 1);
  assertEquals(hcItems[0].externalId, "NOC-291001");
  assertEquals(hcItems[0].jurisdiction, "HEALTH_CANADA");
  assert(hcItems[0].title.includes("NOC/c"));

  const ctItems = parseClinicalTrialsResponse(
    JSON.stringify({
      studies: [
        {
          protocolSection: {
            identificationModule: {
              nctId: "NCT06123456",
              briefTitle: "Phase 3 Study of Drug Q in Advanced Urothelial Carcinoma",
            },
            statusModule: {
              overallStatus: "COMPLETED",
              resultsFirstPostDateStruct: { date: "2026-12-03" },
            },
            designModule: { enrollmentInfo: { count: 640 } },
            conditionsModule: { conditions: ["Urothelial Carcinoma"] },
            armsInterventionsModule: {
              interventions: [{ name: "Drug Q" }, { name: "Standard Chemotherapy" }],
            },
          },
          resultsSection: {
            outcomeMeasuresModule: {
              outcomeMeasures: [
                {
                  type: "PRIMARY",
                  title: "Overall Survival",
                  timeFrame: "Up to 48 months",
                  groups: [
                    { id: "OG000", title: "Drug Q" },
                    { id: "OG001", title: "Chemotherapy" },
                  ],
                  classes: [{
                    categories: [{
                      measurements: [
                        { groupId: "OG000", value: "24.8" },
                        { groupId: "OG001", value: "16.1" },
                      ],
                    }],
                  }],
                  analyses: [{
                    paramType: "Hazard Ratio (HR)",
                    paramValue: "0.69",
                    ciPctValue: "95",
                    ciLowerLimit: "0.56",
                    ciUpperLimit: "0.85",
                    pValue: "0.0004",
                  }],
                },
              ],
            },
          },
        },
        {
          protocolSection: {
            identificationModule: { nctId: "NCT06999999", briefTitle: "Stopped trial" },
            statusModule: { overallStatus: "TERMINATED" },
          },
        },
      ],
    }),
    {
      id: "src-ct",
      name: "ClinicalTrials.gov Completed Phase 3 API",
      feed_url: "https://clinicaltrials.gov/api/v2/studies",
      source_kind: "api",
      jurisdiction: "GLOBAL_TRIAL",
    },
  );
  assertEquals(ctItems.length, 1);
  assertEquals(ctItems[0].externalId, "NCT06123456");
  assert(ctItems[0].text.includes("640 patients"));
  assert(ctItems[0].text.includes("Hazard Ratio (HR) 0.69"));
  assert(ctItems[0].text.includes("p = 0.0004"));

  const niceItems = parseNiceGuidanceHtml(
    `<ul><li><a href="/guidance/ta1024">Osimertinib for EGFR-mutated non-small-cell lung cancer</a><time datetime="2026-12-01">1 December 2026</time></li></ul>`,
    "https://www.nice.org.uk/guidance/published?ngt=Technology%20appraisal%20guidance",
    {
      id: "src-nice",
      name: "NICE Oncology Technology Appraisals",
      feed_url: "https://www.nice.org.uk/guidance/published",
      source_kind: "html",
      jurisdiction: "UK_MHRA",
    },
  );
  assertEquals(niceItems.length, 1);
  assertEquals(niceItems[0].url, "https://www.nice.org.uk/guidance/ta1024");
  assertEquals(niceItems[0].jurisdiction, "UK_MHRA");

  // requires_primary_doi promotes DOI items and skips items lacking primary DOI/PMID
  const societyItems = await fetchFeedItems(
    {
      id: "src-esmo",
      name: "ESMO Oncology News RSS",
      feed_url: "https://www.esmo.org/rss/feed/esmo-news",
      source_kind: "rss",
      jurisdiction: "EU_EMA",
      requires_primary_doi: true,
    },
    {
      fetchImpl: () =>
        Promise.resolve(
          new Response(
            `<rss><channel>
              <item>
                <title>News without primary study identifier</title>
                <link>https://www.esmo.org/newsroom/press-release-1</link>
                <description>${CLINICAL_TEXT_PADDING}</description>
              </item>
              <item>
                <title>Primary Phase III trial reported in Annals of Oncology</title>
                <link>https://www.esmo.org/newsroom/press-release-2</link>
                <description>Full results published at DOI 10.1016/j.annonc.2026.12.010 in 500 patients. ${CLINICAL_TEXT_PADDING}</description>
                <pubDate>Thu, 03 Dec 2026 09:00:00 GMT</pubDate>
              </item>
            </channel></rss>`,
            { status: 200, headers: { "content-type": "application/rss+xml" } },
          ),
        ),
    },
  );
  assertEquals(societyItems.length, 1);
  assertEquals(societyItems[0].url, "https://doi.org/10.1016/j.annonc.2026.12.010");
  assertEquals(societyItems[0].jurisdiction, "EU_EMA");
});

Deno.test("ingest-feeds isolates per-source errors, enforces auth, persists TDM purge & source_published_at, supports dry_run, and bounds concurrency to 4", async () => {
  const unauthRes = await ingestHandleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { Authorization: "Bearer anon-only" },
    }),
    { cronSecret: "cron-secret" },
  );
  assertEquals(unauthRes.status, 403);

  // Verify raw_text_purge_after rules
  const fetchedAt = new Date("2026-12-07T00:00:00Z");
  assertEquals(
    computeRawTextPurgeAfter(
      { url: "https://www.fda.gov/drugs/example", isOpenAccess: false },
      fetchedAt,
    ),
    null,
  );
  assertEquals(
    computeRawTextPurgeAfter(
      { url: "https://pubmed.ncbi.nlm.nih.gov/12345678/", isOpenAccess: true },
      fetchedAt,
    ),
    null,
  );
  assertEquals(
    computeRawTextPurgeAfter(
      { url: "https://pubmed.ncbi.nlm.nih.gov/12345678/", isOpenAccess: false },
      fetchedAt,
    ),
    "2026-12-21T00:00:00.000Z",
  );

  // Verify bounded concurrency (never > 4 active workers)
  let activeWorkers = 0;
  let maxObservedActive = 0;
  await runWithConcurrency([1, 2, 3, 4, 5, 6, 7, 8, 9], 4, async (n) => {
    activeWorkers += 1;
    maxObservedActive = Math.max(maxObservedActive, activeWorkers);
    await new Promise((r) => setTimeout(r, 5));
    activeWorkers -= 1;
    return n;
  });
  assert(maxObservedActive <= 4 && maxObservedActive >= 2);

  // In-batch authority clustering: secondary STAT summary + primary FDA release sharing NCT05555555
  const plan = await planIngestion([
    {
      title: "STAT report on NCT05555555 Phase III lung cancer trial",
      url: "https://www.statnews.com/2026/12/lung-trial",
      text: `Phase III trial NCT05555555 enrolled 600 lung cancer patients. ${CLINICAL_TEXT_PADDING}`,
      sourceName: "STAT News",
      publishedAt: "2026-12-06T00:00:00Z",
    },
    {
      title: "FDA approves therapy from NCT05555555 for lung cancer",
      url: "https://www.fda.gov/drugs/cancer-approvals/lung-therapy",
      text: `FDA approval based on Phase III trial NCT05555555 in 600 patients. ${CLINICAL_TEXT_PADDING}`,
      sourceName: "FDA Press Releases RSS",
      publishedAt: "2026-12-06T00:00:00Z",
    },
  ], { now: fetchedAt });
  assertEquals(plan.summary.kept, 1);
  assertEquals(plan.summary.suppressedDuplicates, 1);
  assertEquals(plan.kept[0].suppressedByCluster, false);
  assertEquals(plan.kept[0].authorityTier, "us_fda");
  assertEquals(
    plan.kept[0].url,
    "https://www.fda.gov/drugs/cancer-approvals/lung-therapy",
  );
  assertEquals(plan.kept[1].suppressedByCluster, true);

  // Live handler source error isolation, dry_run, source_published_at, and raw_text_purge_after
  const insertedRows: Array<Record<string, unknown>> = [];
  let sourceUpdates = 0;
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
            jurisdiction: "US_FDA",
          },
          {
            id: "pm-src",
            name: "PubMed Closed Abstract",
            feed_url: "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?term=Neoplasms",
            source_kind: "pubmed_query",
            jurisdiction: "GLOBAL_TRIAL",
          },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    insert<T>(_table: string, rows: unknown) {
      const list = Array.isArray(rows) ? rows : [rows];
      insertedRows.push(...(list as Record<string, unknown>[]));
      return Promise.resolve([] as T[]);
    },
    upsert: <T>() => Promise.resolve([] as T[]),
    update: <T>() => {
      sourceUpdates += 1;
      return Promise.resolve([] as T[]);
    },
  } as unknown as SupabaseAdminClient;

  const liveMockFetch: typeof fetch = (input) => {
    const url = String(input);
    if (url.includes("broken.example.org")) {
      return Promise.resolve(
        new Response("<html>Cloudflare challenge</html>", {
          status: 200,
          headers: { "content-type": "text/html" },
        }),
      );
    }
    if (url.includes("esearch.fcgi")) {
      return Promise.resolve(
        new Response(JSON.stringify({ esearchresult: { idlist: ["41222333"] } }), {
          status: 200,
          headers: { "content-type": "application/json" },
        }),
      );
    }
    if (url.includes("efetch.fcgi")) {
      return Promise.resolve(
        new Response(
          `<PubmedArticleSet><PubmedArticle><MedlineCitation><PMID>41222333</PMID><Article><Journal><ISOAbbreviation>J Clin Oncol</ISOAbbreviation></Journal><ArticleTitle>Phase III trial in 420 colorectal cancer patients</ArticleTitle><Abstract><AbstractText>Randomized study of 420 patients. ${CLINICAL_TEXT_PADDING}</AbstractText></Abstract><ArticleDate><Year>2026</Year><Month>12</Month><Day>03</Day></ArticleDate></Article></MedlineCitation><PubmedData><ArticleIdList><ArticleId IdType="doi">10.1200/JCO.26.0001</ArticleId></ArticleIdList></PubmedData></PubmedArticle></PubmedArticleSet>`,
          { status: 200, headers: { "content-type": "text/xml" } },
        ),
      );
    }
    return Promise.resolve(
      new Response(
        `<rss><channel><item>
          <title>FDA approves CAR-T therapy for lymphoma</title>
          <link>https://www.fda.gov/drugs/cancer-approvals/cart-lymphoma</link>
          <description>Phase II trial in 120 lymphoma patients. ${CLINICAL_TEXT_PADDING}</description>
          <pubDate>Wed, 02 Dec 2026 12:00:00 GMT</pubDate>
        </item></channel></rss>`,
        { status: 200, headers: { "content-type": "application/rss+xml" } },
      ),
    );
  };

  // 1) dry_run: true makes zero inserts or source updates
  const dryRes = await ingestHandleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
      body: JSON.stringify({ dry_run: true }),
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      now: fetchedAt,
      sleepFn: () => Promise.resolve(),
      fetchImpl: liveMockFetch,
    },
  );
  assertEquals(dryRes.status, 200);
  const dryBody = await dryRes.json();
  assertEquals(dryBody.dryRun, true);
  assertEquals(dryBody.persisted, 0);
  assertEquals(dryBody.summary.kept, 2);
  assertEquals(insertedRows.length, 0);
  assertEquals(sourceUpdates, 0);

  // 2) Live run inserts both rows with source_published_at & distinct raw_text_purge_after
  const liveRes = await ingestHandleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      now: fetchedAt,
      sleepFn: () => Promise.resolve(),
      fetchImpl: liveMockFetch,
    },
  );

  assertEquals(liveRes.status, 200);
  const body = await liveRes.json();
  assertEquals(body.sourceErrors.length, 1);
  assertEquals(body.persisted, 2);
  assertEquals(insertedRows.length, 2);

  const fdaRow = insertedRows.find((r) =>
    String(r.external_url).includes("fda.gov")
  )!;
  const pubmedRow = insertedRows.find((r) =>
    String(r.external_url).includes("pubmed.ncbi.nlm.nih.gov")
  )!;
  assertEquals(fdaRow.external_url, "https://www.fda.gov/drugs/cancer-approvals/cart-lymphoma");
  assertEquals(fdaRow.source_published_at, "2026-12-02T12:00:00.000Z");
  assertEquals(fdaRow.raw_text_purge_after, null);
  assertEquals(pubmedRow.source_published_at, "2026-12-03T00:00:00.000Z");
  assertEquals(pubmedRow.raw_text_purge_after, "2026-12-21T00:00:00.000Z");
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
      license_tier: "open_access",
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
        if (url.includes("withdrawn-cancer-accelerated-approvals")) {
          return Promise.resolve(
            new Response(
              "<table><tr><td>Melphalan flufenamide</td><td>Multiple myeloma</td><td>02/26/2021</td><td>02/23/2024</td></tr></table>",
              { status: 200, headers: { "content-type": "text/html" } },
            ),
          );
        }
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

// --- 5. Pass 2 Prompt 4 vet-candidates & check-retractions tests ---

Deno.test("vet-candidates callScienceEditorLlm honors config.model, uses responseJsonSchema, skips thinking parts, checks finishReason, and clips raw_text", async () => {
  assertEquals(DEFAULT_LLM_MODEL, "gemini-3.5-flash-lite");
  assertEquals(
    resolveGeminiEndpointUrl(
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent",
      "gemini-2.5-flash",
    ),
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent",
  );

  // Raw text clipping preserves head + outcome tail <= 16000 chars
  const headText = `HEAD_MARKER Phase III trial in 500 breast cancer patients. ${"A".repeat(12000)}`;
  const middleNoise = "M".repeat(8000);
  const tailText = `TAIL_OUTCOME Median overall survival was 28.4 months vs 19.1 months (HR 0.68).`;
  const clipped = clipRawTextForPrompt(`${headText}${middleNoise}${tailText}`);
  assert(clipped.length <= 16000);
  assert(clipped.includes("HEAD_MARKER"));
  assert(clipped.includes("TAIL_OUTCOME"));
  assert(clipped.includes("28.4 months vs 19.1 months"));

  const validEditorJson = {
    headline: "Oral therapy improved survival in breast cancer study",
    badge: "Phase III Trial · Breast Cancer",
    layer1:
      "In 500 patients, median overall survival reached 28.4 months compared with 19.1 months (HR 0.68).",
    layer2: "Given as a daily oral tablet. Common side effects included mild fatigue.",
    study_context:
      "Study context and limits: Phase 3 trial in 500 patients; overall survival 28.4 vs 19.1 months (HR 0.68).",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/90111222/",
    cancer_tag: "Breast",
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
    reasoning: "Clinically meaningful survival gain.",
  };

  let capturedUrl = "";
  let capturedBody: Record<string, unknown> = {};
  let capturedApiKey: string | null = null;

  const llmOutput = await callScienceEditorLlm(
    {
      title: "Phase III breast cancer trial",
      source_name: "Lancet Oncol",
      source_url: "https://pubmed.ncbi.nlm.nih.gov/90111222/",
      published_at: "2026-12-01T00:00:00Z",
      raw_text: `${headText}${middleNoise}${tailText}`,
    },
    {
      apiUrl:
        "https://generativelanguage.googleapis.com/v1beta/models/old-model:generateContent",
      apiKey: "gemini-test-key",
      model: "gemini-2.5-flash-lite",
    },
    (input, init) => {
      capturedUrl = String(input);
      capturedBody = JSON.parse(String(init?.body)) as Record<string, unknown>;
      capturedApiKey = new Headers(init?.headers).get("x-goog-api-key");
      return Promise.resolve(
        new Response(
          JSON.stringify({
            candidates: [
              {
                finishReason: "STOP",
                content: {
                  parts: [
                    {
                      thought: true,
                      text: "Thinking step 1: { malformed not json",
                    },
                    { text: JSON.stringify(validEditorJson) },
                  ],
                },
              },
            ],
          }),
          { status: 200, headers: { "content-type": "application/json" } },
        ),
      );
    },
  );

  assertEquals(
    capturedUrl,
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-lite:generateContent",
  );
  assertEquals(capturedApiKey, "gemini-test-key");
  const genCfg = (capturedBody.generationConfig ?? {}) as Record<
    string,
    unknown
  >;
  assertEquals(genCfg.temperature, 0.1);
  assertEquals(genCfg.maxOutputTokens, 4096);
  assertEquals(genCfg.responseMimeType, "application/json");
  assertEquals("responseSchema" in genCfg, false);
  assert("responseJsonSchema" in genCfg);
  assertEquals(llmOutput.cancer_tag, "Breast");

  // Non-STOP finishReason throws descriptive retryable error
  let finishErr = "";
  try {
    await callScienceEditorLlm(
      {
        title: "Test",
        source_name: "FDA",
        source_url: "https://www.fda.gov/test",
        raw_text: "Trial text in 200 patients.",
      },
      {
        apiUrl:
          "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent",
        apiKey: "gemini-test-key",
        model: "gemini-2.5-flash",
      },
      () =>
        Promise.resolve(
          new Response(
            JSON.stringify({
              candidates: [
                {
                  finishReason: "MAX_TOKENS",
                  content: { parts: [{ text: "{}" }] },
                },
              ],
            }),
            { status: 200 },
          ),
        ),
    );
  } catch (err) {
    finishErr = err instanceof Error ? err.message : String(err);
  }
  assert(finishErr.includes("MAX_TOKENS"));
  assert(finishErr.includes("retryable"));
});

Deno.test("vet-candidates CT.gov whyStopped spares positive-efficacy termination, quarantines safety/SUSPENDED/WITHDRAWN, restricts NCT extraction, and grounds registeredOutcomes", async () => {
  assertEquals(
    isPositiveEfficacyTermination(
      "DSMB recommended early stopping due to overwhelming positive efficacy; no new safety concerns.",
    ),
    true,
  );
  assertEquals(
    isPositiveEfficacyTermination("Lack of efficacy and adverse safety events"),
    false,
  );
  assertEquals(isPositiveEfficacyTermination("Slow accrual"), false);
  assertEquals(isPositiveEfficacyTermination(null), false);

  const filteredNcts = await resolveNctIdsFromPmid("81112222", () =>
    Promise.resolve(
      new Response(
        JSON.stringify([
          {
            annotations: [
              { section: "Ref", exact: "NCT04999999" },
              { section: "Discussion", exact: "NCT04777777" },
              { section: "Abstract", exact: "NCT05111222" },
              { section: "Trial Registration", exact: "NCT05222333" },
            ],
          },
        ]),
        { status: 200 },
      ),
    ),
  );
  assertEquals(filteredNcts, ["NCT05111222", "NCT05222333"]);

  // Positive-efficacy TERMINATED trial + Ref/Discussion NCT exclusion + registeredOutcomes grounding
  const requestedCtIds: string[] = [];
  const positiveStopOutcome = await vetCandidate(
    {
      id: "cand-pos-stop",
      title: "Phase III trial NCT05111222 in metastatic colorectal cancer",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/81112222/",
      raw_text:
        `PMID: 81112222. Phase III trial NCT05111222 randomized 480 patients. Median progression-free survival improved from 8.4 to 14.6 months (HR 0.59). Oral regimen caused manageable diarrhea.\n\n## Discussion\nCompared with historical trial NCT04999999 which terminated for toxicity.\n\n<ReferenceList><Ref>NCT04888888</Ref></ReferenceList>`,
      license_tier: "open_access",
    },
    {
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("annotationsByArticleIds")) {
          return Promise.resolve(
            new Response(
              JSON.stringify([
                {
                  annotations: [
                    { section: "Ref", exact: "NCT04999999" },
                    { section: "Discussion", exact: "NCT04777777" },
                    { section: "Abstract", exact: "NCT05111222" },
                  ],
                },
              ]),
              { status: 200 },
            ),
          );
        }
        if (u.includes("clinicaltrials.gov/api/v2/studies/")) {
          const id = u.split("/studies/")[1]?.split("?")[0] ?? "";
          requestedCtIds.push(id);
          return Promise.resolve(
            new Response(
              JSON.stringify({
                protocolSection: {
                  statusModule: {
                    overallStatus: "TERMINATED",
                    whyStopped:
                      "DSMB recommended early termination for overwhelming efficacy at interim analysis; no new safety concerns.",
                  },
                  outcomesModule: {
                    primaryOutcomes: [
                      {
                        measure: "Progression-Free Survival at 36 months",
                        timeFrame: "36 months",
                      },
                    ],
                  },
                },
              }),
              { status: 200 },
            ),
          );
        }
        return Promise.resolve(new Response("Not found", { status: 404 }));
      },
      callModel: () =>
        Promise.resolve({
          headline:
            "Targeted therapy slowed colorectal cancer growth in Phase 3 study",
          badge: "Phase III Trial · Colorectal Cancer",
          layer1:
            "Among 480 patients, the regimen extended median progression-free survival from 8.4 to 14.6 months (HR 0.59) with primary follow-up at 36 months.",
          layer2:
            "Patients took an oral regimen. Diarrhea was the most common side effect.",
          study_context:
            "Study context and limits: Phase 3 trial NCT05111222 in 480 patients stopped early for positive efficacy; PFS 14.6 vs 8.4 months.",
          primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/81112222/",
          cancer_tag: "Colorectal & GI",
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
          reasoning: "Stopped early for overwhelming positive efficacy.",
        }),
    },
  );

  // Notice: 36 months is grounded ONLY by CT.gov primaryOutcomes, and NCT04999999 in Discussion was NEVER queried!
  assertEquals(requestedCtIds, ["NCT05111222"]);
  assertEquals(positiveStopOutcome.status, "in_review", JSON.stringify(positiveStopOutcome.validatorErrors));
  assert(
    positiveStopOutcome.validatorWarnings.some((w) =>
      w.includes("clinicaltrials_terminated_positive_efficacy:NCT05111222")
    ),
  );

  // SUSPENDED trial is auto-quarantined
  const suspendedOutcome = await vetCandidate(
    {
      id: "cand-suspended",
      title: "Phase II trial NCT05999111",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/82223333/",
      raw_text: "Phase II trial NCT05999111 in 120 patients.",
    },
    {
      callModel: () => {
        throw new Error("Should not call LLM for SUSPENDED trial");
      },
      fetchImpl: () =>
        Promise.resolve(
          new Response(
            JSON.stringify({
              protocolSection: {
                statusModule: {
                  overallStatus: "SUSPENDED",
                  whyStopped: "FDA clinical hold for safety review",
                },
              },
            }),
            { status: 200 },
          ),
        ),
    },
  );
  assertEquals(suspendedOutcome.status, "quarantined_auto");
  assert(
    suspendedOutcome.hardFailReasons[0].includes(
      "clinicaltrials_suspended:NCT05999111",
    ),
  );
});

Deno.test("vet-candidates handleRequest uses real source_name/journal/source_published_at, 3-strike vet_failed, TDM purge RPC, reasoning defects, concurrency<=3, and dry_run", async () => {
  const storyUpserts: Array<Record<string, unknown>> = [];
  const auditInserts: Array<Record<string, unknown>> = [];
  const candidateUpdates: Array<{ query: string; patch: Record<string, unknown> }> = [];
  const rpcCalls: string[] = [];

  const mockCandidates = [
    {
      id: "cand-journal-ok",
      title: "Phase III trial in 600 lung cancer patients",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/95000001/",
      raw_text:
        "Journal: Lancet Oncol | Phase III trial in 600 patients. Median overall survival 22.0 vs 15.0 months (HR 0.65). Oral tablet caused fatigue.",
      sources: { name: "PubMed Oncology API", config: null },
      fetched_at: "2026-12-07T10:00:00Z",
      source_published_at: "2026-12-01T00:00:00Z",
      vet_attempts: 0,
      raw_text_purge_after: null,
    },
    {
      id: "cand-quarantined-defects",
      title: "Phase II FDA approval trial in 200 patients",
      external_url: "https://www.fda.gov/drugs/example-quarantined",
      raw_text: "Phase II trial in 200 patients. Median PFS 9.0 vs 7.8 months.",
      sources: { name: "FDA Oncology Approvals", config: null },
      fetched_at: "2026-12-07T11:00:00Z",
      source_published_at: "2026-12-02T00:00:00Z",
      vet_attempts: 0,
      raw_text_purge_after: null,
    },
    {
      id: "cand-poison-pill",
      title: "Phase III broken candidate",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/95000003/",
      raw_text: "Phase III trial in 400 patients.",
      sources: { name: "PubMed Oncology API", config: null },
      fetched_at: "2026-12-07T12:00:00Z",
      source_published_at: "2026-12-03T00:00:00Z",
      vet_attempts: 2,
      raw_text_purge_after: null,
    },
    {
      id: "cand-retryable-err",
      title: "Phase III transient error candidate",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/95000004/",
      raw_text: "Phase III trial in 410 patients.",
      sources: { name: "PubMed Oncology API", config: null },
      fetched_at: "2026-12-07T13:00:00Z",
      source_published_at: "2026-12-04T00:00:00Z",
      vet_attempts: 0,
      raw_text_purge_after: null,
    },
  ];

  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select: <T>(table: string, query?: string) => {
      if (table === "raw_candidates") {
        assert(query?.includes("sources(name,config)"));
        assert(query?.includes("source_published_at"));
        assert(query?.includes("vet_attempts=lt.3"));
        return Promise.resolve(mockCandidates as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    upsert: <T>(_table: string, row: Record<string, unknown>) => {
      storyUpserts.push(row);
      return Promise.resolve([{ id: `story-for-${row.raw_candidate_id}` }] as unknown as T[]);
    },
    insert: <T>(_table: string, row: Record<string, unknown>) => {
      auditInserts.push(row);
      return Promise.resolve([] as T[]);
    },
    update: <T>(_table: string, query: string, patch: Record<string, unknown>) => {
      candidateUpdates.push({ query, patch });
      return Promise.resolve([] as T[]);
    },
    rpc: (fnName: string) => {
      rpcCalls.push(fnName);
      return Promise.resolve({ data: 2, error: null });
    },
  } as unknown as SupabaseAdminClient;

  let activeCalls = 0;
  let maxActiveCalls = 0;

  const modelCaller = async (cand: { id: string }) => {
    activeCalls += 1;
    maxActiveCalls = Math.max(maxActiveCalls, activeCalls);
    await new Promise((r) => setTimeout(r, 8));
    try {
      if (cand.id === "cand-poison-pill" || cand.id === "cand-retryable-err") {
        throw new Error("Gemini candidate did not finish cleanly (retryable): finishReason=RECITATION");
      }
      if (cand.id === "cand-quarantined-defects") {
        return {
          headline: "Marginal therapy is a breakthrough!",
          badge: "Phase II Trial · Breast Cancer",
          layer1: "Patients had 99% response rate.",
          layer2: "Given intravenously.",
          study_context: "Study context and limits: Phase 2 study in 200 patients.",
          primary_source_url: "https://www.fda.gov/drugs/example-quarantined",
          cancer_tag: "Breast" as const,
          evidence_stage: "phase_2_trial" as const,
          jurisdiction: "US_FDA" as const,
          approval_pathway: "regular" as const,
          is_supportive_care: false,
          evidence_stage_score: 18,
          human_relevance_score: 18,
          readability_score: 18,
          constructive_hope_score: 15, // fails ESMO-MCBS gate
          hard_fail_triggered: false,
          hard_fail_reasons: [],
          reasoning: "Marginal gain.",
        };
      }
      return {
        headline: "Oral therapy improved lung cancer survival in Phase 3 study",
        badge: "Phase III Trial · Lung Cancer",
        layer1:
          "In 600 patients, oral therapy extended median overall survival to 22.0 months compared with 15.0 months (HR 0.65).",
        layer2: "Taken as daily oral tablets. Fatigue was common.",
        study_context:
          "Study context and limits: Phase 3 trial in 600 patients; overall survival 22.0 vs 15.0 months.",
        primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/95000001/",
        cancer_tag: "Lung" as const,
        evidence_stage: "phase_3_trial" as const,
        jurisdiction: "GLOBAL_TRIAL" as const,
        approval_pathway: "not_applicable" as const,
        is_supportive_care: false,
        evidence_stage_score: 23,
        human_relevance_score: 22,
        readability_score: 21,
        constructive_hope_score: 21,
        hard_fail_triggered: false,
        hard_fail_reasons: [],
        reasoning: "Clinically meaningful OS improvement.",
      };
    } finally {
      activeCalls -= 1;
    }
  };

  const now = new Date("2026-12-08T00:00:00Z");

  // 1) dry_run: true makes zero writes and zero RPC calls
  const dryRes = await vetHandleRequest(
    new Request("https://edge.local/vet-candidates", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
      body: JSON.stringify({ dry_run: true }),
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      callModel: modelCaller,
      skipExternalIntegrityChecks: true,
      now,
    },
  );
  assertEquals(dryRes.status, 200);
  const dryBody = await dryRes.json();
  assertEquals(dryBody.dryRun, true);
  assertEquals(dryBody.processed, 4);
  assertEquals(storyUpserts.length, 0);
  assertEquals(auditInserts.length, 0);
  assertEquals(candidateUpdates.length, 0);
  assertEquals(rpcCalls.length, 0);

  // 2) Live run executes sequentially (concurrency=1), persists real metadata, logs defects in reasoning, marks 3rd strike vet_failed, and calls purge RPC
  const liveRes = await vetHandleRequest(
    new Request("https://edge.local/vet-candidates", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
      body: JSON.stringify({ batchSize: 10 }),
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      callModel: modelCaller,
      skipExternalIntegrityChecks: true,
      now,
    },
  );
  assertEquals(liveRes.status, 200);
  const liveBody = await liveRes.json();
  assertEquals(maxActiveCalls, 1);
  assertEquals(liveBody.inReview, 1);
  assertEquals(liveBody.quarantined, 1);
  assertEquals(liveBody.vetFailed, 1);
  assertEquals(liveBody.purgedExpiredTexts, true);
  assertEquals(rpcCalls, [
    "expire_stale_pending_candidates",
    "purge_expired_raw_candidate_texts",
  ]);

  assertEquals(storyUpserts.length, 1);
  const okStory = storyUpserts.find((s) =>
    s.raw_candidate_id === "cand-journal-ok"
  )!;
  assertEquals(okStory.source_name, "Lancet Oncol");
  assertEquals(okStory.source_published_at, "2026-12-01T00:00:00Z");

  const quarantinedAudit = auditInserts.find((a) =>
    a.raw_candidate_id === "cand-quarantined-defects"
  )!;
  assertEquals(quarantinedAudit.story_id, null);
  const quarantinedReasoning = String(
    (quarantinedAudit.raw_llm_json as { reasoning?: string }).reasoning ?? "",
  );
  assert(quarantinedReasoning.includes("Post-validator defects:"));
  assert(quarantinedReasoning.includes("ungrounded_number:99"));

  const okCandUpdate = candidateUpdates.find((u) =>
    u.query.includes("cand-journal-ok")
  )!;
  assertEquals(
    okCandUpdate.patch.raw_text_purge_after,
    "2026-12-22T00:00:00.000Z",
  );

  const fdaCandUpdate = candidateUpdates.find((u) =>
    u.query.includes("cand-quarantined-defects")
  )!;
  assertEquals(fdaCandUpdate.patch.raw_text_purge_after, undefined);

  const poisonUpdate = candidateUpdates.find((u) =>
    u.query.includes("cand-poison-pill")
  )!;
  assertEquals(poisonUpdate.patch.vet_attempts, 3);
  assertEquals(poisonUpdate.patch.status, "vet_failed");
  assertEquals(poisonUpdate.patch.ingest_status, "vetted_fail");
  assert(String(poisonUpdate.patch.last_vet_error).includes("RECITATION"));

  const retryUpdate = candidateUpdates.find((u) =>
    u.query.includes("cand-retryable-err")
  )!;
  assertEquals(retryUpdate.patch.vet_attempts, 1);
  assertEquals(retryUpdate.patch.status, undefined);
});

Deno.test("check-retractions defaults to batchSize 400, sweeps PubMed DOI-less retractions + DOI backfill, FDA withdrawn accelerated approvals, CT.gov status changes, concurrency=8, and dry_run", async () => {
  assertEquals(DEFAULT_RETRACTION_BATCH_SIZE, 400);
  assertEquals(RETRACTION_CONCURRENCY, 8);

  // Unit check for PubMed efetch XML retraction + DOI extraction
  const pmMap = await fetchPubmedRetractionStatuses(
    ["40000001", "40000002"],
    () =>
      Promise.resolve(
        new Response(
          `<PubmedArticleSet>
            <PubmedArticle>
              <MedlineCitation>
                <PMID>40000001</PMID>
                <Article>
                  <PublicationTypeList>
                    <PublicationType>Journal Article</PublicationType>
                    <PublicationType>Retracted Publication</PublicationType>
                  </PublicationTypeList>
                </Article>
                <CommentsCorrectionsList>
                  <CommentsCorrections RefType="RetractionIn"><PMID>40999001</PMID></CommentsCorrections>
                </CommentsCorrectionsList>
              </MedlineCitation>
            </PubmedArticle>
            <PubmedArticle>
              <MedlineCitation>
                <PMID>40000002</PMID>
                <Article>
                  <PublicationTypeList><PublicationType>Expression of Concern</PublicationType></PublicationTypeList>
                </Article>
              </MedlineCitation>
              <PubmedData>
                <ArticleIdList><ArticleId IdType="doi">10.1000/resolved.eoc</ArticleId></ArticleIdList>
              </PubmedData>
            </PubmedArticle>
          </PubmedArticleSet>`,
          { status: 200, headers: { "content-type": "text/xml" } },
        ),
      ),
  );
  assert(pmMap.get("40000001")!.reasons.includes("pubmed_retracted_publication:40000001"));
  assert(pmMap.get("40000001")!.reasons.includes("pubmed_retractionin:40000001"));
  assert(pmMap.get("40000002")!.reasons.includes("pubmed_expression_of_concern:40000002"));
  assertEquals(pmMap.get("40000002")!.doi, "10.1000/resolved.eoc");

  // Unit check for FDA withdrawn accelerated approvals HTML parsing + matching (incl. SCLC vs NSCLC guard & regular sparing)
  const fdaHtml = `<table>
    <tr><th>Drug Name</th><th>Indication</th><th>Withdrawn Date</th></tr>
    <tr>
      <td><a href="/drugs/resources-information-approved-drugs/withdrawn-exkivity">Exkivity (mobocertinib)</a></td>
      <td>Adult patients with locally advanced or metastatic non-small cell lung cancer (NSCLC) with EGFR exon 20 insertion mutations</td>
      <td>2024-07-10</td>
    </tr>
    <tr>
      <td>Opdivo (nivolumab)</td>
      <td>Patients with metastatic small cell lung cancer (SCLC) with progression after platinum-based chemotherapy</td>
      <td>2021-01-01</td>
    </tr>
  </table>`;
  const parsedFda = parseFdaWithdrawnApprovalsHtml(fdaHtml);
  assertEquals(parsedFda.length, 2);
  assert(
    matchFdaWithdrawnApproval(
      {
        id: "s-nsclc-accel",
        headline: "FDA accelerated approval for Exkivity (mobocertinib) in EGFR exon 20 NSCLC",
        primary_source_url: "https://www.fda.gov/drugs/example-exkivity",
        jurisdiction: "US_FDA",
        approval_pathway: "accelerated",
        retraction_status: "clear",
      },
      parsedFda,
    ) !== null,
  );
  assertEquals(
    matchFdaWithdrawnApproval(
      {
        id: "s-nsclc-nivolumab",
        headline: "FDA accelerated approval for Opdivo (nivolumab) in non-small cell lung cancer (NSCLC)",
        primary_source_url: "https://www.fda.gov/drugs/example-opdivo-nsclc",
        jurisdiction: "US_FDA",
        approval_pathway: "accelerated",
        retraction_status: "clear",
      },
      parsedFda,
    ),
    null,
  );
  assertEquals(
    matchFdaWithdrawnApproval(
      {
        id: "s-regular-spared",
        headline: "FDA regular approval for Exkivity (mobocertinib) in EGFR NSCLC",
        primary_source_url: "https://www.fda.gov/drugs/example-regular",
        jurisdiction: "US_FDA",
        approval_pathway: "regular",
        retraction_status: "clear",
      },
      parsedFda,
    ),
    null,
  );

  // Full handleRequest sweep across all 4 channels + DOI backfill + dry_run
  const storyUpdates: Array<{ query: string; patch: Record<string, unknown> }> = [];
  const candBackfills: Array<{ query: string; patch: Record<string, unknown> }> = [];
  const auditLogs: Array<Record<string, unknown>> = [];
  let fdaTableFetchCount = 0;

  const publishedStories = [
    {
      id: "story-pm-retracted",
      raw_candidate_id: "cand-pm-ret",
      headline: "DOI-less PubMed study",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40000001/",
      retraction_status: "clear",
    },
    {
      id: "story-epmc-doi-backfill",
      raw_candidate_id: "cand-epmc-backfill",
      headline: "PubMed story with DOI resolved via Europe PMC and retracted on Crossref",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40000003/",
      retraction_status: "clear",
    },
    {
      id: "story-fda-withdrawn",
      raw_candidate_id: null,
      headline: "FDA grants accelerated approval to mobocertinib for EGFR NSCLC",
      primary_source_url: "https://www.fda.gov/drugs/resources-information-approved-drugs/withdrawn-exkivity",
      jurisdiction: "US_FDA",
      approval_pathway: "accelerated",
      retraction_status: "clear",
    },
    {
      id: "story-ct-suspended",
      raw_candidate_id: null,
      headline: "Trial later placed on safety hold",
      primary_source_url: "https://clinicaltrials.gov/study/NCT05888111",
      retraction_status: "clear",
      extracted_ids: { nct_ids: ["NCT05888111"] },
    },
    {
      id: "story-ct-positive-stop",
      raw_candidate_id: null,
      headline: "Trial stopped early for positive efficacy",
      primary_source_url: "https://clinicaltrials.gov/study/NCT05888222",
      retraction_status: "clear",
      extracted_ids: { nct_ids: ["NCT05888222"] },
    },
  ];

  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select: <T>(table: string, query?: string) => {
      if (table === "stories") {
        assert(query?.includes("limit=400"));
        return Promise.resolve(publishedStories as unknown as T[]);
      }
      if (table === "raw_candidates") {
        return Promise.resolve([
          { id: "cand-pm-ret", extracted_ids: { pmid: "40000001" } },
          { id: "cand-epmc-backfill", extracted_ids: { pmid: "40000003" } },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    update: <T>(table: string, query: string, patch: Record<string, unknown>) => {
      if (table === "stories") storyUpdates.push({ query, patch });
      if (table === "raw_candidates") candBackfills.push({ query, patch });
      return Promise.resolve([] as T[]);
    },
    insert: <T>(_table: string, row: Record<string, unknown>) => {
      auditLogs.push(row);
      return Promise.resolve([] as T[]);
    },
    upsert: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const mockFetch: typeof fetch = (input) => {
    const url = String(input);
    if (url.includes("withdrawn-cancer-accelerated-approvals")) {
      fdaTableFetchCount += 1;
      return Promise.resolve(new Response(fdaHtml, { status: 200 }));
    }
    if (url.includes("eutils.ncbi.nlm.nih.gov")) {
      return Promise.resolve(
        new Response(
          `<PubmedArticleSet>
            <PubmedArticle>
              <MedlineCitation>
                <PMID>40000001</PMID>
                <Article><PublicationTypeList><PublicationType>Retracted Publication</PublicationType></PublicationTypeList></Article>
              </MedlineCitation>
            </PubmedArticle>
            <PubmedArticle>
              <MedlineCitation>
                <PMID>40000003</PMID>
                <Article><PublicationTypeList><PublicationType>Journal Article</PublicationType></PublicationTypeList></Article>
              </MedlineCitation>
            </PubmedArticle>
          </PubmedArticleSet>`,
          { status: 200 },
        ),
      );
    }
    if (url.includes("ebi.ac.uk/europepmc/webservices/rest/search")) {
      if (url.includes("40000003")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({
              resultList: {
                result: [{ pmid: "40000003", doi: "10.1000/backfilled.doi" }],
              },
            }),
            { status: 200 },
          ),
        );
      }
      return Promise.resolve(
        new Response(JSON.stringify({ resultList: { result: [] } }), { status: 200 }),
      );
    }
    if (url.includes("api.crossref.org/works/10.1000%2Fbackfilled.doi")) {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            message: {
              "updated-by": [{ type: "retraction", DOI: "10.1000/ret-notice" }],
            },
          }),
          { status: 200 },
        ),
      );
    }
    if (url.includes("clinicaltrials.gov/api/v2/studies/NCT05888111")) {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            protocolSection: {
              statusModule: { overallStatus: "SUSPENDED", whyStopped: "Toxicity" },
            },
          }),
          { status: 200 },
        ),
      );
    }
    if (url.includes("clinicaltrials.gov/api/v2/studies/NCT05888222")) {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            protocolSection: {
              statusModule: {
                overallStatus: "TERMINATED",
                whyStopped: "Stopped early for overwhelming positive efficacy at interim analysis",
              },
            },
          }),
          { status: 200 },
        ),
      );
    }
    return Promise.resolve(new Response("ok", { status: 200 }));
  };

  // Dry run verifies zero writes
  const dryRes = await retractionHandleRequest(
    new Request("https://edge.local/check-retractions", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
      body: JSON.stringify({ dry_run: true }),
    }),
    { cronSecret: "cron-secret", supabase: mockSupabase, fetchImpl: mockFetch },
  );
  assertEquals(dryRes.status, 200);
  const dryBody = await dryRes.json();
  assertEquals(dryBody.dryRun, true);
  assertEquals(dryBody.flagged, 4);
  assertEquals(dryBody.clear, 1);
  assertEquals(storyUpdates.length, 0);
  assertEquals(candBackfills.length, 0);
  assertEquals(auditLogs.length, 0);

  // Live run writes flagged updates, audit logs, DOI backfill, and fetches FDA table once
  fdaTableFetchCount = 0;
  const liveRes = await retractionHandleRequest(
    new Request("https://edge.local/check-retractions", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    { cronSecret: "cron-secret", supabase: mockSupabase, fetchImpl: mockFetch },
  );
  assertEquals(liveRes.status, 200);
  const liveBody = await liveRes.json();
  assertEquals(fdaTableFetchCount, 1);
  assertEquals(liveBody.swept, 5);
  assertEquals(liveBody.flagged, 4);
  assertEquals(liveBody.clear, 1);
  assertEquals(liveBody.backfilledDois, 1);
  assertEquals(auditLogs.length, 4);
  assertEquals(candBackfills.length, 1);
  assertEquals(
    (candBackfills[0].patch.extracted_ids as { doi?: string }).doi,
    "10.1000/backfilled.doi",
  );
  assertEquals(
    storyUpdates.filter((u) => u.patch.retraction_status === "flagged").length,
    4,
  );
  assertEquals(
    storyUpdates.some((u) =>
      u.query.includes("story-ct-positive-stop") &&
      u.patch.retraction_status === undefined
    ),
    true,
  );

  // Quick check of fetchFdaWithdrawnApprovals HTTP failure warning
  const fdaFail = await fetchFdaWithdrawnApprovals(() =>
    Promise.resolve(new Response("Service unavailable", { status: 503 }))
  );
  assertEquals(fdaFail.entries.length, 0);
  assertEquals(fdaFail.warnings, ["fda_withdrawn_table_http_503"]);
});

Deno.test("post_validator rejects manual draft placeholders and handles null raw_text safely", () => {
  const placeholderResult = validateDraft(
    {
      badge: "Manual Draft Required \u00B7 Breast",
      headline: "Phase III trial of adjuvant therapy in triple-negative breast cancer",
      layer1:
        "[Manual draft required] Closed-access citation held by the free-tier license guard.",
      layer2:
        "[TBD] Summarize treatment delivery and side effects from the primary publication.",
      study_context:
        "Study context and limits: [insert enrollment count] patients in multicenter trial.",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40998877/",
      cancer_tag: "Breast",
      evidence_stage: "phase_3_trial",
      jurisdiction: "GLOBAL_TRIAL",
      approval_pathway: "not_applicable",
    },
    {
      title: "Phase III trial of adjuvant therapy in triple-negative breast cancer",
      raw_text: "Phase III trial in breast cancer patients.",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/40998877/",
    },
  );
  assertEquals(placeholderResult.valid, false);
  assert(
    placeholderResult.errors.includes("badge:unreplaced_manual_draft_placeholder"),
  );
  assert(
    placeholderResult.errors.includes("layer1:unreplaced_manual_draft_placeholder"),
  );
  assert(
    placeholderResult.errors.includes("layer2:unreplaced_manual_draft_placeholder"),
  );
  assert(
    placeholderResult.errors.includes(
      "study_context:unreplaced_manual_draft_placeholder",
    ),
  );

  // Null raw_text after 14-day TDM purge must never throw or interpolate literal "null"
  const purgedOk = validateDraft(
    {
      badge: "Phase III Trial \u00B7 Lung Cancer",
      headline: "Oral therapy improved progression-free survival in lung cancer study",
      layer1:
        "In a Phase 3 study of 420 patients, oral therapy extended median progression-free survival to 18.2 months compared with 11.4 months.",
      layer2:
        "Participants took a daily oral tablet with routine blood tests. Fatigue and mild nausea were the most common side effects.",
      study_context:
        "Study context and limits: Randomized Phase 3 trial in 420 adults; median progression-free survival 18.2 vs 11.4 months.",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40111222/",
      cancer_tag: "Lung",
      evidence_stage: "phase_3_trial",
      jurisdiction: "GLOBAL_TRIAL",
      approval_pathway: "not_applicable",
    },
    {
      title: "Phase III oral therapy in 420 lung cancer patients",
      raw_text: null as unknown as string,
      external_url: "https://pubmed.ncbi.nlm.nih.gov/40111222/",
      editor_grounding_notes:
        "Median PFS 18.2 months vs 11.4 months in 420 patients.",
    },
  );
  assertEquals(purgedOk.valid, true, JSON.stringify(purgedOk.errors));

  const purgedUngrounded = validateDraft(
    {
      badge: "Phase III Trial \u00B7 Lung Cancer",
      headline: "Oral therapy improved progression-free survival in lung cancer study",
      layer1:
        "In a Phase 3 study of 420 patients, median progression-free survival reached 29.5 months compared with 11.4 months.",
      layer2:
        "Participants took a daily oral tablet with routine blood tests.",
      study_context:
        "Study context and limits: Phase 3 trial in 420 patients.",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40111222/",
      cancer_tag: "Lung",
      evidence_stage: "phase_3_trial",
      jurisdiction: "GLOBAL_TRIAL",
      approval_pathway: "not_applicable",
    },
    {
      title: "Phase III oral therapy in 420 lung cancer patients",
      raw_text: null as unknown as string,
      external_url: "https://pubmed.ncbi.nlm.nih.gov/40111222/",
    },
  );
  assertEquals(purgedUngrounded.valid, false);
  assert(
    purgedUngrounded.errors.includes("layer1:ungrounded_number:29.5"),
  );
});

Deno.test("post_validator relaxes sentence counts to 4/6/5, grounds published_at years, and expands source number-words & rounded decimals", () => {
  assertEquals(FIELD_LIMITS.layer1.maxSentences, 4);
  assertEquals(FIELD_LIMITS.layer2.maxSentences, 6);
  assertEquals(FIELD_LIMITS.study_context.maxSentences, 5);

  const srcExpanded = extractPhasesAndNumbers(
    "Single dose once daily, twice weekly, double blind, triple therapy, quadruple regimen, half of patients, twenty-one to twenty-eight day cycle, hundred participants; 31.48% and 0.628.",
    {
      expandSubLabels: true,
      expandNumberWords: true,
      expandRoundedDecimals: true,
    },
  );
  for (
    const tok of [
      "1",
      "2",
      "3",
      "4",
      "21",
      "28",
      "100",
      "0.5",
      "50",
      "31.48",
      "31.5",
      "31",
      "0.628",
      "0.63",
      "0.6",
    ]
  ) {
    assert(
      srcExpanded.numbers.has(tok),
      `Expected expanded token ${tok} in ${[...srcExpanded.numbers].join(",")}`,
    );
  }
  assertEquals(srcExpanded.numbers.has("20"), false);

  const validDraft = validateDraft(
    {
      badge: "Phase 3 Trial \u00B7 Melanoma",
      headline: "Targeted regimen tested in advanced melanoma in 2026",
      layer1:
        "Sentence one covers 31.5% tumor shrinkage compared with 15.2% on placebo (rounded from 31.48%). Sentence two notes half (50%) needed 1 daily pill or 2 doses per week. Sentence three explains HR 0.63 (from 0.628) over a 21-to-28 day cycle. Sentence four stays within the four-sentence cap.",
      layer2:
        "First sentence explains mechanism. Second covers oral dosing 1 time daily and 2 times weekly. Third notes 3 supportive drugs and 4-drug regimen. Fourth lists 24-hour monitoring. Fifth lists 100 patients evaluated in safety. Sixth stays within six sentences.",
      study_context:
        "Study context and limits: Published in 2026. Second sentence gives 31% vs 15.2% response rate. Third notes HR 0.6. Fourth covers follow-up. Fifth notes limits.",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/41000999/",
      cancer_tag: "Melanoma",
      evidence_stage: "phase_3_trial",
      jurisdiction: "GLOBAL_TRIAL",
      approval_pathway: "not_applicable",
    },
    {
      title: "Phase III trial in advanced melanoma",
      raw_text:
        "Single daily dose or twice weekly schedule with triple or quadruple combination across a twenty-one to twenty-eight day cycle and twenty-four hour observation in one hundred patients. Response occurred in half of patients (31.48% vs 15.2%; HR 0.628).",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/41000999/",
      published_at: "2026-12-04T00:00:00.000Z",
    },
  );
  assertEquals(validDraft.valid, true, JSON.stringify(validDraft.errors));

  // Source 0.628 (< 10) must NOT round to integer "1"; "1" is not in source text here.
  const noSubTenRound = validateDraft(
    {
      badge: "Phase 3 Trial \u00B7 Melanoma",
      headline: "Targeted regimen tested in melanoma",
      layer1: "Response rate was 1% across the cohort.",
      layer2: "Oral tablet taken daily.",
      study_context: "Study context and limits: Phase 3 trial.",
      primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/41000999/",
    },
    {
      title: "Phase III melanoma study",
      raw_text: "Hazard ratio was 0.628 in the melanoma study.",
      external_url: "https://pubmed.ncbi.nlm.nih.gov/41000999/",
    },
  );
  assertEquals(noSubTenRound.valid, false);
  assert(noSubTenRound.errors.includes("layer1:ungrounded_number:1"));
});

