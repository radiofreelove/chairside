// Chairside candidate vetting Edge Function.
//
// Protected by constant-time X-Chairside-Cron-Secret authentication (POST only).
// Processes bounded batches of raw_candidates (ingest_status = 'pending_vet',
// vet_attempts < 3) sequentially 1-at-a-time (defaultBatchSize = 4) with
// 12000 ms pacing between Gemini calls in production (<= 5 RPM) and defers
// HTTP 429 (RESOURCE_EXHAUSTED) responses without incrementing vet_attempts:
// 1. Runs Crossref retraction / expression-of-concern check on DOI.
// 2. Extracts NCT IDs strictly from title, abstract, and structured registry
//    metadata (never from full-text Ref/Discussion citations), resolves
//    PMID -> NCT via Europe PMC Annotations if needed, then queries
//    ClinicalTrials.gov v2 (quarantines WITHDRAWN, SUSPENDED, and
//    adverse/futility/safety/accrual TERMINATED while sparing DSMB early stops
//    for overwhelming positive efficacy, and injects primaryOutcomes).
// 3. Calls configurable LLM_API_URL / LLM_API_KEY / LLM_MODEL structured JSON
//    endpoint (honoring config.model, Gemini responseJsonSchema,
//    maxOutputTokens=4096, finishReason==="STOP", non-thought text part, and
//    16000-char raw_text clipping).
// 4. Evaluates shared passesEditorialGate and validateDraft (always validating
//    even quarantined_auto drafts and logging defects in reasoning).
// 5. Persists stories with real source_name & source_published_at, records
//    14-day raw_text_purge_after for closed-access candidates, tracks poison-pill
//    vet_attempts/last_vet_error (marking vet_failed at 3 attempts), and invokes
//    purge_expired_raw_candidate_texts() at the end of live runs.

import { jsonResponse, readEnv, verifyCronRequest } from "../_shared/edge_auth.ts";
import {
  extractAllNctIds,
  extractDoi,
  extractPmid,
  type ExtractedStudyIds,
} from "../_shared/dedupe.ts";
import {
  buildScienceEditorUserPrompt,
  type CandidatePromptInput,
  parseScienceEditorOutput,
  SCIENCE_EDITOR_JSON_SCHEMA,
  SCIENCE_EDITOR_SYSTEM_PROMPT,
  type ScienceEditorOutput,
} from "../_shared/science_editor_prompt.ts";
import {
  passesEditorialGate,
  type StoryDraft,
  validateDraft,
} from "../_shared/post_validator.ts";
import {
  checkCrossrefIntegrity,
  type IntegrityCheckResult,
} from "../_shared/crossref.ts";
import {
  checkClinicalTrialIntegrity,
  type ClinicalTrialCheckResult,
  isPositiveEfficacyTermination,
} from "../_shared/clinical_trials.ts";
import { safeFetch } from "../_shared/url_guard.ts";
import {
  createSupabaseAdminClient,
  type FetchLike,
  getSupabaseConfigFromEnv,
  type SupabaseAdminClient,
} from "../_shared/supabase_client.ts";

export {
  checkClinicalTrialIntegrity,
  checkCrossrefIntegrity,
  type ClinicalTrialCheckResult,
  type IntegrityCheckResult,
  isPositiveEfficacyTermination,
};

export const DEFAULT_LLM_MODEL = "gemini-3.5-flash-lite";
export const DEFAULT_BATCH_SIZE = 4;
export const DEFAULT_LLM_PACE_DELAY_MS = 12000;
export const MAX_PROMPT_RAW_TEXT_CHARS = 16000;
export const MAX_VET_ATTEMPTS = 3;
export const VET_CONCURRENCY = 1;

const PUBLIC_OPEN_HOST_SUFFIXES = [
  "fda.gov",
  "cancer.gov",
  "clinicaltrials.gov",
  "ema.europa.eu",
  "gov.uk",
  "nice.org.uk",
  "canada.ca",
  "who.int",
  "pmc.ncbi.nlm.nih.gov",
];

const HOSTNAME_SOURCE_LABELS: Array<[string, string]> = [
  ["fda.gov", "U.S. FDA"],
  ["pubmed.ncbi.nlm.nih.gov", "PubMed"],
  ["pmc.ncbi.nlm.nih.gov", "PubMed Central"],
  ["europepmc.org", "Europe PMC"],
  ["ebi.ac.uk", "Europe PMC"],
  ["clinicaltrials.gov", "ClinicalTrials.gov"],
  ["cancer.gov", "National Cancer Institute"],
  ["ema.europa.eu", "European Medicines Agency"],
  ["nice.org.uk", "NICE"],
  ["gov.uk", "UK MHRA"],
  ["canada.ca", "Health Canada"],
  ["ascopubs.org", "ASCO"],
  ["asco.org", "ASCO"],
  ["esmo.org", "ESMO"],
];

