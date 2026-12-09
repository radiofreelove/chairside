import {
  type EvidenceStage,
  type ScienceEditorOutput,
} from "./science_editor_prompt.ts";
import { prefilter } from "./prefilter.ts";
import { computeCompositeScore, countWords } from "./post_validator.ts";

export interface DeterministicEvaluationInput {
  title: string;
  rawText: string;
  externalUrl: string;
  modelOutput: ScienceEditorOutput;
  evidenceStageHint?: EvidenceStage | null;
  registeredPrimaryOutcomes?: string[];
}

export interface EditorialSubscores {
  evidence_stage_score: number;
  human_relevance_score: number;
  readability_score: number;
  constructive_hope_score: number;
  composite_score: number;
}

export interface DeterministicEvaluationResult {
  evidenceStage: EvidenceStage;
  evidenceStageScore: number;
  humanRelevanceScore: number;
  readabilityScore: number;
  constructiveHopeScore: number;
  compositeScore: number;
  hardFailTriggered: boolean;
  hardFailReasons: string[];
  warnings: string[];
  codeScores: EditorialSubscores;
  modelSelfScores: EditorialSubscores;
}

function clampScore(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return Math.max(0, Math.min(25, Math.round(value)));
}

const PREFILTER_HARD_FAIL_REASONS = new Set([
  "preclinical_title",
  "preclinical_no_human_markers",
  "blocked_protocol",
  "blocked_erratum",
  "blocked_commentary",
  "blocked_recall",
  "press_wire",
  "blocked_index_or_roundup",
  "epidemiology_scare_headline",
  "hospital_promotional_marketing",
  "paywalled_stat_plus",
]);

const EXPLICIT_PAYWALL_PHRASE_RE =
  /\b(?:purchase\s+access|subscribe\s+to\s+read\s+full|subscribe\s+to\s+continue\s+reading|buy\s+this\s+article|institutional\s+access\s+required)\b/i;

const NEGATED_OR_IMMATURE_SURVIVAL_PATTERNS: RegExp[] = [
  /\b(?:(?:overall\s+|median\s+)?survival|\bOS\b)\s+(?:data\s+|results\s+|analysis\s+|outcomes?\s+)?(?:did\s+not|was\s+not|were\s+not|failed\s+to)\s+(?:statistically\s+)?(?:significantly\s+)?(?:improve|differ|prolong(?:ed)?|extend(?:ed)?|reach(?:ed)?)/i,
  /\b(?:did\s+not|failed\s+to)\s+(?:statistically\s+)?(?:significantly\s+)?(?:improve|prolong|extend|meet\s+(?:the\s+|its\s+)?(?:primary\s+|coprimary\s+|secondary\s+)?(?:end\s*point|outcome)\s+of)\s+(?:overall\s+|median\s+)?(?:survival|\bOS\b)/i,
  /\bno\s+(?:statistically\s+)?significant\s+(?:difference|improvement|benefit|advantage|gain)\s+in\s+(?:overall\s+|median\s+)?(?:survival|\bOS\b)/i,
  /\b(?:(?:overall|median)\s+survival|\bOS\b)\s*(?:data|results|analysis|outcomes?)?\s*(?:were|was|are|is|remained|remains)\s*(?:similar|comparable|not\s+reached|not\s+yet\s+reached|not\s+(?:statistically\s+)?significant(?:ly)?(?:\s+(?:different|improved|prolonged|extended))?|immature|not\s+mature|not\s+yet\s+mature|ongoing|pending|underpowered|at\s+\d+(?:\.\d+)?\s*%\s*maturity)/i,
  /\b(?:overall\s+survival|\bOS\b)[^;\n]{0,45}\b(?:\d+(?:\.\d+)?\s*%\s*maturity|immature|not\s+yet\s+mature)\b/i,
  /\bfollow[-\s]?up\s+for\s+(?:overall\s+survival|\bOS\b)\s+(?:is|was|remains)\s+ongoing\b/i,
  /\b(?:overall\s+survival|\bOS\b)\s+follow[-\s]?up\s+(?:is|was|remains)\s+ongoing\b/i,
  /\b(?:primary|secondary|exploratory|key\s+secondary)\s+(?:end\s*points?|outcomes?|objectives?)\s+(?:included|were|was|are|is)\s+[^.;\n]{0,100}\b(?:overall\s+survival|\bOS\b)\b/i,
  /\b(?:overall\s+survival|\bOS\b)\s+(?:was|is)\s+a\s+(?:secondary|exploratory|key\s+secondary)\s+(?:end\s*point|outcome)\b/i,
  /\b(?:HR|hazard\s+ratio)\s*(?:of\s+|was\s+|=|:|\s|\()\s*(?:[1-9]\d*(?:\.\d+)?|0\.9[5-9]\d*)\b/i,
  /\bp\s*(?:=|>|>=)\s*(?:0\.(?:0[5-9]|[1-9]\d*)|[1-9]\d*(?:\.\d+)?)\b/i,
  /\b(?:HR|hazard\s+ratio)\b[^.;\n]{0,40}?\bCI\b[^);\n]{0,30}?(?:\bto\b|-)\s*\b[1-9]\d*(?:\.\d+)?\b(?!(?:\s*(?:months?|weeks?|years?|days?)))/i,
];

