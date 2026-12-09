// Unit tests for Pass 3 ingest-feeds fixes and adapters.
// Run with: deno test supabase/functions/ingest-feeds supabase/functions/_shared

import {
  assert,
  assertEquals,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  classifySourceAuthority,
  resolveClusterWinner,
} from "../_shared/dedupe.ts";
import { countSubstantiveWords, prefilter } from "../_shared/prefilter.ts";
import type { SupabaseAdminClient } from "../_shared/supabase_client.ts";
import {
  createNcbiRateLimiter,
  DETAIL_ENRICHABLE_HOSTS,
  enrichShortTrustedFeedItems,
  extractDetailPageContent,
  fetchEuropePmcQuery,
  fetchFdaHtmlApprovals,
  fetchFeedItems,
  fetchGovUkSearchApi,
  fetchOpenFdaShortages,
  fetchPmcOaQuery,
  fetchPubmedQuery,
  handleRequest,
  HTTPS_UPGRADEABLE_HOSTS,
  isPermissiveOpenAccessLicense,
  isPublicDomainUrl,
  NCBI_MIN_SPACING_NO_KEY_MS,
  NCBI_MIN_SPACING_WITH_KEY_MS,
  parseAtomEntries,
  parseFdaApprovalHtml,
  parseGovUkSearchResponse,
  parseOpenFdaShortagesResponse,
  parsePmcEfetchXml,
  parseRssItems,
  planIngestion,
  resolveEmaEparAuthorizationDate,
  type SourceRecord,
} from "./index.ts";

Deno.test("ingest-feeds upgrades http:// links for trusted hosts in RSS/Atom and rejects untrusted http:// hosts", () => {
  assert(HTTPS_UPGRADEABLE_HOSTS.has("www.fda.gov"));
  assert(HTTPS_UPGRADEABLE_HOSTS.has("www.cancer.gov"));
  assert(HTTPS_UPGRADEABLE_HOSTS.has("www.ema.europa.eu"));
  assert(HTTPS_UPGRADEABLE_HOSTS.has("www.gov.uk"));
  assert(HTTPS_UPGRADEABLE_HOSTS.has("recalls-rappels.canada.ca"));
  assert(HTTPS_UPGRADEABLE_HOSTS.has("www.esmo.org"));
  assert(HTTPS_UPGRADEABLE_HOSTS.has("mascc.org"));

  const rss = `<?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0">
    <channel>
      <item>
        <title>FDA approves targeted therapy for lung cancer</title>
        <link>http://www.fda.gov/drugs/cancer-approvals/lung-targeted-therapy</link>
        <description>FDA granted regular approval based on a Phase 3 randomized clinical trial.</description>
        <pubDate>Thu, 03 Dec 2026 12:00:00 GMT</pubDate>
      </item>
      <item>
        <title>FDA biologics permalink via http guid</title>
        <link/>
        <guid isPermaLink="true">http://www.fda.gov/vaccines-blood-biologics/car-t-update</guid>
        <description>Biologics approval update for relapsed myeloma patients.</description>
        <pubDate>Thu, 03 Dec 2026 12:30:00 GMT</pubDate>
      </item>
      <item>
        <title>Untrusted insecure blog post</title>
        <link>http://untrusted-blog.example.com/cancer-news</link>
        <description>Should be dropped because host is not in HTTPS_UPGRADEABLE_HOSTS.</description>
        <pubDate>Thu, 03 Dec 2026 13:00:00 GMT</pubDate>
      </item>
      <item>
        <title>Untrusted insecure guid permalink</title>
        <guid isPermaLink="true">http://untrusted-blog.example.com/guid-story</guid>
        <description>Should also be dropped.</description>
      </item>
    </channel>
  </rss>`;

  const rssItems = parseRssItems(rss);
  assertEquals(rssItems.length, 2);
  assertEquals(
    rssItems[0].url,
    "https://www.fda.gov/drugs/cancer-approvals/lung-targeted-therapy",
  );
  assertEquals(
    rssItems[1].url,
    "https://www.fda.gov/vaccines-blood-biologics/car-t-update",
  );

  const atom = `<?xml version="1.0" encoding="utf-8"?>
  <feed xmlns="http://www.w3.org/2005/Atom">
    <entry>
      <title>MHRA oncology drug safety update</title>
      <link rel="alternate" href="http://www.gov.uk/drug-safety-update/oncology-update" />
      <published>2026-12-03T10:00:00Z</published>
      <summary>MHRA safety guidance for patients receiving targeted cancer therapy.</summary>
    </entry>
    <entry>
      <title>Untrusted Atom entry</title>
      <link rel="alternate" href="http://evil.example.net/article" />
      <published>2026-12-03T10:00:00Z</published>
      <summary>Should be rejected.</summary>
    </entry>
  </feed>`;

  const atomItems = parseAtomEntries(atom);
  assertEquals(atomItems.length, 1);
  assertEquals(
    atomItems[0].url,
    "https://www.gov.uk/drug-safety-update/oncology-update",
  );
});

Deno.test("ingest-feeds enriches short regulatory RSS items (18 words) via detail HTML to pass 40-word prefilter and caps fetches at 6", async () => {
  assert(DETAIL_ENRICHABLE_HOSTS.has("www.fda.gov"));
  assert(DETAIL_ENRICHABLE_HOSTS.has("www.gov.uk"));
  assert(DETAIL_ENRICHABLE_HOSTS.has("www.ema.europa.eu"));

  const shortTeaser =
    "FDA approved oral targeted therapy for adults with advanced non-small cell lung cancer after a Phase 3 study.";
  assertEquals(countSubstantiveWords(shortTeaser), 18);

  // Confirm raw 18-word teaser alone fails the 40-word prefilter.
  const preBefore = prefilter({
    title: "FDA approves oral therapy for lung cancer",
    url: "https://www.fda.gov/drugs/resources-information-approved-drugs/oral-lung-therapy",
    text: shortTeaser,
    sourceName: "FDA Press Releases RSS",
    isGeneralFeed: true,
    publishedAt: "2026-12-05T00:00:00Z",
    now: new Date("2026-12-07T00:00:00Z"),
  });
  assertEquals(preBefore.keep, false);
  assert(preBefore.reasons.includes("paywall_or_stub_snippet"));

  const detailHtml = `<!DOCTYPE html>
  <html>
    <head><title>FDA Approval</title><style>.hidden{display:none}</style></head>
    <body>
      <nav>Skip to main content Home Drugs Press Announcements</nav>
      <main>
        <article>
          <h1>FDA approves oral therapy for non-small cell lung cancer</h1>
          <p>On December 5, 2026, the U.S. Food and Drug Administration granted regular approval to oral therapy for adult patients with metastatic non-small cell lung cancer harboring EGFR mutations in trial NCT05987654.</p>
          <p>Efficacy was evaluated in 540 randomized patients across multicenter clinics. Median progression-free survival was 22.4 months in the treatment arm compared with 14.1 months in the control arm (hazard ratio 0.64; p &lt; 0.0001). Common adverse reactions included fatigue, rash, and diarrhea.</p>
          <script>window.trackEvent("noise");</script>
        </article>
      </main>
      <footer>U.S. Food and Drug Administration footer links</footer>
    </body>
  </html>`;

  const fetchedDetailUrls: string[] = [];
  const source: SourceRecord = {
    id: "src-fda-press",
    name: "FDA Press Releases RSS",
    feed_url:
      "https://www.fda.gov/about-fda/contact-fda/stay-informed/rss-feeds/press-releases/rss.xml",
    source_kind: "rss",
    jurisdiction: "US_FDA",
    is_general_feed: true,
  };

  // Build 8 oncology items + 1 non-oncology item to verify relevance skip and 6-fetch cap.
  const items = [
    {
      title: "FDA updates peanut butter labeling rules",
      url: "https://www.fda.gov/news-events/press-announcements/peanut-butter",
      text: "FDA issued routine food labeling guidance for packaged peanut butter products.",
      publishedAt: "2026-12-05T00:00:00Z",
    },
    ...Array.from({ length: 8 }, (_, idx) => ({
      title: `FDA approves oral therapy ${idx + 1} for lung cancer`,
      url: `https://www.fda.gov/drugs/resources-information-approved-drugs/oral-lung-therapy-${idx + 1}`,
      text: shortTeaser,
      publishedAt: "2026-12-05T00:00:00Z",
    })),
  ];

  const enriched = await enrichShortTrustedFeedItems(items, source, {
    fetchImpl: (input) => {
      const u = String(input);
      fetchedDetailUrls.push(u);
      return Promise.resolve(
        new Response(detailHtml, {
          status: 200,
          headers: { "content-type": "text/html; charset=utf-8" },
        }),
      );
    },
  });

  // Non-oncology item must not consume a detail fetch, and cap must stop at 6 fetches.
  assertEquals(fetchedDetailUrls.length, 6);
  assert(!fetchedDetailUrls.some((u) => u.includes("peanut-butter")));

  const firstOncology = enriched[1];
  assert(countSubstantiveWords(firstOncology.text) >= 60);
  assert(firstOncology.text.includes("NCT05987654"));
  assert(firstOncology.text.includes("p < 0.0001"));
  assert(!firstOncology.text.includes("Skip to main content"));
  assert(!firstOncology.text.includes("window.trackEvent"));
  assert(!firstOncology.text.includes("footer links"));
  assertEquals(firstOncology.licenseTier, "public_domain");

  const preAfter = prefilter({
    title: firstOncology.title,
    url: firstOncology.url,
    text: firstOncology.text,
    sourceName: source.name,
    isGeneralFeed: true,
    publishedAt: firstOncology.publishedAt,
    now: new Date("2026-12-07T00:00:00Z"),
  });
  assertEquals(preAfter.keep, true, JSON.stringify(preAfter.reasons));
});

