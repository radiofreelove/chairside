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
  stripNonPrimarySections,
} from "../_shared/dedupe.ts";
import {
  buildScienceEditorUserPrompt,
  type CancerTag,
  type CandidatePromptInput,
  EVIDENCE_STAGES,
  type EvidenceStage,
  type Jurisdiction,
  parseScienceEditorOutput,
  SCIENCE_EDITOR_JSON_SCHEMA,
  SCIENCE_EDITOR_SYSTEM_PROMPT,
  type ScienceEditorOutput,
} from "../_shared/science_editor_prompt.ts";
import {
  type DeterministicEvaluationResult,
  type EditorialSubscores,
  evaluateCandidateDeterministically,
} from "../_shared/editorial_scorer.ts";
import {
  clipRawTextForPrompt,
  MAX_PROMPT_RAW_TEXT_CHARS,
  passesEditorialGate,
  type StoryDraft,
  stripPromptTruncationMarker,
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
  clipRawTextForPrompt,
  type IntegrityCheckResult,
  isPositiveEfficacyTermination,
  MAX_PROMPT_RAW_TEXT_CHARS,
  stripPromptTruncationMarker,
};

export type LicenseTier = "public_domain" | "open_access" | "restricted";

export const DEFAULT_LLM_MODEL = "gemini-3.5-flash-lite";
export const DEFAULT_BATCH_SIZE = 10;
export const MAX_CANDIDATES_PER_RUN = 25;
export const MAX_DETERMINISTIC_PER_RUN = 150;
export const DEFAULT_LLM_PACE_DELAY_MS = 4000;
export const MAX_VET_WALL_CLOCK_MS = 120_000;
export const MAX_VET_ATTEMPTS = 3;
export const VET_CONCURRENCY = 1;
export const MIN_CT_GOV_PUBLIC_WORDS = 40;
export const FREE_TIER_MANUAL_DRAFT_REASON =
  "free_tier_closed_access_manual_draft";
export const FREE_TIER_CT_GOV_GROUNDING_NOTE =
  "Drafted from public ClinicalTrials.gov record only (free-tier license guard); verify against linked journal article before publishing.";

const PUBLIC_DOMAIN_HOST_SUFFIXES = [
  "fda.gov",
  "cancer.gov",
  "clinicaltrials.gov",
  "ema.europa.eu",
  "gov.uk",
  "nice.org.uk",
  "canada.ca",
  "cdc.gov",
  "who.int",
];