const REGULATORY_APPROVAL_RE =
  /\b(?:(?:FDA|U\.S\.\s+FDA|MHRA|EMA|European\s+Commission|CHMP|Health\s+Canada|NICE)\b[^.]{0,90}\b(?:approv(?:es|ed|al)|grant(?:s|ed)\s+(?:accelerated|traditional|regular)\s+approval|authori[sz](?:es|ed|ation)|recommend(?:s|ed)\s+(?:for\s+use|routine\s+commissioning|marketing))|(?:accelerated|traditional|regular)\s+approval\b|marketing\s+authori[sz]ation\b)/i;

const SHORTAGE_OR_SAFETY_RE =
  /\b(?:drug\s+shortage|shortage\s+(?:alert|update|notice)|discontinuation\s+of\s+supply|safety\s+(?:communication|alert|update|notice|announcement)|boxed\s+warning|black\s+box\s+warning)\b/i;

const GUIDELINE_SOURCE_RE =
  /\b(?:clinical\s+practice\s+guideline|(?:ASCO|ESMO|NCCN|NICE|ASTRO|SGO|ASH)\s+(?:clinical\s+)?(?:practice\s+)?guideline|consensus\s+(?:guideline|recommendation)|technology\s+appraisal\s+guidance|systematic\s+review\s+and\s+meta-analysis)\b/i;

const PHASE_3_RE =
  /\b(?:phase\s*(?:III|3)\b|PHASE3\b|phase\s*(?:II\/III|2\/3)\b)/i;

const PHASE_2_RE =
  /\b(?:phase\s*(?:II|2|I\/II|1\/2|Ib\/II|1b\/2)\b|PHASE2\b)/i;

const PHASE_1_RE =
  /\b(?:phase\s*(?:I|1|Ia|1a|Ib|1b)\b|PHASE1\b|first-in-human|dose[-\s]escalation|dose[-\s]finding|maximum\s+tolerated\s+dose)\b/i;

const OBSERVATIONAL_STUDY_RE =
  /\b(?:retrospective\s+(?:study|cohort|analysis|review)|observational\s+(?:study|cohort)|case[-\s]control\s+study|real[-\s]world\s+(?:cohort|study|analysis|database)|SEER\s+(?:database|analysis)|NCDB|claims\s+database)\b/i;

const SUPPORTIVE_CARE_RE =
  /\b(?:supportive\s+care|palliative\s+care|quality\s+of\s+life|symptom\s+burden|antiemetic|chemotherapy[-\s]induced\s+(?:nausea|vomiting|peripheral\s+neuropathy)|peripheral\s+neuropathy|febrile\s+neutropenia|mucositis|lymphedema|cancer[-\s]related\s+fatigue|cardiotoxicity|pain\s+management|fertility\s+preservation|psychological\s+distress)\b/i;

const RANDOMIZED_RE =
  /\b(?:randomi[sz]ed|double[-\s]blind|placebo[-\s]controlled|versus\s+(?:standard|chemotherapy|placebo|control|observation)|compared\s+with\s+(?:standard|chemotherapy|placebo|control))\b/i;

function splitClinicalSurvivalUnits(text: string): string[] {
  const units: string[] = [];
  for (const rawLine of text.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line) continue;
    if (/^\s*Registered\s+primary\s+outcomes\s*:/i.test(line)) {
      continue;
    }
    if (/^\s*(?:[A-Z_]+\s+)?Outcome:\s*/.test(line)) {
      units.push(line);
      continue;
    }
    const parts = line
      .split(/(?<!\bvs)(?<!\d)\.(?=\s+|$)|;(?![^()]*\))/)
      .map((p) => p.trim())
      .filter(Boolean);
    units.push(...parts);
  }
  return units;
}

function normalizeSurvivalUnit(rawUnit: string): string {
  return rawUnit
    .replace(/\bper\s+os\b/gi, "by mouth")
    .replace(/\b(?!OS\b)[Oo][Ss]\b/g, "");
}

function isNegatedOrImmatureSurvivalUnit(unit: string): boolean {
  return NEGATED_OR_IMMATURE_SURVIVAL_PATTERNS.some((re) => re.test(unit));
}