Deno.test("ingest-feeds society feeds (requires_primary_doi) extract primary DOI/PMID/NCT without persisting copyrighted prose", async () => {
  const esmoSource: SourceRecord = {
    id: "src-esmo",
    name: "ESMO Oncology News RSS",
    feed_url: "https://www.esmo.org/rss/feed/esmo-news",
    source_kind: "rss",
    jurisdiction: "EU_EMA",
    requires_primary_doi: true,
    is_general_feed: false,
  };

  const rssXml = `<?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0">
    <channel>
      <item>
        <title>Phase 3 colorectal cancer trial reports survival gain</title>
        <link>http://www.esmo.org/newsroom/esmo-news/colorectal-phase3-trial</link>
        <description>Short ESMO teaser announcing new randomized Phase 3 survival results in 620 colorectal cancer patients.</description>
        <pubDate>Thu, 03 Dec 2026 09:00:00 GMT</pubDate>
      </item>
    </channel>
  </rss>`;

  const societyDetailHtml = `<!DOCTYPE html>
  <html>
    <body>
      <main>
        <article>
          <h1>SUNRISE-3 Phase III Trial in Metastatic Colorectal Cancer</h1>
          <p>COPYRIGHTED_SOCIETY_PROSE_MUST_NOT_BE_STORED_VERBATIM. Detailed editorial commentary written by ESMO staff journalists about the study.</p>
          <p>Read the primary publication at <a href="https://doi.org/10.1016/j.annonc.2026.11.042">Annals of Oncology</a> (PMID: 41888999, NCT05888111).</p>
        </article>
      </main>
    </body>
  </html>`;

  const promoted = await fetchFeedItems(esmoSource, {
    fetchImpl: (input) => {
      const u = String(input);
      if (u.includes("/rss/feed/esmo-news")) {
        return Promise.resolve(
          new Response(rssXml, {
            status: 200,
            headers: { "content-type": "application/rss+xml" },
          }),
        );
      }
      if (u.includes("colorectal-phase3-trial")) {
        return Promise.resolve(
          new Response(societyDetailHtml, {
            status: 200,
            headers: { "content-type": "text/html" },
          }),
        );
      }
      return Promise.resolve(new Response("Not found", { status: 404 }));
    },
  });

  assertEquals(promoted.length, 1);
  assertEquals(promoted[0].url, "https://doi.org/10.1016/j.annonc.2026.11.042");
  assertEquals(promoted[0].licenseTier, "restricted");
  assertEquals(promoted[0].isOpenAccess, false);
  assertEquals(promoted[0].isPublicDomain, false);
  assert(promoted[0].text.includes("10.1016/j.annonc.2026.11.042"));
  assert(promoted[0].text.includes("41888999"));
  assert(promoted[0].text.includes("NCT05888111"));
  assert(
    promoted[0].text.includes(
      "SUNRISE-3 Phase III Trial in Metastatic Colorectal Cancer",
    ),
  );
  assert(
    !promoted[0].text.includes("COPYRIGHTED_SOCIETY_PROSE_MUST_NOT_BE_STORED_VERBATIM"),
  );
});

Deno.test("ingest-feeds openFDA Drug Shortages defaults sort=update_date:desc & limit=100 and generates live accessdata.fda.gov URLs", async () => {
  const requestedUrls: string[] = [];
  const source: SourceRecord = {
    id: "src-shortages",
    name: "openFDA Drug Shortages API",
    feed_url: "https://api.fda.gov/drug/shortages.json",
    source_kind: "api",
    jurisdiction: "US_FDA",
  };

  const payload = JSON.stringify({
    results: [
      {
        generic_name: "Cisplatin Injection",
        status: "Current",
        therapeutic_category: "Oncology",
        dosage_form: "Injection, Solution",
        shortage_reason: "Demand increase",
        availability: "Limited supply",
        update_date: "2026-12-04",
      },
      {
        generic_name: "Carboplatin Injection",
        status: "Resolved",
        therapeutic_category: "Oncology",
        dosage_form: "Injection, Solution",
        shortage_reason: "Manufacturing delay resolved",
        availability: "Available",
        update_date: "2026-12-03",
      },
    ],
  });

  const items = await fetchOpenFdaShortages(source, {
    fetchImpl: (input) => {
      requestedUrls.push(String(input));
      return Promise.resolve(
        new Response(payload, {
          status: 200,
          headers: { "content-type": "application/json" },
        }),
      );
    },
  });

  assertEquals(requestedUrls.length, 1);
  const reqUrl = new URL(requestedUrls[0]);
  assertEquals(reqUrl.searchParams.get("sort"), "update_date:desc");
  assertEquals(reqUrl.searchParams.get("limit"), "100");

  assertEquals(items.length, 2);
  const currentItem = items.find((i) => i.title.includes("Cisplatin"))!;
  const resolvedItem = items.find((i) => i.title.includes("Carboplatin"))!;

  assertEquals(
    currentItem.url,
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Cisplatin%20Injection&st=c&tab=tabs-1",
  );
  assertEquals(
    resolvedItem.url,
    "https://www.accessdata.fda.gov/scripts/drugshortages/dsp_ActiveIngredientDetails.cfm?AI=Carboplatin%20Injection&st=r&tab=tabs-1",
  );
  assertEquals(currentItem.licenseTier, "public_domain");
  assertEquals(currentItem.isPublicDomain, true);
  assertEquals(isPublicDomainUrl(currentItem.url), true);
  assertEquals(
    classifySourceAuthority({ url: currentItem.url }).tier,
    "us_fda",
  );

  // Direct parser check ensures dps.fda.gov is never emitted.
  const directParsed = parseOpenFdaShortagesResponse(payload, source);
  assert(directParsed.every((i) => !i.url.includes("dps.fda.gov")));
});