export interface JoinedSourceRecord {
  name?: string | null;
  config?: Record<string, unknown> | null;
}

export interface Candidate {
  id: string;
  source_id?: string | null;
  title?: string;
  external_url: string;
  raw_text: string;
  source_name?: string;
  sources?: JoinedSourceRecord | JoinedSourceRecord[] | null;
  fetched_at?: string;
  source_published_at?: string | null;
  raw_text_purge_after?: string | null;
  vet_attempts?: number | null;
  ingest_status?: string | null;
  status?: string | null;
  extracted_ids?: (Partial<ExtractedStudyIds> & {
    journal?: string | null;
    is_open_access?: boolean | null;
  }) | null;
}

export interface LlmConfig {
  apiUrl: string;
  apiKey: string;
  model: string;
}

export type ModelCaller = (
  candidate: Candidate,
  promptInput: CandidatePromptInput,
) => Promise<ScienceEditorOutput>;

export interface VetOutcome {
  candidateId: string;
  status: "in_review" | "quarantined_auto";
  ingestStatus: "vetted_pass" | "vetted_fail";
  gatePassed: boolean;
  hardFailReasons: string[];
  validatorErrors: string[];
  validatorWarnings: string[];
  output: ScienceEditorOutput | null;
  draft: StoryDraft | null;
}

export async function runWithConcurrency<T, R>(
  items: T[],
  limit: number,
  worker: (item: T, index: number) => Promise<R>,
): Promise<R[]> {
  if (items.length === 0) return [];
  const workerCount = Math.min(Math.max(1, Math.floor(limit)), items.length);
  const results = new Array<R>(items.length);
  let nextIndex = 0;

  async function runWorker(): Promise<void> {
    while (true) {
      const idx = nextIndex;
      nextIndex += 1;
      if (idx >= items.length) return;
      results[idx] = await worker(items[idx], idx);
    }
  }

  await Promise.all(
    Array.from({ length: workerCount }, () => runWorker()),
  );
  return results;
}

function getJoinedSource(candidate: Candidate): JoinedSourceRecord | null {
  if (!candidate.sources) return null;
  return Array.isArray(candidate.sources)
    ? (candidate.sources[0] ?? null)
    : candidate.sources;
}

function extractJournalFromText(rawText: string): string | null {
  const match = rawText.match(
    /(?:^|\r?\n|\|\s*)Journal:\s*([^\r\n|;]{2,80})/i,
  );
  const cleaned = match?.[1]?.trim();
  return cleaned && cleaned.length > 0 ? cleaned : null;
}

function deriveSourceLabelFromUrl(externalUrl: string): string {
  try {
    const hostname = new URL(externalUrl).hostname.toLowerCase();
    for (const [suffix, label] of HOSTNAME_SOURCE_LABELS) {
      if (hostname === suffix || hostname.endsWith(`.${suffix}`)) {
        return label;
      }
    }
    const stripped = hostname.replace(/^www\./i, "");
    return stripped || "Clinical Registry";
  } catch {
    return "Clinical Registry";
  }
}

export function resolveSourceName(candidate: Candidate): string {
  const joined = getJoinedSource(candidate);
  const joinedName = joined?.name?.trim() ?? "";
  const directName = candidate.source_name?.trim() ?? "";
  const baseName = joinedName || directName;

  const configJournal =
    typeof joined?.config?.journal_name === "string"
      ? joined.config.journal_name.trim()
      : "";
  const extractedJournal =
    typeof candidate.extracted_ids?.journal === "string"
      ? candidate.extracted_ids.journal.trim()
      : "";
  const rawJournal = extractJournalFromText(candidate.raw_text) ?? "";
  const journalName = extractedJournal || configJournal || rawJournal;

  if (
    baseName &&
    /\b(?:pubmed|europe\s*pmc)\b/i.test(baseName) &&
    journalName &&
    journalName.toLowerCase() !== "primary source"
  ) {
    return journalName;
  }

  if (baseName && baseName.toLowerCase() !== "primary source") {
    return baseName;
  }

  if (journalName && journalName.toLowerCase() !== "primary source") {
    return journalName;
  }

  return deriveSourceLabelFromUrl(candidate.external_url);
}

