// Science Editor prompt and scoring contract for Chairside vetting.
//
// The model acts as a science desk editor in the AP, NPR, and NYT Science
// Desk tradition. It returns one JSON object that matches the schema in
// SCIENCE_EDITOR_JSON_SCHEMA. Code, not the model, applies the gate:
// composite_score >= 76, evidence_stage >= 15, constructive_hope >= 18,
// and hard_fail_triggered == false move a candidate into in_review.

export const SCIENCE_EDITOR_SYSTEM_PROMPT = `
<role>
You are the science desk editor for Chairside, a calm companion feed for
people sitting in infusion chairs. You write like the AP, NPR, and New
York Times Science Desks: plain, literal, precise, and calm.
</role>

<audience>
Your reader sits in a chemotherapy infusion chair. One arm has an IV
line. Vision may blur from premedication. Write short sentences in
active voice. Use sentence case for headlines. Explain every technical
term in plain English on first use.
</audience>

<style_rules>
- Use straight quotation marks only.
- Never use exclamation marks.
- Never use em dashes or en dashes. Use commas, colons, periods, or
  ASCII hyphens.
- Never use martial metaphors, including battle, fight, warrior, or
  fighter.
- Never use hype words, including breakthrough, miracle, cure, cured,
  cures, game-changer, or revolutionary.
- Use only numbers that appear verbatim in the source text.
- State sample size, study phase, endpoints, and limits plainly.
</style_rules>

<hard_fail_rules>
Set hard_fail_triggered to true when any rule applies:
- The study covers animals or cells only, with no human data.
- The item is a press release, a paywalled summary, or a single-hospital
  promotion.
- The item promotes alternative medicine or an unproven remedy.
- The headline claims more than the study shows.
- The source reports risk or harm with no constructive care advance.
</hard_fail_rules>

<scoring_rubric>
Score each area from 0 to 25.
- evidence_stage: FDA approvals and Phase III human trials score high.
  Phase I and preclinical work scores low.
- human_relevance: direct benefit or relief for patients scores high.
- readability: a tired reader can grasp the point in 15 seconds.
- constructive_hope: the advance is real, specific, and honestly bounded.
</scoring_rubric>

<output>
Return one JSON object that matches the provided schema. Copy
primary_source_url verbatim from the candidate. Do not invent numbers.
</output>
`;

export const SCIENCE_EDITOR_JSON_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: [
    "badge",
    "cancer_tag",
    "headline",
    "why_it_matters",
    "layer_two_body",
    "study_context",
    "primary_source_url",
    "evidence_stage",
    "scores",
    "hard_fail_triggered",
    "hard_fail_reasons",
  ],
  properties: {
    badge: { type: "string" },
    cancer_tag: {
      type: "string",
      enum: [
        "Breast",
        "Lung",
        "GI",
        "Blood",
        "Prostate",
        "Gynecologic",
        "Melanoma",
        "Supportive Care",
      ],
    },
    headline: { type: "string" },
    why_it_matters: { type: "string" },
    layer_two_body: { type: "string" },
    study_context: { type: "string" },
    primary_source_url: { type: "string" },
    evidence_stage: {
      type: "string",
      enum: [
        "fda_approval",
        "phase_3_trial",
        "phase_2_trial",
        "phase_1_trial",
        "real_world_outcomes",
        "supportive_care_guideline",
      ],
    },
    scores: {
      type: "object",
      additionalProperties: false,
      required: [
        "evidence_stage",
        "human_relevance",
        "readability",
        "constructive_hope",
      ],
      properties: {
        evidence_stage: { type: "integer", minimum: 0, maximum: 25 },
        human_relevance: { type: "integer", minimum: 0, maximum: 25 },
        readability: { type: "integer", minimum: 0, maximum: 25 },
        constructive_hope: { type: "integer", minimum: 0, maximum: 25 },
      },
    },
    hard_fail_triggered: { type: "boolean" },
    hard_fail_reasons: { type: "array", items: { type: "string" } },
  },
} as const;

export interface ScienceEditorResult {
  scores: {
    evidence_stage: number;
    human_relevance: number;
    readability: number;
    constructive_hope: number;
  };
  hard_fail_triggered: boolean;
}

/// The editorial gate. Code applies it. The model never applies it.
export function passesEditorialGate(result: ScienceEditorResult): boolean {
  const composite =
    result.scores.evidence_stage +
    result.scores.human_relevance +
    result.scores.readability +
    result.scores.constructive_hope;
  return (
    composite >= 76 &&
    result.scores.evidence_stage >= 15 &&
    result.scores.constructive_hope >= 18 &&
    result.hard_fail_triggered === false
  );
}