Deno.test("ingest-feeds GOV.UK /api/search.json parses results, sets public_domain, and enriches short descriptions", async () => {
  const govUkSource: SourceRecord = {
    id: "src-mhra-search",
    name: "UK MHRA Oncology & Safety Search API",
    feed_url:
      "https://www.gov.uk/api/search.json?q=cancer+OR+oncology&filter_organisations=medicines-and-healthcare-products-regulatory-agency&order=-public_timestamp&count=15&fields=title,link,description,public_timestamp",
    source_kind: "api",
    jurisdiction: "UK_MHRA",
    is_general_feed: false,
    config: { adapter: "gov_uk_search_api", regulator: "MHRA" },
  };

  const searchJson = JSON.stringify({
    results: [
      {
        title: "MHRA approves targeted oncology medicine for adult lung cancer",
        link: "/government/news/mhra-approves-targeted-lung-cancer-medicine",
        description: "Short MHRA announcement on new targeted cancer therapy.",
        public_timestamp: "2026-12-04T09:30:00Z",
        content_id: "govuk-mhra-101",
      },
    ],
  });

  const parsedOnly = parseGovUkSearchResponse(searchJson, govUkSource);
  assertEquals(parsedOnly.length, 1);
  assertEquals(
    parsedOnly[0].url,
    "https://www.gov.uk/government/news/mhra-approves-targeted-lung-cancer-medicine",
  );
  assertEquals(parsedOnly[0].publishedAt, "2026-12-04T09:30:00.000Z");
  assertEquals(parsedOnly[0].isPublicDomain, true);
  assertEquals(parsedOnly[0].licenseTier, "public_domain");
  assertEquals(parsedOnly[0].jurisdiction, "UK_MHRA");

  const detailHtml = `<!DOCTYPE html>
  <html>
    <body>
      <main>
        <p>The UK Medicines and Healthcare products Regulatory Agency has approved a targeted oral medicine for adult patients with locally advanced or metastatic non-small cell lung cancer after a Phase 3 clinical trial enrolling 480 patients.</p>
        <p>In the randomized multicenter study (NCT05444333), median progression-free survival reached 18.6 months compared with 11.2 months on standard chemotherapy (HR 0.62; p &lt; 0.001). Healthcare professionals should monitor liver function tests during therapy.</p>
      </main>
    </body>
  </html>`;

  const enrichedItems = await fetchGovUkSearchApi(govUkSource, {
    fetchImpl: (input) => {
      const u = String(input);
      if (u.includes("/api/search.json")) {
        return Promise.resolve(
          new Response(searchJson, {
            status: 200,
            headers: { "content-type": "application/json" },
          }),
        );
      }
      if (u.includes("/government/news/mhra-approves-targeted-lung-cancer-medicine")) {
        return Promise.resolve(
          new Response(detailHtml, {
            status: 200,
            headers: { "content-type": "text/html" },
          }),
        );
      }
      return Promise.resolve(new Response("Not Found", { status: 404 }));
    },
  });

  assertEquals(enrichedItems.length, 1);
  assertEquals(enrichedItems[0].licenseTier, "public_domain");
  assert(enrichedItems[0].text.includes("NCT05444333"));
  assert(countSubstantiveWords(enrichedItems[0].text) >= 50);

  const pf = prefilter({
    title: enrichedItems[0].title,
    url: enrichedItems[0].url,
    text: enrichedItems[0].text,
    sourceName: govUkSource.name,
    isGeneralFeed: false,
    publishedAt: enrichedItems[0].publishedAt,
    now: new Date("2026-12-07T00:00:00Z"),
  });
  assertEquals(pf.keep, true, JSON.stringify(pf.reasons));
});

Deno.test("ingest-feeds db=pmc open-access ingestion emits canonical PMC/PubMed URLs, classifies CC BY vs CC BY-NC-ND, omits sort=pub_date, and filters by permissive license", async () => {
  const pmcSource: SourceRecord = {
    id: "src-pmc-oa",
    name: "NCBI PMC Open-Access Oncology & Supportive Care",
    feed_url: "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi",
    source_kind: "pubmed_query",
    jurisdiction: "GLOBAL_TRIAL",
    config: {
      adapter: "pmc_oa_query",
      db: "pmc",
      reldate: 45,
      datetype: "edat",
      retmax: 15,
      open_access_only: true,
      journals: ["ESMO Open", "Support Care Cancer"],
    },
  };

  const pmcXml = `<?xml version="1.0" ?>
  <!DOCTYPE pmc-articleset PUBLIC "-//NLM//DTD ARTICLE SET 2.0//EN" "https://dtd.nlm.nih.gov/ncbi/pmc/articleset/nlm-articleset-2.0.dtd">
  <pmc-articleset>
    <article article-type="research-article">
      <front>
        <journal-meta>
          <journal-title-group><journal-title>ESMO Open</journal-title></journal-title-group>
        </journal-meta>
        <article-meta>
          <article-id pub-id-type="pmid">41555111</article-id>
          <article-id pub-id-type="pmc">11666777</article-id>
          <article-id pub-id-type="doi">10.1016/j.esmoop.2026.103001</article-id>
          <title-group>
            <article-title>Phase III randomized trial of supportive antiemetic care in breast cancer</article-title>
          </title-group>
          <pub-date pub-type="epub"><day>02</day><month>12</month><year>2026</year></pub-date>
          <permissions>
            <license license-type="open-access" xlink:href="https://creativecommons.org/licenses/by/4.0/">
              <license-p>This is an open-access article distributed under the Creative Commons Attribution 4.0 International License (CC BY 4.0).</license-p>
            </license>
          </permissions>
          <abstract>
            <p>A multicenter Phase 3 randomized clinical trial (NCT05777888) enrolled 420 adult patients receiving chemotherapy for breast cancer and evaluated complete antiemetic response, fatigue, and quality of life over four treatment cycles across outpatient oncology clinics with standardized adverse event grading.</p>
          </abstract>
        </article-meta>
      </front>
      <body><p>Main article body.</p></body>
      <back>
        <ref-list>
          <ref><mixed-citation>Cited old trial NCT01000001 doi:10.9999/old-ref</mixed-citation></ref>
        </ref-list>
      </back>
    </article>
    <article article-type="research-article">
      <front>
        <journal-meta>
          <journal-title-group><journal-title>Support Care Cancer</journal-title></journal-title-group>
        </journal-meta>
        <article-meta>
          <article-id pub-id-type="pmid">41555222</article-id>
          <article-id pub-id-type="pmc">11666888</article-id>
          <article-id pub-id-type="doi">10.1007/s00520-026-00002-x</article-id>
          <title-group>
            <article-title>Phase III supportive neuropathy intervention under CC BY-NC-ND license</article-title>
          </title-group>
          <pub-date pub-type="epub"><day>03</day><month>12</month><year>2026</year></pub-date>
          <permissions>
            <license license-type="open-access" xlink:href="https://creativecommons.org/licenses/by-nc-nd/4.0/">
              <license-p>Distributed under Creative Commons Attribution-NonCommercial-NoDerivatives 4.0 International License (CC BY-NC-ND 4.0).</license-p>
            </license>
          </permissions>
          <abstract>
            <p>A randomized Phase 3 study enrolled 310 adult oncology patients evaluating peripheral neuropathy prevention during taxane chemotherapy.</p>
          </abstract>
        </article-meta>
      </front>
    </article>
  </pmc-articleset>`;

  const parsedDirect = parsePmcEfetchXml(pmcXml);
  assertEquals(parsedDirect.length, 2);
  assertEquals(
    parsedDirect[0].url,
    "https://pmc.ncbi.nlm.nih.gov/articles/PMC11666777/",
  );
  assertEquals(parsedDirect[0].isOpenAccess, true);
  assertEquals(parsedDirect[0].licenseTier, "open_access");
  assert(parsedDirect[0].text.includes("10.1016/j.esmoop.2026.103001"));
  assert(parsedDirect[0].text.includes("41555111"));
  assert(parsedDirect[0].text.includes("NCT05777888"));
  assert(!parsedDirect[0].text.includes("NCT01000001"));
  assert(!parsedDirect[0].text.includes("10.9999/old-ref"));

  assertEquals(
    parsedDirect[1].url,
    "https://pmc.ncbi.nlm.nih.gov/articles/PMC11666888/",
  );
  assertEquals(parsedDirect[1].isOpenAccess, false);
  assertEquals(parsedDirect[1].licenseTier, "restricted");

  const capturedUrls: string[] = [];
  const items = await fetchPmcOaQuery(pmcSource, {
    ncbiRateLimiter: createNcbiRateLimiter(),
    sleepFn: () => Promise.resolve(),
    fetchImpl: (input) => {
      const u = String(input);
      capturedUrls.push(u);
      if (u.includes("esearch.fcgi")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({ esearchresult: { idlist: ["11666777", "11666888"] } }),
            { status: 200, headers: { "content-type": "application/json" } },
          ),
        );
      }
      if (u.includes("efetch.fcgi")) {
        return Promise.resolve(
          new Response(pmcXml, {
            status: 200,
            headers: { "content-type": "text/xml" },
          }),
        );
      }
      return Promise.resolve(new Response("Not found", { status: 404 }));
    },
  });

  assertEquals(capturedUrls.length, 2);
  const esearchUrl = new URL(capturedUrls[0]);
  assertEquals(esearchUrl.searchParams.get("db"), "pmc");
  assertEquals(esearchUrl.searchParams.get("reldate"), "45");
  assertEquals(esearchUrl.searchParams.get("datetype"), "edat");
  assertEquals(esearchUrl.searchParams.get("retmax"), "15");
  assertEquals(esearchUrl.searchParams.has("sort"), false);
  const esearchTerm = esearchUrl.searchParams.get("term") ?? "";
  assert(esearchTerm.includes('"ESMO Open"[Journal]'));
  assert(esearchTerm.includes('("cc by license"[Filter] OR "cc0 license"[Filter])'));

  const efetchUrl = new URL(capturedUrls[1]);
  assertEquals(efetchUrl.searchParams.get("db"), "pmc");
  assertEquals(efetchUrl.searchParams.get("id"), "11666777,11666888");

  assertEquals(items.length, 2);
  assertEquals(items[0].isOpenAccess, true);
  assertEquals(items[0].licenseTier, "open_access");
  assertEquals(items[0].publishedAt, "2026-12-02T00:00:00.000Z");
  assertEquals(items[1].isOpenAccess, false);
  assertEquals(items[1].licenseTier, "restricted");
});