export function computeClosedAccessPurgeAfter(
  candidate: Candidate,
  now: Date = new Date(),
): string | null | undefined {
  if (
    typeof candidate.raw_text_purge_after === "string" &&
    candidate.raw_text_purge_after.trim().length > 0
  ) {
    return undefined;
  }

  const joined = getJoinedSource(candidate);
  if (
    joined?.config?.open_access_only === true ||
    candidate.extracted_ids?.is_open_access === true
  ) {
    return null;
  }

  try {
    const hostname = new URL(candidate.external_url).hostname.toLowerCase();
    if (
      PUBLIC_OPEN_HOST_SUFFIXES.some((suffix) =>
        hostname === suffix || hostname.endsWith(`.${suffix}`)
      )
    ) {
      return null;
    }
  } catch {
    // Non-URL string falls through to conservative closed-access 14-day purge.
  }

  return new Date(now.getTime() + 14 * 24 * 60 * 60 * 1000).toISOString();
}

export function clipRawTextForPrompt(
  rawText: string,
  maxChars = MAX_PROMPT_RAW_TEXT_CHARS,
): string {
  if (rawText.length <= maxChars) return rawText;
  const separator = "\n\n[... middle text truncated for token budget ...]\n\n";
  const budget = maxChars - separator.length;
  if (budget <= 200) return rawText.slice(0, maxChars);

  let headLen = Math.floor(budget * 0.65);
  let tailLen = budget - headLen;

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

export function extractPrimaryStudyTextForNct(
  title: string,
  rawText: string,
  externalUrl: string,
): string {
  let cleaned = rawText
    .replace(
      /<(?:ref-list|ReferenceList|Ref|back)\b[^>]*>[\s\S]*?<\/(?:ref-list|ReferenceList|Ref|back)>/gi,
      " ",
    );

  const sectionStopRe =
    /(?:\r?\n)\s*(?:#{1,6}\s*)?(?:Discussion|References|Bibliography|Acknowledgements|Acknowledgments|Supplementary(?:\s+Material)?|Related\s+Trials)\s*(?:\r?\n|:)/gi;
  for (const match of cleaned.matchAll(sectionStopRe)) {
    if ((match.index ?? 0) >= 40) {
      cleaned = cleaned.slice(0, match.index);
      break;
    }
  }

  const registrationLines: string[] = [];
  for (
    const regMatch of cleaned.matchAll(
      /(?:^|\r?\n)\s*(?:Trial\s+Registration|ClinicalTrials\.gov(?:\s+Identifier)?|Registry)\s*:\s*([^\r\n]+)/gi,
    )
  ) {
    registrationLines.push(regMatch[0].trim());
  }

  const abstractSlice = cleaned.slice(0, 4000);
  return [externalUrl, title, abstractSlice, ...registrationLines]
    .filter(Boolean)
    .join(" ");
}

const ALLOWED_EPMC_ANNOTATION_SECTION_RE =
  /^(?:title|abstract|trial\s*registration|clinical\s*trial\s*registration|registry|metadata|article\s*metadata)$/i;

export async function resolveNctIdsFromPmid(
  pmid: string,
  fetchImpl: FetchLike = fetch,
): Promise<string[]> {
  try {
    const url =
      `https://www.ebi.ac.uk/europepmc/annotations_api/annotationsByArticleIds?articleIds=MED:${encodeURIComponent(pmid)}&type=Accession%20Numbers&format=JSON`;
    const res = await safeFetch(
      url,
      {
        method: "GET",
        headers: { Accept: "application/json" },
      },
      { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
    );
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      return [];
    }
    const raw = await res.text();
    let parsed: unknown;
    try {
      parsed = JSON.parse(raw);
    } catch {
      return [];
    }
    if (!Array.isArray(parsed)) return [];

    const acceptedParts: string[] = [];
    for (const article of parsed) {
      if (!article || typeof article !== "object") continue;
      const annotations = (article as { annotations?: unknown }).annotations;
      if (!Array.isArray(annotations)) continue;
      for (const ann of annotations) {
        if (!ann || typeof ann !== "object") continue;
        const rec = ann as {
          exact?: string;
          section?: string;
          tags?: Array<{ name?: string; uri?: string }>;
        };
        const section = typeof rec.section === "string"
          ? rec.section.trim()
          : "";
        if (section && !ALLOWED_EPMC_ANNOTATION_SECTION_RE.test(section)) {
          continue;
        }
        if (typeof rec.exact === "string") {
          acceptedParts.push(rec.exact);
        }
        if (Array.isArray(rec.tags)) {
          for (const tag of rec.tags) {
            if (typeof tag?.name === "string") acceptedParts.push(tag.name);
            if (typeof tag?.uri === "string") acceptedParts.push(tag.uri);
          }
        }
      }
    }
    return extractAllNctIds(acceptedParts.join(" "));
  } catch {
    return [];
  }
}

export function getLlmConfigFromEnv(): LlmConfig | null {
  const apiUrl = readEnv("LLM_API_URL");
  const apiKey = readEnv("LLM_API_KEY");
  const model = readEnv("LLM_MODEL")?.trim() || DEFAULT_LLM_MODEL;
  if (!apiUrl || !apiKey) return null;
  return { apiUrl, apiKey, model };
}

export function resolveGeminiEndpointUrl(
  apiUrl: string,
  model: string,
): string {
  const cleanModel = model.trim().replace(/^models\//i, "") || DEFAULT_LLM_MODEL;
  const encodedModel = encodeURIComponent(cleanModel);

  let resolved = apiUrl
    .replace(/\{model\}/gi, encodedModel)
    .replace(/%7Bmodel%7D/gi, encodedModel);

  try {
    const parsed = new URL(resolved);
    if (/\/models\/[^/:]+(?=:generateContent\b)/i.test(parsed.pathname)) {
      parsed.pathname = parsed.pathname.replace(
        /\/models\/[^/:]+(?=:generateContent\b)/i,
        `/models/${encodedModel}`,
      );
      return parsed.toString();
    }
    if (/\/models\/?$/i.test(parsed.pathname)) {
      parsed.pathname = `${parsed.pathname.replace(/\/$/, "")}/${encodedModel}:generateContent`;
      return parsed.toString();
    }
    if (/\/v1(?:beta|alpha)?\/?$/i.test(parsed.pathname)) {
      parsed.pathname = `${parsed.pathname.replace(/\/$/, "")}/models/${encodedModel}:generateContent`;
      return parsed.toString();
    }
    if (!/:generateContent\b/i.test(parsed.pathname)) {
      parsed.pathname = `${parsed.pathname.replace(/\/$/, "")}/models/${encodedModel}:generateContent`;
      return parsed.toString();
    }
    return parsed.toString();
  } catch {
    return resolved.replace(
      /\/models\/[^/:]+(?=:generateContent\b)/i,
      `/models/${encodedModel}`,
    );
  }
}

export class LlmRateLimitError extends Error {
  readonly status: number;
  readonly retryAfterSeconds: number | null;

  constructor(
    message: string,
    status = 429,
    retryAfterSeconds: number | null = null,
  ) {
    super(message);
    this.name = "LlmRateLimitError";
    this.status = status;
    this.retryAfterSeconds = retryAfterSeconds;
  }
}

export function isLlmRateLimitError(err: unknown): boolean {
  if (err instanceof LlmRateLimitError) return true;
  if (err && typeof err === "object") {
    const rec = err as {
      status?: unknown;
      statusCode?: unknown;
      code?: unknown;
    };
    if (rec.status === 429 || rec.statusCode === 429 || rec.code === 429) {
      return true;
    }
  }
  const msg = err instanceof Error ? err.message : String(err);
  return (
    /\bRESOURCE_EXHAUSTED\b/i.test(msg) ||
    /\b(?:HTTP\s*429|status\s*(?:code\s*)?429|\(429\)|rate[-_\s]?limit(?:ed)?|too many requests)\b/i
      .test(msg)
  );
}

export async function callScienceEditorLlm(
  promptInput: CandidatePromptInput,
  config: LlmConfig,
  fetchImpl: FetchLike = fetch,
): Promise<ScienceEditorOutput> {
  const clippedInput: CandidatePromptInput = {
    ...promptInput,
    raw_text: clipRawTextForPrompt(promptInput.raw_text),
  };
  const userPrompt = buildScienceEditorUserPrompt(clippedInput);
  const isGeminiEndpoint =
    config.apiUrl.includes("generativelanguage.googleapis.com") ||
    config.apiUrl.includes(":generateContent");

  let targetUrl = config.apiUrl;
  let requestBody: unknown;
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
  };

  if (isGeminiEndpoint) {
    targetUrl = resolveGeminiEndpointUrl(config.apiUrl, config.model);
    headers["x-goog-api-key"] = config.apiKey;
    requestBody = {
      systemInstruction: {
        parts: [{ text: SCIENCE_EDITOR_SYSTEM_PROMPT }],
      },
      contents: [
        {
          role: "user",
          parts: [{ text: userPrompt }],
        },
      ],
      generationConfig: {
        temperature: 0.1,
        maxOutputTokens: 4096,
        responseMimeType: "application/json",
        responseJsonSchema: SCIENCE_EDITOR_JSON_SCHEMA,
      },
    };
  } else {
    headers.Authorization = `Bearer ${config.apiKey}`;
    requestBody = {
      model: config.model,
      temperature: 0.1,
      max_tokens: 4096,
      messages: [
        { role: "system", content: SCIENCE_EDITOR_SYSTEM_PROMPT },
        { role: "user", content: userPrompt },
      ],
      response_format: {
        type: "json_schema",
        json_schema: {
          name: "chairside_science_editor_output",
          strict: true,
          schema: SCIENCE_EDITOR_JSON_SCHEMA,
        },
      },
    };
  }

  const res = await fetchImpl(targetUrl, {
    method: "POST",
    headers,
    body: JSON.stringify(requestBody),
    signal: AbortSignal.timeout(30000),
  });

  const rawText = await res.text();
  if (!res.ok) {
    const snippet = rawText.slice(0, 300);
    if (res.status === 429 || /\bRESOURCE_EXHAUSTED\b/i.test(rawText)) {
      const retryAfterHeader = res.headers?.get?.("retry-after");
      const parsedRetryAfter = retryAfterHeader
        ? Number(retryAfterHeader)
        : NaN;
      throw new LlmRateLimitError(
        `LLM rate limited (${res.status}): ${snippet}`,
        res.status,
        Number.isFinite(parsedRetryAfter) ? parsedRetryAfter : null,
      );
    }
    throw new Error(
      `LLM request failed (${res.status}): ${snippet}`,
    );
  }

  const payload = JSON.parse(rawText) as {
    promptFeedback?: { blockReason?: string };
    choices?: Array<{
      finish_reason?: string;
      message?: { content?: string };
    }>;
    candidates?: Array<{
      finishReason?: string;
      content?: {
        parts?: Array<Record<string, unknown>>;
      };
    }>;
  };

  let jsonContent: unknown = payload;
  if (isGeminiEndpoint || Array.isArray(payload.candidates)) {
    const candidate = payload.candidates?.[0];
    if (!candidate) {
      const blockReason = payload.promptFeedback?.blockReason;
      throw new Error(
        `Gemini returned no candidates (retryable)${
          blockReason ? `: blockReason=${blockReason}` : ""
        }`,
      );
    }
    if (candidate.finishReason !== "STOP") {
      throw new Error(
        `Gemini candidate did not finish cleanly (retryable): finishReason=${
          candidate.finishReason ?? "MISSING"
        }`,
      );
    }
    const parts = Array.isArray(candidate.content?.parts)
      ? candidate.content.parts
      : [];
    const textPart =
      parts.find((p) =>
        !p.thought && typeof p.text === "string" && p.text.trim().length > 0
      ) ??
      parts.find((p) => !p.thought && typeof p.text === "string");
    if (!textPart || typeof textPart.text !== "string") {
      throw new Error(
        "Gemini candidate contained no non-thought JSON text part (retryable).",
      );
    }
    jsonContent = JSON.parse(textPart.text);
  } else if (Array.isArray(payload.choices)) {
    const choice = payload.choices[0];
    if (choice?.finish_reason && choice.finish_reason !== "stop") {
      throw new Error(
        `LLM choice did not finish cleanly (retryable): finish_reason=${choice.finish_reason}`,
      );
    }
    if (!choice?.message?.content) {
      throw new Error("LLM response contained no message content (retryable).");
    }
    jsonContent = JSON.parse(choice.message.content);
  }

  return parseScienceEditorOutput(jsonContent);
}

export interface VetDependencies {
  callModel: ModelCaller;
  fetchImpl?: FetchLike;
  skipExternalIntegrityChecks?: boolean;
}

export async function vetCandidate(
  candidate: Candidate,
  depsOrCaller: VetDependencies | ModelCaller,
): Promise<VetOutcome> {
  const deps: VetDependencies = typeof depsOrCaller === "function"
    ? { callModel: depsOrCaller, skipExternalIntegrityChecks: true }
    : depsOrCaller;
  const fetchImpl = deps.fetchImpl ?? fetch;

  const primaryStudyText = extractPrimaryStudyTextForNct(
    candidate.title ?? "",
    candidate.raw_text,
    candidate.external_url,
  );
  const doi = candidate.extracted_ids?.doi ?? extractDoi(primaryStudyText);
  const pmid = candidate.extracted_ids?.pmid ?? extractPmid(primaryStudyText);
  const nctSet = new Set<string>([
    ...(candidate.extracted_ids?.nct_ids ?? []),
    ...extractAllNctIds(primaryStudyText),
  ]);

  const preWarnings: string[] = [];
  const preHardFailReasons: string[] = [];
  const registeredOutcomes: string[] = [];
  let trialStatus: string | null = null;

  if (!deps.skipExternalIntegrityChecks) {
    if (doi) {
      const crossref = await checkCrossrefIntegrity(doi, fetchImpl);
      preWarnings.push(...crossref.warnings);
      if (crossref.compromised) {
        preHardFailReasons.push(...crossref.reasons);
      }
    }

    if (preHardFailReasons.length === 0 && nctSet.size === 0 && pmid) {
      const resolved = await resolveNctIdsFromPmid(pmid, fetchImpl);
      for (const nct of resolved) nctSet.add(nct);
    }

    if (preHardFailReasons.length === 0) {
      for (const nctId of nctSet) {
        const trial = await checkClinicalTrialIntegrity(nctId, fetchImpl);
        preWarnings.push(...trial.warnings);
        if (trial.overallStatus && !trialStatus) {
          trialStatus = trial.overallStatus;
        }
        registeredOutcomes.push(...trial.primaryOutcomes);
        if (trial.compromised) {
          preHardFailReasons.push(...trial.reasons);
        }
      }
    }
  }

  if (preHardFailReasons.length > 0) {
    return {
      candidateId: candidate.id,
      status: "quarantined_auto",
      ingestStatus: "vetted_fail",
      gatePassed: false,
      hardFailReasons: preHardFailReasons,
      validatorErrors: [],
      validatorWarnings: preWarnings,
      output: null,
      draft: null,
    };
  }

  const resolvedSourceName = resolveSourceName(candidate);
  const resolvedPublishedAt =
    candidate.source_published_at ?? candidate.fetched_at ?? null;

  const promptInput: CandidatePromptInput = {
    title: candidate.title ?? "",
    source_name: resolvedSourceName,
    source_url: candidate.external_url,
    published_at: resolvedPublishedAt,
    raw_text: clipRawTextForPrompt(candidate.raw_text),
    registered_primary_outcomes: registeredOutcomes,
    trial_status: trialStatus,
  };

  const output = await deps.callModel(candidate, promptInput);
  const gatePassed = passesEditorialGate(output);

  const validation = validateDraft(output, {
    title: candidate.title,
    raw_text: candidate.raw_text,
    external_url: candidate.external_url,
    registered_primary_outcomes: registeredOutcomes,
  });

  const outputWithReasoning: ScienceEditorOutput = validation.errors.length > 0
    ? {
      ...output,
      reasoning: output.reasoning
        ? `${output.reasoning} [Post-validator defects: ${
          validation.errors.join("; ")
        }]`
        : `[Post-validator defects: ${validation.errors.join("; ")}]`,
    }
    : output;

  const combinedWarnings = [...preWarnings, ...validation.warnings];
  const passed = gatePassed && validation.valid;

  return {
    candidateId: candidate.id,
    status: passed ? "in_review" : "quarantined_auto",
    ingestStatus: passed ? "vetted_pass" : "vetted_fail",
    gatePassed,
    hardFailReasons: outputWithReasoning.hard_fail_reasons,
    validatorErrors: validation.errors,
    validatorWarnings: combinedWarnings,
    output: outputWithReasoning,
    draft: passed ? validation.draft : null,
  };
}

export interface VetHandlerDeps {
  cronSecret?: string | null;
  supabase?: SupabaseAdminClient;
  fetchImpl?: FetchLike;
  callModel?: ModelCaller;
  llmConfig?: LlmConfig | null;
  skipExternalIntegrityChecks?: boolean;
  now?: Date;
  paceDelayMs?: number;
  sleepImpl?: (ms: number) => Promise<void>;
}

export function resolvePaceDelayMs(
  deps: Pick<
    VetHandlerDeps,
    "paceDelayMs" | "supabase" | "callModel" | "fetchImpl" | "llmConfig"
  >,
  isMainModule = import.meta.main,
): number {
  if (
    typeof deps.paceDelayMs === "number" &&
    Number.isFinite(deps.paceDelayMs)
  ) {
    return Math.max(0, deps.paceDelayMs);
  }
  const hasInjectedTestDeps = Boolean(
    deps.supabase ||
      deps.callModel ||
      deps.fetchImpl ||
      deps.llmConfig !== undefined,
  );
  if (!isMainModule || hasInjectedTestDeps) {
    return 0;
  }
  return DEFAULT_LLM_PACE_DELAY_MS;
}

export async function handleRequest(
  req: Request,
  deps: VetHandlerDeps = {},
): Promise<Response> {
  const auth = verifyCronRequest(req, deps.cronSecret);
  if (!auth.ok) return auth.response;

  const body = (await req.json().catch(() => ({}))) as {
    batchSize?: number;
    batch_size?: number;
    dry_run?: boolean;
  };
  const defaultBatchSize = DEFAULT_BATCH_SIZE;
  const requestedBatchSize = body.batch_size ?? body.batchSize ??
    defaultBatchSize;
  const batchSize = Math.min(
    Math.max(Number(requestedBatchSize) || defaultBatchSize, 1),
    20,
  );
  const dryRun = body.dry_run === true;
  const now = deps.now ?? new Date();

  const supabase = deps.supabase ?? (() => {
    const cfg = getSupabaseConfigFromEnv();
    return cfg ? createSupabaseAdminClient(cfg, deps.fetchImpl) : null;
  })();

  if (!supabase) {
    return jsonResponse(
      { error: "Supabase configuration missing for vet-candidates." },
      500,
    );
  }

  let modelCaller = deps.callModel;
  if (!modelCaller) {
    const llmConfig = deps.llmConfig ?? getLlmConfigFromEnv();
    if (!llmConfig) {
      return jsonResponse(
        { error: "LLM_API_URL and LLM_API_KEY must be configured." },
        500,
      );
    }
    modelCaller = (_cand, promptInput) =>
      callScienceEditorLlm(promptInput, llmConfig, deps.fetchImpl);
  }

  const paceDelayMs = resolvePaceDelayMs(deps);
  const sleepImpl = deps.sleepImpl ??
    ((ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)));
  let llmCallsAttempted = 0;
  const pacedModelCaller: ModelCaller = async (candidate, promptInput) => {
    if (llmCallsAttempted > 0 && paceDelayMs > 0) {
      await sleepImpl(paceDelayMs);
    }
    llmCallsAttempted += 1;
    return await modelCaller(candidate, promptInput);
  };

  const candidates = await supabase.select<Candidate>(
    "raw_candidates",
    `select=id,source_id,title,external_url,raw_text,fetched_at,source_published_at,extracted_ids,raw_text_purge_after,vet_attempts,ingest_status,status,sources(name,config)&ingest_status=eq.pending_vet&vet_attempts=lt.${MAX_VET_ATTEMPTS}&order=fetched_at.asc&limit=${batchSize}`,
  );

  const results: Array<{
    candidateId: string;
    status: string;
    ingestStatus: string;
    errors: string[];
  }> = [];
  let rateLimited = false;

  for (const candidate of candidates) {
    try {
      const outcome = await vetCandidate(candidate, {
        callModel: pacedModelCaller,
        fetchImpl: deps.fetchImpl,
        skipExternalIntegrityChecks: deps.skipExternalIntegrityChecks,
      });

      const resolvedSourceName = resolveSourceName(candidate);
      const resolvedPublishedAt =
        candidate.source_published_at ?? candidate.fetched_at ?? null;

      if (!dryRun) {
        let storyId: string | null = null;
        if (outcome.output && /^https:\/\//i.test(candidate.external_url)) {
          const upserted = await supabase.upsert<{ id: string }>(
            "stories",
            {
              raw_candidate_id: candidate.id,
              badge: outcome.draft?.badge ?? outcome.output.badge,
              cancer_tag: outcome.output.cancer_tag,
              headline: outcome.draft?.headline ?? outcome.output.headline,
              why_it_matters: outcome.draft?.layer1 ?? outcome.output.layer1,
              layer_two_body: outcome.draft?.layer2 ?? outcome.output.layer2,
              study_context:
                outcome.draft?.study_context ?? outcome.output.study_context,
              primary_source_url: candidate.external_url,
              evidence_stage: outcome.output.evidence_stage,
              status: outcome.status,
              source_name: resolvedSourceName,
              source_published_at: resolvedPublishedAt,
              jurisdiction: outcome.output.jurisdiction,
              approval_pathway: outcome.output.approval_pathway,
              is_supportive_care: outcome.output.is_supportive_care,
              retraction_status: "clear",
            },
            "raw_candidate_id",
          );
          storyId = upserted[0]?.id ?? null;
        }

        const out = outcome.output;
        await supabase.insert(
          "curation_audit_logs",
          {
            raw_candidate_id: candidate.id,
            story_id: storyId,
            evidence_stage_score: out?.evidence_stage_score ?? 0,
            human_relevance_score: out?.human_relevance_score ?? 0,
            readability_score: out?.readability_score ?? 0,
            constructive_hope_score: out?.constructive_hope_score ?? 0,
            hard_fail_triggered: !outcome.gatePassed ||
              outcome.hardFailReasons.length > 0 ||
              outcome.validatorErrors.length > 0,
            hard_fail_reasons: [
              ...outcome.hardFailReasons,
              ...outcome.validatorErrors,
            ],
            validator_warnings: outcome.validatorWarnings,
            raw_llm_json: out
              ? { ...out }
              : { auto_quarantine_reasons: outcome.hardFailReasons },
          },
          { returning: false },
        );

        const purgeAfter = computeClosedAccessPurgeAfter(candidate, now);
        await supabase.update(
          "raw_candidates",
          `id=eq.${encodeURIComponent(candidate.id)}`,
          {
            ingest_status: outcome.ingestStatus,
            status: outcome.status,
            last_vet_error: null,
            ...(typeof purgeAfter === "string"
              ? { raw_text_purge_after: purgeAfter }
              : {}),
          },
        );
      }

      results.push({
        candidateId: candidate.id,
        status: outcome.status,
        ingestStatus: outcome.ingestStatus,
        errors: [...outcome.hardFailReasons, ...outcome.validatorErrors],
      });
    } catch (err) {
      const errorMessage = err instanceof Error ? err.message : String(err);

      if (isLlmRateLimitError(err)) {
        // Defer without strike penalty: leave raw_candidates in pending_vet
        // with vet_attempts unchanged and break out cleanly for the next cron run.
        rateLimited = true;
        results.push({
          candidateId: candidate.id,
          status: "rate_limited_429_deferred",
          ingestStatus: "pending_vet",
          errors: [errorMessage],
        });
        break;
      }

      const nextAttempts = (candidate.vet_attempts ?? 0) + 1;
      const isPoisonPill = nextAttempts >= MAX_VET_ATTEMPTS;

      if (!dryRun) {
        await supabase.update(
          "raw_candidates",
          `id=eq.${encodeURIComponent(candidate.id)}`,
          {
            vet_attempts: nextAttempts,
            last_vet_error: errorMessage.slice(0, 1000),
            ...(isPoisonPill
              ? { status: "vet_failed", ingest_status: "vetted_fail" }
              : {}),
          },
        ).catch(() => {});
      }

      results.push({
        candidateId: candidate.id,
        status: isPoisonPill ? "vet_failed" : "error",
        ingestStatus: isPoisonPill ? "vetted_fail" : "pending_vet",
        errors: [errorMessage],
      });
    }
  }

  let purgedExpiredTexts = false;
  if (!dryRun) {
    try {
      const maybeRpc = (
        supabase as unknown as {
          rpc?: (
            fn: string,
            args?: Record<string, unknown>,
          ) => Promise<unknown>;
        }
      ).rpc;
      if (typeof maybeRpc === "function") {
        await maybeRpc.call(supabase, "purge_expired_raw_candidate_texts", {});
        purgedExpiredTexts = true;
      } else if (!deps.supabase) {
        const supaUrl = readEnv("SUPABASE_URL");
        const serviceKey = readEnv("SUPABASE_SERVICE_ROLE_KEY");
        if (supaUrl && serviceKey) {
          const rpcFetch = deps.fetchImpl ?? fetch;
          const rpcRes = await rpcFetch(
            `${supaUrl.replace(/\/+$/, "")}/rest/v1/rpc/purge_expired_raw_candidate_texts`,
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                apikey: serviceKey,
                Authorization: `Bearer ${serviceKey}`,
              },
              body: "{}",
              signal: AbortSignal.timeout(15000),
            },
          );
          await rpcRes.body?.cancel?.().catch(() => {});
          purgedExpiredTexts = rpcRes.ok;
        }
      }
    } catch {
      purgedExpiredTexts = false;
    }
  }

  const rateLimitedDeferred = results.filter(
    (r) => r.status === "rate_limited_429_deferred",
  ).length;
  const processedCount = results.filter(
    (r) => r.status !== "rate_limited_429_deferred",
  ).length;

  return jsonResponse({
    dryRun,
    processed: processedCount,
    inReview: results.filter((r) => r.status === "in_review").length,
    quarantined: results.filter((r) => r.status === "quarantined_auto").length,
    vetFailed: results.filter((r) => r.status === "vet_failed").length,
    rateLimitedDeferred,
    ...(rateLimited
      ? {
        status: "rate_limited_429_deferred",
        deferredRemaining: Math.max(0, candidates.length - results.length),
      }
      : {}),
    purgedExpiredTexts,
    results,
  }, 200);
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