const PUBLIC_OPEN_HOST_SUFFIXES = [
  ...PUBLIC_DOMAIN_HOST_SUFFIXES,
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
  license_tier?: LicenseTier | string | null;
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
  editorGroundingNotes?: string | null;
  licenseTier?: LicenseTier;
  usedClinicalTrialsOnlyPrompt?: boolean;
  publicGroundingCorpus?: string | null;
  registeredPrimaryOutcomes?: string[];
  codeScores?: EditorialSubscores;
  modelSelfScores?: EditorialSubscores;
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

  const explicitTier = typeof candidate.license_tier === "string"
    ? candidate.license_tier.trim().toLowerCase()
    : "";
  if (explicitTier === "open_access" || explicitTier === "public_domain") {
    return null;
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

export function isLlmPaidZeroRetentionEnabled(override?: boolean): boolean {
  if (typeof override === "boolean") return override;
  const raw = readEnv("LLM_PAID_ZERO_RETENTION")?.trim().toLowerCase();
  return raw === "true" || raw === "1" || raw === "yes";
}

function isPublicDomainHostname(hostname: string): boolean {
  const normalized = hostname.toLowerCase().replace(/^www\./, "");
  if (
    normalized === "pubmed.ncbi.nlm.nih.gov" ||
    normalized === "pmc.ncbi.nlm.nih.gov"
  ) {
    return false;
  }
  if (
    PUBLIC_DOMAIN_HOST_SUFFIXES.some((suffix) =>
      normalized === suffix || normalized.endsWith(`.${suffix}`)
    )
  ) {
    return true;
  }
  return normalized.endsWith(".gov");
}

export function resolveCandidateLicenseTier(candidate: Candidate): LicenseTier {
  const explicit = typeof candidate.license_tier === "string"
    ? candidate.license_tier.trim().toLowerCase()
    : "";
  if (
    explicit === "public_domain" ||
    explicit === "open_access" ||
    explicit === "restricted"
  ) {
    return explicit;
  }

  const hasPurgeAfter = typeof candidate.raw_text_purge_after === "string" &&
    candidate.raw_text_purge_after.trim().length > 0;

  try {
    const hostname = new URL(candidate.external_url).hostname.toLowerCase();
    if (isPublicDomainHostname(hostname)) {
      return "public_domain";
    }
    if (hostname === "pmc.ncbi.nlm.nih.gov") {
      if (hasPurgeAfter || candidate.extracted_ids?.is_open_access === false) {
        return "restricted";
      }
      return "open_access";
    }
  } catch {
    // Non-URL string falls through to metadata / conservative restricted fallback.
  }

  if (hasPurgeAfter || candidate.extracted_ids?.is_open_access === false) {
    return "restricted";
  }

  const joined = getJoinedSource(candidate);
  if (
    joined?.config?.open_access_only === true ||
    candidate.extracted_ids?.is_open_access === true
  ) {
    return "open_access";
  }

  if (candidate.raw_text_purge_after === null) {
    return "open_access";
  }

  return "restricted";
}

const LICENSE_TIER_PRIORITY: Record<LicenseTier, number> = {
  public_domain: 0,
  open_access: 1,
  restricted: 2,
};

export function prioritizeCandidatesByLicenseTier<T extends Candidate>(
  candidates: T[],
): T[] {
  return candidates
    .map((candidate, index) => ({
      candidate,
      index,
      rank: LICENSE_TIER_PRIORITY[resolveCandidateLicenseTier(candidate)],
    }))
    .sort((a, b) => (a.rank !== b.rank ? a.rank - b.rank : a.index - b.index))
    .map((entry) => entry.candidate);
}

export function countSubstantiveWords(text: string): number {
  const matches = text.match(
    /(?:\d+(?:\.\d+)?|[A-Za-z]{2,})(?:[/-][A-Za-z0-9]+)*/g,
  );
  return matches ? matches.length : 0;
}

function sanitizeAsciiProse(text: string): string {
  return text
    .replace(/[\u2018\u2019]/g, "'")
    .replace(/[\u201C\u201D]/g, '"')
    .replace(/[\u2013\u2014]/g, "-")
    .replace(/!/g, ".")
    .replace(/\s+/g, " ")
    .trim();
}

interface ClinicalTrialsStudyPayload {
  hasResults?: boolean;
  protocolSection?: {
    identificationModule?: {
      nctId?: string;
      briefTitle?: string;
      officialTitle?: string;
    };
    statusModule?: {
      overallStatus?: string;
      whyStopped?: string;
      resultsFirstPostDateStruct?: { date?: string };
    };
    descriptionModule?: {
      briefSummary?: string;
      detailedDescription?: string;
    };
    conditionsModule?: {
      conditions?: string[];
    };
    designModule?: {
      studyType?: string;
      phases?: string[];
      enrollmentInfo?: { count?: number; type?: string };
    };
    armsInterventionsModule?: {
      armGroups?: Array<{
        label?: string;
        type?: string;
        description?: string;
      }>;
      interventions?: Array<{
        type?: string;
        name?: string;
        description?: string;
      }>;
    };
    outcomesModule?: {
      primaryOutcomes?: Array<{
        measure?: string;
        description?: string;
        timeFrame?: string;
      }>;
    };
  };
  resultsSection?: {
    participantFlowModule?: {
      preAssignmentDetails?: string;
      recruitmentDetails?: string;
    };
    outcomeMeasuresModule?: {
      outcomeMeasures?: Array<{
        type?: string;
        title?: string;
        description?: string;
        timeFrame?: string;
        unitOfMeasure?: string;
        groups?: Array<{ id?: string; title?: string; description?: string }>;
        classes?: Array<{
          title?: string;
          categories?: Array<{
            title?: string;
            measurements?: Array<{
              groupId?: string;
              value?: string;
              spread?: string;
              lowerLimit?: string;
              upperLimit?: string;
            }>;
          }>;
        }>;
        analyses?: Array<{
          paramType?: string;
          paramValue?: string;
          ciPctValue?: string;
          ciLowerLimit?: string;
          ciUpperLimit?: string;
          pValue?: string;
          statisticalMethod?: string;
        }>;
      }>;
    };
    adverseEventsModule?: {
      frequencyThreshold?: string;
      seriousEvents?: Array<{
        term?: string;
        organSystem?: string;
      }>;
      otherEvents?: Array<{
        term?: string;
        organSystem?: string;
      }>;
    };
  };
}

export interface ClinicalTrialPublicSummary {
  nctId: string;
  text: string;
  hasPostedOutcomes: boolean;
  substantiveWordCount: number;
}

export function buildClinicalTrialsPublicDomainSummary(
  nctId: string,
  study: ClinicalTrialsStudyPayload,
): ClinicalTrialPublicSummary {
  const proto = study.protocolSection;
  const results = study.resultsSection;
  const idMod = proto?.identificationModule;
  const statusMod = proto?.statusModule;
  const designMod = proto?.designModule;
  const descMod = proto?.descriptionModule;
  const condMod = proto?.conditionsModule;
  const armsMod = proto?.armsInterventionsModule;
  const outcomesMod = proto?.outcomesModule;

  const outcomeMeasures =
    results?.outcomeMeasuresModule?.outcomeMeasures ?? [];
  const hasPostedOutcomes = Boolean(
    study.hasResults === true ||
      outcomeMeasures.length > 0 ||
      results?.adverseEventsModule?.seriousEvents?.length ||
      results?.adverseEventsModule?.otherEvents?.length ||
      results?.participantFlowModule?.recruitmentDetails ||
      results?.participantFlowModule?.preAssignmentDetails,
  );

  const parts: string[] = [];
  const briefTitle = sanitizeAsciiProse(idMod?.briefTitle ?? "");
  const officialTitle = sanitizeAsciiProse(idMod?.officialTitle ?? "");
  if (briefTitle) {
    parts.push(`ClinicalTrials.gov record ${nctId}: ${briefTitle}.`);
  } else if (officialTitle) {
    parts.push(`ClinicalTrials.gov record ${nctId}: ${officialTitle}.`);
  }
  if (officialTitle && officialTitle !== briefTitle) {
    parts.push(`Official title: ${officialTitle}.`);
  }

  const phases = (designMod?.phases ?? []).map((p) => sanitizeAsciiProse(p))
    .filter(Boolean);
  if (phases.length > 0) {
    parts.push(`Phase: ${phases.join(", ")}.`);
  }
  if (typeof designMod?.enrollmentInfo?.count === "number") {
    parts.push(`Enrollment: ${designMod.enrollmentInfo.count} participants.`);
  }
  if (statusMod?.overallStatus) {
    parts.push(`Overall status: ${sanitizeAsciiProse(statusMod.overallStatus)}.`);
  }
  if (statusMod?.resultsFirstPostDateStruct?.date) {
    parts.push(
      `Results first posted: ${sanitizeAsciiProse(statusMod.resultsFirstPostDateStruct.date)}.`,
    );
  }

  const conditions = (condMod?.conditions ?? [])
    .map((c) => sanitizeAsciiProse(c))
    .filter(Boolean);
  if (conditions.length > 0) {
    parts.push(`Conditions: ${conditions.join(", ")}.`);
  }

  const interventions = (armsMod?.interventions ?? [])
    .map((i) => {
      const name = sanitizeAsciiProse(i.name ?? "");
      const desc = sanitizeAsciiProse(i.description ?? "");
      if (!name) return "";
      return desc ? `${name} (${desc.slice(0, 240)})` : name;
    })
    .filter(Boolean);
  if (interventions.length > 0) {
    parts.push(`Interventions: ${interventions.slice(0, 6).join("; ")}.`);
  }

  const briefSummary = sanitizeAsciiProse(descMod?.briefSummary ?? "");
  if (briefSummary) {
    parts.push(`Study summary: ${briefSummary.slice(0, 1200)}`);
  }

  const primaryRegistered = (outcomesMod?.primaryOutcomes ?? [])
    .map((o) =>
      [
        sanitizeAsciiProse(o.measure ?? ""),
        o.timeFrame ? `Time frame: ${sanitizeAsciiProse(o.timeFrame)}` : "",
        sanitizeAsciiProse(o.description ?? "").slice(0, 240),
      ].filter(Boolean).join(". ")
    )
    .filter(Boolean);
  if (primaryRegistered.length > 0) {
    parts.push(
      `Registered primary outcomes: ${primaryRegistered.slice(0, 4).join(" | ")}.`,
    );
  }

  for (const measure of outcomeMeasures.slice(0, 5)) {
    const mTitle = sanitizeAsciiProse(measure.title ?? "");
    if (!mTitle) continue;
    const mType = sanitizeAsciiProse(measure.type ?? "");
    const mTimeFrame = sanitizeAsciiProse(measure.timeFrame ?? "");
    const mUnit = sanitizeAsciiProse(measure.unitOfMeasure ?? "");
    const mDesc = sanitizeAsciiProse(measure.description ?? "").slice(0, 300);

    const groupMap = new Map<string, string>();
    for (const g of measure.groups ?? []) {
      if (g.id && g.title) {
        groupMap.set(g.id, sanitizeAsciiProse(g.title));
      }
    }

    const measurements: string[] = [];
    for (const cls of measure.classes ?? []) {
      for (const cat of cls.categories ?? []) {
        const catTitle = sanitizeAsciiProse(cat.title ?? "");
        for (const meas of cat.measurements ?? []) {
          if (!meas.value) continue;
          const gName = (meas.groupId && groupMap.get(meas.groupId)) ||
            meas.groupId || "Arm";
          const valParts = [sanitizeAsciiProse(meas.value)];
          if (mUnit) valParts.push(mUnit);
          if (meas.lowerLimit && meas.upperLimit) {
            valParts.push(
              `(range ${sanitizeAsciiProse(meas.lowerLimit)} to ${sanitizeAsciiProse(meas.upperLimit)})`,
            );
          }
          const prefix = catTitle ? `${gName} [${catTitle}]` : gName;
          measurements.push(`${prefix}: ${valParts.join(" ")}`);
        }
      }
    }

    const stats: string[] = [];
    for (const analysis of measure.analyses ?? []) {
      const statParts: string[] = [];
      if (analysis.paramType && analysis.paramValue) {
        statParts.push(
          `${sanitizeAsciiProse(analysis.paramType)} ${sanitizeAsciiProse(analysis.paramValue)}`,
        );
      }
      if (analysis.ciLowerLimit && analysis.ciUpperLimit) {
        statParts.push(
          `${sanitizeAsciiProse(analysis.ciPctValue ?? "95")}% CI ${sanitizeAsciiProse(analysis.ciLowerLimit)} to ${sanitizeAsciiProse(analysis.ciUpperLimit)}`,
        );
      }
      if (analysis.pValue) {
        statParts.push(`p = ${sanitizeAsciiProse(analysis.pValue)}`);
      }
      if (statParts.length > 0) stats.push(statParts.join(", "));
    }

    const line = [
      `${mType ? `${mType} ` : ""}Outcome: ${mTitle}${mTimeFrame ? ` (${mTimeFrame})` : ""}`,
      mDesc,
      measurements.length > 0 ? `Results: ${measurements.slice(0, 8).join(" vs ")}` : "",
      stats.length > 0 ? `Statistics: ${stats.slice(0, 4).join("; ")}` : "",
    ].filter(Boolean).join(". ");
    parts.push(line);
  }

  const seriousTerms = (results?.adverseEventsModule?.seriousEvents ?? [])
    .map((e) => sanitizeAsciiProse(e.term ?? ""))
    .filter(Boolean)
    .slice(0, 8);
  const otherTerms = (results?.adverseEventsModule?.otherEvents ?? [])
    .map((e) => sanitizeAsciiProse(e.term ?? ""))
    .filter(Boolean)
    .slice(0, 8);
  if (seriousTerms.length > 0) {
    parts.push(`Posted serious adverse events: ${seriousTerms.join(", ")}.`);
  }
  if (otherTerms.length > 0) {
    parts.push(`Posted other adverse events: ${otherTerms.join(", ")}.`);
  }

  const flowDetails = [
    sanitizeAsciiProse(results?.participantFlowModule?.preAssignmentDetails ?? ""),
    sanitizeAsciiProse(results?.participantFlowModule?.recruitmentDetails ?? ""),
  ].filter(Boolean).join(" ");
  if (flowDetails) {
    parts.push(`Participant flow: ${flowDetails.slice(0, 400)}`);
  }

  const text = parts.join("\n").trim();
  return {
    nctId,
    text,
    hasPostedOutcomes,
    substantiveWordCount: countSubstantiveWords(text),
  };
}

interface ClinicalTrialVetResult extends ClinicalTrialCheckResult {
  publicSummary: ClinicalTrialPublicSummary | null;
}

async function fetchClinicalTrialStudyAndIntegrity(
  nctId: string,
  fetchImpl: FetchLike = fetch,
): Promise<ClinicalTrialVetResult> {
  const warnings: string[] = [];
  const reasons: string[] = [];
  const primaryOutcomes: string[] = [];
  let overallStatus: string | null = null;
  let whyStopped: string | null = null;
  let positiveEfficacyTermination = false;

  try {
    const res = await safeFetch(
      `https://clinicaltrials.gov/api/v2/studies/${encodeURIComponent(nctId)}`,
      {
        method: "GET",
        headers: { Accept: "application/json" },
      },
      { fetchImpl, maxRedirects: 3, timeoutMs: 15000 },
    );
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`clinicaltrials_http_${res.status}:${nctId}`);
      return {
        nctId,
        overallStatus,
        whyStopped,
        primaryOutcomes,
        positiveEfficacyTermination,
        compromised: false,
        reasons,
        warnings,
        publicSummary: null,
      };
    }

    const json = (await res.json()) as ClinicalTrialsStudyPayload;
    overallStatus = json.protocolSection?.statusModule?.overallStatus ?? null;
    whyStopped = json.protocolSection?.statusModule?.whyStopped?.trim() || null;

    if (overallStatus === "WITHDRAWN") {
      reasons.push(
        `clinicaltrials_withdrawn:${nctId}${whyStopped ? ` (${whyStopped})` : ""}`,
      );
    } else if (overallStatus === "SUSPENDED") {
      reasons.push(
        `clinicaltrials_suspended:${nctId}${whyStopped ? ` (${whyStopped})` : ""}`,
      );
    } else if (overallStatus === "TERMINATED") {
      if (isPositiveEfficacyTermination(whyStopped)) {
        positiveEfficacyTermination = true;
        warnings.push(
          `clinicaltrials_terminated_positive_efficacy:${nctId} (${whyStopped})`,
        );
      } else {
        reasons.push(
          `clinicaltrials_terminated:${nctId}${whyStopped ? ` (${whyStopped})` : ""}`,
        );
      }
    }

    for (
      const outcome of json.protocolSection?.outcomesModule?.primaryOutcomes ?? []
    ) {
      const line = [
        outcome.measure?.trim() ?? "",
        outcome.timeFrame ? `[Time Frame: ${outcome.timeFrame.trim()}]` : "",
        outcome.description?.trim() ?? "",
      ]
        .filter(Boolean)
        .join(" ");
      if (line) primaryOutcomes.push(line);
    }

    const publicSummary = buildClinicalTrialsPublicDomainSummary(nctId, json);

    return {
      nctId,
      overallStatus,
      whyStopped,
      primaryOutcomes,
      positiveEfficacyTermination,
      compromised: reasons.length > 0,
      reasons,
      warnings,
      publicSummary,
    };
  } catch (err) {
    warnings.push(
      `clinicaltrials_lookup_failed:${
        err instanceof Error ? err.message : String(err)
      }`,
    );
    return {
      nctId,
      overallStatus,
      whyStopped,
      primaryOutcomes,
      positiveEfficacyTermination,
      compromised: false,
      reasons,
      warnings,
      publicSummary: null,
    };
  }
}