Deno.test("ingest-feeds Europe PMC sets synonym=FALSE and classifies cc by/cc0 vs cc by-nc/cc by-nd/missing licenses", async () => {
  assertEquals(isPermissiveOpenAccessLicense("cc by"), true);
  assertEquals(isPermissiveOpenAccessLicense("CC-BY 4.0"), true);
  assertEquals(isPermissiveOpenAccessLicense("cc by-sa"), true);
  assertEquals(isPermissiveOpenAccessLicense("cc0"), true);
  assertEquals(isPermissiveOpenAccessLicense("public domain"), true);
  assertEquals(isPermissiveOpenAccessLicense("cc by-nc"), false);
  assertEquals(isPermissiveOpenAccessLicense("CC BY-NC-SA 4.0"), false);
  assertEquals(isPermissiveOpenAccessLicense("cc by-nd"), false);
  assertEquals(isPermissiveOpenAccessLicense("cc by-nc-nd"), false);
  assertEquals(isPermissiveOpenAccessLicense(""), false);
  assertEquals(isPermissiveOpenAccessLicense(undefined), false);

  const requestedUrls: string[] = [];
  const epmcItems = await fetchEuropePmcQuery(
    {
      id: "src-epmc-lic",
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
      now: new Date("2026-12-07T00:00:00Z"),
      fetchImpl: (input) => {
        requestedUrls.push(String(input));
        return Promise.resolve(
          new Response(
            JSON.stringify({
              resultList: {
                result: [
                  {
                    pmid: "42000001",
                    title: "CC BY open-access Phase 3 oncology trial",
                    abstractText: "Phase 3 randomized trial in 400 cancer patients.",
                    firstPublicationDate: "2026-12-05",
                    isOpenAccess: "Y",
                    license: "cc by",
                  },
                  {
                    pmid: "42000002",
                    title: "CC BY-NC restricted Phase 3 oncology trial",
                    abstractText: "Phase 3 randomized trial in 350 cancer patients.",
                    firstPublicationDate: "2026-12-04",
                    isOpenAccess: "Y",
                    license: "cc by-nc",
                  },
                  {
                    pmid: "42000003",
                    title: "CC BY-ND restricted Phase 3 oncology trial",
                    abstractText: "Phase 3 randomized trial in 300 cancer patients.",
                    firstPublicationDate: "2026-12-03",
                    isOpenAccess: "Y",
                    license: "cc by-nd",
                  },
                  {
                    pmid: "42000004",
                    title: "Missing license Phase 3 oncology trial",
                    abstractText: "Phase 3 randomized trial in 250 cancer patients.",
                    firstPublicationDate: "2026-12-02",
                    isOpenAccess: "Y",
                  },
                ],
              },
            }),
            { status: 200, headers: { "content-type": "application/json" } },
          ),
        );
      },
    },
  );

  const reqUrl = new URL(requestedUrls[0]);
  assertEquals(reqUrl.searchParams.get("synonym"), "FALSE");

  assertEquals(epmcItems.length, 4);
  assertEquals(epmcItems[0].externalId, "42000001");
  assertEquals(epmcItems[0].isOpenAccess, true);
  assertEquals(epmcItems[0].licenseTier, "open_access");

  for (const restricted of epmcItems.slice(1)) {
    assertEquals(restricted.isOpenAccess, false, restricted.title);
    assertEquals(restricted.licenseTier, "restricted", restricted.title);
  }
});

Deno.test("ingest-feeds serializes concurrent NCBI requests with >= 380ms spacing (no key) and >= 125ms spacing (with key), and forwards reldate/datetype", async () => {
  // 1) No NCBI_API_KEY: 4 concurrent workers must never overlap and must wait >= 380ms.
  let virtualNow = 1000;
  const noKeySleeps: number[] = [];
  const noKeyStartTimes: number[] = [];
  let inFlight = 0;
  let maxInFlight = 0;
  const capturedEsearchUrls: string[] = [];

  const noKeyLimiter = createNcbiRateLimiter(() => virtualNow);
  const noKeySleep = (ms: number) => {
    noKeySleeps.push(ms);
    virtualNow += ms;
    return Promise.resolve();
  };

  const mockNcbiFetch: typeof fetch = async (input) => {
    const u = String(input);
    inFlight += 1;
    maxInFlight = Math.max(maxInFlight, inFlight);
    noKeyStartTimes.push(virtualNow);
    await Promise.resolve();
    virtualNow += 10;
    inFlight -= 1;

    if (u.includes("esearch.fcgi")) {
      capturedEsearchUrls.push(u);
      return new Response(
        JSON.stringify({ esearchresult: { idlist: [] } }),
        { status: 200, headers: { "content-type": "application/json" } },
      );
    }
    return new Response("<PubmedArticleSet/>", {
      status: 200,
      headers: { "content-type": "text/xml" },
    });
  };

  const sources: SourceRecord[] = Array.from({ length: 4 }, (_, i) => ({
    id: `pm-${i}`,
    name: `PubMed Lane ${i}`,
    feed_url:
      `https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?term=Neoplasms`,
    source_kind: "pubmed_query",
    config: { reldate: 45, datetype: "edat" },
  }));

  await Promise.all(
    sources.map((src) =>
      fetchPubmedQuery(src, {
        fetchImpl: mockNcbiFetch,
        ncbiApiKey: "",
        ncbiRateLimiter: noKeyLimiter,
        sleepFn: noKeySleep,
      })
    ),
  );

  assertEquals(maxInFlight, 1);
  assertEquals(noKeyStartTimes.length, 4);
  for (let i = 1; i < noKeyStartTimes.length; i += 1) {
    assert(
      noKeyStartTimes[i] - noKeyStartTimes[i - 1] >= NCBI_MIN_SPACING_NO_KEY_MS,
      `Expected >= ${NCBI_MIN_SPACING_NO_KEY_MS}ms spacing, got ${
        noKeyStartTimes[i] - noKeyStartTimes[i - 1]
      }ms`,
    );
  }
  assertEquals(noKeySleeps.length, 3);
  for (const u of capturedEsearchUrls) {
    const parsed = new URL(u);
    assertEquals(parsed.searchParams.get("reldate"), "45");
    assertEquals(parsed.searchParams.get("datetype"), "edat");
  }

  // 2) With NCBI_API_KEY: spacing must be >= 125ms.
  let keyNow = 5000;
  const keyStartTimes: number[] = [];
  const keyLimiter = createNcbiRateLimiter(() => keyNow);
  await Promise.all(
    sources.slice(0, 3).map((src) =>
      fetchPubmedQuery(src, {
        fetchImpl: () => {
          keyStartTimes.push(keyNow);
          keyNow += 5;
          return Promise.resolve(
            new Response(
              JSON.stringify({ esearchresult: { idlist: [] } }),
              { status: 200, headers: { "content-type": "application/json" } },
            ),
          );
        },
        ncbiApiKey: "valid-ncbi-key",
        ncbiRateLimiter: keyLimiter,
        sleepFn: (ms) => {
          keyNow += ms;
          return Promise.resolve();
        },
      })
    ),
  );

  assertEquals(keyStartTimes.length, 3);
  for (let i = 1; i < keyStartTimes.length; i += 1) {
    assert(
      keyStartTimes[i] - keyStartTimes[i - 1] >= NCBI_MIN_SPACING_WITH_KEY_MS,
      `Expected >= ${NCBI_MIN_SPACING_WITH_KEY_MS}ms spacing with API key`,
    );
  }
});

