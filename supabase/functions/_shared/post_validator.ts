// Deterministic post-LLM validator for Chairside drafts.
//
// The validator runs after the Science Editor model returns a draft and
// before any human sees it. It rejects style violations, hype language,
// and any number that does not appear in the raw source text. It locks
// the primary source URL to the raw candidate URL verbatim.

export const BANNED_WORDS = [
  "breakthrough",
  "miracle",
  "cure",
  "cured",
  "cures",
  "game-changer",
  "revolutionary",
  "battle",
  "fight",
  "warrior",
  "fighter",
];

export interface StoryDraft {
  badge: string;
  headline: string;
  why_it_matters: string;
  layer_two_body: string;
  study_context: string;
  primary_source_url: string;
}

export interface ValidationResult {
  valid: boolean;
  errors: string[];
  warnings: string[];
  draft: StoryDraft;
}

function numbersIn(text: string): string[] {
  return text.match(/\d+(?:\.\d+)?/g) ?? [];
}

export function validateDraft(
  draft: StoryDraft,
  rawSourceText: string,
  rawCandidateUrl: string,
): ValidationResult {
  const errors: string[] = [];
  const warnings: string[] = [];

  const locked: StoryDraft = {
    ...draft,
    primary_source_url: rawCandidateUrl,
  };
  if (draft.primary_source_url !== rawCandidateUrl) {
    warnings.push("primary_source_url_relocked_to_raw_candidate");
  }

  const fields: Array<[string, string]> = [
    ["badge", locked.badge],
    ["headline", locked.headline],
    ["why_it_matters", locked.why_it_matters],
    ["layer_two_body", locked.layer_two_body],
    ["study_context", locked.study_context],
  ];

  const sourceNumbers = new Set(numbersIn(rawSourceText));

  for (const [name, value] of fields) {
    if (value.includes("!")) {
      errors.push(`${name}:exclamation_mark`);
    }
    if (value.includes("\u2014") || value.includes("\u2013")) {
      errors.push(`${name}:em_or_en_dash`);
    }
    const lower = value.toLowerCase();
    for (const word of BANNED_WORDS) {
      const pattern = new RegExp(`\\b${word}\\b`);
      if (pattern.test(lower)) {
        errors.push(`${name}:banned_word:${word}`);
      }
    }
    for (const token of numbersIn(value)) {
      if (!sourceNumbers.has(token)) {
        errors.push(`${name}:ungrounded_number:${token}`);
      }
    }
  }

  return { valid: errors.length === 0, errors, warnings, draft: locked };
}