const SUPPORTIVE_CARE_HEURISTIC_RE =
  /\b(?:supportive\s+care|palliative|symptom\s+management|neuropathy|antiemetic|nausea|vomiting|fatigue|mucositis|neutropenia|febrile\s+neutropenia|pain\s+management|quality\s+of\s+life|survivorship|distress|cardiotoxicity|alopecia|lymphedema|drug\s+shortage|shortage)\b/i;

const CANCER_TAG_RULES: Array<{ tag: CancerTag; pattern: RegExp }> = [
  {
    tag: "Breast",
    pattern:
      /\b(?:breast|her2[\s-]*(?:positive|negative|low)|triple[\s-]+negative|tnbc|ductal\s+carcinoma|mammary)\b/i,
  },
  {
    tag: "Lung",
    pattern:
      /\b(?:lung|nsclc|sclc|non[\s-]+small[\s-]+cell|small[\s-]+cell|mesothelioma|pleural)\b/i,
  },
  {
    tag: "Colorectal & GI",
    pattern:
      /\b(?:colorectal|colon|rectal|gastric|stomach|esophageal|oesophageal|pancreatic|pancreas|hepatocellular|liver\s+cancer|biliary|cholangiocarcinoma|gastrointestinal|gi\s+cancer|anal\s+cancer)\b/i,
  },
  {
    tag: "Blood & Marrow",
    pattern:
      /\b(?:leukemia|leukaemia|lymphoma|myeloma|myelodysplastic|mds|aml|cll|cml|hodgkin|hematologic|haematologic|bone\s+marrow|stem\s+cell\s+transplant|myelofibrosis)\b/i,
  },
  {
    tag: "Prostate",
    pattern: /\b(?:prostate|prostatic|mcrpc|castration[\s-]+resistant)\b/i,
  },
  {
    tag: "Gynecologic",
    pattern:
      /\b(?:ovarian|ovary|endometrial|uterine|cervical|cervix|vulvar|vaginal|fallopian|gynecologic|gynaecologic)\b/i,
  },
  {
    tag: "Melanoma",
    pattern: /\b(?:melanoma|merkel\s+cell|cutaneous\s+squamous|basal\s+cell)\b/i,
  },
  {
    tag: "Kidney & Bladder",
    pattern: /\b(?:kidney|renal\s+cell|rcc|bladder|urothelial|ureteral)\b/i,
  },
  {
    tag: "Brain & CNS",
    pattern:
      /\b(?:brain\s+tumor|brain\s+cancer|glioblastoma|gbm|glioma|astrocytoma|meningioma|medulloblastoma|central\s+nervous\s+system|cns\s+tumor)\b/i,
  },
  {
    tag: "Head & Neck",
    pattern:
      /\b(?:head\s+and\s+neck|hnscc|nasopharyngeal|oropharyngeal|laryngeal|oral\s+cavity|thyroid|salivary\s+gland)\b/i,
  },
  {
    tag: "Sarcoma",
    pattern:
      /\b(?:sarcoma|gist|gastrointestinal\s+stromal|osteosarcoma|liposarcoma|leiomyosarcoma|rhabdomyosarcoma|ewing)\b/i,
  },
];

export function inferCancerTagHeuristic(
  title: string,
  sourceName = "",
  isSupportiveSource = false,
): { cancerTag: CancerTag; isSupportiveCare: boolean } {
  const combined = `${title} ${sourceName}`;
  const isSupportive = isSupportiveSource ||
    SUPPORTIVE_CARE_HEURISTIC_RE.test(combined);

  if (isSupportiveSource) {
    return { cancerTag: "Supportive Care", isSupportiveCare: true };
  }

  for (const rule of CANCER_TAG_RULES) {
    if (rule.pattern.test(combined)) {
      return { cancerTag: rule.tag, isSupportiveCare: isSupportive };
    }
  }

  if (isSupportive) {
    return { cancerTag: "Supportive Care", isSupportiveCare: true };
  }

  return { cancerTag: "Other & Multi-Cancer", isSupportiveCare: false };
}

function inferEvidenceStageHeuristic(
  title: string,
  isSupportiveCare: boolean,
): EvidenceStage {
  if (/\b(?:fda\s+(?:approves|approved|grants|approval)|accelerated\s+approval)\b/i.test(title)) {
    return "fda_approval";
  }
  if (/\bphase\s+(?:iii|3)\b/i.test(title)) return "phase_3_trial";
  if (/\bphase\s+(?:ii|2)\b/i.test(title)) return "phase_2_trial";
  if (/\bphase\s+(?:i|1)\b/i.test(title)) return "phase_1_trial";
  if (isSupportiveCare || /\bguideline|consensus|recommendation\b/i.test(title)) {
    return "supportive_care_guideline";
  }
  return "real_world_outcomes";
}

