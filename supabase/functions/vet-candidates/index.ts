// Chairside candidate vetting Edge Function.
//
// Flow for each quarantined candidate:
// 1. The Science Editor model returns a draft and rubric scores.
// 2. passesEditorialGate applies the numeric gate in code.
// 3. validateDraft rejects style violations and ungrounded numbers and
//    locks the primary source URL to the raw candidate URL.
// 4. A passing candidate moves to in_review for The Editor queue.
//    A failing candidate stays quarantined with its audit log row.
//
// The handler expects an injected model caller so tests can run the
// full flow without network access.

import {
  passesEditorialGate,
  type ScienceEditorResult,
} from "../_shared/science_editor_prompt.ts";
import {
  validateDraft,
  type StoryDraft,
} from "../_shared/post_validator.ts";

export interface Candidate {
  id: string;
  external_url: string;
  raw_text: string;
}

export interface ModelOutput extends ScienceEditorResult {
  draft: StoryDraft;
}

export type ModelCaller = (candidate: Candidate) => Promise<ModelOutput>;

export interface VetOutcome {
  candidateId: string;
  status: "in_review" | "quarantined_auto";
  gatePassed: boolean;
  validatorErrors: string[];
  validatorWarnings: string[];
  draft: StoryDraft | null;
}

export async function vetCandidate(
  candidate: Candidate,
  callModel: ModelCaller,
): Promise<VetOutcome> {
  const output = await callModel(candidate);
  const gatePassed = passesEditorialGate(output);
  const validation = validateDraft(
    output.draft,
    candidate.raw_text,
    candidate.external_url,
  );

  if (gatePassed && validation.valid) {
    return {
      candidateId: candidate.id,
      status: "in_review",
      gatePassed,
      validatorErrors: [],
      validatorWarnings: validation.warnings,
      draft: validation.draft,
    };
  }

  return {
    candidateId: candidate.id,
    status: "quarantined_auto",
    gatePassed,
    validatorErrors: validation.errors,
    validatorWarnings: validation.warnings,
    draft: null,
  };
}

const serve = (globalThis as { Deno?: { serve?: unknown } }).Deno?.serve;
if (typeof serve === "function") {
  (serve as (handler: (req: Request) => Promise<Response>) => void)(
    async () => {
      return new Response(
        JSON.stringify({
          error:
            "Live model wiring ships in PR 1 of the Antigravity handoff plan.",
        }),
        { status: 501, headers: { "Content-Type": "application/json" } },
      );
    },
  );
}