Deno.test("ingest-feeds handleRequest persists license_tier for public_domain, open_access, and restricted raw_candidates", async () => {
  const insertedRows: Array<Record<string, unknown>> = [];
  const now = new Date("2026-12-07T00:00:00Z");

  const mockSupabase = {
    auth: {
      getUser: () => Promise.resolve({ data: { user: null }, error: null }),
    },
    select<T>(table: string) {
      if (table === "sources") {
        return Promise.resolve([
          {
            id: "src-govuk",
            name: "UK MHRA Oncology & Safety Search API",
            feed_url:
              "https://www.gov.uk/api/search.json?q=cancer&filter_organisations=medicines-and-healthcare-products-regulatory-agency",
            source_kind: "api",
            jurisdiction: "UK_MHRA",
            is_general_feed: false,
            config: { adapter: "gov_uk_search_api" },
          },
          {
            id: "src-epmc",
            name: "Europe PMC Open Access Oncology API",
            feed_url:
              "https://www.ebi.ac.uk/europepmc/webservices/rest/search?synonym=FALSE",
            source_kind: "europe_pmc_query",
            jurisdiction: "GLOBAL_TRIAL",
            is_general_feed: false,
            config: { open_access_only: true },
          },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    insert<T>(_table: string, row: unknown) {
      const list = Array.isArray(row) ? row : [row];
      insertedRows.push(...(list as Record<string, unknown>[]));
      return Promise.resolve([] as T[]);
    },
    upsert: <T>() => Promise.resolve([] as T[]),
    update: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const clinicalPadding =
    "Eligible adult patients were randomized across multicenter academic oncology clinics and followed prospectively for progression-free survival, overall survival, confirmed objective response rates, quality of life, laboratory safety monitoring, and graded treatment-emergent adverse events throughout longitudinal clinic follow-up.";

  const res = await handleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      now,
      sleepFn: () => Promise.resolve(),
      ncbiRateLimiter: createNcbiRateLimiter(),
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("www.gov.uk/api/search.json")) {
          return Promise.resolve(
            new Response(
              JSON.stringify({
                results: [
                  {
                    title: "MHRA approves oncology drug for adult breast cancer",
                    link: "/government/news/mhra-breast-cancer-drug",
                    description: `MHRA approved a targeted oral medicine after a Phase 3 study in 500 breast cancer patients. ${clinicalPadding}`,
                    public_timestamp: "2026-12-05T00:00:00Z",
                  },
                ],
              }),
              { status: 200, headers: { "content-type": "application/json" } },
            ),
          );
        }
        if (u.includes("ebi.ac.uk/europepmc")) {
          return Promise.resolve(
            new Response(
              JSON.stringify({
                resultList: {
                  result: [
                    {
                      pmid: "43000001",
                      title: "CC BY Phase 3 trial in 600 melanoma patients",
                      abstractText: `Phase 3 randomized clinical trial in 600 patients. ${clinicalPadding}`,
                      firstPublicationDate: "2026-12-05",
                      isOpenAccess: "Y",
                      license: "cc by",
                    },
                    {
                      pmid: "43000002",
                      title: "CC BY-NC Phase 3 trial in 450 myeloma patients",
                      abstractText: `Phase 3 randomized clinical trial in 450 patients. ${clinicalPadding}`,
                      firstPublicationDate: "2026-12-04",
                      isOpenAccess: "Y",
                      license: "cc by-nc",
                    },
                  ],
                },
              }),
              { status: 200, headers: { "content-type": "application/json" } },
            ),
          );
        }
        return Promise.resolve(new Response("Not Found", { status: 404 }));
      },
    },
  );

  assertEquals(res.status, 200);
  assertEquals(insertedRows.length, 3);

  const govRow = insertedRows.find((r) =>
    String(r.external_url).includes("www.gov.uk")
  )!;
  const oaRow = insertedRows.find((r) =>
    String(r.external_url).includes("43000001")
  )!;
  const restrictedRow = insertedRows.find((r) =>
    String(r.external_url).includes("43000002")
  )!;

  assertEquals(govRow.license_tier, "public_domain");
  assertEquals(govRow.raw_text_purge_after, null);

  assertEquals(oaRow.license_tier, "open_access");
  assertEquals(oaRow.raw_text_purge_after, null);

  assertEquals(restrictedRow.license_tier, "restricted");
  assertEquals(restrictedRow.raw_text_purge_after, "2026-12-21T00:00:00.000Z");
});

Deno.test("ingest-feeds fetchPubmedQuery performs one batch Europe PMC lookup to upgrade CC-BY/CC0 PMIDs and degrades non-fatally on lookup failure", async () => {
  const pubmedSource: SourceRecord = {
    id: "src-pubmed-oa-upgrade",
    name: "PubMed Clinical Oncology",
    feed_url:
      "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?term=Neoplasms",
    source_kind: "pubmed_query",
    jurisdiction: "GLOBAL_TRIAL",
  };

  const efetchXml = `<PubmedArticleSet>
    <PubmedArticle>
      <MedlineCitation>
        <PMID>44000001</PMID>
        <Article>
          <Journal><ISOAbbreviation>Lancet Oncol</ISOAbbreviation></Journal>
          <ArticleTitle>CC BY Phase 3 trial in 500 breast cancer patients</ArticleTitle>
          <Abstract><AbstractText>Randomized Phase 3 study of 500 patients.</AbstractText></Abstract>
          <ArticleDate><Year>2026</Year><Month>12</Month><Day>04</Day></ArticleDate>
        </Article>
      </MedlineCitation>
    </PubmedArticle>
    <PubmedArticle>
      <MedlineCitation>
        <PMID>44000002</PMID>
        <Article>
          <Journal><ISOAbbreviation>ESMO Open</ISOAbbreviation></Journal>
          <ArticleTitle>CC0 public domain Phase 2 trial in 200 lung cancer patients</ArticleTitle>
          <Abstract><AbstractText>Phase 2 trial of 200 patients.</AbstractText></Abstract>
          <ArticleDate><Year>2026</Year><Month>12</Month><Day>04</Day></ArticleDate>
        </Article>
      </MedlineCitation>
    </PubmedArticle>
    <PubmedArticle>
      <MedlineCitation>
        <PMID>44000003</PMID>
        <Article>
          <Journal><ISOAbbreviation>Ann Oncol</ISOAbbreviation></Journal>
          <ArticleTitle>CC BY-NC restricted Phase 3 trial in 400 melanoma patients</ArticleTitle>
          <Abstract><AbstractText>Randomized Phase 3 study of 400 patients.</AbstractText></Abstract>
          <ArticleDate><Year>2026</Year><Month>12</Month><Day>03</Day></ArticleDate>
        </Article>
      </MedlineCitation>
    </PubmedArticle>
    <PubmedArticle>
      <MedlineCitation>
        <PMID>44000004</PMID>
        <Article>
          <Journal><ISOAbbreviation>N Engl J Med</ISOAbbreviation></Journal>
          <ArticleTitle>Unmatched closed-access Phase 3 trial in 600 prostate cancer patients</ArticleTitle>
          <Abstract><AbstractText>Randomized Phase 3 study of 600 patients.</AbstractText></Abstract>
          <ArticleDate><Year>2026</Year><Month>12</Month><Day>02</Day></ArticleDate>
        </Article>
      </MedlineCitation>
    </PubmedArticle>
  </PubmedArticleSet>`;

  let epmcUrls: string[] = [];
  const upgradedItems = await fetchPubmedQuery(pubmedSource, {
    ncbiRateLimiter: createNcbiRateLimiter(),
    sleepFn: () => Promise.resolve(),
    fetchImpl: (input) => {
      const u = String(input);
      if (u.includes("esearch.fcgi")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({
              esearchresult: {
                idlist: ["44000001", "44000002", "44000003", "44000004"],
              },
            }),
            { status: 200, headers: { "content-type": "application/json" } },
          ),
        );
      }
      if (u.includes("efetch.fcgi")) {
        return Promise.resolve(
          new Response(efetchXml, {
            status: 200,
            headers: { "content-type": "text/xml" },
          }),
        );
      }
      if (u.includes("ebi.ac.uk/europepmc/webservices/rest/search")) {
        epmcUrls.push(u);
        return Promise.resolve(
          new Response(
            JSON.stringify({
              resultList: {
                result: [
                  { pmid: "44000001", license: "cc by" },
                  { id: "44000002", source: "MED", license: "cc0" },
                  { pmid: "44000003", license: "cc by-nc" },
                ],
              },
            }),
            { status: 200, headers: { "content-type": "application/json" } },
          ),
        );
      }
      return Promise.resolve(new Response("Not Found", { status: 404 }));
    },
  });

  assertEquals(epmcUrls.length, 1);
  const parsedEpmcUrl = new URL(epmcUrls[0]);
  assertEquals(parsedEpmcUrl.searchParams.get("synonym"), "FALSE");
  assertEquals(parsedEpmcUrl.searchParams.get("format"), "json");
  assertEquals(parsedEpmcUrl.searchParams.get("resultType"), "core");
  assertEquals(parsedEpmcUrl.searchParams.get("pageSize"), "25");
  const epmcQ = parsedEpmcUrl.searchParams.get("query") ?? "";
  assert(epmcQ.includes("SRC:MED"));
  assert(epmcQ.includes("EXT_ID:44000001"));
  assert(epmcQ.includes("EXT_ID:44000004"));

  assertEquals(upgradedItems.length, 4);
  const byId = new Map(upgradedItems.map((item) => [item.externalId, item]));
  assertEquals(byId.get("44000001")?.isOpenAccess, true);
  assertEquals(byId.get("44000001")?.licenseTier, "open_access");
  assertEquals(byId.get("44000002")?.isOpenAccess, true);
  assertEquals(byId.get("44000002")?.licenseTier, "open_access");
  assertEquals(byId.get("44000003")?.isOpenAccess, false);
  assertEquals(byId.get("44000003")?.licenseTier, "restricted");
  assertEquals(byId.get("44000004")?.isOpenAccess, false);
  assertEquals(byId.get("44000004")?.licenseTier, "restricted");

  // Non-fatal fallback when Europe PMC fails or times out
  epmcUrls = [];
  const resilientItems = await fetchPubmedQuery(pubmedSource, {
    ncbiRateLimiter: createNcbiRateLimiter(),
    sleepFn: () => Promise.resolve(),
    fetchImpl: (input) => {
      const u = String(input);
      if (u.includes("esearch.fcgi")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({ esearchresult: { idlist: ["44000001"] } }),
            { status: 200, headers: { "content-type": "application/json" } },
          ),
        );
      }
      if (u.includes("efetch.fcgi")) {
        return Promise.resolve(
          new Response(efetchXml, {
            status: 200,
            headers: { "content-type": "text/xml" },
          }),
        );
      }
      if (u.includes("ebi.ac.uk/europepmc")) {
        epmcUrls.push(u);
        return Promise.reject(new Error("Simulated Europe PMC timeout"));
      }
      return Promise.resolve(new Response("Not Found", { status: 404 }));
    },
  });

  assertEquals(epmcUrls.length, 1);
  assertEquals(resilientItems.length, 4);
  for (const item of resilientItems) {
    assertEquals(item.isOpenAccess, false);
    assertEquals(item.licenseTier, "restricted");
  }
});

