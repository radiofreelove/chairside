// Deterministic post-LLM and human-edit validator for Chairside drafts.
//
// Rejects style/tone violations (curly quotes, exclamation marks, em/en dashes,
// expanded banned hype/martial stems with clinical-term exceptions), empty
// required fields, non-HTTPS URLs, over-limit word/sentence counts, ungrounded
// numbers (normalizing leading-dot decimals, thousands commas, trailing .0
// decimals, Roman/Arabic phases/stages and sub-labels, and HR complements),
// and relative risk reductions / standalone HRs presented without paired
// absolute efficacy metrics (enforcing Layer 1 self-containment).

import {
  APPROVAL_PATHWAYS,
  type ApprovalPathway,
  CANCER_TAGS,
  type CancerTag,
  computeCompositeScore,
  EVIDENCE_STAGES,
  type EvidenceStage,
  JURISDICTIONS,
  type Jurisdiction,
  passesEditorialGate,
} from "./science_editor_prompt.ts";

export { computeCompositeScore, passesEditorialGate };

export interface StoryDraft {
  badge: string;
  headline: string;
  layer1: string;
  layer2: string;
  study_context: string;
  primary_source_url: string;
  cancer_tag?: CancerTag | string;
  evidence_stage?: EvidenceStage | string;
  jurisdiction?: Jurisdiction | string;
  approval_pathway?: ApprovalPathway | string;
  is_supportive_care?: boolean;
}

export interface StoryDraftInput {
  badge?: string;
  headline?: string;
  layer1?: string;
  why_it_matters?: string;
  layer2?: string;
  layer_two_body?: string;
  study_context?: string;
  primary_source_url?: string;
  cancer_tag?: string;
  evidence_stage?: string;
  jurisdiction?: string;
  approval_pathway?: string;
  is_supportive_care?: boolean;
}

export interface CandidateSource {
  title?: string;
  raw_text: string | null;
  external_url: string;
  published_at?: string | null;
  registered_primary_outcomes?: string[];
  editor_grounding_notes?: string;
}

export interface ValidationResult {
  valid: boolean;
  errors: string[];
  warnings: string[];
  draft: StoryDraft;
}

export interface ValidateOptions {
  skipNumberGrounding?: boolean;
  editorGroundingNotes?: string;
}