function inferJurisdictionHeuristic(externalUrl: string): Jurisdiction {
  try {
    const host = new URL(externalUrl).hostname.toLowerCase();
    if (host.endsWith("fda.gov") || host.endsWith("cancer.gov")) return "US_FDA";
    if (host.endsWith("ema.europa.eu")) return "EU_EMA";
    if (host.endsWith("gov.uk") || host.endsWith("nice.org.uk")) return "UK_MHRA";
    if (host.endsWith("canada.ca")) return "HEALTH_CANADA";
  } catch {
    // Fallback to GLOBAL_TRIAL
  }
  return "GLOBAL_TRIAL";
}

function buildDeterministicHeadline(rawTitle: string): string {
  const cleaned = sanitizeAsciiProse(rawTitle)
    .replace(/[.!?]+$/g, "")
    .replace(/\s*\.\s+/g, ": ")
    .trim();
  if (!cleaned) {
    return "Closed-access citation queued for manual editorial drafting";
  }
  const words = cleaned.split(/\s+/).filter(Boolean);
  if (words.length <= 24) return cleaned;
  return words.slice(0, 24).join(" ");
}

export function buildManualDraftQuarantineOutcome(
  candidate: Candidate,
  params: {
    resolvedSourceName: string;
    doi: string | null;
    pmid: string | null;
    nctIds: string[];
    preWarnings: string[];
  },
): VetOutcome {
  const joined = getJoinedSource(candidate);
  const isSupportiveSource = joined?.config?.is_supportive_care === true;
  const { cancerTag, isSupportiveCare } = inferCancerTagHeuristic(
    candidate.title ?? "",
    params.resolvedSourceName,
    isSupportiveSource,
  );
  const evidenceStage = inferEvidenceStageHeuristic(
    candidate.title ?? "",
    isSupportiveCare,
  );
  const jurisdiction = inferJurisdictionHeuristic(candidate.external_url);

  const primaryUrl = /^https:\/\//i.test(candidate.external_url)
    ? candidate.external_url
    : params.pmid
    ? `https://pubmed.ncbi.nlm.nih.gov/${encodeURIComponent(params.pmid)}/`
    : params.doi
    ? `https://doi.org/${encodeURIComponent(params.doi).replace(/%2F/g, "/")}`
    : candidate.external_url;

  const idTokens: string[] = [];
  if (params.pmid) idTokens.push(`PMID ${params.pmid}`);
  if (params.doi) idTokens.push(`DOI ${params.doi}`);
  if (params.nctIds.length > 0) {
    idTokens.push(`NCT ${params.nctIds.join(", ")}`);
  }

  const headline = buildDeterministicHeadline(candidate.title ?? "");
  const badge = `Manual Draft Required · ${cancerTag}`;
  const layer1 =
    "[Manual draft required] Closed-access citation held by the free-tier license guard. Review the linked primary publication and draft a plain-English summary with absolute efficacy metrics before rescuing to Pending Review.";
  const layer2 =
    "[Manual draft required] Summarize treatment delivery, plain-English mechanism, and common or serious side effects directly from the primary publication.";
  const studyContext =
    `Study context and limits: [Manual draft required] Source: ${params.resolvedSourceName}.${
      idTokens.length > 0 ? ` Identifiers: ${idTokens.join(" | ")}.` : ""
    } Verify study design, enrollment, primary endpoint, and limits directly from the linked publication.`;

  const groundingNote =
    `Closed-access source held by free-tier license guard (zero LLM cost). Review linked primary publication${
      idTokens.length > 0 ? ` (${idTokens.join(", ")})` : ""
    } and replace placeholder copy before rescuing to review.`;

  const output: ScienceEditorOutput = {
    headline,
    badge,
    layer1,
    layer2,
    study_context: studyContext,
    primary_source_url: primaryUrl,
    cancer_tag: cancerTag,
    evidence_stage: evidenceStage,
    jurisdiction,
    approval_pathway: "not_applicable",
    is_supportive_care: isSupportiveCare,
    evidence_stage_score: 0,
    human_relevance_score: 0,
    readability_score: 0,
    constructive_hope_score: 0,
    hard_fail_triggered: true,
    hard_fail_reasons: [FREE_TIER_MANUAL_DRAFT_REASON],
    reasoning:
      "Held deterministically at $0 LLM cost by free-tier zero-copyright-leakage guard (license_tier=restricted, LLM_PAID_ZERO_RETENTION=false, no public-domain ClinicalTrials.gov posted outcomes record >= 40 words). Draft manually in /admin from the linked primary publication.",
  };

  const draft: StoryDraft = {
    badge,
    headline,
    layer1,
    layer2,
    study_context: studyContext,
    primary_source_url: primaryUrl,
    cancer_tag: cancerTag,
    evidence_stage: evidenceStage,
    jurisdiction,
    approval_pathway: "not_applicable",
    is_supportive_care: isSupportiveCare,
  };

  return {
    candidateId: candidate.id,
    status: "quarantined_auto",
    ingestStatus: "vetted_fail",
    gatePassed: false,
    hardFailReasons: [FREE_TIER_MANUAL_DRAFT_REASON],
    validatorErrors: [],
    validatorWarnings: params.preWarnings,
    output,
    draft,
    editorGroundingNotes: groundingNote,
    licenseTier: "restricted",
    usedClinicalTrialsOnlyPrompt: false,
  };
}

export function extractPrimaryStudyTextForNct(
  title: string,
  rawText: string,
  externalUrl: string,
): string {
  const cleaned = stripNonPrimarySections(rawText);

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

export class LlmConfigError extends Error {
  readonly status: number;

  constructor(message: string, status = 404) {
    super(message);
    this.name = "LlmConfigError";
    this.status = status;
  }
}

export class LlmUpstreamError extends Error {
  readonly status: number | null;

  constructor(message: string, status: number | null = null) {
    super(message);
    this.name = "LlmUpstreamError";
    this.status = status;
  }
}

export class LlmTransientOutputError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "LlmTransientOutputError";
  }
}

export class LlmContentBlockError extends Error {
  readonly blockReason: string;

  constructor(message: string, blockReason = "SAFETY") {
    super(message);
    this.name = "LlmContentBlockError";
    this.blockReason = blockReason;
  }
}

function readNumericErrorStatus(err: unknown): number | null {
  if (err && typeof err === "object") {
    const rec = err as { status?: unknown; statusCode?: unknown; code?: unknown };
    for (const candidate of [rec.status, rec.statusCode, rec.code]) {
      if (typeof candidate === "number" && Number.isFinite(candidate)) {
        return candidate;
      }
    }
  }
  return null;
}

export function isLlmRateLimitError(err: unknown): boolean {
  if (err instanceof LlmRateLimitError) return true;
  if (readNumericErrorStatus(err) === 429) return true;
  const msg = err instanceof Error ? err.message : String(err);
  return (
    /\bRESOURCE_EXHAUSTED\b/i.test(msg) ||
    /\b(?:HTTP\s*429|status\s*(?:code\s*)?429|\(429\)|rate[-_\s]?limit(?:ed)?|too many requests)\b/i
      .test(msg)
  );
}

export function isLlmConfigError(err: unknown): boolean {
  if (err instanceof LlmConfigError) return true;
  const status = readNumericErrorStatus(err);
  if (status === 401 || status === 403 || status === 404) return true;
  const msg = err instanceof Error ? err.message : String(err);
  if (
    /\b(?:HTTP\s*(?:401|403|404)|status\s*(?:code\s*)?(?:401|403|404)|\((?:401|403|404)\))\b/i
      .test(msg)
  ) {
    return true;
  }
  return /\b(?:API_KEY_INVALID|PERMISSION_DENIED|UNAUTHENTICATED|NOT_FOUND)\b|models\/[^\s]+\s+is\s+not\s+found|model\s+not\s+found/i
    .test(msg);
}