Deno.test("ingest-feeds parseFdaApprovalHtml ignores nav/aside/header/footer hub links, undated rows, and li fallback when table rows exist", () => {
  const fdaSource: Pick<
    SourceRecord,
    "id" | "name" | "feed_url" | "source_kind" | "jurisdiction"
  > = {
    id: "src-fda-html",
    name: "FDA Oncology / Hematologic Approval Notifications",
    feed_url:
      "https://www.fda.gov/drugs/cancer-approvals/oncology-cancerhematologic-malignancies-approval-notifications",
    source_kind: "html",
    jurisdiction: "US_FDA",
  };

  const htmlWithTable = `<!DOCTYPE html>
  <html>
    <body>
      <header>
        <a href="https://wayback.archive-it.org/7993/2026/https://www.fda.gov/drugs/cancer-approvals/archived">Archived FDA 12/04/2026</a>
      </header>
      <nav>
        <ul>
          <li><a href="/drugs/cancer-approvals/verified-clinical-benefit-cancer-accelerated-approvals">Verified Clinical Benefit Cancer Accelerated Approvals</a> <time datetime="2026-12-04">12/04/2026</time></li>
          <li><a href="/drugs/cancer-approvals/ongoing-cancer-accelerated-approvals">Ongoing Cancer Accelerated Approvals</a> 12/04/2026</li>
        </ul>
      </nav>
      <aside>
        <ul>
          <li><a href="/drugs/cancer-approvals/withdrawn-cancer-accelerated-approvals">Withdrawn Cancer Accelerated Approvals</a> 12/04/2026</li>
        </ul>
      </aside>
      <main>
        <table>
          <tr>
            <td><a href="/drugs/cancer-approvals/verified-clinical-benefit-cancer-accelerated-approvals">Verified Clinical Benefit Cancer Accelerated Approvals</a></td>
            <td>Cumulative ledger</td>
            <td>12/04/2026</td>
          </tr>
          <tr>
            <td><a href="/drugs/resources-information-approved-drugs/fda-approves-undated-therapy">FDA approves undated therapy for breast cancer</a></td>
            <td>Breast cancer</td>
            <td>Pending</td>
          </tr>
          <tr>
            <td><a href="/drugs/resources-information-approved-drugs/fda-approves-single-agent-melanoma">FDA approves single-agent targeted therapy for advanced melanoma</a></td>
            <td>Unresectable or metastatic melanoma in 420 patients</td>
            <td>12/04/2026</td>
          </tr>
        </table>
        <ul>
          <li><a href="/drugs/resources-information-approved-drugs/fda-approves-extra-li-drug">FDA approves extra list drug</a> <time datetime="2026-12-04">December 4, 2026</time></li>
        </ul>
      </main>
      <footer>
        <a href="/drugs/cancer-approvals/other-cancer-accelerated-approvals">Other Cancer Accelerated Approvals</a> 12/04/2026
      </footer>
    </body>
  </html>`;

  const tableItems = parseFdaApprovalHtml(
    htmlWithTable,
    fdaSource.feed_url,
    fdaSource,
  );
  assertEquals(tableItems.length, 1);
  assertEquals(
    tableItems[0].url,
    "https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-single-agent-melanoma",
  );
  assertEquals(tableItems[0].publishedAt, "2026-12-04T00:00:00.000Z");

  // Fallback <li> parsing runs ONLY when zero <tr> rows exist, and still skips undated / hub links.
  const htmlListOnly = `<!DOCTYPE html>
  <html>
    <body>
      <main>
        <ul>
          <li><a href="/drugs/cancer-approvals/verified-clinical-benefit-cancer-accelerated-approvals">Verified Clinical Benefit Cancer Accelerated Approvals</a> <time datetime="2026-12-04">December 4, 2026</time></li>
          <li><a href="/drugs/resources-information-approved-drugs/fda-approves-undated-list-item">FDA approves undated list therapy</a></li>
          <li><a href="/drugs/resources-information-approved-drugs/fda-approves-li-fallback-drug">FDA approves fallback targeted therapy for lung cancer</a> <time datetime="2026-12-04">December 4, 2026</time></li>
        </ul>
      </main>
    </body>
  </html>`;

  const listItems = parseFdaApprovalHtml(
    htmlListOnly,
    fdaSource.feed_url,
    fdaSource,
  );
  assertEquals(listItems.length, 1);
  assertEquals(
    listItems[0].url,
    "https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-li-fallback-drug",
  );
  assertEquals(listItems[0].publishedAt, "2026-12-04T00:00:00.000Z");
});

