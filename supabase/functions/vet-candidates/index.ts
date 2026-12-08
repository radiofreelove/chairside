// Chairside candidate vetting Edge Function.
//
// Protected by constant-time X-Chairside-Cron-Secret authentication (POST only).
// Processes bounded batches of raw_candidates with ingest_status = 'pending_vet':
// 1. Runs Crossref retraction / expression-of-concern check on DOI.
// 2. Resolves PMID -> NCT via Europe PMC Annotations if needed, then queries
//    ClinicalTrials.gov v2 (auto-quarantines TERMINATED / WITHDRAWN and injects
//    registered primaryOutcomes into the prompt to prevent negative-endpoint spin).
// 3. Calls configurable LLM_API_URL / LLM_API_KEY / LLM_MODEL structured JSON
//    endpoint with SCIENCE_EDITOR_SYSTEM_PROMPT & SCIENCE_EDITOR_JSON_SCHEMA.
// 4. Evaluates passesEditorialGate and validateDraft (against title + raw_text).
// 5. Persists stories (in_review or quarantined_auto) + curation_audit_logs
//    and updates raw_candidates.ingest_status ('vetted_pass' or 'vetted_fail').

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
  type StoryDraft,
  validateDraft,
} from "../_shared/post_validator.ts";
import {
  createSupabaseAdminClient,
  type FetchLike,
  getSupabaseConfigFromEnv,
  type SupabaseAdminClient,
} from "../_shared/supabase_client.ts";

export interface Candidate {
  id: string;
  title?: string;
  external_url: string;
  raw_text: string;
  source_name?: string;
  fetched_at?: string;
  extracted_ids?: Partial<ExtractedStudyIds> | null;
}

export interface IntegrityCheckResult {
  compromised: boolean;
  reasons: string[];
  warnings: string[];
}

export interface ClinicalTrialCheckResult extends IntegrityCheckResult {
  nctId: string;
  overallStatus: string | null;
  primaryOutcomes: string[];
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

const COMPROMISED_UPDATE_TYPE_RE =
  /retract|withdraw|expression.?of.?concern|removal/i;

export async function checkCrossrefIntegrity(
  doi: string,
  fetchImpl: FetchLike = fetch,
): Promise<IntegrityCheckResult> {
  const warnings: string[] = [];
  const reasons: string[] = [];
  try {
    const res = await fetchImpl(
      `https://api.crossref.org/works/${encodeURIComponent(doi)}`,
      {
        method: "GET",
        headers: {
          Accept: "application/json",
          "User-Agent": "ChairsideVet/1.0 (+https://readchairside.com)",
        },
        signal: AbortSignal.timeout(15000),
      },
    );
    if (res.status === 404) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`crossref_doi_not_found:${doi}`);
      return { compromised: false, reasons, warnings };
    }
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`crossref_http_${res.status}:${doi}`);
      return { compromised: false, reasons, warnings };
    }

    const data = (await res.json()) as {
      message?: {
        "updated-by"?: Array<{ type?: string; label?: string; DOI?: string }>;
        "update-to"?: Array<{ type?: string; label?: string; DOI?: string }>;
      };
    };

    const updates = [
      ...(data.message?.["updated-by"] ?? []),
      ...(data.message?.["update-to"] ?? []),
    ];
    for (const item of updates) {
      const updateType = `${item.type ?? ""} ${item.label ?? ""}`.trim();
      if (COMPROMISED_UPDATE_TYPE_RE.test(updateType)) {
        reasons.push(
          `crossref_${(item.type ?? "compromised").toLowerCase().replace(/\s+/g, "_")}:${item.DOI ?? doi}`,
        );
      }
    }

    return {
      compromised: reasons.length > 0,
      reasons,
      warnings,
    };
  } catch (err) {
    warnings.push(
      `crossref_lookup_failed:${err instanceof Error ? err.message : String(err)}`,
    );
    return { compromised: false, reasons, warnings };
  }
}