export function isLlmUpstreamError(err: unknown): boolean {
  if (err instanceof LlmUpstreamError) return true;
  const status = readNumericErrorStatus(err);
  if (status !== null && status >= 500 && status <= 599) return true;
  if (err instanceof Error && (err.name === "TimeoutError" || err.name === "AbortError")) {
    return true;
  }
  const msg = err instanceof Error ? err.message : String(err);
  return (
    /\b(?:HTTP\s*50[0-9]|status\s*(?:code\s*)?50[0-9]|\(50[0-9]\))\b/i.test(msg) ||
    /\b(?:UNAVAILABLE|DEADLINE_EXCEEDED|INTERNAL|ECONNRESET|ETIMEDOUT|EAI_AGAIN|ENOTFOUND|network\s+error|fetch\s+failed|timed\s*out|service\s+unavailable|bad\s+gateway)\b/i
      .test(msg)
  );
}

export function isLlmTransientOutputError(err: unknown): boolean {
  if (err instanceof LlmTransientOutputError) return true;
  if (err instanceof SyntaxError) return true;
  const msg = err instanceof Error ? err.message : String(err);
  return (
    /\b(?:finishReason=(?:MAX_TOKENS|LENGTH|OTHER|STOP_SEQUENCE|UNSPECIFIED)|finish_reason=(?:length|content_filter)|Unexpected\s+token|JSON|non-thought\s+JSON|no\s+message\s+content|Invalid\s+science\s+editor)\b/i
      .test(msg) ||
    /returned no candidates \(retryable\)(?!: blockReason=)/i.test(msg)
  );
}

export function isLlmContentBlockError(err: unknown): boolean {
  if (err instanceof LlmContentBlockError) return true;
  const msg = err instanceof Error ? err.message : String(err);
  return /\b(?:blockReason=|finishReason=(?:SAFETY|RECITATION|PROHIBITED_CONTENT|BLOCKLIST|SPII|IMAGE_SAFETY))\b/i
    .test(msg);
}

export type ClassifiedLlmErrorKind =
  | "rate_limit"
  | "config_error"
  | "upstream_error"
  | "transient_output"
  | "candidate_block";

export function classifyModelError(err: unknown): ClassifiedLlmErrorKind {
  if (isLlmRateLimitError(err)) return "rate_limit";
  if (isLlmConfigError(err)) return "config_error";
  if (isLlmContentBlockError(err)) return "candidate_block";
  if (isLlmUpstreamError(err)) return "upstream_error";
  if (isLlmTransientOutputError(err)) return "transient_output";
  return "candidate_block";
}