Deno.test("ingest-feeds overrides EMA EPAR pubDate with Date of authorisation and requires publishedAt for html and gov_uk_search_api", async () => {
  assertEquals(
    resolveEmaEparAuthorizationDate({
      url: "https://www.ema.europa.eu/en/medicines/human/EPAR/atriance",
      title: "Atriance",
      text: "European public assessment report (EPAR). Date of authorisation: 22/08/2007.",
    }),
    "2007-08-22T00:00:00.000Z",
  );
  assertEquals(
    resolveEmaEparAuthorizationDate({
      url: "https://www.ema.europa.eu/en/medicines/human/EPAR/example-new",
      title: "New Oncology Medicine",
      text: "European public assessment report (EPAR). Date of authorisation: 2026-12-02.",
    }),
    "2026-12-02T00:00:00.000Z",
  );

  const clinicalProse =
    "European public assessment report (EPAR) for Atriance (nelarabine) indicated for patients with T-cell acute lymphoblastic leukaemia and T-cell lymphoblastic lymphoma evaluated in clinical trials across multiple European oncology centers with standardized hematologic safety monitoring, response evaluation, quality of life tracking, and supportive care protocols. Date of authorisation: 22/08/2007.";

  const emaRss = `<?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0">
    <channel>
      <item>
        <title>Atriance (nelarabine) - European public assessment report (EPAR)</title>
        <link>https://www.ema.europa.eu/en/medicines/human/EPAR/atriance</link>
        <description>${clinicalProse}</description>
        <pubDate>Fri, 04 Dec 2026 10:00:00 GMT</pubDate>
      </item>
    </channel>
  </rss>`;

  const emaItems = parseRssItems(emaRss);
  assertEquals(emaItems.length, 1);
  assertEquals(emaItems[0].publishedAt, "2007-08-22T00:00:00.000Z");

  const pf = prefilter({
    title: emaItems[0].title,
    url: emaItems[0].url,
    text: emaItems[0].text,
    sourceName: "EMA New Human Medicines (EPAR)",
    isGeneralFeed: true,
    publishedAt: emaItems[0].publishedAt,
    now: new Date("2026-12-07T00:00:00Z"),
  });
  assertEquals(pf.keep, false);
  assertEquals(pf.reasons, ["stale_item_over_30d"]);

  const validProse =
    "In a Phase 3 randomized clinical trial of 450 adult patients with advanced non-small cell lung cancer, median progression-free survival improved to 18.4 months compared with 11.2 months on standard chemotherapy across participating multicenter oncology clinics with routine laboratory safety monitoring, dose adjustments, and patient quality of life follow-up.";
  const plan = await planIngestion(
    [
      {
        title: "Undated FDA HTML item",
        url: "https://www.fda.gov/drugs/resources-information-approved-drugs/undated-item",
        text: validProse,
        publishedAt: null,
        sourceKind: "html",
      },
      {
        title: "Undated GOV.UK MHRA oncology update",
        url: "https://www.gov.uk/drug-safety-update/undated-oncology",
        text: validProse,
        publishedAt: null,
        sourceKind: "gov_uk_search_api",
      },
      {
        title: "Dated GOV.UK MHRA oncology approval",
        url: "https://www.gov.uk/government/news/dated-oncology-approval",
        text: validProse,
        publishedAt: "2026-12-05T00:00:00.000Z",
        sourceKind: "gov_uk_search_api",
      },
    ],
    { now: new Date("2026-12-07T00:00:00Z") },
  );

  assertEquals(plan.summary.kept, 1);
  assertEquals(plan.summary.dropped, 2);
  assertEquals(plan.summary.dropReasons.missing_published_date, 2);
  assertEquals(plan.summary.dropReasons.paywall_or_stub_snippet, undefined);
});

Deno.test("ingest-feeds Items #4 & #5 require publishedAt on all sources, backfill detail HTML dates, avoid non-society prose DOIs, and respect cluster winner rules", async () => {
  const clinicalPadding =
    "Eligible adult patients were randomized across multicenter academic oncology clinics and followed prospectively for progression-free survival, overall survival, confirmed objective response rates, quality of life, laboratory safety monitoring, and graded adverse events throughout clinic follow-up.";
  const now = new Date("2026-12-08T12:00:00Z");

  // 1) Non-society regulatory detail page ignores cited background DOI in body while extracting meta publishedAt
  const detail = extractDetailPageContent(
    `<html>
      <head>
        <meta property="article:published_time" content="2026-12-06T09:00:00Z">
      </head>
      <body>
        <article>
          <h1>FDA approves oral therapy for advanced breast cancer</h1>
          <p>Approval based on DESTINY trial (NCT05999111). Background prior work appeared at doi:10.1056/NEJMoa1800000.</p>
        </article>
      </body>
    </html>`,
    { allowProseDoiPmid: false },
  );
  assertEquals(detail.publishedAt, "2026-12-06T09:00:00.000Z");
  assertEquals(detail.ids.doi, null, "regulatory detail page must not scrape prose DOIs");
  assertEquals(detail.ids.nct_ids, ["NCT05999111"]);

  // 2) Enrich undated regulatory RSS item via detail HTML meta date, then verify undated/far-future RSS/API items are dropped in planIngestion
  const enriched = await enrichShortTrustedFeedItems(
    [
      {
        title: "FDA approves oral therapy for breast cancer",
        url: "https://www.fda.gov/drugs/news-events-human-drugs/fda-approves-oral-breast",
        text: "FDA granted approval based on a randomized study.",
        publishedAt: null,
        sourceKind: "rss",
      },
    ],
    {
      id: "src-fda",
      name: "U.S. FDA",
      feed_url: "https://www.fda.gov/rss.xml",
      source_kind: "rss",
    },
    {
      fetchImpl: () =>
        Promise.resolve(
          new Response(
            `<html><head><meta property="article:published_time" content="2026-12-06T09:00:00Z"></head><body><article><p>${clinicalPadding}</p></article></body></html>`,
            { status: 200, headers: { "Content-Type": "text/html" } },
          ),
        ),
    },
  );
  assertEquals(enriched[0].publishedAt, "2026-12-06T09:00:00.000Z");

  const planned = await planIngestion(
    [
      ...enriched,
      {
        title: "Undated RSS study in 400 lung cancer patients",
        url: "https://pubmed.ncbi.nlm.nih.gov/49500001/",
        text: `Phase III trial in 400 lung cancer patients. ${clinicalPadding}`,
        publishedAt: null,
        sourceKind: "rss",
      },
      {
        title: "Far-future API item in 400 lung cancer patients",
        url: "https://pubmed.ncbi.nlm.nih.gov/49500002/",
        text: `Phase III trial in 400 lung cancer patients. ${clinicalPadding}`,
        publishedAt: "2028-06-01T00:00:00Z",
        sourceKind: "api",
      },
    ],
    { now },
  );
  assertEquals(planned.summary.kept, 1);
  assertEquals(planned.summary.dropped, 2);
  assertEquals(planned.summary.dropReasons.missing_published_date, 1);
  assertEquals(planned.summary.dropReasons.invalid_future_published_date, 1);

  assertEquals(
    resolveClusterWinner(100, 50, { existingIngestStatus: "vetted_fail" }),
    "promote_incoming",
  );
});

