// Fixture tests for the Chairside prefilter, validator, dedupe, and
// editorial gate. Run with: deno test supabase/functions/_shared/tests/
// An FDA human approval passes. A mouse CAR-T paper, a STAT+ paywall
// title, a press wire item, and an ungrounded number all fail.

import {
  assert,
  assertEquals,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import { prefilter } from "../prefilter.ts";
import { validateDraft, type StoryDraft } from "../post_validator.ts";
import { dedupeForCandidate } from "../dedupe.ts";
import { passesEditorialGate } from "../science_editor_prompt.ts";

Deno.test("prefilter keeps an FDA human approval", () => {
  const result = prefilter({
    title: "FDA approves datopotamab deruxtecan for breast cancer",
    url: "https://www.fda.gov/drugs/resources-information-approved-drugs/example",
    text:
      "The FDA approved the drug for patients in a Phase III study of 732 patients.",
  });
  assertEquals(result.keep, true);
  assertEquals(result.reasons, []);
});

Deno.test("prefilter drops a mouse CAR-T paper", () => {
  const result = prefilter({
    title: "CAR-T cells clear tumors in a mouse model",
    url: "https://www.nature.com/articles/example",
    text:
      "Engineered CAR-T cells shrank xenograft tumors in mice in vitro and in a petri dish assay.",
  });
  assertEquals(result.keep, false);
  assert(result.reasons.includes("preclinical_no_human_markers"));
});

Deno.test("prefilter drops a STAT+ paywall title", () => {
  const result = prefilter({
    title: "STAT+: A new drug wins FDA approval",
    url: "https://www.statnews.com/2026/01/01/example",
    text: "Patients in a Phase III study.",
  });
  assertEquals(result.keep, false);
  assert(result.reasons.includes("paywalled_stat_plus"));
});

Deno.test("prefilter drops press wire items", () => {
  for (const host of [
    "prnewswire",
    "businesswire",
    "globenewswire",
    "eurekalert",
  ]) {
    const result = prefilter({
      title: "Company announces Phase III results in patients",
      url: `https://www.${host}.com/news/example`,
      text: "Phase III study in patients.",
    });
    assertEquals(result.keep, false, host);
    assert(result.reasons.includes("press_wire"), host);
  }
});

Deno.test("prefilter drops epidemiology scare headlines", () => {
  const result = prefilter({
    title: "Common sweetener increases risk of cancer, study says",
    url: "https://example.org/news/sweetener",
    text: "A cohort analysis in adults.",
  });
  assertEquals(result.keep, false);
  assert(result.reasons.includes("epidemiology_scare_headline"));
});

const cleanDraft: StoryDraft = {
  badge: "FDA Approval - Breast Cancer",
  headline: "FDA approves a new therapy for breast cancer",
  why_it_matters:
    "The therapy held the cancer steady for a median of 6.9 months in the study.",
  layer_two_body: "The study enrolled 732 patients with breast cancer.",
  study_context:
    "Study context and limits: Phase III study, 732 patients, median 6.9 months.",
  primary_source_url: "https://www.fda.gov/example",
};

const rawText =
  "FDA approval summary. Phase III study, 732 patients, median progression-free survival 6.9 months compared with 4.9 months.";

Deno.test("validator accepts a grounded clean draft", () => {
  const result = validateDraft(
    cleanDraft,
    rawText,
    "https://www.fda.gov/example",
  );
  assertEquals(result.valid, true);
  assertEquals(result.errors, []);
});

Deno.test("validator rejects an ungrounded number", () => {
  const draft = {
    ...cleanDraft,
    why_it_matters: "The therapy helped 91 percent of patients.",
  };
  const result = validateDraft(draft, rawText, "https://www.fda.gov/example");
  assertEquals(result.valid, false);
  assert(result.errors.some((e) => e.includes("ungrounded_number:91")));
});

Deno.test("validator rejects hype words and punctuation violations", () => {
  const draft = {
    ...cleanDraft,
    headline: "A breakthrough therapy arrives for patients\u2014today",
    why_it_matters: "This changes care for everyone.",
  };
  const result = validateDraft(draft, rawText, "https://www.fda.gov/example");
  assertEquals(result.valid, false);
  assert(result.errors.some((e) => e.includes("banned_word:breakthrough")));
  assert(result.errors.some((e) => e.includes("em_or_en_dash")));
});

Deno.test("validator locks the primary source URL verbatim", () => {
  const draft = { ...cleanDraft, primary_source_url: "https://evil.example/x" };
  const result = validateDraft(draft, rawText, "https://www.fda.gov/example");
  assertEquals(result.draft.primary_source_url, "https://www.fda.gov/example");
  assert(result.warnings.includes("primary_source_url_relocked_to_raw_candidate"));
});

Deno.test("dedupe groups outlets by NCT id", async () => {
  const a = await dedupeForCandidate({
    url: "https://www.statnews.com/story-one",
    title: "Trial NCT01234567 reports results",
    text: "Phase III results.",
  });
  const b = await dedupeForCandidate({
    url: "https://www.npr.org/story-two",
    title: "Another report on NCT01234567",
    text: "Phase III results.",
  });
  assertEquals(a.dedupeKey, "nct:NCT01234567");
  assertEquals(a.storyClusterKey, b.storyClusterKey);
});

Deno.test("editorial gate enforces composite and sub-score floors", () => {
  assertEquals(
    passesEditorialGate({
      scores: {
        evidence_stage: 22,
        human_relevance: 20,
        readability: 20,
        constructive_hope: 19,
      },
      hard_fail_triggered: false,
    }),
    true,
  );
  assertEquals(
    passesEditorialGate({
      scores: {
        evidence_stage: 22,
        human_relevance: 20,
        readability: 20,
        constructive_hope: 19,
      },
      hard_fail_triggered: true,
    }),
    false,
  );
  assertEquals(
    passesEditorialGate({
      scores: {
        evidence_stage: 14,
        human_relevance: 25,
        readability: 25,
        constructive_hope: 25,
      },
      hard_fail_triggered: false,
    }),
    false,
  );
});