export function hasVerifiedSurvivalBenefit(primaryClinicalText: string): boolean {
  const units = splitClinicalSurvivalUnits(primaryClinicalText);
  for (const rawUnit of units) {
    const unit = normalizeSurvivalUnit(rawUnit);
    if (!/\b(?:overall\s+survival|median\s+survival|OS|death|mortality)\b/i.test(unit)) {
      continue;
    }
    if (isNegatedOrImmatureSurvivalUnit(unit)) {
      continue;
    }

    if (
      /\b(?:improved|improves|prolonged|prolongs|extended|extends|increased|increases|lengthened|lengthens|longer|superior)\s+(?:median\s+)?(?:overall\s+survival|\bOS\b)\b/i
        .test(unit) ||
      /\b(?:overall\s+survival|\bOS\b)\s+(?:was\s+|were\s+)?(?:statistically\s+)?(?:significantly\s+)?(?:longer|improved|prolonged|extended|higher|increased|favored|superior)\b/i
        .test(unit)
    ) {
      return true;
    }

    const medianVsMatch = unit.match(
      /\bmedian\s+(?:overall\s+survival|\bOS\b)\b[^;\n]{0,90}?\b(\d+(?:\.\d+)?)\s*(?:months?|years?)?\s*(?:vs\.?|versus|compared\s+(?:with|to))\s*(\d+(?:\.\d+)?)\b/i,
    );
    if (medianVsMatch) {
      const first = Number.parseFloat(medianVsMatch[1]);
      const second = Number.parseFloat(medianVsMatch[2]);
      if (Number.isFinite(first) && Number.isFinite(second) && first > second) {
        return true;
      }
    }

    const medianFromToMatch = unit.match(
      /\bmedian\s+(?:overall\s+survival|\bOS\b)\b[^;\n]{0,60}?\bfrom\s+(\d+(?:\.\d+)?)\s*(?:months?|years?)?\s+to\s+(\d+(?:\.\d+)?)\b/i,
    );
    if (medianFromToMatch) {
      const fromVal = Number.parseFloat(medianFromToMatch[1]);
      const toVal = Number.parseFloat(medianFromToMatch[2]);
      if (Number.isFinite(fromVal) && Number.isFinite(toVal) && toVal > fromVal) {
        return true;
      }
    }

    const hrAfterMatch = unit.match(
      /\b(?:overall\s+survival|\bOS\b|risk\s+of\s+death|mortality)\b[^;\n]{0,160}?\b(?:HR|hazard\s+ratio)\s*(?:for\s+death\s*)?(?:of\s+|was\s+|=|:|\s|\()\s*(0\.\d+)\b/i,
    );
    if (hrAfterMatch) {
      const hr = Number.parseFloat(hrAfterMatch[1]);
      if (Number.isFinite(hr) && hr > 0 && hr < 0.95) {
        return true;
      }
    }

    const hrBeforeMatch = unit.match(
      /\b(?:HR|hazard\s+ratio)\s+(?:for\s+)?(?:death|overall\s+survival|\bOS\b|mortality)\b[^;\n]{0,40}?\b(0\.\d+)\b/i,
    );
    if (hrBeforeMatch) {
      const hr = Number.parseFloat(hrBeforeMatch[1]);
      if (Number.isFinite(hr) && hr > 0 && hr < 0.95) {
        return true;
      }
    }

    const ctOutcomeMatch = unit.match(
      /\bOutcome:\s*[^\n]*?\b(?:overall\s+survival|\bOS\b)\b[^\n]*?\bResults:\s*[^:\n]+:\s*(\d+(?:\.\d+)?)\s*(?:months?|years?)\s+vs\s+[^:\n]+:\s*(\d+(?:\.\d+)?)\s*(?:months?|years?)/i,
    );
    if (ctOutcomeMatch) {
      const first = Number.parseFloat(ctOutcomeMatch[1]);
      const second = Number.parseFloat(ctOutcomeMatch[2]);
      if (Number.isFinite(first) && Number.isFinite(second) && first > second) {
        return true;
      }
    }

    const pctRateMatch = unit.match(
      /\b(?:overall\s+survival|\bOS\b)\b[^;\n]{0,60}?\b(\d+(?:\.\d+)?)\s*%\s*(?:vs\.?|versus|compared\s+(?:with|to))\s*(\d+(?:\.\d+)?)\s*%/i,
    );
    if (pctRateMatch) {
      const first = Number.parseFloat(pctRateMatch[1]);
      const second = Number.parseFloat(pctRateMatch[2]);
      if (Number.isFinite(first) && Number.isFinite(second) && first > second) {
        return true;
      }
    }
  }
  return false;
}

const CLINICAL_EFFICACY_ENDPOINT_RE =
  /\b(?:overall\s+survival|progression[-\s]free\s+survival|disease[-\s]free\s+survival|event[-\s]free\s+survival|recurrence[-\s]free\s+survival|relapse[-\s]free\s+survival|objective\s+response\s+rate|overall\s+response\s+rate|complete\s+response|pathologic(?:al)?\s+complete\s+response|quality\s+of\s+life|antiemetic\s+response|symptom\s+(?:score|relief|control))\b/i;

const SURROGATE_ONLY_RE =
  /\b(?:progression[-\s]free\s+survival|r?PFS|objective\s+response\s+rate|overall\s+response\s+rate|ORR|pathologic\s+complete\s+response|pCR|disease\s+control\s+rate)\b/i;

const NEGATIVE_PRIMARY_ENDPOINT_RE =
  /\b(?:did\s+not\s+meet\s+(?:the\s+|its\s+)?primary\s+(?:end\s*point|outcome)|failed\s+to\s+meet\s+(?:the\s+|its\s+)?primary\s+(?:end\s*point|outcome)|no\s+statistically\s+significant\s+(?:improvement|difference|benefit)\s+in\s+(?:overall\s+survival|progression[-\s]free\s+survival|disease[-\s]free\s+survival|event[-\s]free\s+survival)|did\s+not\s+significantly\s+(?:improve|prolong|extend)\s+(?:overall\s+survival|progression[-\s]free\s+survival)|negative\s+phase\s*(?:III|3|II|2)\s+(?:trial|study))\b/i;

const NON_INFERIORITY_CONFIRMED_RE =
  /\b(?:non[-\s]?inferior(?:ity)?\s+(?:was\s+)?(?:demonstrated|confirmed|established|met|achieved)|met\s+(?:its\s+|the\s+)?non[-\s]?inferiority\s+(?:primary\s+)?(?:end\s*point|margin))\b/i;

const POSITIVE_COPRIMARY_OR_APPROVAL_RE =
  /\b(?:coprimary\s+(?:end\s*point|outcome)[^.]{0,60}\bmet\b|met\s+(?:its\s+)?other\s+primary\s+end\s*point|FDA\s+approv(?:es|ed)|traditional\s+approval)\b/i;

const MULTI_DRUG_ROUNDUP_TITLE_RE =
  /\b(?:multiple\s+(?:cancer\s+)?(?:therapies|drugs|agents|approvals)|approval\s+notifications|roundup|summary\s+of\s+(?:oncology|FDA|EMA|CHMP)\s+approvals)\b/i;

const PATIENT_PRESENCE_RE =
  /\b(?:\d[\d,]*\s+)?(?:patients|participants|adults|people|women|men|children|survivors|caregivers)\b/i;

const DISEASE_SPECIFIER_RE =
  /\b(?:stage\s+(?:I|II|III|IV|1|2|3|4)|metastatic|advanced|unresectable|resected|early[-\s]stage|locally\s+advanced|relapsed|refractory|adjuvant|neoadjuvant|first[-\s]line|second[-\s]line)\b/i;

const SAFETY_OR_DOSING_RE =
  /\b(?:adverse\s+(?:events?|reactions?)|side\s+effects?|grade\s+[34]|dose\s+(?:reduction|modification|daily)|toxicity|toxicities|tolerability|tablet|oral(?:ly)?|infusion|intravenous|subcutaneous)\b/i;

const PK_OR_BIOMARKER_ONLY_RE =
  /\b(?:pharmacokinetic|pharmacodynamics?|dose[-\s]limiting\s+toxicit|biomarker[-\s]only|ctDNA\s+kinetics|maximum\s+tolerated\s+dose)\b/i;

const WELL_KNOWN_ACRONYMS = new Set([
  "FDA",
  "EMA",
  "NICE",
  "MHRA",
  "NHS",
  "NCI",
  "ASCO",
  "ESMO",
  "NCCN",
  "DNA",
  "RNA",
  "CAR",
  "MRI",
  "PET",
  "PSA",
  "USA",
  "UK",
  "NCT",
]);

function extractLargestCohortSize(text: string): number {
  let maxN = 0;
  for (
    const m of text.matchAll(
      /\bEnrollment:\s*(\d{1,6})\s+participants\b|\b(\d{1,6})\s+(?:adult\s+|pediatric\s+)?(?:patients|participants|adults|subjects|women|men)\b|\b(?:n|N)\s*=\s*(\d{1,6})\b/gi,
    )
  ) {
    const raw = m[1] ?? m[2] ?? m[3] ?? "";
    const parsed = Number.parseInt(raw.replace(/,/g, ""), 10);
    if (Number.isFinite(parsed) && parsed > maxN && parsed < 500_000) {
      maxN = parsed;
    }
  }
  return maxN;
}

function extractMaxMedianDurationGapMonths(text: string): {
  hasPair: boolean;
  maxGapMonths: number;
} {
  let hasPair = false;
  let maxGap = 0;
  for (
    const m of text.matchAll(
      /(\d+(?:\.\d+)?)\s*(?:months?)?\s*(?:vs\.?|versus|compared\s+with)\s*(\d+(?:\.\d+)?)\s*months?\b/gi,
    )
  ) {
    const a = Number.parseFloat(m[1]);
    const b = Number.parseFloat(m[2]);
    if (Number.isFinite(a) && Number.isFinite(b) && a < 200 && b < 200) {
      hasPair = true;
      maxGap = Math.max(maxGap, Math.abs(a - b));
    }
  }
  for (
    const m of text.matchAll(
      /:\s*(\d+(?:\.\d+)?)\s+months?\s+vs\s+[^:\n]{1,60}:\s*(\d+(?:\.\d+)?)\s+months?\b/gi,
    )
  ) {
    const a = Number.parseFloat(m[1]);
    const b = Number.parseFloat(m[2]);
    if (Number.isFinite(a) && Number.isFinite(b) && a < 200 && b < 200) {
      hasPair = true;
      maxGap = Math.max(maxGap, Math.abs(a - b));
    }
  }
  return { hasPair, maxGapMonths: maxGap };
}

function extractMaxPercentageOrGain(text: string): {
  maxPct: number;
  maxGainPts: number;
} {
  let maxPct = 0;
  let maxGainPts = 0;
  for (const m of text.matchAll(/(\d{1,3}(?:\.\d+)?)\s*%/g)) {
    const v = Number.parseFloat(m[1]);
    if (Number.isFinite(v) && v !== 95 && v <= 100) {
      maxPct = Math.max(maxPct, v);
    }
  }
  for (
    const m of text.matchAll(
      /(\d{1,3}(?:\.\d+)?)\s*%?\s*(?:vs\.?|versus|compared\s+with)\s*(\d{1,3}(?:\.\d+)?)\s*%/gi,
    )
  ) {
    const a = Number.parseFloat(m[1]);
    const b = Number.parseFloat(m[2]);
    if (Number.isFinite(a) && Number.isFinite(b) && a <= 100 && b <= 100) {
      maxGainPts = Math.max(maxGainPts, Math.abs(a - b));
    }
  }
  return { maxPct, maxGainPts };
}

function extractBestHazardRatio(text: string): number | null {
  let best: number | null = null;
  for (
    const m of text.matchAll(
      /\b(?:HR|hazard\s+ratio)\s*(?:of\s+|was\s+|=|:|\s|\()\s*(\d(?:\.\d+)?)\b/gi,
    )
  ) {
    const v = Number.parseFloat(m[1]);
    if (Number.isFinite(v) && v > 0.05 && v < 3) {
      if (best === null || v < best) best = v;
    }
  }
  return best;
}

function resolveVerifiedEvidenceStage(
  sourceText: string,
  externalUrl: string,
  modelOutput: ScienceEditorOutput,
  hint?: EvidenceStage | null,
): {
  stage: EvidenceStage;
  flags: {
    isRegulatoryApproval: boolean;
    isShortageOrSafety: boolean;
    isGuideline: boolean;
    isPhase3: boolean;
    isPhase2: boolean;
    isPhase1: boolean;
    isObservational: boolean;
    isSupportive: boolean;
    isRandomized: boolean;
  };
} {
  const lowerUrl = externalUrl.toLowerCase();
  const isRegulatoryUrl =
    lowerUrl.includes("fda.gov/drugs/resources-information-approved-drugs") ||
    lowerUrl.includes("fda.gov/drugs/news-events-human-drugs/fda-approves") ||
    lowerUrl.includes("gov.uk/government/news") ||
    lowerUrl.includes("ema.europa.eu/en/medicines/human/epar");
  const isShortageUrl = lowerUrl.includes("accessdata.fda.gov/scripts/drugshortages");

  const isShortageOrSafety = isShortageUrl || SHORTAGE_OR_SAFETY_RE.test(sourceText);
  const isRegulatoryApproval = !isShortageOrSafety &&
    (isRegulatoryUrl || REGULATORY_APPROVAL_RE.test(sourceText));
  const isGuideline = GUIDELINE_SOURCE_RE.test(sourceText);
  const isPhase3 = PHASE_3_RE.test(sourceText);
  const isPhase2 = PHASE_2_RE.test(sourceText);
  const isPhase1 = PHASE_1_RE.test(sourceText) && !isPhase2 && !isPhase3;
  const isObservational = !isRegulatoryApproval &&
    !isPhase3 &&
    !isPhase2 &&
    OBSERVATIONAL_STUDY_RE.test(sourceText);
  const isSupportive = modelOutput.is_supportive_care ||
    SUPPORTIVE_CARE_RE.test(sourceText);
  const isRandomized = RANDOMIZED_RE.test(sourceText);

  let stage: EvidenceStage = modelOutput.evidence_stage;

  if (stage === "fda_approval" && !isRegulatoryApproval && !isShortageOrSafety) {
    if (isGuideline || isSupportive) {
      stage = "supportive_care_guideline";
    } else if (isPhase3) {
      stage = "phase_3_trial";
    } else if (isPhase2) {
      stage = "phase_2_trial";
    } else if (isPhase1) {
      stage = "phase_1_trial";
    } else {
      stage = "real_world_outcomes";
    }
  } else if (
    stage === "phase_3_trial" &&
    !isPhase3 &&
    !isRegulatoryApproval
  ) {
    if (isPhase2) {
      stage = "phase_2_trial";
    } else if (isGuideline) {
      stage = "supportive_care_guideline";
    } else if (isPhase1) {
      stage = "phase_1_trial";
    } else {
      stage = "real_world_outcomes";
    }
  } else if (
    stage === "phase_2_trial" &&
    !isPhase2 &&
    !isPhase3 &&
    !isRegulatoryApproval
  ) {
    if (isPhase1) {
      stage = "phase_1_trial";
    } else if (isObservational) {
      stage = "real_world_outcomes";
    }
  } else if (
    stage === "supportive_care_guideline" &&
    isPhase1 &&
    !isPhase2 &&
    !isPhase3 &&
    !isRandomized &&
    !isGuideline &&
    !isShortageOrSafety
  ) {
    stage = "phase_1_trial";
  }

  if (hint && hint !== stage) {
    if (hint === "fda_approval" && (isRegulatoryApproval || isShortageOrSafety)) {
      stage = "fda_approval";
    } else if (
      hint === "supportive_care_guideline" &&
      (isGuideline || isSupportive || isShortageOrSafety)
    ) {
      stage = "supportive_care_guideline";
    }
  }

  return {
    stage,
    flags: {
      isRegulatoryApproval,
      isShortageOrSafety,
      isGuideline,
      isPhase3,
      isPhase2,
      isPhase1,
      isObservational,
      isSupportive,
      isRandomized,
    },
  };
}

function countUnexplainedDraftAcronyms(
  draftText: string,
  headlineText: string,
): number {
  let count = 0;
  const seen = new Set<string>();
  const combined = `${headlineText} ${draftText}`;
  for (const m of combined.matchAll(/\b([A-Z][A-Z0-9-]{2,6})\b/g)) {
    const tok = m[1];
    if (WELL_KNOWN_ACRONYMS.has(tok) || /^NCT\d+$/i.test(tok) || /^[IVX]+$/.test(tok)) {
      continue;
    }
    if (tok === "HR" && /hazard\s+ratio|risk/i.test(combined)) {
      continue;
    }
    const escaped = tok.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const explained = new RegExp(`\\(${escaped}\\)`, "i").test(combined) ||
      new RegExp(`${escaped}\\s*\\(`, "i").test(combined);
    if (!explained && !seen.has(tok)) {
      seen.add(tok);
      count += 1;
    }
  }
  return count;
}

/**
 * Computes source-grounded editorial subscores, verified evidence stage, and
 * deterministic hard-fail gates. Model self-reported scores act only as a floor/cap
 * (`Math.min(codeScore, modelScore)`), preventing LLM score inflation on weak
 * preclinical, Phase 1 dose-finding, marginal surrogate, or negative trials.
 */
export function evaluateCandidateDeterministically(
  input: DeterministicEvaluationInput,
): DeterministicEvaluationResult {
  const { title, rawText, externalUrl, modelOutput, evidenceStageHint } = input;
  const registeredText = (input.registeredPrimaryOutcomes ?? []).join(" ");
  const sourceText = `${title}\n${rawText}\n${registeredText}`.trim();
  const warnings: string[] = [];
  const hardFailReasons: string[] = [];

  const pf = prefilter({
    title,
    url: externalUrl,
    text: rawText,
    requirePublishedAt: false,
  });
  for (const reason of pf.reasons) {
    if (PREFILTER_HARD_FAIL_REASONS.has(reason)) {
      hardFailReasons.push(`deterministic:${reason}`);
    }
  }
  if (EXPLICIT_PAYWALL_PHRASE_RE.test(sourceText)) {
    hardFailReasons.push("deterministic:explicit_paywall_snippet");
  }

  if (MULTI_DRUG_ROUNDUP_TITLE_RE.test(title)) {
    hardFailReasons.push("deterministic:multi_drug_omnibus_roundup");
  }

  if (
    NEGATIVE_PRIMARY_ENDPOINT_RE.test(sourceText) &&
    !NON_INFERIORITY_CONFIRMED_RE.test(sourceText) &&
    !POSITIVE_COPRIMARY_OR_APPROVAL_RE.test(sourceText)
  ) {
    hardFailReasons.push("deterministic:negative_primary_endpoint_in_source");
  }

  const { stage: verifiedStage, flags } = resolveVerifiedEvidenceStage(
    sourceText,
    externalUrl,
    modelOutput,
    evidenceStageHint,
  );
  if (verifiedStage !== modelOutput.evidence_stage) {
    warnings.push(
      `stage_downgraded:${modelOutput.evidence_stage}->${verifiedStage}`,
    );
  }

  const primaryClinicalText = `${title}\n${rawText}`.trim();
  const cohortSize = extractLargestCohortSize(sourceText);
  const { hasPair: hasMedianGap, maxGapMonths } =
    extractMaxMedianDurationGapMonths(sourceText);
  const { maxPct, maxGainPts } = extractMaxPercentageOrGain(sourceText);
  const bestHr = extractBestHazardRatio(sourceText);
  const hasSurvivalBenefit = hasVerifiedSurvivalBenefit(primaryClinicalText);
  const hasClinicalEfficacy = CLINICAL_EFFICACY_ENDPOINT_RE.test(sourceText);

  // 1. Deterministic evidence_stage_score (0-25)
  let codeStageScore = 12;
  switch (verifiedStage) {
    case "fda_approval": {
      if (flags.isShortageOrSafety) {
        codeStageScore = 20;
        if (
          modelOutput.primary_source_url.includes("fda.gov") ||
          modelOutput.primary_source_url.includes("gov.uk") ||
          modelOutput.primary_source_url.includes("ema.europa.eu")
        ) {
          codeStageScore += 2;
        }
      } else {
        codeStageScore = 22;
        if (flags.isPhase3 || hasSurvivalBenefit) codeStageScore += 2;
        if (cohortSize >= 100 || flags.isRandomized) codeStageScore += 1;
      }
      break;
    }
    case "supportive_care_guideline": {
      if (flags.isGuideline) {
        codeStageScore = 20;
        if (flags.isRandomized || flags.isPhase3 || cohortSize >= 200) {
          codeStageScore += 2;
        }
        if (hasClinicalEfficacy) codeStageScore += 1;
      } else if (flags.isShortageOrSafety) {
        codeStageScore = 20;
        if (hasClinicalEfficacy) codeStageScore += 1;
      } else if (flags.isPhase3 || flags.isRandomized) {
        codeStageScore = 20;
        if (cohortSize >= 100) codeStageScore += 2;
        if (hasClinicalEfficacy) codeStageScore += 2;
      } else if (flags.isPhase2 || cohortSize >= 60) {
        codeStageScore = 17;
        if (hasClinicalEfficacy) codeStageScore += 2;
      } else {
        codeStageScore = 13;
      }
      break;
    }
    case "phase_3_trial": {
      codeStageScore = 19;
      if (flags.isRandomized) codeStageScore += 2;
      if (cohortSize >= 200) codeStageScore += 2;
      if (hasSurvivalBenefit || hasClinicalEfficacy) codeStageScore += 2;
      break;
    }
    case "phase_2_trial": {
      if (cohortSize > 0 && cohortSize < 25 && !flags.isRandomized) {
        codeStageScore = 13;
      } else {
        codeStageScore = 16;
        if (flags.isRandomized) codeStageScore += 2;
        if (cohortSize >= 80) codeStageScore += 2;
        if (hasClinicalEfficacy) codeStageScore += 1;
      }
      break;
    }
    case "real_world_outcomes": {
      const isSystematicOrLarge = cohortSize >= 500 ||
        /\bmeta-analysis\b|\bsystematic\s+review\b/i.test(sourceText);
      codeStageScore = isSystematicOrLarge && hasClinicalEfficacy ? 16 : 12;
      if (isSystematicOrLarge && hasSurvivalBenefit) codeStageScore += 1;
      break;
    }
    case "phase_1_trial": {
      codeStageScore = cohortSize >= 40 && maxPct >= 30 && flags.isPhase2
        ? 13
        : 9;
      break;
    }
  }
  codeStageScore = clampScore(codeStageScore);

  // 2. Deterministic human_relevance_score (0-25)
  let codeRelevance = 12;
  if (
    PATIENT_PRESENCE_RE.test(sourceText) ||
    flags.isRegulatoryApproval ||
    flags.isShortageOrSafety ||
    flags.isGuideline
  ) {
    codeRelevance += 3;
  }
  if (
    flags.isRandomized ||
    flags.isRegulatoryApproval ||
    flags.isShortageOrSafety ||
    flags.isGuideline
  ) {
    codeRelevance += 3;
  }
  if (
    hasClinicalEfficacy ||
    flags.isSupportive ||
    flags.isShortageOrSafety ||
    flags.isRegulatoryApproval
  ) {
    codeRelevance += 3;
  }
  if (DISEASE_SPECIFIER_RE.test(sourceText) || cohortSize >= 100) {
    codeRelevance += 2;
  }
  if (SAFETY_OR_DOSING_RE.test(sourceText) || flags.isShortageOrSafety) {
    codeRelevance += 2;
  }
  if (
    PK_OR_BIOMARKER_ONLY_RE.test(sourceText) &&
    !hasSurvivalBenefit &&
    !flags.isRegulatoryApproval &&
    !flags.isRandomized &&
    maxPct < 20
  ) {
    codeRelevance -= 5;
  }
  if (
    cohortSize > 0 &&
    cohortSize < 25 &&
    !flags.isRegulatoryApproval &&
    !flags.isShortageOrSafety &&
    !flags.isGuideline
  ) {
    codeRelevance -= 4;
  }
  if (
    modelOutput.cancer_tag === "Other & Multi-Cancer" &&
    !flags.isSupportive &&
    !flags.isGuideline &&
    !flags.isShortageOrSafety &&
    !flags.isRegulatoryApproval &&
    !PATIENT_PRESENCE_RE.test(sourceText)
  ) {
    codeRelevance -= 3;
  }
  codeRelevance = clampScore(codeRelevance);

  // 3. Deterministic readability_score (0-25)
  let codeReadability = 24;
  const patientBody = `${modelOutput.layer1} ${modelOutput.layer2}`.trim();
  const sentences = patientBody
    .split(/[.!?]+(?:\s+|$)/)
    .map((s) => s.trim())
    .filter(Boolean);
  const avgWords = sentences.length > 0
    ? countWords(patientBody) / sentences.length
    : countWords(patientBody);
  if (avgWords > 28) {
    codeReadability -= 5;
  } else if (avgWords > 23) {
    codeReadability -= 3;
  }
  if (countWords(modelOutput.layer1) > 65 || countWords(modelOutput.layer2) < 10) {
    codeReadability -= 3;
  }
  const unexplainedAcronyms = countUnexplainedDraftAcronyms(
    patientBody,
    modelOutput.headline,
  );
  if (unexplainedAcronyms >= 4) {
    codeReadability -= 8;
    warnings.push(`readability:unexplained_acronyms:${unexplainedAcronyms}`);
  } else if (unexplainedAcronyms >= 2) {
    codeReadability -= 4;
    warnings.push(`readability:unexplained_acronyms:${unexplainedAcronyms}`);
  } else if (unexplainedAcronyms === 1) {
    codeReadability -= 1;
  }
  const untranslatedJargon = (
    patientBody.match(
      /\b(?:pharmacokinetic|myelosuppression|pancytopenia|thrombocytopenia|paresthesia|hyperbilirubinemia|statistically\s+significant\s+hazard\s+ratio)\b/gi,
    ) ?? []
  ).length;
  if (untranslatedJargon >= 2) {
    codeReadability -= 4;
  } else if (untranslatedJargon === 1) {
    codeReadability -= 2;
  }
  codeReadability = clampScore(codeReadability);

  // 4. Deterministic constructive_hope_score (0-25)
  let codeHope = 17;
  if (
    flags.isRegulatoryApproval ||
    flags.isGuideline ||
    flags.isShortageOrSafety ||
    flags.isSupportive
  ) {
    codeHope += 3;
  } else if (hasSurvivalBenefit) {
    codeHope += 3;
  }
  if (
    maxGapMonths >= 3.0 ||
    maxGainPts >= 10 ||
    (bestHr !== null && bestHr <= 0.72) ||
    (!flags.isRandomized && maxPct >= 40)
  ) {
    codeHope += 2;
  }
  if (
    modelOutput.study_context.trim().length > 0 &&
    countWords(modelOutput.layer2) >= 15
  ) {
    codeHope += 2;
  }

  // ESMO-MCBS style marginal surrogate cap:
  // A small surrogate PFS/ORR gain (< 3 months difference and modest HR >= 0.78)
  // with NO overall survival gain, NO regulatory approval, and NO supportive-care QoL benefit
  // cannot pass the constructive_hope_score >= 18 gate via LLM self-inflation.
  const isSurrogateOnlyMarginalGain =
    !flags.isRegulatoryApproval &&
    !flags.isGuideline &&
    !flags.isShortageOrSafety &&
    !flags.isSupportive &&
    !hasSurvivalBenefit &&
    SURROGATE_ONLY_RE.test(sourceText) &&
    ((hasMedianGap && maxGapMonths < 3.0 && (bestHr === null || bestHr >= 0.78)) ||
      (!hasMedianGap && !flags.isRandomized && maxPct > 0 && maxPct < 20));

  if (isSurrogateOnlyMarginalGain) {
    codeHope = Math.min(codeHope, 14);
    warnings.push("marginal_surrogate_magnitude_cap");
  }

  if (
    (verifiedStage === "phase_1_trial" || verifiedStage === "real_world_outcomes") &&
    !flags.isRegulatoryApproval &&
    !flags.isSupportive &&
    cohortSize > 0 &&
    cohortSize < 40
  ) {
    codeHope = Math.min(codeHope, 15);
    warnings.push("early_small_cohort_hope_cap");
  }
  codeHope = clampScore(codeHope);

  const hardFailTriggered = modelOutput.hard_fail_triggered ||
    hardFailReasons.length > 0;

  const modelSelfScores: EditorialSubscores = {
    evidence_stage_score: modelOutput.evidence_stage_score,
    human_relevance_score: modelOutput.human_relevance_score,
    readability_score: modelOutput.readability_score,
    constructive_hope_score: modelOutput.constructive_hope_score,
    composite_score: computeCompositeScore(modelOutput),
  };

  const codeScores: EditorialSubscores = {
    evidence_stage_score: codeStageScore,
    human_relevance_score: codeRelevance,
    readability_score: codeReadability,
    constructive_hope_score: codeHope,
    composite_score: computeCompositeScore({
      evidence_stage_score: codeStageScore,
      human_relevance_score: codeRelevance,
      readability_score: codeReadability,
      constructive_hope_score: codeHope,
      hard_fail_triggered: hardFailTriggered,
    }),
  };

  // Code scores act as a strict ceiling over model self-scores.
  const finalStageScore = Math.min(
    modelSelfScores.evidence_stage_score,
    codeScores.evidence_stage_score,
  );
  const finalRelevanceScore = Math.min(
    modelSelfScores.human_relevance_score,
    codeScores.human_relevance_score,
  );
  const finalReadabilityScore = Math.min(
    modelSelfScores.readability_score,
    codeScores.readability_score,
  );
  const finalHopeScore = Math.min(
    modelSelfScores.constructive_hope_score,
    codeScores.constructive_hope_score,
  );
  const finalComposite = computeCompositeScore({
    evidence_stage_score: finalStageScore,
    human_relevance_score: finalRelevanceScore,
    readability_score: finalReadabilityScore,
    constructive_hope_score: finalHopeScore,
    hard_fail_triggered: hardFailTriggered,
  });

  if (
    finalStageScore < modelSelfScores.evidence_stage_score ||
    finalHopeScore < modelSelfScores.constructive_hope_score ||
    finalRelevanceScore < modelSelfScores.human_relevance_score ||
    finalReadabilityScore < modelSelfScores.readability_score
  ) {
    warnings.push(
      `score_clamped:model=${modelSelfScores.composite_score}->final=${finalComposite}`,
    );
  }

  return {
    evidenceStage: verifiedStage,
    evidenceStageScore: finalStageScore,
    humanRelevanceScore: finalRelevanceScore,
    readabilityScore: finalReadabilityScore,
    constructiveHopeScore: finalHopeScore,
    compositeScore: finalComposite,
    hardFailTriggered,
    hardFailReasons: [
      ...(modelOutput.hard_fail_reasons ?? []),
      ...hardFailReasons,
    ],
    warnings,
    codeScores,
    modelSelfScores,
  };
}
