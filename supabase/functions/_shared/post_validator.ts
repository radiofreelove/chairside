// Deterministic post-LLM and human-edit validator for Chairside drafts.
//
// Rejects style/tone violations (curly quotes, exclamation marks, em/en dashes,
// expanded banned hype/martial stems), empty required fields, non-HTTPS URLs,
// over-limit word/sentence counts, ungrounded numbers (normalizing thousands
// commas, trailing .0 decimals, Roman/Arabic phases, and HR complements), and
// relative percentage reductions presented without an absolute metric.

import {
  APPROVAL_PATHWAYS,
  type ApprovalPathway,
  CANCER_TAGS,
  type CancerTag,
  EVIDENCE_STAGES,
  type EvidenceStage,
  JURISDICTIONS,
  type Jurisdiction,
} from "./science_editor_prompt.ts";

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
  raw_text: string;
  external_url: string;
}

export interface ValidationResult {
  valid: boolean;
  errors: string[];
  warnings: string[];
  draft: StoryDraft;
}

export interface ValidateOptions {
  skipNumberGrounding?: boolean;
}

export const BANNED_STEM_RULES: Array<{ label: string; pattern: RegExp }> = [
  { label: "cure", pattern: /\bcur(?:e|ed|es|ing)\b/i },
  { label: "miracle", pattern: /\bmiracl(?:e|es)|miraculous\b/i },
  { label: "breakthrough", pattern: /\bbreakthroughs?\b/i },
  { label: "game_changer", pattern: /\bgame[\s-]+(?:changers?|changing)\b/i },
  { label: "magic_bullet", pattern: /\bmagic[\s-]+bullets?\b/i },
  { label: "silver_bullet", pattern: /\bsilver[\s-]+bullets?\b/i },
  { label: "war_on_cancer", pattern: /\bwar\s+on\s+cancer\b/i },
  { label: "fighting", pattern: /\bfight(?:s|ing|er|ers)?\b/i },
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
  layer1: { maxWords: 100, maxSentences: 3 },
  layer2: { maxWords: 160, maxSentences: 5 },
  study_context: { maxWords: 140, maxSentences: 4 },
};

const ROMAN_TO_ARABIC_PHASE: Record<string, string> = {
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
  /\bphase\s+(i{1,3}|iv|[1-4])(?:\s*\/\s*(i{1,3}|iv|[1-4]))?\b/gi;

const RELATIVE_REDUCTION_RE =
  /\b(?:\d+(?:\.\d+)?\s*(?:%|percent)\s+(?:lower|reduced|reduction|decrease|decreased)\s+(?:in\s+(?:the\s+)?)?(?:risk|hazard|death|mortality|progression|recurrence)|(?:lowered|reduced|decreased|fell|dropped|cut)\s+(?:the\s+)?(?:relative\s+)?risk[^.]{0,90}?\bby\s+\d+(?:\.\d+)?\s*(?:%|percent)|relative\s+risk\s+reduction[^.]{0,40}?\d+(?:\.\d+)?\s*(?:%|percent))/i;

const ABSOLUTE_METRIC_PATTERNS: RegExp[] = [
  /\bmedian\b[^.]{0,90}?\b(?:months?|weeks?|years?|days?)\b/i,
  /\bnot\s+(?:yet\s+)?reached\s+(?:vs\.?|versus|compared\s+with)\s+\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)\b/i,
  /\b\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)\s+(?:vs\.?|versus|compared\s+with)\s+\d+(?:\.\d+)?\s+(?:months?|weeks?|years?|days?)\b/i,
  /\b\d+(?:\.\d+)?\s*(?:%|percent)\s+(?:vs\.?|versus|compared\s+with)\s+\d+(?:\.\d+)?\s*(?:%|percent)\b/i,
  /\b\d+\s*\/\s*\d+\s*[\[(]?\d+(?:\.\d+)?\s*(?:%|percent)/i,
  /\b(?:absolute\s+(?:risk\s+)?(?:difference|reduction|benefit|gain)|percentage\s+points?|number\s+needed\s+to\s+treat)\b/i,
];

export function canonicalizeNumberToken(token: string): string {
  const noCommas = token.replace(/,/g, "");
  if (!noCommas.includes(".")) return noCommas;
  return noCommas.replace(/(\.\d*?[1-9])0+$/, "$1").replace(/\.0+$/, "");
}

function normalizePhaseToken(part: string): string {
  return ROMAN_TO_ARABIC_PHASE[part.toLowerCase()] ?? part;
}

export function extractPhasesAndNumbers(text: string): {
  phases: Set<string>;
  numbers: Set<string>;
} {
  const phases = new Set<string>();
  const stripped = text.replace(
    PHASE_PHRASE_RE,
    (_full, first: string, second?: string) => {
      const a = normalizePhaseToken(first);
      if (second) {
        const b = normalizePhaseToken(second);
        phases.add(`phase:${a}/${b}`);
      } else {
        phases.add(`phase:${a}`);
      }
      return "Phase ";
    },
  );

  const numbers = new Set<string>();
  const rawMatches = stripped.match(/\d+(?:,\d{3})*(?:\.\d+)?/g) ?? [];
  for (const raw of rawMatches) {
    numbers.add(canonicalizeNumberToken(raw));
  }
  return { phases, numbers };
}

function addHrComplementNumbers(
  sourceText: string,
  sourceNumbers: Set<string>,
): void {
  const hrMatches = sourceText.matchAll(
    /(?:\bHR\b|\bhazard\s+ratio\b)\s*(?:of|=|:|\s|,)\s*(0\.\d+)/gi,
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
    ...sourceText.matchAll(
      /(\d{1,2}(?:\.\d+)?)\s*(?:%|percent)\s+(?:lower\s+risk|risk\s+reduction|reduction\s+in\s+(?:the\s+)?risk)/gi,
    ),
    ...sourceText.matchAll(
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
  const trimmed = text.trim();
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

export function validateDraft(
  draftInput: StoryDraftInput,
  source: CandidateSource | string,
  rawCandidateUrl?: string,
  options: ValidateOptions = {},
): ValidationResult {
  const errors: string[] = [];
  const warnings: string[] = [];

  const canonicalUrl = typeof source === "string"
    ? (rawCandidateUrl ?? draftInput.primary_source_url ?? "").trim()
    : source.external_url.trim();

  const combinedSourceText = typeof source === "string"
    ? source
    : `${source.title ?? ""} ${source.raw_text}`.trim();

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

  const sourceExtracted = extractPhasesAndNumbers(combinedSourceText);
  addHrComplementNumbers(combinedSourceText, sourceExtracted.numbers);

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
        if (!sourceExtracted.phases.has(phase)) {
          errors.push(`${name}:ungrounded_number:${phase}`);
        }
      }
      for (const token of draftExtracted.numbers) {
        if (!sourceExtracted.numbers.has(token)) {
          errors.push(`${name}:ungrounded_number:${token}`);
        }
      }
    }
  }

  const combinedDraftProse = `${locked.layer1} ${locked.layer2} ${locked.study_context}`;
  if (RELATIVE_REDUCTION_RE.test(combinedDraftProse)) {
    const hasAbsolute = ABSOLUTE_METRIC_PATTERNS.some((pattern) =>
      pattern.test(combinedDraftProse)
    );
    if (!hasAbsolute) {
      errors.push("missing_absolute_metric_for_relative_reduction");
    }
  }

  return { valid: errors.length === 0, errors, warnings, draft: locked };
}