const PERMANENT_CONTENT_FINISH_REASONS = new Set([
  "SAFETY",
  "RECITATION",
  "PROHIBITED_CONTENT",
  "BLOCKLIST",
  "SPII",
  "IMAGE_SAFETY",
]);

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

  const retryDelayMs = fetchImpl === fetch ? 2000 : 0;
  let rawText = "";
  for (let attempt = 0; attempt < 2; attempt += 1) {
    let res: Response;
    try {
      res = await fetchImpl(targetUrl, {
        method: "POST",
        headers,
        body: JSON.stringify(requestBody),
        signal: AbortSignal.timeout(30000),
      });
    } catch (networkErr) {
      if (attempt === 0) {
        if (retryDelayMs > 0) {
          await new Promise<void>((r) => setTimeout(r, retryDelayMs));
        }
        continue;
      }
      const msg = networkErr instanceof Error
        ? networkErr.message
        : String(networkErr);
      throw new LlmUpstreamError(`LLM network/timeout error: ${msg}`);
    }

    if (
      !res.ok &&
      attempt === 0 &&
      (res.status === 502 || res.status === 503 || res.status === 504)
    ) {
      await res.body?.cancel?.().catch(() => {});
      if (retryDelayMs > 0) {
        await new Promise<void>((r) => setTimeout(r, retryDelayMs));
      }
      continue;
    }

    rawText = await res.text();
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
      if (
        res.status === 401 ||
        res.status === 403 ||
        res.status === 404 ||
        (res.status === 400 &&
          /\b(?:API_KEY_INVALID|NOT_FOUND|PERMISSION_DENIED|UNAUTHENTICATED)\b|model/i
            .test(rawText))
      ) {
        throw new LlmConfigError(
          `LLM config/model error (${res.status}): ${snippet}`,
          res.status,
        );
      }
      if (
        res.status >= 500 ||
        /\b(?:UNAVAILABLE|DEADLINE_EXCEEDED|INTERNAL)\b/i.test(rawText)
      ) {
        throw new LlmUpstreamError(
          `LLM upstream error (${res.status}): ${snippet}`,
          res.status,
        );
      }
      throw new LlmConfigError(
        `LLM request rejected (${res.status}): ${snippet}`,
        res.status,
      );
    }
    break;
  }

  let payload: {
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
  try {
    payload = JSON.parse(rawText);
  } catch (parseErr) {
    const msg = parseErr instanceof Error ? parseErr.message : String(parseErr);
    throw new LlmTransientOutputError(
      `LLM outer JSON parse error: ${msg}`,
    );
  }

  let jsonContent: unknown = payload;
  if (isGeminiEndpoint || Array.isArray(payload.candidates)) {
    const candidate = payload.candidates?.[0];
    if (!candidate) {
      const blockReason = payload.promptFeedback?.blockReason;
      if (blockReason) {
        throw new LlmContentBlockError(
          `Gemini blocked candidate: blockReason=${blockReason}`,
          blockReason,
        );
      }
      throw new LlmTransientOutputError(
        "Gemini returned no candidates (retryable)",
      );
    }
    const finishReason = candidate.finishReason ?? "MISSING";
    if (finishReason !== "STOP") {
      if (PERMANENT_CONTENT_FINISH_REASONS.has(finishReason)) {
        throw new LlmContentBlockError(
          `Gemini candidate blocked: finishReason=${finishReason}`,
          finishReason,
        );
      }
      throw new LlmTransientOutputError(
        `Gemini candidate did not finish cleanly (retryable): finishReason=${finishReason}`,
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
      throw new LlmTransientOutputError(
        "Gemini candidate contained no non-thought JSON text part (retryable).",
      );
    }
    try {
      jsonContent = JSON.parse(textPart.text);
    } catch (innerErr) {
      const msg = innerErr instanceof Error ? innerErr.message : String(innerErr);
      throw new LlmTransientOutputError(`Gemini output JSON parse error: ${msg}`);
    }
  } else if (Array.isArray(payload.choices)) {
    const choice = payload.choices[0];
    if (choice?.finish_reason && choice.finish_reason !== "stop") {
      if (choice.finish_reason === "content_filter") {
        throw new LlmContentBlockError(
          `LLM choice blocked: finish_reason=${choice.finish_reason}`,
          choice.finish_reason,
        );
      }
      throw new LlmTransientOutputError(
        `LLM choice did not finish cleanly (retryable): finish_reason=${choice.finish_reason}`,
      );
    }
    if (!choice?.message?.content) {
      throw new LlmTransientOutputError(
        "LLM response contained no message content (retryable).",
      );
    }
    try {
      jsonContent = JSON.parse(choice.message.content);
    } catch (innerErr) {
      const msg = innerErr instanceof Error ? innerErr.message : String(innerErr);
      throw new LlmTransientOutputError(`LLM output JSON parse error: ${msg}`);
    }
  }

  try {
    return parseScienceEditorOutput(jsonContent);
  } catch (schemaErr) {
    const msg = schemaErr instanceof Error
      ? schemaErr.message
      : String(schemaErr);
    throw new LlmTransientOutputError(msg);
  }
}

export interface VetDependencies {
  callModel: ModelCaller;
  fetchImpl?: FetchLike;
  skipExternalIntegrityChecks?: boolean;
  llmPaidZeroRetention?: boolean;
}

function normalizeLlmProseField(value: string): string {
  return value
    .replace(/\u00A0/g, " ")
    .replace(/[\u2018\u2019\u2032]/g, "'")
    .replace(/[\u201C\u201D\u2033]/g, '"')
    .replace(/\s*\u2014\s*/g, " - ")
    .replace(/[\u2013\u2212]/g, "-")
    .replace(/([.?])!+/g, "$1")
    .replace(/!+([.?])/g, "$1")
    .replace(/!+/g, ".")
    .replace(/[ \t]{2,}/g, " ")
    .trim();
}

export function formatDeterministicAuditNote(
  output: ScienceEditorOutput,
  det: DeterministicEvaluationResult,
): string | null {
  const parts: string[] = [];
  if (det.evidenceStage !== output.evidence_stage) {
    parts.push(`stage ${output.evidence_stage} -> ${det.evidenceStage}`);
  }
  if (det.compositeScore < det.modelSelfScores.composite_score) {
    const subClamps: string[] = [];
    if (det.evidenceStageScore < det.modelSelfScores.evidence_stage_score) {
      subClamps.push(
        `evidence ${det.modelSelfScores.evidence_stage_score} -> ${det.evidenceStageScore}`,
      );
    }
    if (det.humanRelevanceScore < det.modelSelfScores.human_relevance_score) {
      subClamps.push(
        `relevance ${det.modelSelfScores.human_relevance_score} -> ${det.humanRelevanceScore}`,
      );
    }
    if (det.readabilityScore < det.modelSelfScores.readability_score) {
      subClamps.push(
        `readability ${det.modelSelfScores.readability_score} -> ${det.readabilityScore}`,
      );
    }
    if (det.constructiveHopeScore < det.modelSelfScores.constructive_hope_score) {
      const hopeCapReason = det.warnings.find((w) =>
        w === "marginal_surrogate_magnitude_cap" ||
        w === "early_small_cohort_hope_cap"
      );
      subClamps.push(
        `hope ${det.modelSelfScores.constructive_hope_score} -> ${det.constructiveHopeScore}${
          hopeCapReason ? `: ${hopeCapReason}` : ""
        }`,
      );
    }
    parts.push(
      subClamps.length > 0
        ? `scores clamped ${det.modelSelfScores.composite_score} -> ${det.compositeScore} (${
          subClamps.join(", ")
        })`
        : `scores clamped ${det.modelSelfScores.composite_score} -> ${det.compositeScore}`,
    );
  }
  const detHardFails = det.hardFailReasons.filter((r) =>
    r.startsWith("deterministic:")
  );
  if (detHardFails.length > 0) {
    parts.push(`hard-fail ${detHardFails.join(", ")}`);
  }
  return parts.length > 0
    ? `[Deterministic audit: ${parts.join("; ")}]`
    : null;
}

export function normalizeLlmDraftTypography(
  output: ScienceEditorOutput,
): ScienceEditorOutput {
  return {
    ...output,
    headline: normalizeLlmProseField(output.headline),
    badge: normalizeLlmProseField(output.badge),
    layer1: normalizeLlmProseField(output.layer1),
    layer2: normalizeLlmProseField(output.layer2),
    study_context: normalizeLlmProseField(output.study_context),
  };
}

export async function vetCandidate(
  candidate: Candidate,
  depsOrCaller: VetDependencies | ModelCaller,
): Promise<VetOutcome> {
  const deps: VetDependencies = typeof depsOrCaller === "function"
    ? { callModel: depsOrCaller, skipExternalIntegrityChecks: true }
    : depsOrCaller;
  const fetchImpl = deps.fetchImpl ?? fetch;
  const licenseTier = resolveCandidateLicenseTier(candidate);
  const paidZeroRetention = isLlmPaidZeroRetentionEnabled(
    deps.llmPaidZeroRetention,
  );
  const isRestrictedFreeTier = !paidZeroRetention &&
    licenseTier === "restricted";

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
  const ctPublicSummaries: ClinicalTrialPublicSummary[] = [];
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
        if (isRestrictedFreeTier) {
          const trial = await fetchClinicalTrialStudyAndIntegrity(
            nctId,
            fetchImpl,
          );
          preWarnings.push(...trial.warnings);
          if (trial.overallStatus && !trialStatus) {
            trialStatus = trial.overallStatus;
          }
          registeredOutcomes.push(...trial.primaryOutcomes);
          if (trial.compromised) {
            preHardFailReasons.push(...trial.reasons);
          } else if (
            trial.publicSummary &&
            trial.publicSummary.hasPostedOutcomes &&
            trial.publicSummary.substantiveWordCount >= MIN_CT_GOV_PUBLIC_WORDS
          ) {
            ctPublicSummaries.push(trial.publicSummary);
          }
        } else {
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
      licenseTier,
      usedClinicalTrialsOnlyPrompt: false,
    };
  }

  const resolvedSourceName = resolveSourceName(candidate);
  const resolvedPublishedAt =
    candidate.source_published_at ?? candidate.fetched_at ?? null;

  let promptRawText = clipRawTextForPrompt(candidate.raw_text);
  let groundingRawText = stripPromptTruncationMarker(promptRawText);
  let editorGroundingNotes: string | null = null;
  let usedClinicalTrialsOnlyPrompt = false;

  if (isRestrictedFreeTier) {
    if (ctPublicSummaries.length === 0) {
      return buildManualDraftQuarantineOutcome(candidate, {
        resolvedSourceName,
        doi,
        pmid,
        nctIds: [...nctSet],
        preWarnings,
      });
    }

    const idParts: string[] = [];
    if (pmid) idParts.push(`PMID: ${pmid}`);
    if (doi) idParts.push(`DOI: ${doi}`);
    if (nctSet.size > 0) idParts.push(`NCT: ${[...nctSet].join(", ")}`);

    const ctOnlyBody = [
      "Bibliographic metadata (publisher abstract withheld by free-tier license guard):",
      `Title: ${sanitizeAsciiProse(candidate.title ?? "")}`,
      `Journal / Source: ${resolvedSourceName}`,
      `Published: ${resolvedPublishedAt ?? "unknown"}`,
      idParts.length > 0 ? `Identifiers: ${idParts.join(" | ")}` : "",
      "",
      "Public-domain ClinicalTrials.gov v2 trial record and posted outcomes:",
      ...ctPublicSummaries.map((s) => s.text),
    ].filter((line) => line !== undefined).join("\n");

    promptRawText = clipRawTextForPrompt(ctOnlyBody);
    groundingRawText = stripPromptTruncationMarker(promptRawText);
    editorGroundingNotes = FREE_TIER_CT_GOV_GROUNDING_NOTE;
    usedClinicalTrialsOnlyPrompt = true;
  }

  const promptInput: CandidatePromptInput = {
    title: candidate.title ?? "",
    source_name: resolvedSourceName,
    source_url: candidate.external_url,
    published_at: resolvedPublishedAt,
    raw_text: promptRawText,
    registered_primary_outcomes: registeredOutcomes,
    trial_status: trialStatus,
  };

  const rawOutput = await deps.callModel(candidate, promptInput);
  const output = normalizeLlmDraftTypography(rawOutput);

  const rawStageHint = getJoinedSource(candidate)?.config?.evidence_stage_hint;
  const evidenceStageHint = typeof rawStageHint === "string" &&
      (EVIDENCE_STAGES as readonly string[]).includes(rawStageHint)
    ? rawStageHint as EvidenceStage
    : null;

  const det = evaluateCandidateDeterministically({
    title: candidate.title ?? "",
    rawText: groundingRawText,
    externalUrl: candidate.external_url,
    modelOutput: output,
    evidenceStageHint,
    registeredPrimaryOutcomes: registeredOutcomes,
  });

  const scoredOutput: ScienceEditorOutput = {
    ...output,
    evidence_stage: det.evidenceStage,
    evidence_stage_score: det.evidenceStageScore,
    human_relevance_score: det.humanRelevanceScore,
    readability_score: det.readabilityScore,
    constructive_hope_score: det.constructiveHopeScore,
    hard_fail_triggered: det.hardFailTriggered,
    hard_fail_reasons: det.hardFailReasons,
  };

  const gatePassed = passesEditorialGate(scoredOutput);

  const validation = validateDraft(scoredOutput, {
    title: candidate.title,
    raw_text: groundingRawText,
    external_url: candidate.external_url,
    published_at: resolvedPublishedAt,
    registered_primary_outcomes: registeredOutcomes,
  });

  const detAuditSuffix = formatDeterministicAuditNote(output, det);
  const validatorDefectSuffix = validation.errors.length > 0
    ? `[Post-validator defects: ${validation.errors.join("; ")}]`
    : null;
  const auditSuffixes = [detAuditSuffix, validatorDefectSuffix].filter(
    (s): s is string => typeof s === "string" && s.length > 0,
  );
  const combinedReasoning = auditSuffixes.length > 0
    ? [scoredOutput.reasoning, ...auditSuffixes].filter(Boolean).join(" ")
    : scoredOutput.reasoning;

  const outputWithReasoning: ScienceEditorOutput = auditSuffixes.length > 0
    ? {
      ...scoredOutput,
      reasoning: combinedReasoning,
    }
    : scoredOutput;

  const combinedWarnings = [
    ...preWarnings,
    ...det.warnings,
    ...validation.warnings,
  ];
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
    editorGroundingNotes,
    licenseTier,
    usedClinicalTrialsOnlyPrompt,
    publicGroundingCorpus: usedClinicalTrialsOnlyPrompt ? groundingRawText : null,
    ...(registeredOutcomes.length > 0
      ? { registeredPrimaryOutcomes: registeredOutcomes }
      : {}),
    codeScores: det.codeScores,
    modelSelfScores: det.modelSelfScores,
  };
}