Deno.test("ingest-feeds Items #7 & #9 retry Europe PMC timeouts, update source health columns, surface top-level errors, and batch 65 inserts", async () => {
  const clinicalPadding =
    "Eligible adult patients were randomized across multicenter academic oncology clinics and followed prospectively for progression-free survival, overall survival, confirmed objective response rates, quality of life, laboratory safety monitoring, and graded adverse events throughout clinic follow-up.";
  const now = new Date("2026-12-08T12:00:00Z");

  // 1) Europe PMC retries once on TimeoutError
  let epmcAttempts = 0;
  const epmcItems = await fetchEuropePmcQuery(
    {
      id: "src-epmc",
      name: "Europe PMC",
      feed_url: "https://www.ebi.ac.uk/europepmc/webservices/rest/search?synonym=FALSE",
      source_kind: "europe_pmc_query",
    },
    {
      now,
      sleepFn: () => Promise.resolve(),
      fetchImpl: () => {
        epmcAttempts += 1;
        if (epmcAttempts === 1) {
          const err = new Error("Request timed out");
          err.name = "TimeoutError";
          return Promise.reject(err);
        }
        return Promise.resolve(
          new Response(
            JSON.stringify({
              resultList: {
                result: [
                  {
                    pmid: "49600001",
                    title: "Phase 3 study in 300 lung cancer patients",
                    abstractText: `Randomized Phase 3 study in 300 patients. ${clinicalPadding}`,
                    firstPublicationDate: "2026-12-06",
                    isOpenAccess: "Y",
                    license: "cc by",
                  },
                ],
              },
            }),
            { status: 200, headers: { "Content-Type": "application/json" } },
          ),
        );
      },
    },
  );
  assertEquals(epmcAttempts, 2);
  assertEquals(epmcItems.length, 1);

  // 2) Batched DB persistence for 65 candidates + source health updates (bad source never advances last_fetched_at)
  const rssItemsXml = Array.from({ length: 65 }, (_, i) => `
    <item>
      <title>Phase 3 trial ${i + 1} improves outcomes in 400 breast cancer patients</title>
      <link>https://www.fda.gov/drugs/news-events-human-drugs/trial-${i + 1}</link>
      <description>Phase III randomized clinical trial ${i + 1} in 400 patients. ${clinicalPadding}</description>
      <pubDate>Sun, 06 Dec 2026 12:00:00 GMT</pubDate>
    </item>`).join("\n");

  let selectCount = 0;
  let insertCallCount = 0;
  const insertedBatchSizes: number[] = [];
  const sourceUpdates: Array<{ query: string; patch: Record<string, unknown> }> = [];

  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select<T>(table: string) {
      selectCount += 1;
      if (table === "sources") {
        return Promise.resolve([
          {
            id: "src-good",
            name: "FDA Feed",
            feed_url: "https://www.fda.gov/rss/good.xml",
            source_kind: "rss",
            consecutive_failures: 2,
          },
          {
            id: "src-bad",
            name: "Broken NCI Feed",
            feed_url: "https://www.cancer.gov/rss/broken.xml",
            source_kind: "rss",
            consecutive_failures: 1,
          },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    insert<T>(_table: string, rows: unknown) {
      insertCallCount += 1;
      insertedBatchSizes.push(Array.isArray(rows) ? rows.length : 1);
      return Promise.resolve([] as T[]);
    },
    upsert: <T>() => Promise.resolve([] as T[]),
    update<T>(_table: string, query: string, patch: Record<string, unknown>) {
      if (query.includes("src-good") || query.includes("src-bad")) {
        sourceUpdates.push({ query, patch });
      }
      return Promise.resolve([] as T[]);
    },
  } as unknown as SupabaseAdminClient;

  const batchRes = await handleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      now,
      sleepFn: () => Promise.resolve(),
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("broken.xml")) {
          return Promise.resolve(new Response("Not Found", { status: 404 }));
        }
        return Promise.resolve(
          new Response(`<rss><channel>${rssItemsXml}</channel></rss>`, {
            status: 200,
            headers: { "Content-Type": "application/rss+xml" },
          }),
        );
      },
    },
  );
  assertEquals(batchRes.status, 200);
  const rawJsonText = await batchRes.text();
  const body = JSON.parse(rawJsonText);
  // Status + sourceErrors appear right at top of JSON before summary
  const topKeys = Object.keys(body).slice(0, 4);
  assertEquals(topKeys, ["status", "sourceErrorCount", "sourceErrors", "persistenceProgress"]);
  assertEquals(body.status, "partial_source_errors");
  assertEquals(body.sourceErrorCount, 1);
  assertEquals(body.persisted, 65);
  assertEquals(body.persistenceProgress.completed, true);
  assertEquals(insertCallCount, 2, "65 rows inserted in 2 chunks (50 + 15)");
  assertEquals(insertedBatchSizes, [50, 15]);
  assert(selectCount <= 4, `Expected <= 4 select queries total (1 sources + 1 dedupe batch), got ${selectCount}`);

  const goodUpd = sourceUpdates.find((u) => u.query.includes("src-good"))!;
  assertEquals(goodUpd.patch.last_fetch_status, "ok");
  assertEquals(goodUpd.patch.consecutive_failures, 0);
  assertEquals(goodUpd.patch.last_fetched_at, now.toISOString());

  const badUpd = sourceUpdates.find((u) => u.query.includes("src-bad"))!;
  assertEquals(badUpd.patch.last_fetch_status, "error");
  assertEquals(badUpd.patch.consecutive_failures, 2);
  assertEquals(badUpd.patch.last_fetched_at, undefined, "failing source must NOT advance last_fetched_at");
  assert(String(badUpd.patch.last_fetch_error).includes("404"));

  // 3) Wall-clock cutoff halts inserts cleanly, returns 502, and does NOT advance last_fetched_at
  const cutoffUpdates: Array<{ patch: Record<string, unknown> }> = [];
  const wallRes = await handleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      maxWallClockMs: 0,
      now,
      sleepFn: () => Promise.resolve(),
      supabase: {
        ...mockSupabase,
        update: <T>(_t: string, _q: string, patch: Record<string, unknown>) => {
          cutoffUpdates.push({ patch });
          return Promise.resolve([] as T[]);
        },
      } as unknown as SupabaseAdminClient,
      fetchImpl: () =>
        Promise.resolve(
          new Response(`<rss><channel>${rssItemsXml}</channel></rss>`, {
            status: 200,
            headers: { "Content-Type": "application/rss+xml" },
          }),
        ),
    },
  );
  assertEquals(wallRes.status, 502);
  const wallBody = await wallRes.json();
  assertEquals(wallBody.status, "incomplete_persistence");
  assertEquals(wallBody.persistenceProgress.completed, false);
  assertEquals(wallBody.persistenceProgress.haltedByWallClock, true);
  assertEquals(cutoffUpdates.length, 0, "incomplete persistence must not advance last_fetched_at");
});

Deno.test("ingest-feeds Pass 6 reports consecutiveFailures & maxConsecutiveSourceFailures and spaces FDA detail HTML fetches", async () => {
  const now = new Date("2026-12-08T12:00:00Z");

  // 1) Single failing source populates consecutiveFailures and maxConsecutiveSourceFailures
  const mockSupabase = {
    auth: { getUser: () => Promise.resolve({ data: { user: null }, error: null }) },
    select<T>(table: string) {
      if (table === "sources") {
        return Promise.resolve([
          {
            id: "src-ok",
            name: "Healthy FDA Feed",
            feed_url: "https://www.fda.gov/rss/ok.xml",
            source_kind: "rss",
            consecutive_failures: 0,
          },
          {
            id: "src-slow",
            name: "Europe PMC Slow Feed",
            feed_url: "https://www.ebi.ac.uk/europepmc/webservices/rest/search?synonym=FALSE",
            source_kind: "europe_pmc_query",
            consecutive_failures: 2,
          },
        ] as unknown as T[]);
      }
      return Promise.resolve([] as T[]);
    },
    insert: <T>() => Promise.resolve([] as T[]),
    upsert: <T>() => Promise.resolve([] as T[]),
    update: <T>() => Promise.resolve([] as T[]),
  } as unknown as SupabaseAdminClient;

  const res = await handleRequest(
    new Request("https://edge.local/ingest-feeds", {
      method: "POST",
      headers: { "X-Chairside-Cron-Secret": "cron-secret" },
    }),
    {
      cronSecret: "cron-secret",
      supabase: mockSupabase,
      now,
      sleepFn: () => Promise.resolve(),
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("ebi.ac.uk")) {
          const err = new Error("Request timed out");
          err.name = "TimeoutError";
          return Promise.reject(err);
        }
        return Promise.resolve(
          new Response("<rss><channel></channel></rss>", {
            status: 200,
            headers: { "Content-Type": "application/rss+xml" },
          }),
        );
      },
    },
  );
  assertEquals(res.status, 200);
  const body = await res.json() as {
    sourceErrorCount: number;
    maxConsecutiveSourceFailures: number;
    sourceErrors: Array<{ sourceId: string; consecutiveFailures: number }>;
  };
  assertEquals(body.sourceErrorCount, 1);
  assertEquals(body.maxConsecutiveSourceFailures, 3);
  assertEquals(body.sourceErrors[0].sourceId, "src-slow");
  assertEquals(body.sourceErrors[0].consecutiveFailures, 3);

  // 2) fetchFdaHtmlApprovals spaces detail-page fetches (300ms after first)
  const listHtml = `
    <table>
      <tr><th>Drug</th><th>Summary</th><th>Date</th></tr>
      <tr>
        <td><a href="/drugs/cancer-approvals/drug-one-approval">FDA approves Drug One</a></td>
        <td>Oncology approval.</td>
        <td>12/05/2026</td>
      </tr>
      <tr>
        <td><a href="/drugs/cancer-approvals/drug-two-approval">FDA approves Drug Two</a></td>
        <td>Oncology approval.</td>
        <td>12/06/2026</td>
      </tr>
    </table>
  `;
  const sleepCalls: number[] = [];
  const fdaItems = await fetchFdaHtmlApprovals(
    {
      id: "src-fda-html",
      name: "FDA Oncology Approvals",
      feed_url: "https://www.fda.gov/drugs/cancer-approvals/oncology-cancerhematologic-malignancies-approval-notifications",
      source_kind: "html",
      jurisdiction: "US_FDA",
    },
    {
      sleepFn: (ms) => {
        sleepCalls.push(ms);
        return Promise.resolve();
      },
      fetchImpl: (input) => {
        const u = String(input);
        if (u.includes("oncology-cancerhematologic")) {
          return Promise.resolve(new Response(listHtml, { status: 200, headers: { "Content-Type": "text/html" } }));
        }
        return Promise.resolve(
          new Response(
            "<main>FDA approved treatment based on randomized Phase 3 trial enrolling 320 adult patients with median overall survival 22.0 vs 15.0 months.</main>",
            { status: 200, headers: { "Content-Type": "text/html" } },
          ),
        );
      },
    },
  );
  assertEquals(fdaItems.length, 2);
  assertEquals(sleepCalls, [300]);
});