export const BANNED_STEM_RULES: Array<{ label: string; pattern: RegExp }> = [
  { label: "cure", pattern: /\bcur(?:e|ed|es|ing)\b/i },
  { label: "miracle", pattern: /\b(?:miracles?|miraculous)\b/i },
  {
    label: "breakthrough",
    pattern:
      /\bbreakthroughs?\b(?!\s+(?:(?:cancer\s+)?pain|nausea|emesis|seizures?|bleeding|infections?|hemolysis)\b)(?![\s-]+therapy[\s-]+designation\b)(?:(?<!\bfda(?:'s)?\s+breakthrough)|(?![\s-]+therapy\b))/i,
  },
  { label: "game_changer", pattern: /\bgame[\s-]+(?:changers?|changing)\b/i },
  { label: "magic_bullet", pattern: /\bmagic[\s-]+bullets?\b/i },
  { label: "silver_bullet", pattern: /\bsilver[\s-]+bullets?\b/i },
  { label: "war_on_cancer", pattern: /\bwar\s+on\s+cancer\b/i },
  {
    label: "fighting",
    pattern:
      /\bfight(?:s|ing|er|ers)?\b(?:(?<!\binfection[\s-]+fighting)|(?!\s+(?:white\s+blood\s+cells?|neutrophils?)\b))/i,
  },
  { label: "battling", pattern: /\bbattl(?:e|es|ed|ing)\b/i },
  { label: "warrior", pattern: /\bwarriors?\b/i },
  {
    label: "lose_the_battle",
    pattern: /\b(?:lose|lost|losing)\s+(?:the|their|her|his)\s+battle\b/i,
  },
  { label: "revolutionary", pattern: /\brevolutionary\b/i },
];

export const BANNED_WORDS = BANNED_STEM_RULES.map((r) => r.label);

export const FIELD_LIMITS: Record<
  "badge" | "headline" | "layer1" | "layer2" | "study_context",
  { maxWords: number; maxSentences?: number }
> = {
  badge: { maxWords: 12 },
  headline: { maxWords: 24, maxSentences: 1 },
  layer1: { maxWords: 100, maxSentences: 4 },
  layer2: { maxWords: 160, maxSentences: 6 },
  study_context: { maxWords: 140, maxSentences: 5 },
};

const ROMAN_TO_ARABIC_NUMERAL: Record<string, string> = {
  i: "1",
  ii: "2",
  iii: "3",
  iv: "4",
  "1": "1",
  "2": "2",
  "3": "3",
  "4": "4",
};

const PHASE_PHRASE_RE =
  /\bphases?\s+(iv|i{1,3}|[1-4])([a-c])?(?:\s*(?:\/|-)\s*(iv|i{1,3}|[1-4])([a-c])?)?\b/gi;

const STAGE_PHRASE_RE =
  /\bstages?\s+(iv|i{1,3}|[1-4])([a-c])?(?:\s*(?:\/|-|\bto\b|\band\b)\s*(?:stage\s+)?(iv|i{1,3}|[1-4])([a-c])?)?\b/gi;

const RELATIVE_REDUCTION_RE =
  /(?:\b(?:HR|hazard\s+ratio)\s*(?:of\s+|=|:|\s|\()\s*0\.\d+\b|\b\d+(?:\.\d+)?\s*(?:%|percent\b)\s+(?:lower|less|reduced|reduction|decrease|decreased|fewer)\s+(?:in\s+(?:the\s+)?)?(?:relative\s+)?(?:risk|hazard|death|mortality|progression|recurrence|relapse)\b|\b(?:lowered|reduced|decreased|fell|dropped|cut|slashed)\s+(?:the\s+)?(?:relative\s+)?(?:risk|hazard|death|mortality|progression|recurrence|relapse)[^.]{0,90}?\bby\s+\d+(?:\.\d+)?\s*(?:%|percent\b)|\b(?:relative\s+)?(?:risk|hazard|death|mortality|progression|recurrence|relapse)[^.]{0,60}?\b(?:fell|dropped|decreased|declined)\s+by\s+\d+(?:\.\d+)?\s*(?:%|percent\b)|\brelative\s+risk\s+reduction[^.]{0,40}?\d+(?:\.\d+)?\s*(?:%|percent\b))/i;

const ABSOLUTE_METRIC_PATTERNS: RegExp[] = [
  /\b\d+(?:\.\d+)?\s*(?:months?|weeks?|years?|days?)?\s+(?:vs\.?|versus|compared\s+(?:with|to))\s+\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)\b/i,
  /\bnot\s+(?:yet\s+)?(?:been\s+)?reached\b[^.]{0,60}?\b(?:vs\.?|versus|compared\s+(?:with|to)|while)\b[^.]{0,50}?\b\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)\b/i,
  /\b(?:vs\.?|versus|compared\s+(?:with|to))\s+(?:a\s+)?median\s+(?:of\s+)?\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)\b/i,
  /\bmedian\s+(?:overall\s+survival|OS|(?:radiographic\s+)?progression[\s-]+free\s+survival|r?PFS|event[\s-]+free\s+survival|EFS|disease[\s-]+free\s+survival|DFS|recurrence[\s-]+free\s+survival|RFS|duration\s+of\s+response|DoR|survival)\b[^.]{0,90}?(?:\d+(?:\.\d+)?\s*(?:months?|weeks?|years?|days?)|not\s+(?:yet\s+)?(?:been\s+)?reached)\b[^.]{0,80}?\b(?:vs\.?|versus|compared\s+(?:with|to)|and|while)\b[^.]{0,50}?\b\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)\b/i,
  /\b(?:extended|prolonged|increased|lengthened|improved)\b[^.]{0,70}?\b(?:to\s+\d+(?:\.\d+)?\s*(?:months?|weeks?|years?|days?)\s+(?:from|vs\.?|versus|compared\s+(?:with|to))\s+\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)|from\s+\d+(?:\.\d+)?\s*(?:months?|weeks?|years?|days?)?\s+to\s+\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)|by\s+\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?))\b/i,
  /\b\d+(?:\.\d+)?\s*(?:%|percent\b)[^.]{0,60}?\b(?:vs\.?|versus|compared\s+(?:with|to))\b[^.]{0,40}?\b\d+(?:\.\d+)?\s*(?:%|percent\b)/i,
  /\bfrom\s+\d+(?:\.\d+)?\s*(?:%|percent\b)\s+to\s+\d+(?:\.\d+)?\s*(?:%|percent\b)/i,
  /\b\d+(?:,\d{3})*\s*(?:\/|\bof\b|\bout\s+of\b)\s*\d+(?:,\d{3})*\s*(?:patients?|participants?|people|responders?|[\[(]\s*\d+(?:\.\d+)?\s*(?:%|percent\b))/i,
  /\b\d+(?:,\d{3})*\s*(?:\/|\bof\b|\bout\s+of\b)\s*\d+(?:,\d{3})*\b[^.]{0,30}?\b(?:vs\.?|versus|compared\s+(?:with|to))\b[^.]{0,30}?\b\d+(?:,\d{3})*\s*(?:\/|\bof\b|\bout\s+of\b)\s*\d+(?:,\d{3})*\b/i,
  /\b(?:absolute\s+(?:risk\s+)?(?:difference|reduction|benefit|gain)|percentage[\s-]+points?|number\s+needed\s+to\s+treat|NNT|ARR)\b/i,
];

export function normalizeLeadingDecimals(text: string): string {
  return text.replace(/(?<![A-Za-z0-9_./])\.(\d+)(?!\.\d)/g, "0.$1");
}

export function hasAbsoluteMetric(text: string): boolean {
  const cleaned = normalizeLeadingDecimals(text)
    .replace(
      /\bmedian\s+(?:(?:duration\s+of\s+)?follow[\s-]?up|age|(?:number\s+of\s+)?cycles?|(?:duration\s+of\s+)?(?:treatment|therapy|exposure))\b(?:[^.,;]{0,40}?\b(?:months?|weeks?|years?|days?|cycles?)\b(?:\s*(?:vs\.?|versus|compared\s+(?:with|to))\s*\d+(?:\.\d+)?\s*(?:months?|weeks?|years?|days?|cycles?)\b)?|[^.,;]{0,40})/gi,
      " ",
    )
    .replace(/\bmedian\s+(?:of\s+)?\d+(?:\.\d+)?\s+cycles?\b/gi, " ");

  return ABSOLUTE_METRIC_PATTERNS.some((pattern) => pattern.test(cleaned));
}

export function canonicalizeNumberToken(token: string): string {
  const noCommas = token.replace(/,/g, "");
  if (!noCommas.includes(".")) return noCommas;
  return noCommas.replace(/(\.\d*?[1-9])0+$/, "$1").replace(/\.0+$/, "");
}

function normalizeClinicalNumeralToken(part: string, sub?: string): string {
  const base = ROMAN_TO_ARABIC_NUMERAL[part.toLowerCase()] ?? part.toLowerCase();
  return sub ? `${base}${sub.toLowerCase()}` : base;
}

export interface ExtractNumbersOptions {
  expandSubLabels?: boolean;
  expandNumberWords?: boolean;
  expandRoundedDecimals?: boolean;
}

const NUMBER_WORD_EQUIVALENTS: Record<string, string[]> = {
  one: ["1"],
  once: ["1"],
  single: ["1"],
  two: ["2"],
  twice: ["2"],
  double: ["2"],
  dual: ["2"],
  three: ["3"],
  thrice: ["3"],
  triple: ["3"],
  four: ["4"],
  quadruple: ["4"],
  five: ["5"],
  six: ["6"],
  seven: ["7"],
  eight: ["8"],
  nine: ["9"],
  ten: ["10"],
  eleven: ["11"],
  twelve: ["12"],
  thirteen: ["13"],
  fourteen: ["14"],
  fifteen: ["15"],
  sixteen: ["16"],
  seventeen: ["17"],
  eighteen: ["18"],
  nineteen: ["19"],
  twenty: ["20"],
  "twenty-one": ["21"],
  "twenty-four": ["24"],
  "twenty-eight": ["28"],
  thirty: ["30"],
  forty: ["40"],
  fifty: ["50"],
  sixty: ["60"],
  seventy: ["70"],
  eighty: ["80"],
  ninety: ["90"],
  hundred: ["100"],
  half: ["0.5", "50"],
};

const NUMBER_WORD_RE = new RegExp(
  `\\b(${
    Object.keys(NUMBER_WORD_EQUIVALENTS)
      .sort((a, b) => b.length - a.length)
      .join("|")
  })\\b`,
  "gi",
);

function roundDecimalFixed(val: number, decimals: 1 | 2): string {
  const shifted = Number(`${val}e${decimals}`);
  if (Number.isFinite(shifted)) {
    return Number(`${Math.round(shifted)}e-${decimals}`).toFixed(decimals);
  }
  return val.toFixed(decimals);
}

const NON_QUANTITY_HALF_SUFFIX_RE =
  /^-(?:life|lives|way|time|hearted|baked|measure)\b/i;

export function extractPhasesAndNumbers(
  text: string,
  options: ExtractNumbersOptions = {},
): {
  phases: Set<string>;
  numbers: Set<string>;
} {
  const normalizedText = normalizeLeadingDecimals(text);
  const phases = new Set<string>();

  const phaseStripped = normalizedText.replace(
    PHASE_PHRASE_RE,
    (
      _full,
      first: string,
      firstSub?: string,
      second?: string,
      secondSub?: string,
    ) => {
      const a = normalizeClinicalNumeralToken(first, firstSub);
      const aBase = normalizeClinicalNumeralToken(first);
      if (second) {
        const b = normalizeClinicalNumeralToken(second, secondSub);
        const bBase = normalizeClinicalNumeralToken(second);
        phases.add(`phase:${a}/${b}`);
        if (options.expandSubLabels) {
          phases.add(`phase:${a}`);
          phases.add(`phase:${b}`);
          phases.add(`phase:${aBase}`);
          phases.add(`phase:${bBase}`);
        }
      } else {
        phases.add(`phase:${a}`);
        if (options.expandSubLabels && firstSub) {
          phases.add(`phase:${aBase}`);
        }
      }
      return "Phase ";
    },
  );

  const stageStripped = phaseStripped.replace(
    STAGE_PHRASE_RE,
    (
      _full,
      first: string,
      firstSub?: string,
      second?: string,
      secondSub?: string,
    ) => {
      const a = normalizeClinicalNumeralToken(first, firstSub);
      const aBase = normalizeClinicalNumeralToken(first);
      phases.add(`stage:${a}`);
      if (options.expandSubLabels && firstSub) {
        phases.add(`stage:${aBase}`);
      }
      if (second) {
        const b = normalizeClinicalNumeralToken(second, secondSub);
        const bBase = normalizeClinicalNumeralToken(second);
        phases.add(`stage:${b}`);
        phases.add(`stage:${a}-${b}`);
        if (options.expandSubLabels && secondSub) {
          phases.add(`stage:${bBase}`);
        }
      }
      return "Stage ";
    },
  );

  const numbers = new Set<string>();
  const rawMatches = stageStripped.match(/\d+(?:,\d{3})*(?:\.\d+)?/g) ?? [];
  for (const raw of rawMatches) {
    numbers.add(canonicalizeNumberToken(raw));
    if (options.expandRoundedDecimals && raw.includes(".")) {
      const val = Number.parseFloat(raw.replace(/,/g, ""));
      if (Number.isFinite(val)) {
        if (val > 0) {
          const fixed1 = canonicalizeNumberToken(roundDecimalFixed(val, 1));
          const rawFixed1 = canonicalizeNumberToken(val.toFixed(1));
          if (fixed1 !== "0") numbers.add(fixed1);
          if (rawFixed1 !== "0") numbers.add(rawFixed1);

          const fixed2 = canonicalizeNumberToken(roundDecimalFixed(val, 2));
          const rawFixed2 = canonicalizeNumberToken(val.toFixed(2));
          if (fixed2 !== "0") numbers.add(fixed2);
          if (rawFixed2 !== "0") numbers.add(rawFixed2);
        }
        if (val >= 10) {
          numbers.add(String(Math.round(val)));
        }
      }
    }
  }

  if (options.expandNumberWords) {
    for (const match of stageStripped.matchAll(NUMBER_WORD_RE)) {
      const word = match[1].toLowerCase();
      if (word === "half") {
        const after = stageStripped.slice((match.index ?? 0) + match[0].length);
        if (NON_QUANTITY_HALF_SUFFIX_RE.test(after)) {
          continue;
        }
      }
      const equivalents = NUMBER_WORD_EQUIVALENTS[word];
      if (equivalents) {
        for (const token of equivalents) {
          numbers.add(token);
        }
      }
    }
  }

  return { phases, numbers };
}

function addHrComplementNumbers(
  sourceText: string,
  sourceNumbers: Set<string>,
): void {
  const normalized = normalizeLeadingDecimals(sourceText);
  const hrMatches = normalized.matchAll(
    /(?:\bHR\b|\bhazard\s+ratio\b)\s*(?:of\s+|=|:|\s|,|\()\s*(0\.\d+)/gi,
  );
  for (const match of hrMatches) {
    const hr = Number.parseFloat(match[1]);
    if (Number.isFinite(hr) && hr > 0 && hr < 1) {
      const compExact = Number(((1 - hr) * 100).toFixed(1));
      const compRounded = Math.round((1 - hr) * 100);
      sourceNumbers.add(canonicalizeNumberToken(String(compExact)));
      sourceNumbers.add(String(compRounded));
    }
  }

  const pctMatches = [
    ...normalized.matchAll(
      /(\d{1,2}(?:\.\d+)?)\s*(?:%|percent)\s+(?:lower\s+risk|risk\s+reduction|reduction\s+in\s+(?:the\s+)?risk)/gi,
    ),
    ...normalized.matchAll(
      /(?:lowered|reduced|cut|decreased)\s+(?:the\s+)?(?:relative\s+)?risk[^.]{0,60}?\bby\s+(\d{1,2}(?:\.\d+)?)\s*(?:%|percent)/gi,
    ),
  ];
  for (const match of pctMatches) {
    const pct = Number.parseFloat(match[1]);
    if (Number.isFinite(pct) && pct > 0 && pct < 100) {
      const hr = (100 - pct) / 100;
      sourceNumbers.add(canonicalizeNumberToken(hr.toFixed(2)));
    }
  }
}

export function countWords(text: string): number {
  const trimmed = text.trim();
  if (!trimmed) return 0;
  return trimmed.split(/\s+/).length;
}

export function countSentences(text: string): number {
  const trimmed = normalizeLeadingDecimals(text).trim();
  if (!trimmed) return 0;
  // Protect decimal points, U.S./Dr./vs./e.g./i.e. abbreviations, and URLs
  // before counting sentence-ending punctuation.
  const masked = trimmed
    .replace(/https?:\/\/\S+/gi, "URL")
    .replace(/\b(?:U\.S\.|U\.K\.|Dr\.|Mr\.|Ms\.|vs\.|e\.g\.|i\.e\.|et\s+al\.)/gi, "ABBR")
    .replace(/(\d)\.(\d)/g, "$1DECIMAL$2");
  const segments = masked
    .split(/[.!?]+(?:\s+|$)/)
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
  return Math.max(segments.length, 1);
}

export function isValidHttpsUrl(rawUrl: string): boolean {
  const trimmed = rawUrl.trim();
  if (!/^https:\/\//i.test(trimmed)) return false;
  try {
    const parsed = new URL(trimmed);
    return parsed.protocol === "https:" && parsed.hostname.length > 0;
  } catch {
    return false;
  }
}

const UNREPLACED_MANUAL_DRAFT_RE = /\bmanual\s+draft\s+required\b/i;
const BRACKETED_PLACEHOLDER_RE =
  /\[(?:manual\s+draft[^\]]*|tbd|todo|placeholder|insert\s+[^\]]*)\]/i;

export function checkStyleAndBannedStems(
  fieldName: string,
  value: string,
): string[] {
  const errors: string[] = [];
  if (value.includes("!")) {
    errors.push(`${fieldName}:exclamation_mark`);
  }
  if (value.includes("\u2014") || value.includes("\u2013")) {
    errors.push(`${fieldName}:em_or_en_dash`);
  }
  if (/[\u2018\u2019\u201C\u201D]/.test(value)) {
    errors.push(`${fieldName}:curly_quotes`);
  }
  if (
    UNREPLACED_MANUAL_DRAFT_RE.test(value) ||
    BRACKETED_PLACEHOLDER_RE.test(value)
  ) {
    errors.push(`${fieldName}:unreplaced_manual_draft_placeholder`);
  }
  for (const rule of BANNED_STEM_RULES) {
    if (rule.pattern.test(value)) {
      errors.push(`${fieldName}:banned_word:${rule.label}`);
    }
  }
  return errors;
}

export function validateCorrectionNote(note: string): string[] {
  const trimmed = note.trim();
  if (!trimmed) return ["correction_note:empty_required_field"];
  const errors = checkStyleAndBannedStems("correction_note", trimmed);
  if (countWords(trimmed) > 80) {
    errors.push("correction_note:word_limit_exceeded");
  }
  return errors;
}

type EndpointFamily = "OS" | "PFS" | "EFS" | "RESPONSE" | "SAFETY_AE";

const ENDPOINT_TRIGGER_RULES: Array<{
  family: EndpointFamily;
  pattern: RegExp;
}> = [
  {
    family: "OS",
    pattern: /\b(?:overall\s+survival|OS|lived\s+longer)\b/gi,
  },
  {
    family: "PFS",
    pattern:
      /\b(?:(?:radiographic\s+)?progression[-\s]free\s+survival|r?PFS|progression[-\s]free|time\s+without\s+(?:cancer\s+|tumor\s+|scan[-\s]detected\s+)?growth|slowed\s+(?:cancer\s+|tumor\s+)?growth|free\s+of\s+scan[-\s]confirmed\s+progression)\b/gi,
  },
  {
    family: "EFS",
    pattern:
      /\b(?:(?:event|disease|recurrence|relapse)[-\s]free\s+survival|EFS|DFS|RFS)\b/gi,
  },
  {
    family: "RESPONSE",
    pattern:
      /\b(?:(?:overall|objective|confirmed|complete|partial|delayed(?:[-\s]phase)?(?:\s+antiemetic)?|antiemetic|symptom)\s+(?:pathologic(?:al)?\s+)?(?:complete\s+)?response(?:\s+rate)?|complete\s+pathologic(?:al)?\s+response|pathologic(?:al)?\s+complete\s+response|response\s+rate|ORR|pCR|tumor\s+shrinkage)\b/gi,
  },
  {
    family: "SAFETY_AE",
    pattern:
      /\b(?:adverse\s+(?:events?|reactions?)|side\s+effects?|treatment[-\s]emergent\s+adverse|grade\s+[1-5](?:\s*-\s*[1-5])?\s+[a-z]|dose\s+reductions?|discontinuations?\s+due\s+to)\b/gi,
  },
];

const PATIENT_HALF_PHRASE_RE =
  /\bhalf\s+(?:of\s+)?(?:the\s+)?(?:patients|participants|adults|people|responders|cohort|arm|group|men|women|children|subjects)\b/i;

const YEAR_TOKEN_RE = /\b((?:19|20)\d{2})\b/;

const CONFIDENCE_INTERVAL_95_RE = /\b95\s*%\s*(?:CI|confidence\s+interval)\b/gi;

function extractPublishedYearToken(
  publishedAt: string | null | undefined,
): string | null {
  if (!publishedAt) return null;
  const match = publishedAt.trim().match(YEAR_TOKEN_RE);
  return match ? match[1] : null;
}

function addExpandedUnitToken(
  target: Set<string>,
  rawToken: string,
  allowRounding: boolean,
): void {
  const canon = canonicalizeNumberToken(rawToken);
  target.add(canon);
  if (allowRounding && rawToken.includes(".")) {
    const val = Number.parseFloat(rawToken.replace(/,/g, ""));
    if (Number.isFinite(val)) {
      if (val > 0) {
        const fixed1 = canonicalizeNumberToken(roundDecimalFixed(val, 1));
        const rawFixed1 = canonicalizeNumberToken(val.toFixed(1));
        if (fixed1 !== "0") target.add(fixed1);
        if (rawFixed1 !== "0") target.add(rawFixed1);

        const fixed2 = canonicalizeNumberToken(roundDecimalFixed(val, 2));
        const rawFixed2 = canonicalizeNumberToken(val.toFixed(2));
        if (fixed2 !== "0") target.add(fixed2);
        if (rawFixed2 !== "0") target.add(rawFixed2);
      }
      if (val >= 10) {
        target.add(String(Math.round(val)));
      }
    }
  }
}

function canonicalizeDurationUnit(rawUnit: string): string {
  const lower = rawUnit.toLowerCase();
  if (lower.startsWith("month")) return "month";
  if (lower.startsWith("week")) return "week";
  if (lower.startsWith("year")) return "year";
  if (lower.startsWith("day")) return "day";
  if (lower.startsWith("hour")) return "hour";
  if (lower.startsWith("minute")) return "minute";
  if (lower.startsWith("cycle")) return "cycle";
  return lower;
}

interface ExtractedUnitMentions {
  percentages: Array<{ token: string; index: number }>;
  hrs: Array<{ token: string; index: number }>;
  durations: Array<{ token: string; unit: string; index: number }>;
}

function extractUnitMentions(
  text: string,
  options: { expandRounded?: boolean; expandWords?: boolean } = {},
): {
  mentions: ExtractedUnitMentions;
  pctSet: Set<string>;
  hrSet: Set<string>;
  durationSets: Map<string, Set<string>>;
} {
  const norm = normalizeLeadingDecimals(text);
  const pctSet = new Set<string>();
  const hrSet = new Set<string>();
  const durationSets = new Map<string, Set<string>>();

  const mentions: ExtractedUnitMentions = {
    percentages: [],
    hrs: [],
    durations: [],
  };

  const addDur = (rawToken: string, unit: string, index: number) => {
    const canon = canonicalizeNumberToken(rawToken);
    mentions.durations.push({ token: canon, unit, index });
    let set = durationSets.get(unit);
    if (!set) {
      set = new Set<string>();
      durationSets.set(unit, set);
    }
    addExpandedUnitToken(set, rawToken, Boolean(options.expandRounded));
  };

  // Mask "95% CI" / "95% confidence interval" before collecting percentages so
  // statistical CI levels never falsely ground clinical response/toxicity rates.
  const maskedForPct = norm.replace(
    CONFIDENCE_INTERVAL_95_RE,
    (m) => " ".repeat(m.length),
  );

  for (
    const match of maskedForPct.matchAll(
      /(\d+(?:,\d{3})*(?:\.\d+)?)\s*(?:%|percent\b)/gi,
    )
  ) {
    const idx = match.index ?? 0;
    const rawTok = match[1];
    const canon = canonicalizeNumberToken(rawTok);
    mentions.percentages.push({ token: canon, index: idx });
    addExpandedUnitToken(pctSet, rawTok, Boolean(options.expandRounded));
  }

  for (
    const match of maskedForPct.matchAll(
      /(\d+(?:,\d{3})*(?:\.\d+)?)\s*(?:%|percent\b)?\s*(?:to|vs\.?|versus|compared\s+(?:with|to)|-|and|or)\s*(\d+(?:,\d{3})*(?:\.\d+)?)\s*(?:%|percent\b)/gi,
    )
  ) {
    const idx = match.index ?? 0;
    const rawTok = match[1];
    const canon = canonicalizeNumberToken(rawTok);
    if (!mentions.percentages.some((p) => p.index === idx && p.token === canon)) {
      mentions.percentages.push({ token: canon, index: idx });
    }
    addExpandedUnitToken(pctSet, rawTok, Boolean(options.expandRounded));
  }

  if (options.expandWords && PATIENT_HALF_PHRASE_RE.test(norm)) {
    pctSet.add("50");
  }

  for (
    const match of norm.matchAll(
      /\b(?:HR|hazard\s+ratio)\s*(?:of\s+|was\s+|=|:|\s|,|\()\s*(\d+(?:\.\d+)?)\b/gi,
    )
  ) {
    const idx = match.index ?? 0;
    const rawTok = match[1];
    const canon = canonicalizeNumberToken(rawTok);
    mentions.hrs.push({ token: canon, index: idx });
    addExpandedUnitToken(hrSet, rawTok, Boolean(options.expandRounded));
  }

  if (options.expandRounded) {
    const pctReductionMatches = [
      ...norm.matchAll(
        /(\d{1,2}(?:\.\d+)?)\s*(?:%|percent)\s+(?:lower\s+risk|risk\s+reduction|reduction\s+in\s+(?:the\s+)?risk)/gi,
      ),
      ...norm.matchAll(
        /(?:lowered|reduced|cut|decreased)\s+(?:the\s+)?(?:relative\s+)?risk[^.]{0,60}?\bby\s+(\d{1,2}(?:\.\d+)?)\s*(?:%|percent)/gi,
      ),
    ];
    for (const match of pctReductionMatches) {
      const pct = Number.parseFloat(match[1]);
      if (Number.isFinite(pct) && pct > 0 && pct < 100) {
        const hr = canonicalizeNumberToken(((100 - pct) / 100).toFixed(2));
        addExpandedUnitToken(hrSet, hr, true);
      }
    }
  }

  for (
    const match of norm.matchAll(
      /(\d+(?:,\d{3})*(?:\.\d+)?)(?:\s*(?:to|vs\.?|versus|compared\s+(?:with|to)|-|through|and|or)\s*(\d+(?:,\d{3})*(?:\.\d+)?))?[\s-]+(months?|weeks?|years?|days?|hours?|minutes?|cycles?)\b/gi,
    )
  ) {
    const idx = match.index ?? 0;
    const unit = canonicalizeDurationUnit(match[3]);
    addDur(match[1], unit, idx);
    if (match[2]) {
      addDur(match[2], unit, idx);
    }
  }

  for (
    const match of norm.matchAll(
      /\b(days?|cycles?)[\s-]+(\d+(?:,\d{3})*(?:\.\d+)?)(?:\s*(?:to|through|-|and)\s*(\d+(?:,\d{3})*(?:\.\d+)?))?\b/gi,
    )
  ) {
    const idx = match.index ?? 0;
    const unit = canonicalizeDurationUnit(match[1]);
    addDur(match[2], unit, idx);
    if (match[3]) {
      addDur(match[3], unit, idx);
    }
  }

  if (options.expandWords) {
    const wordKeys = Object.keys(NUMBER_WORD_EQUIVALENTS)
      .sort((a, b) => b.length - a.length)
      .join("|");
    const wordDurRe = new RegExp(
      `\\b(${wordKeys})(?:\\s+(?:to|or|and|-)\\s+(${wordKeys}))?[\\s-]+(months?|weeks?|years?|days?|hours?|minutes?|cycles?)\\b`,
      "gi",
    );
    for (const match of norm.matchAll(wordDurRe)) {
      const unit = canonicalizeDurationUnit(match[3]);
      for (const word of [match[1], match[2]].filter(Boolean)) {
        const equivs = NUMBER_WORD_EQUIVALENTS[word.toLowerCase()];
        if (equivs) {
          for (const tok of equivs) {
            addDur(tok, unit, match.index ?? 0);
          }
        }
      }
    }
  }

  return { mentions, pctSet, hrSet, durationSets };
}

function splitClinicalSentences(text: string): string[] {
  const norm = normalizeLeadingDecimals(text).trim();
  if (!norm) return [];
  const masked = norm
    .replace(/https?:\/\/\S+/gi, (m) => "U".repeat(m.length))
    .replace(/\b(?:U\.S\.|U\.K\.|Dr\.|Mr\.|Ms\.|vs\.|e\.g\.|i\.e\.|et\s+al\.)/gi, (m) => "A".repeat(m.length))
    .replace(/(\d)\.(\d)/g, "$1D$2");

  const sentences: string[] = [];
  let start = 0;
  for (const match of masked.matchAll(/(?:[.!?;]+(?:\s+|$)|\r?\n+)/g)) {
    const end = (match.index ?? 0) + match[0].length;
    const slice = norm.slice(start, end).trim();
    if (slice) sentences.push(slice);
    start = end;
  }
  const tail = norm.slice(start).trim();
  if (tail) sentences.push(tail);
  return sentences;
}

function collectEndpointTriggersInSentence(
  sentence: string,
): Array<{ index: number; family: EndpointFamily }> {
  const triggers: Array<{ index: number; family: EndpointFamily }> = [];
  for (const rule of ENDPOINT_TRIGGER_RULES) {
    for (const match of sentence.matchAll(rule.pattern)) {
      triggers.push({
        index: match.index ?? 0,
        family: rule.family,
      });
    }
  }
  triggers.sort((a, b) => a.index - b.index);
  return triggers;
}

function resolveEndpointAtOffset(
  triggers: Array<{ index: number; family: EndpointFamily }>,
  offset: number,
): EndpointFamily | "NEUTRAL" {
  if (triggers.length === 0) return "NEUTRAL";
  let preceding: EndpointFamily | null = null;
  for (const trig of triggers) {
    if (trig.index <= offset) {
      preceding = trig.family;
    } else {
      break;
    }
  }
  if (preceding) return preceding;
  if (triggers.length === 1) return triggers[0].family;
  return "NEUTRAL";
}

function buildSourceEndpointIndex(
  sourceSegments: Array<{ text: string; isEditorNote: boolean }>,
): {
  tokenEndpoints: Map<string, Set<EndpointFamily | "NEUTRAL" | "WILDCARD">>;
  sentenceTokenSets: Array<Set<string>>;
  editorTokens: Set<string>;
} {
  const tokenEndpoints = new Map<
    string,
    Set<EndpointFamily | "NEUTRAL" | "WILDCARD">
  >();
  const sentenceTokenSets: Array<Set<string>> = [];
  const editorTokens = new Set<string>();

  const registerEndpoint = (
    token: string,
    ep: EndpointFamily | "NEUTRAL" | "WILDCARD",
  ) => {
    let set = tokenEndpoints.get(token);
    if (!set) {
      set = new Set();
      tokenEndpoints.set(token, set);
    }
    set.add(ep);
  };

  for (const segment of sourceSegments) {
    const sentences = splitClinicalSentences(segment.text);
    for (const sentence of sentences) {
      const extracted = extractPhasesAndNumbers(sentence, {
        expandNumberWords: true,
        expandRoundedDecimals: true,
      });
      addHrComplementNumbers(sentence, extracted.numbers);
      sentenceTokenSets.push(extracted.numbers);
      if (segment.isEditorNote) {
        for (const tok of extracted.numbers) editorTokens.add(tok);
      }

      const triggers = collectEndpointTriggersInSentence(sentence);
      const unitInfo = extractUnitMentions(sentence, {
        expandRounded: true,
        expandWords: true,
      });

      const registerExpanded = (
        rawTok: string,
        ep: EndpointFamily | "NEUTRAL" | "WILDCARD",
      ) => {
        const tmp = new Set<string>();
        addExpandedUnitToken(tmp, rawTok, true);
        for (const t of tmp) registerEndpoint(t, ep);
      };

      for (const p of unitInfo.mentions.percentages) {
        const ep = segment.isEditorNote && triggers.length === 0
          ? "WILDCARD"
          : resolveEndpointAtOffset(triggers, p.index);
        registerExpanded(p.token, ep);
      }
      for (const h of unitInfo.mentions.hrs) {
        const ep = segment.isEditorNote && triggers.length === 0
          ? "WILDCARD"
          : resolveEndpointAtOffset(triggers, h.index);
        registerExpanded(h.token, ep);

        const hrVal = Number.parseFloat(h.token);
        if (Number.isFinite(hrVal) && hrVal > 0 && hrVal < 1) {
          const compExact = canonicalizeNumberToken(
            String(Number(((1 - hrVal) * 100).toFixed(1))),
          );
          const compRounded = String(Math.round((1 - hrVal) * 100));
          registerEndpoint(compExact, ep);
          registerEndpoint(compRounded, ep);
        }
      }
      for (const d of unitInfo.mentions.durations) {
        if (d.unit === "month" || d.unit === "week" || d.unit === "year") {
          const ep = segment.isEditorNote && triggers.length === 0
            ? "WILDCARD"
            : resolveEndpointAtOffset(triggers, d.index);
          registerExpanded(d.token, ep);
        }
      }
    }
  }

  return { tokenEndpoints, sentenceTokenSets, editorTokens };
}

function checkSentenceHasRelativeRiskFraming(sentence: string): boolean {
  const norm = normalizeLeadingDecimals(sentence);
  return (
    RELATIVE_REDUCTION_RE.test(norm) ||
    /\b(?:HR|hazard\s+ratio)\b/i.test(norm) ||
    /\b(?:lowered|reduced|decreased|fell|dropped|cut|slashed|lower|less|fewer)\b[^.]{0,70}\b(?:risk|hazard|death|mortality|progression|recurrence|relapse)\b/i
      .test(norm)
  );
}

const COMPARATOR_PAIR_RE =
  /\b(\d+(?:,\d{3})*(?:\.\d+)?)\s*(?:%|percent|months?|weeks?|years?)?\s+(?:vs\.?|versus|compared\s+(?:with|to))\s+(\d+(?:,\d{3})*(?:\.\d+)?)\s*(%|percent|months?|weeks?|years?)\b/gi;

const COMPARATOR_PAIR_LEFT_UNIT_RE =
  /\b(\d+(?:,\d{3})*(?:\.\d+)?)\s*(%|percent|months?|weeks?|years?)\s+(?:vs\.?|versus|compared\s+(?:with|to))\s+(\d+(?:,\d{3})*(?:\.\d+)?)\b/gi;

export function validateDraft(
  draftInput: StoryDraftInput,
  source: CandidateSource | string,
  rawCandidateUrl?: string,
  options: ValidateOptions = {},
  editorGroundingNotes?: string,
): ValidationResult {
  const errors: string[] = [];
  const warnings: string[] = [];

  const canonicalUrl = typeof source === "string"
    ? (rawCandidateUrl ?? draftInput.primary_source_url ?? "").trim()
    : source.external_url.trim();

  const publishedAt = typeof source !== "string" ? source.published_at : null;
  const publishedYear = extractPublishedYearToken(publishedAt);

  const primarySourceSegments: string[] = [];
  const editorNoteSegments: string[] = [];

  const rawText = typeof source === "string" ? source : (source.raw_text ?? "");
  const baseSourceText = typeof source === "string"
    ? rawText
    : `${source.title ?? ""} ${rawText}`.trim();
  if (baseSourceText) primarySourceSegments.push(baseSourceText);

  if (typeof source !== "string") {
    if (
      Array.isArray(source.registered_primary_outcomes) &&
      source.registered_primary_outcomes.length > 0
    ) {
      primarySourceSegments.push(...source.registered_primary_outcomes);
    }
    if (source.editor_grounding_notes?.trim()) {
      editorNoteSegments.push(source.editor_grounding_notes.trim());
    }
  }
  if (options.editorGroundingNotes?.trim()) {
    editorNoteSegments.push(options.editorGroundingNotes.trim());
  }
  if (editorGroundingNotes?.trim()) {
    editorNoteSegments.push(editorGroundingNotes.trim());
  }

  const combinedSourceText = [...primarySourceSegments, ...editorNoteSegments]
    .filter((part) => part && part.trim().length > 0)
    .join(" ");

  const locked: StoryDraft = {
    badge: (draftInput.badge ?? "").trim(),
    headline: (draftInput.headline ?? "").trim(),
    layer1: (draftInput.layer1 ?? draftInput.why_it_matters ?? "").trim(),
    layer2: (draftInput.layer2 ?? draftInput.layer_two_body ?? "").trim(),
    study_context: (draftInput.study_context ?? "").trim(),
    primary_source_url: canonicalUrl,
    ...(draftInput.cancer_tag !== undefined
      ? { cancer_tag: draftInput.cancer_tag.trim() }
      : {}),
    ...(draftInput.evidence_stage !== undefined
      ? { evidence_stage: draftInput.evidence_stage.trim() }
      : {}),
    ...(draftInput.jurisdiction !== undefined
      ? { jurisdiction: draftInput.jurisdiction.trim() }
      : {}),
    ...(draftInput.approval_pathway !== undefined
      ? { approval_pathway: draftInput.approval_pathway.trim() }
      : {}),
    ...(draftInput.is_supportive_care !== undefined
      ? { is_supportive_care: draftInput.is_supportive_care }
      : {}),
  };

  if (
    draftInput.primary_source_url !== undefined &&
    draftInput.primary_source_url.trim() !== canonicalUrl
  ) {
    warnings.push("primary_source_url_relocked_to_raw_candidate");
  }

  if (!locked.primary_source_url) {
    errors.push("primary_source_url:empty_required_field");
  } else if (!isValidHttpsUrl(locked.primary_source_url)) {
    errors.push("primary_source_url:must_be_https");
  }

  if (
    locked.cancer_tag !== undefined &&
    !CANCER_TAGS.includes(locked.cancer_tag as CancerTag)
  ) {
    errors.push(`cancer_tag:invalid_enum:${locked.cancer_tag}`);
  }
  if (
    locked.evidence_stage !== undefined &&
    !EVIDENCE_STAGES.includes(locked.evidence_stage as EvidenceStage)
  ) {
    errors.push(`evidence_stage:invalid_enum:${locked.evidence_stage}`);
  }
  if (
    locked.jurisdiction !== undefined &&
    !JURISDICTIONS.includes(locked.jurisdiction as Jurisdiction)
  ) {
    errors.push(`jurisdiction:invalid_enum:${locked.jurisdiction}`);
  }
  if (
    locked.approval_pathway !== undefined &&
    !APPROVAL_PATHWAYS.includes(locked.approval_pathway as ApprovalPathway)
  ) {
    errors.push(`approval_pathway:invalid_enum:${locked.approval_pathway}`);
  }

  const sourceWithoutHalfExpansion = extractPhasesAndNumbers(combinedSourceText, {
    expandSubLabels: true,
    expandNumberWords: true,
    expandRoundedDecimals: true,
  });
  const baseSourceNumbers = new Set(sourceWithoutHalfExpansion.numbers);

  // Admit "50" / "0.5" from "half" ONLY when "half" describes a patient/cohort
  // proportion (not "half-life" or unrelated prose).
  const sourceNoWords = extractPhasesAndNumbers(combinedSourceText, {
    expandSubLabels: true,
    expandNumberWords: false,
    expandRoundedDecimals: true,
  });
  if (
    /\bhalf\b/i.test(combinedSourceText) &&
    !PATIENT_HALF_PHRASE_RE.test(combinedSourceText)
  ) {
    if (!sourceNoWords.numbers.has("50")) {
      baseSourceNumbers.delete("50");
    }
    if (!sourceNoWords.numbers.has("0.5")) {
      baseSourceNumbers.delete("0.5");
    }
  }

  const allSourceNumbers = new Set(baseSourceNumbers);
  addHrComplementNumbers(combinedSourceText, allSourceNumbers);
  const hrComplementOnlyNumbers = new Set<string>();
  for (const tok of allSourceNumbers) {
    if (!baseSourceNumbers.has(tok)) {
      hrComplementOnlyNumbers.add(tok);
    }
  }

  const sourceUnitInfo = extractUnitMentions(combinedSourceText, {
    expandRounded: true,
    expandWords: true,
  });
  const sourceEndpointIndex = buildSourceEndpointIndex([
    ...primarySourceSegments.map((text) => ({ text, isEditorNote: false })),
    ...editorNoteSegments.map((text) => ({ text, isEditorNote: true })),
  ]);

  const fields: Array<
    [
      "badge" | "headline" | "layer1" | "layer2" | "study_context",
      string,
    ]
  > = [
    ["badge", locked.badge],
    ["headline", locked.headline],
    ["layer1", locked.layer1],
    ["layer2", locked.layer2],
    ["study_context", locked.study_context],
  ];

  for (const [name, value] of fields) {
    if (!value) {
      errors.push(`${name}:empty_required_field`);
      continue;
    }

    errors.push(...checkStyleAndBannedStems(name, value));

    const limit = FIELD_LIMITS[name];
    const words = countWords(value);
    if (words > limit.maxWords) {
      errors.push(
        `${name}:word_limit_exceeded:${words}_gt_${limit.maxWords}`,
      );
    }
    if (limit.maxSentences !== undefined) {
      const sentences = countSentences(value);
      if (sentences > limit.maxSentences) {
        errors.push(
          `${name}:sentence_limit_exceeded:${sentences}_gt_${limit.maxSentences}`,
        );
      }
    }

    if (!options.skipNumberGrounding) {
      const draftExtracted = extractPhasesAndNumbers(value);
      for (const phase of draftExtracted.phases) {
        if (!sourceWithoutHalfExpansion.phases.has(phase)) {
          errors.push(`${name}:ungrounded_number:${phase}`);
        }
      }

      const publishedYearOnlyToken =
        publishedYear && !allSourceNumbers.has(publishedYear)
          ? publishedYear
          : null;

      for (const token of draftExtracted.numbers) {
        if (publishedYearOnlyToken && token === publishedYearOnlyToken) {
          continue;
        }
        if (!allSourceNumbers.has(token)) {
          errors.push(`${name}:ungrounded_number:${token}`);
        }
      }

      // Contextual per-sentence checks:
      // 1) publishedYearOnlyToken cannot be used as a quantity (%, months, patients, HR).
      // 2) hrComplementOnlyNumbers require relative-risk / HR framing in the same sentence.
      // 3) Unit-bound tokens (%, HR, durations) must match the same unit in source.
      // 4) Endpoint-attributed outcome tokens cannot swap endpoints (e.g. PFS -> OS).
      // 5) Outcome comparator pairs X vs Y must co-occur and respect superiority direction.
      const fieldSentences = splitClinicalSentences(value);
      for (const sentence of fieldSentences) {
        const normSentence = normalizeLeadingDecimals(sentence);
        const sentenceHasRelative = checkSentenceHasRelativeRiskFraming(
          normSentence,
        );

        if (publishedYearOnlyToken) {
          const yearAsUnitRe = new RegExp(
            `(?:\\b(?:HR|hazard\\s+ratio)\\s*(?:of\\s+|was\\s+|=|:|\\s|\\()\\s*${publishedYearOnlyToken}\\b|\\b${publishedYearOnlyToken}\\s*(?:%|percent|patients?|participants?|months?|weeks?|years?|days?|hours?)\\b)`,
            "i",
          );
          if (yearAsUnitRe.test(normSentence)) {
            errors.push(`${name}:ungrounded_number:${publishedYearOnlyToken}`);
          }
        }

        const sentExtracted = extractPhasesAndNumbers(normSentence);
        for (const tok of sentExtracted.numbers) {
          if (hrComplementOnlyNumbers.has(tok) && !sentenceHasRelative) {
            errors.push(`${name}:ungrounded_number:${tok}`);
          }
        }

        const draftUnits = extractUnitMentions(normSentence, {
          expandRounded: false,
          expandWords: false,
        });
        const triggers = collectEndpointTriggersInSentence(normSentence);

        for (const pct of draftUnits.mentions.percentages) {
          const isValidPct =
            sourceUnitInfo.pctSet.has(pct.token) ||
            (hrComplementOnlyNumbers.has(pct.token) && sentenceHasRelative);
          if (!isValidPct) {
            errors.push(`${name}:ungrounded_percentage:${pct.token}`);
            continue;
          }

          const draftEp = resolveEndpointAtOffset(triggers, pct.index);
          if (draftEp !== "NEUTRAL") {
            const allowedEps = sourceEndpointIndex.tokenEndpoints.get(pct.token);
            if (
              allowedEps &&
              allowedEps.size > 0 &&
              !allowedEps.has(draftEp) &&
              !allowedEps.has("NEUTRAL") &&
              !allowedEps.has("WILDCARD")
            ) {
              errors.push(
                `${name}:endpoint_number_mismatch:${draftEp.toLowerCase()}:${pct.token}`,
              );
            }
          }
        }

        for (const hr of draftUnits.mentions.hrs) {
          if (!sourceUnitInfo.hrSet.has(hr.token)) {
            errors.push(`${name}:ungrounded_hazard_ratio:${hr.token}`);
            continue;
          }
          const draftEp = resolveEndpointAtOffset(triggers, hr.index);
          if (draftEp !== "NEUTRAL") {
            const allowedEps = sourceEndpointIndex.tokenEndpoints.get(hr.token);
            if (
              allowedEps &&
              allowedEps.size > 0 &&
              !allowedEps.has(draftEp) &&
              !allowedEps.has("NEUTRAL") &&
              !allowedEps.has("WILDCARD")
            ) {
              errors.push(
                `${name}:endpoint_number_mismatch:${draftEp.toLowerCase()}:${hr.token}`,
              );
            }
          }
        }

        for (const dur of draftUnits.mentions.durations) {
          const allowedForUnit = sourceUnitInfo.durationSets.get(dur.unit);
          if (!allowedForUnit || !allowedForUnit.has(dur.token)) {
            errors.push(
              `${name}:ungrounded_duration:${dur.token}_${dur.unit}`,
            );
            continue;
          }
          if (
            dur.unit === "month" ||
            dur.unit === "week" ||
            dur.unit === "year"
          ) {
            const draftEp = resolveEndpointAtOffset(triggers, dur.index);
            if (draftEp !== "NEUTRAL") {
              const allowedEps = sourceEndpointIndex.tokenEndpoints.get(
                dur.token,
              );
              if (
                allowedEps &&
                allowedEps.size > 0 &&
                !allowedEps.has(draftEp) &&
                !allowedEps.has("NEUTRAL") &&
                !allowedEps.has("WILDCARD")
              ) {
                errors.push(
                  `${name}:endpoint_number_mismatch:${draftEp.toLowerCase()}:${dur.token}`,
                );
              }
            }
          }
        }

        // Comparator pair co-occurrence & direction check
        const seenPairs = new Set<string>();
        const comparatorMatches = [
          ...[...normSentence.matchAll(COMPARATOR_PAIR_RE)].map((m) => ({
            rawX: m[1],
            rawY: m[2],
            index: m.index ?? 0,
          })),
          ...[...normSentence.matchAll(COMPARATOR_PAIR_LEFT_UNIT_RE)].map(
            (m) => ({
              rawX: m[1],
              rawY: m[3],
              index: m.index ?? 0,
            }),
          ),
        ];

        for (const comp of comparatorMatches) {
          const x = canonicalizeNumberToken(comp.rawX);
          const y = canonicalizeNumberToken(comp.rawY);
          const pairKey = `${x}_vs_${y}`;
          if (seenPairs.has(pairKey)) continue;
          seenPairs.add(pairKey);

          const inEditorNotes = sourceEndpointIndex.editorTokens.has(x) ||
            sourceEndpointIndex.editorTokens.has(y);
          if (!inEditorNotes && sourceEndpointIndex.sentenceTokenSets.length > 0) {
            let coOccurs = false;
            for (
              let idx = 0;
              idx < sourceEndpointIndex.sentenceTokenSets.length;
              idx += 1
            ) {
              const cur = sourceEndpointIndex.sentenceTokenSets[idx];
              const next = sourceEndpointIndex.sentenceTokenSets[idx + 1];
              if (cur.has(x) && cur.has(y)) {
                coOccurs = true;
                break;
              }
              if (
                next &&
                ((cur.has(x) && next.has(y)) || (cur.has(y) && next.has(x)))
              ) {
                coOccurs = true;
                break;
              }
            }
            if (!coOccurs) {
              errors.push(`${name}:unpaired_comparator_numbers:${pairKey}`);
            }
          }

          const prefix = normSentence.slice(0, comp.index);
          if (
            /\b(?:extended|prolonged|lengthened|increased|improved|raised)\b[^.,;]{0,80}?\bto\s*$/i
              .test(prefix)
          ) {
            const xVal = Number.parseFloat(x);
            const yVal = Number.parseFloat(y);
            if (Number.isFinite(xVal) && Number.isFinite(yVal) && xVal < yVal) {
              errors.push(`${name}:inverted_comparator_direction:${x}_lt_${y}`);
            }
          }
        }
      }
    }
  }

  const normHeadline = normalizeLeadingDecimals(locked.headline);
  const normLayer1 = normalizeLeadingDecimals(locked.layer1);
  const normLayer2 = normalizeLeadingDecimals(locked.layer2);
  const normStudyContext = normalizeLeadingDecimals(locked.study_context);
  const combinedDraftProse =
    `${normHeadline} ${normLayer1} ${normLayer2} ${normStudyContext}`;

  if (
    /\b(?:multiple|several|various|numerous)\s+(?:cancer\s+|oncology\s+)?(?:therapies|treatments|drugs|medicines|agents|approvals)\b/i
      .test(locked.headline)
  ) {
    errors.push("omnibus_multi_therapy_headline");
  }

  if (
    RELATIVE_REDUCTION_RE.test(combinedDraftProse) &&
    !hasAbsoluteMetric(combinedDraftProse)
  ) {
    errors.push("missing_absolute_metric_for_relative_reduction");
  }

  if (
    (RELATIVE_REDUCTION_RE.test(normHeadline) ||
      RELATIVE_REDUCTION_RE.test(normLayer1)) &&
    !hasAbsoluteMetric(normLayer1)
  ) {
    errors.push("missing_absolute_metric_in_layer1_for_relative_reduction");
  }

  return { valid: errors.length === 0, errors, warnings, draft: locked };
}

export const MAX_PROMPT_RAW_TEXT_CHARS = 16000;

const PROMPT_TRUNCATION_MARKER =
  "\n\n[... middle text truncated for token budget ...]\n\n";

export function stripPromptTruncationMarker(clipped: string): string {
  return clipped.includes(PROMPT_TRUNCATION_MARKER)
    ? clipped.replace(PROMPT_TRUNCATION_MARKER, "\n\n")
    : clipped;
}

export function clipRawTextForPrompt(
  rawText: string,
  maxChars = MAX_PROMPT_RAW_TEXT_CHARS,
): string {
  if (rawText.length <= maxChars) return rawText;
  const separator = PROMPT_TRUNCATION_MARKER;
  const budget = maxChars - separator.length;
  if (budget <= 200) return rawText.slice(0, maxChars);

  let headLen = Math.floor(budget * 0.65);
  const tailLen = budget - headLen;

  const headSnap = rawText.lastIndexOf(" ", headLen);
  if (headSnap > headLen - 60 && headSnap > 0) {
    headLen = headSnap;
  }
  const tailStartCandidate = rawText.length - tailLen;
  const tailSnap = rawText.indexOf(" ", tailStartCandidate);
  let tailStart = tailStartCandidate;
  if (tailSnap !== -1 && tailSnap - tailStartCandidate < 60) {
    tailStart = tailSnap + 1;
  }

  const clipped =
    `${rawText.slice(0, headLen).trimEnd()}${separator}${rawText.slice(tailStart).trimStart()}`;
  return clipped.length <= maxChars ? clipped : clipped.slice(0, maxChars);
}