const GUIDELINE_FRESHNESS_RE =
  /\b(?:guideline|guidelines|practice\s+guideline|consensus\s+statement|cochrane\s+(?:review|database)|systematic\s+review)\b/i;

export function checkCandidateFreshnessForVet(
  candidate: Pick<Candidate, "title" | "raw_text" | "external_url" | "source_published_at" | "fetched_at">,
  now: Date,
): { fresh: boolean; reason: string | null } {
  const rawDate = candidate.source_published_at ?? candidate.fetched_at ?? null;
  if (!rawDate) {
    return { fresh: true, reason: null };
  }
  const parsed = new Date(rawDate);
  if (Number.isNaN(parsed.getTime())) {
    return { fresh: false, reason: "missing_or_invalid_published_date" };
  }
  const ageDays = (now.getTime() - parsed.getTime()) / 86_400_000;
  if (ageDays < -60) {
    return { fresh: false, reason: "invalid_future_published_date" };
  }
  const isGuideline = GUIDELINE_FRESHNESS_RE.test(
    `${candidate.title ?? ""} ${candidate.raw_text ?? ""}`,
  );
  const maxAgeDays = isGuideline ? 90 : 30;
  if (ageDays > maxAgeDays) {
    return {
      fresh: false,
      reason: isGuideline ? "stale_guideline_over_90d" : "stale_item_over_30d",
    };
  }
  return { fresh: true, reason: null };
}

export interface VetHandlerDeps {
  cronSecret?: string | null;
  supabase?: SupabaseAdminClient;
  fetchImpl?: FetchLike;
  callModel?: ModelCaller;
  llmConfig?: LlmConfig | null;
  skipExternalIntegrityChecks?: boolean;
  llmPaidZeroRetention?: boolean;
  now?: Date;
  paceDelayMs?: number;
  sleepImpl?: (ms: number) => Promise<void>;
  maxWallClockMs?: number;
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
  const envPace = Number(readEnv("LLM_PACE_DELAY_MS"));
  if (Number.isFinite(envPace) && envPace >= 0) {
    return envPace;
  }
  return DEFAULT_LLM_PACE_DELAY_MS;
}