export async function resolveNctIdsFromPmid(
  pmid: string,
  fetchImpl: FetchLike = fetch,
): Promise<string[]> {
  try {
    const url =
      `https://www.ebi.ac.uk/europepmc/annotations_api/annotationsByArticleIds?articleIds=MED:${encodeURIComponent(pmid)}&type=Accession%20Numbers&format=JSON`;
    const res = await fetchImpl(url, {
      method: "GET",
      headers: { Accept: "application/json" },
      signal: AbortSignal.timeout(15000),
    });
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      return [];
    }
    const raw = await res.text();
    return extractAllNctIds(raw);
  } catch {
    return [];
  }
}

export async function checkClinicalTrialIntegrity(
  nctId: string,
  fetchImpl: FetchLike = fetch,
): Promise<ClinicalTrialCheckResult> {
  const warnings: string[] = [];
  const reasons: string[] = [];
  const primaryOutcomes: string[] = [];
  let overallStatus: string | null = null;

  try {
    const res = await fetchImpl(
      `https://clinicaltrials.gov/api/v2/studies/${encodeURIComponent(nctId)}`,
      {
        method: "GET",
        headers: { Accept: "application/json" },
        signal: AbortSignal.timeout(15000),
      },
    );
    if (!res.ok) {
      await res.body?.cancel?.().catch(() => {});
      warnings.push(`clinicaltrials_http_${res.status}:${nctId}`);
      return {
        nctId,
        overallStatus,
        primaryOutcomes,
        compromised: false,
        reasons,
        warnings,
      };
    }

    const json = (await res.json()) as {
      protocolSection?: {
        statusModule?: { overallStatus?: string; whyStopped?: string };
        outcomesModule?: {
          primaryOutcomes?: Array<{
            measure?: string;
            description?: string;
            timeFrame?: string;
          }>;
        };
      };
    };

    overallStatus = json.protocolSection?.statusModule?.overallStatus ?? null;
    if (overallStatus === "TERMINATED" || overallStatus === "WITHDRAWN") {
      const why = json.protocolSection?.statusModule?.whyStopped;
      reasons.push(
        `clinicaltrials_${overallStatus.toLowerCase()}:${nctId}${why ? ` (${why})` : ""}`,
      );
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

    return {
      nctId,
      overallStatus,
      primaryOutcomes,
      compromised: reasons.length > 0,
      reasons,
      warnings,
    };
  } catch (err) {
    warnings.push(
      `clinicaltrials_lookup_failed:${err instanceof Error ? err.message : String(err)}`,
    );
    return {
      nctId,
      overallStatus,
      primaryOutcomes,
      compromised: false,
      reasons,
      warnings,
    };
  }
}

export function getLlmConfigFromEnv(): LlmConfig | null {
  const apiUrl = readEnv("LLM_API_URL");
  const apiKey = readEnv("LLM_API_KEY");
  const model = readEnv("LLM_MODEL") ?? "gemini-2.5-flash";
  if (!apiUrl || !apiKey) return null;
  return { apiUrl, apiKey, model };
}

export async function callScienceEditorLlm(
  promptInput: CandidatePromptInput,
  config: LlmConfig,
  fetchImpl: FetchLike = fetch,
): Promise<ScienceEditorOutput> {
  const userPrompt = buildScienceEditorUserPrompt(promptInput);
  const isGeminiEndpoint =
    config.apiUrl.includes("generativelanguage.googleapis.com") ||
    config.apiUrl.includes(":generateContent");

  let requestBody: unknown;
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
  };

  if (isGeminiEndpoint) {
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
        responseMimeType: "application/json",
        responseSchema: SCIENCE_EDITOR_JSON_SCHEMA,
      },
    };
  } else {
    headers.Authorization = `Bearer ${config.apiKey}`;
    requestBody = {
      model: config.model,
      temperature: 0.1,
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

  const res = await fetchImpl(config.apiUrl, {
    method: "POST",
    headers,
    body: JSON.stringify(requestBody),
    signal: AbortSignal.timeout(30000),
  });

  const rawText = await res.text();
  if (!res.ok) {
    throw new Error(
      `LLM request failed (${res.status}): ${rawText.slice(0, 300)}`,
    );
  }

  const payload = JSON.parse(rawText) as {
    choices?: Array<{ message?: { content?: string } }>;
    candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
  };

  let jsonContent: unknown = payload;
  if (Array.isArray(payload.choices) && payload.choices[0]?.message?.content) {
    jsonContent = JSON.parse(payload.choices[0].message.content);
  } else if (
    Array.isArray(payload.candidates) &&
    payload.candidates[0]?.content?.parts?.[0]?.text
  ) {
    jsonContent = JSON.parse(payload.candidates[0].content.parts[0].text);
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

  const combinedText = `${candidate.external_url} ${candidate.title ?? ""} ${candidate.raw_text}`;
  const doi = candidate.extracted_ids?.doi ?? extractDoi(combinedText);
  const pmid = candidate.extracted_ids?.pmid ?? extractPmid(combinedText);
  const nctSet = new Set<string>([
    ...(candidate.extracted_ids?.nct_ids ?? []),
    ...extractAllNctIds(combinedText),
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

  const promptInput: CandidatePromptInput = {
    title: candidate.title ?? "",
    source_name: candidate.source_name ?? "Primary Source",
    source_url: candidate.external_url,
    published_at: candidate.fetched_at ?? null,
    raw_text: candidate.raw_text,
    registered_primary_outcomes: registeredOutcomes,
    trial_status: trialStatus,
  };

  const output = await deps.callModel(candidate, promptInput);
  const composite =
    output.evidence_stage_score +
    output.human_relevance_score +
    output.readability_score +
    output.constructive_hope_score;

  const gatePassed =
    composite >= 76 &&
    output.evidence_stage_score >= 15 &&
    output.constructive_hope_score >= 18 &&
    output.hard_fail_triggered === false;

  const validation = validateDraft(output, {
    title: candidate.title,
    raw_text: candidate.raw_text,
    external_url: candidate.external_url,
  });

  const combinedWarnings = [...preWarnings, ...validation.warnings];
  const passed = gatePassed && validation.valid;

  return {
    candidateId: candidate.id,
    status: passed ? "in_review" : "quarantined_auto",
    ingestStatus: passed ? "vetted_pass" : "vetted_fail",
    gatePassed,
    hardFailReasons: output.hard_fail_reasons,
    validatorErrors: validation.errors,
    validatorWarnings: combinedWarnings,
    output,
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
}

export async function handleRequest(
  req: Request,
  deps: VetHandlerDeps = {},
): Promise<Response> {
  const auth = verifyCronRequest(req, deps.cronSecret);
  if (!auth.ok) return auth.response;

  const body = (await req.json().catch(() => ({}))) as {
    batchSize?: number;
  };
  const batchSize = Math.min(Math.max(Number(body.batchSize ?? 10) || 10, 1), 20);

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

  const candidates = await supabase.select<Candidate>(
    "raw_candidates",
    `ingest_status=eq.pending_vet&order=fetched_at.asc&limit=${batchSize}`,
  );

  const results: Array<{
    candidateId: string;
    status: string;
    ingestStatus: string;
    errors: string[];
  }> = [];

  for (const candidate of candidates) {
    try {
      const outcome = await vetCandidate(candidate, {
        callModel: modelCaller,
        fetchImpl: deps.fetchImpl,
        skipExternalIntegrityChecks: deps.skipExternalIntegrityChecks,
      });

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
            source_name: candidate.source_name ?? "Primary Source",
            source_published_at: candidate.fetched_at ?? null,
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

      await supabase.update(
        "raw_candidates",
        `id=eq.${encodeURIComponent(candidate.id)}`,
        {
          ingest_status: outcome.ingestStatus,
          status: outcome.status,
        },
      );

      results.push({
        candidateId: candidate.id,
        status: outcome.status,
        ingestStatus: outcome.ingestStatus,
        errors: [...outcome.hardFailReasons, ...outcome.validatorErrors],
      });
    } catch (err) {
      results.push({
        candidateId: candidate.id,
        status: "error",
        ingestStatus: "pending_vet",
        errors: [err instanceof Error ? err.message : String(err)],
      });
    }
  }

  return jsonResponse({
    processed: candidates.length,
    inReview: results.filter((r) => r.status === "in_review").length,
    quarantined: results.filter((r) => r.status === "quarantined_auto").length,
    results,
  }, 200);
}

if (import.meta.main) {
  Deno.serve((req) => handleRequest(req));
}