export async function handleRequest(
  req: Request,
  deps: VetHandlerDeps = {},
): Promise<Response> {
  const startedAtMs = Date.now();
  const auth = verifyCronRequest(req, deps.cronSecret);
  if (!auth.ok) return auth.response;

  const body = (await req.json().catch(() => ({}))) as {
    batchSize?: number;
    batch_size?: number;
    dry_run?: boolean;
    requeue_vet_failed?: boolean;
    requeue_max_age_days?: number;
  };
  const defaultBatchSize = DEFAULT_BATCH_SIZE;
  const requestedBatchSize = body.batch_size ?? body.batchSize ??
    defaultBatchSize;
  const batchSize = Math.min(
    Math.max(Number(requestedBatchSize) || defaultBatchSize, 1),
    MAX_CANDIDATES_PER_RUN,
  );
  const dryRun = body.dry_run === true;
  const now = deps.now ?? new Date();
  const maxWallClockMs = deps.maxWallClockMs ?? MAX_VET_WALL_CLOCK_MS;
  const paidZeroRetention = isLlmPaidZeroRetentionEnabled(
    deps.llmPaidZeroRetention,
  );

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

  const maybeRpc = (
    supabase as unknown as {
      rpc?: (
        fn: string,
        args?: Record<string, unknown>,
      ) => Promise<unknown>;
    }
  ).rpc;

  const invokeOptionalRpc = async (
    fnName: string,
    args: Record<string, unknown>,
  ): Promise<{ invoked: boolean; data: unknown }> => {
    try {
      if (typeof maybeRpc === "function") {
        const data = await maybeRpc.call(supabase, fnName, args);
        return { invoked: true, data };
      }
      if (!deps.supabase) {
        const supaUrl = readEnv("SUPABASE_URL");
        const serviceKey = readEnv("SUPABASE_SERVICE_ROLE_KEY");
        if (supaUrl && serviceKey) {
          const rpcFetch = deps.fetchImpl ?? fetch;
          const rpcRes = await rpcFetch(
            `${supaUrl.replace(/\/+$/, "")}/rest/v1/rpc/${fnName}`,
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                apikey: serviceKey,
                Authorization: `Bearer ${serviceKey}`,
              },
              body: JSON.stringify(args),
              signal: AbortSignal.timeout(15000),
            },
          );
          if (rpcRes.ok) {
            const data = await rpcRes.json().catch(() => null);
            return { invoked: true, data };
          }
          await rpcRes.body?.cancel?.().catch(() => {});
        }
      }
    } catch {
      // Non-fatal if helper RPC is not present yet.
    }
    return { invoked: false, data: null };
  };

  let requeuedVetFailed = 0;
  if (body.requeue_vet_failed === true && !dryRun) {
    const maxAgeDays = Math.min(
      Math.max(Number(body.requeue_max_age_days) || 30, 1),
      90,
    );
    const rpcRes = await invokeOptionalRpc("requeue_vet_failed_candidates", {
      p_max_age_days: maxAgeDays,
    });
    if (rpcRes.invoked && typeof rpcRes.data === "number") {
      requeuedVetFailed = rpcRes.data;
    } else if (!rpcRes.invoked) {
      const cutoffIso = new Date(now.getTime() - maxAgeDays * 86_400_000)
        .toISOString();
      const encodedCutoff = encodeURIComponent(cutoffIso);
      const updated = await supabase.update<{ id: string }>(
        "raw_candidates",
        `and=(or(status.eq.vet_failed,ingest_status.eq.vet_failed,and(ingest_status.eq.vetted_fail,vet_attempts.gte.${MAX_VET_ATTEMPTS})),or(source_published_at.gte.${encodedCutoff},and(source_published_at.is.null,fetched_at.gte.${encodedCutoff})))`,
        {
          ingest_status: "pending_vet",
          status: "quarantined_auto",
          vet_attempts: 0,
          last_vet_error: null,
        },
      ).catch(() => []);
      requeuedVetFailed = Array.isArray(updated) ? updated.length : 0;
    }
  }

  let bulkExpiredStale = 0;
  if (!dryRun) {
    const staleSweep = await invokeOptionalRpc(
      "expire_stale_pending_candidates",
      { p_now: now.toISOString() },
    );
    if (staleSweep.invoked && typeof staleSweep.data === "number") {
      bulkExpiredStale = staleSweep.data;
    }
  }

  class LlmBatchBudgetReachedError extends Error {
    constructor() {
      super("LLM batch budget reached");
      this.name = "LlmBatchBudgetReachedError";
    }
  }

  const paceDelayMs = resolvePaceDelayMs(deps);
  const sleepImpl = deps.sleepImpl ??
    ((ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)));
  let llmCallsAttempted = 0;
  const pacedModelCaller: ModelCaller = async (candidate, promptInput) => {
    if (llmCallsAttempted >= batchSize) {
      throw new LlmBatchBudgetReachedError();
    }
    if (llmCallsAttempted > 0 && paceDelayMs > 0) {
      await sleepImpl(paceDelayMs);
    }
    llmCallsAttempted += 1;
    return await modelCaller(candidate, promptInput);
  };

  // Query newest candidates first so current news is never stranded behind older
  // backlog, then prioritize in memory: public_domain -> open_access -> restricted.
  const fetchWindow = Math.min(Math.max(batchSize * 15, 150), 250);
  const rawCandidates = await supabase.select<Candidate>(
    "raw_candidates",
    `select=id,source_id,title,external_url,raw_text,fetched_at,source_published_at,extracted_ids,license_tier,raw_text_purge_after,vet_attempts,ingest_status,status,sources(name,config)&ingest_status=eq.pending_vet&vet_attempts=lt.${MAX_VET_ATTEMPTS}&order=source_published_at.desc.nullslast,fetched_at.desc&limit=${fetchWindow}`,
  );
  const candidates = prioritizeCandidatesByLicenseTier(rawCandidates);
  const maxTotalProcessed = Math.min(
    Math.max(batchSize * 6, 60),
    MAX_DETERMINISTIC_PER_RUN,
  );

  const results: Array<{
    candidateId: string;
    status: string;
    ingestStatus: string;
    errors: string[];
  }> = [];
  let totalProcessed = 0;
  let rateLimited = false;
  let configError: string | null = null;
  let wallClockReached = false;
  let consecutiveUpstreamErrors = 0;

  for (const candidate of candidates) {
    if (totalProcessed >= maxTotalProcessed) {
      break;
    }
    if (Date.now() - startedAtMs >= maxWallClockMs) {
      wallClockReached = true;
      break;
    }

    const freshness = checkCandidateFreshnessForVet(candidate, now);
    if (!freshness.fresh && freshness.reason) {
      if (!dryRun) {
        await supabase.update(
          "raw_candidates",
          `id=eq.${encodeURIComponent(candidate.id)}`,
          {
            ingest_status: "rejected_prefilter",
            status: "quarantined_auto",
            last_vet_error: `expired_before_vet:${freshness.reason}`,
          },
        ).catch(() => {});
      }
      results.push({
        candidateId: candidate.id,
        status: "expired_stale",
        ingestStatus: "rejected_prefilter",
        errors: [freshness.reason],
      });
      totalProcessed += 1;
      continue;
    }

    const candidateTier = resolveCandidateLicenseTier(candidate);
    if (llmCallsAttempted >= batchSize) {
      if (paidZeroRetention) {
        break;
      }
      if (candidateTier !== "restricted") {
        continue;
      }
    }

    try {
      const outcome = await vetCandidate(candidate, {
        callModel: pacedModelCaller,
        fetchImpl: deps.fetchImpl,
        skipExternalIntegrityChecks: deps.skipExternalIntegrityChecks,
        llmPaidZeroRetention: paidZeroRetention,
      });
      consecutiveUpstreamErrors = 0;

      const resolvedSourceName = resolveSourceName(candidate);
      const resolvedPublishedAt =
        candidate.source_published_at ?? candidate.fetched_at ?? null;

      if (!dryRun) {
        let storyId: string | null = null;
        const storyPrimaryUrl = outcome.draft?.primary_source_url ??
          outcome.output?.primary_source_url ??
          candidate.external_url;
        const shouldUpsertStory = Boolean(
          outcome.output &&
            /^https:\/\//i.test(storyPrimaryUrl) &&
            (outcome.status === "in_review" ||
              (outcome.gatePassed === true &&
                !outcome.hardFailReasons.includes(
                  FREE_TIER_MANUAL_DRAFT_REASON,
                ))),
        );
        if (shouldUpsertStory && outcome.output) {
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
              primary_source_url: storyPrimaryUrl,
              evidence_stage: outcome.output.evidence_stage,
              status: outcome.status,
              source_name: resolvedSourceName,
              source_published_at: resolvedPublishedAt,
              jurisdiction: outcome.output.jurisdiction,
              approval_pathway: outcome.output.approval_pathway,
              is_supportive_care: outcome.output.is_supportive_care,
              retraction_status: "clear",
              ...(outcome.editorGroundingNotes
                ? { editor_grounding_notes: outcome.editorGroundingNotes }
                : {}),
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
              ? {
                ...out,
                ...(outcome.modelSelfScores
                  ? { model_self_scores: outcome.modelSelfScores }
                  : {}),
                ...(outcome.codeScores
                  ? { code_scores: outcome.codeScores }
                  : {}),
                ...(outcome.usedClinicalTrialsOnlyPrompt &&
                    outcome.publicGroundingCorpus
                  ? { ct_gov_grounding_text: outcome.publicGroundingCorpus }
                  : {}),
                ...(outcome.registeredPrimaryOutcomes &&
                    outcome.registeredPrimaryOutcomes.length > 0
                  ? {
                    registered_primary_outcomes:
                      outcome.registeredPrimaryOutcomes,
                  }
                  : {}),
              }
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
      totalProcessed += 1;
    } catch (err) {
      if (err instanceof LlmBatchBudgetReachedError) {
        continue;
      }

      const errorMessage = err instanceof Error ? err.message : String(err);
      const errorKind = classifyModelError(err);

      if (errorKind === "rate_limit") {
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

      if (errorKind === "config_error") {
        // Model 404 / auth error is systemic: burn zero candidate strikes and fail HTTP 502.
        configError = errorMessage;
        results.push({
          candidateId: candidate.id,
          status: "llm_config_error",
          ingestStatus: "pending_vet",
          errors: [errorMessage],
        });
        break;
      }

      if (errorKind === "upstream_error") {
        consecutiveUpstreamErrors += 1;
        if (!dryRun) {
          await supabase.update(
            "raw_candidates",
            `id=eq.${encodeURIComponent(candidate.id)}`,
            {
              last_vet_error: `deferred_upstream:${errorMessage.slice(0, 950)}`,
            },
          ).catch(() => {});
        }
        results.push({
          candidateId: candidate.id,
          status: "upstream_error_deferred",
          ingestStatus: "pending_vet",
          errors: [errorMessage],
        });
        if (consecutiveUpstreamErrors >= 2) {
          break;
        }
        continue;
      }

      if (errorKind === "transient_output") {
        consecutiveUpstreamErrors = 0;
        if (!dryRun) {
          await supabase.update(
            "raw_candidates",
            `id=eq.${encodeURIComponent(candidate.id)}`,
            {
              last_vet_error: `deferred_output:${errorMessage.slice(0, 950)}`,
            },
          ).catch(() => {});
        }
        results.push({
          candidateId: candidate.id,
          status: "transient_output_deferred",
          ingestStatus: "pending_vet",
          errors: [errorMessage],
        });
        totalProcessed += 1;
        continue;
      }

      // Only candidate-specific blocks (SAFETY / RECITATION / etc.) consume a strike.
      consecutiveUpstreamErrors = 0;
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
      totalProcessed += 1;
    }
  }

  let purgedExpiredTexts = false;
  if (!dryRun) {
    const purgeRes = await invokeOptionalRpc(
      "purge_expired_raw_candidate_texts",
      {},
    );
    purgedExpiredTexts = purgeRes.invoked;
  }

  const rateLimitedDeferred = results.filter(
    (r) => r.status === "rate_limited_429_deferred",
  ).length;
  const upstreamDeferred = results.filter(
    (r) => r.status === "upstream_error_deferred",
  ).length;
  const transientOutputDeferred = results.filter(
    (r) => r.status === "transient_output_deferred",
  ).length;
  const expiredStale = results.filter(
    (r) => r.status === "expired_stale",
  ).length;
  const processedCount = results.filter(
    (r) =>
      r.status !== "rate_limited_429_deferred" &&
      r.status !== "llm_config_error" &&
      r.status !== "upstream_error_deferred" &&
      r.status !== "transient_output_deferred",
  ).length;

  const responseStatus = configError
    ? "llm_config_error"
    : rateLimited
    ? "rate_limited_429_deferred"
    : upstreamDeferred > 0
    ? "upstream_error_deferred"
    : wallClockReached
    ? "wall_clock_partial"
    : "ok";

  return jsonResponse({
    status: responseStatus,
    ...(configError ? { error: configError } : {}),
    dryRun,
    processed: processedCount,
    inReview: results.filter((r) => r.status === "in_review").length,
    quarantined: results.filter((r) => r.status === "quarantined_auto").length,
    expiredStale: expiredStale + bulkExpiredStale,
    vetFailed: results.filter((r) => r.status === "vet_failed").length,
    requeuedVetFailed,
    rateLimitedDeferred,
    upstreamDeferred,
    transientOutputDeferred,
    wallClockReached,
    ...((rateLimited || configError || upstreamDeferred > 0)
      ? {
        deferredRemaining: Math.max(0, candidates.length - results.length),
      }
      : {}),
    purgedExpiredTexts,
    results,
  }, configError ? 502 : 200);
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
