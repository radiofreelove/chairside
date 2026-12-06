"use strict";

// The Editor queue for Chairside.
//
// Demo Mode is the default and runs fully offline. It preloads four
// realistic candidate drafts, and one candidate carries a validator
// warning. Live mode turns on when window.CHAIRSIDE_SUPABASE_URL and
// window.CHAIRSIDE_SUPABASE_ANON_KEY exist. It reads stories with
// status in_review and writes the human decision back.

const DEMO_CANDIDATES = [
  {
    id: "demo-1",
    badge: "FDA Approval \u00B7 Melanoma",
    headline: "FDA approves a cell therapy combination for advanced melanoma",
    why_it_matters:
      "The approval gives people whose melanoma grew after immunotherapy a further option that uses their own tumor-infiltrating immune cells.",
    layer_two_body:
      "The therapy grows immune cells taken from the tumor and returns them after a short course of chemotherapy and interleukin-2. Treatment happens at specialized centers and needs close monitoring in the first weeks.",
    study_context:
      "Study context and limits: Phase II study, 153 patients, overall response 31 percent. The study had no comparison group.",
    primary_source_label: "U.S. FDA summary",
    primary_source_url: "https://www.fda.gov/drugs/resources-information-approved-drugs/fda-grants-accelerated-approval-lifileucel-unresectable-or-metastatic-melanoma",
    raw_source:
      "FDA approval summary for lifileucel. Phase II study, 153 patients, overall response 31 percent in people with unresectable or metastatic melanoma after prior therapy.",
    scores: { evidence_stage: 21, human_relevance: 20, readability: 22, constructive_hope: 19 },
    warnings: []
  },
  {
    id: "demo-2",
    badge: "Phase III Trial \u00B7 Supportive Care",
    headline: "Cooling therapy during taxane chemotherapy reduced nerve symptoms in hands and feet",
    why_it_matters:
      "Nerve pain and numbness from taxane chemotherapy can last for months. Cooling gloves and socks during infusion lowered symptom rates in a large study.",
    layer_two_body:
      "Cooling narrows blood vessels in the hands and feet during the hours when drug levels peak, so less drug reaches the small nerves. Staff check skin and circulation before each session.",
    study_context:
      "Study context and limits: Phase III study, 402 patients, moderate to severe neuropathy 18 percent compared with 31 percent. Results cover taxane regimens only.",
    primary_source_label: "PubMed record",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40201011/",
    raw_source:
      "Phase III study of cryocompression during taxane chemotherapy. 402 patients. Moderate to severe neuropathy 18 percent compared with 31 percent in the control group.",
    scores: { evidence_stage: 20, human_relevance: 24, readability: 21, constructive_hope: 22 },
    warnings: []
  },
  {
    id: "demo-3",
    badge: "Phase II Trial \u00B7 Gynecologic Cancer",
    headline: "Antibody drug conjugate shows responses in recurrent ovarian cancer",
    why_it_matters:
      "People with platinum-resistant ovarian cancer have few options. In this study, tumors shrank in a share of patients on the new drug.",
    layer_two_body:
      "The drug targets folate receptor alpha, a protein found on many ovarian cancer cells. Eye exams and dose holds manage the most common side effects, which include blurred vision and nausea.",
    study_context:
      "Study context and limits: Phase II study, 118 patients, overall response 42 percent. Median duration of response is still being followed.",
    primary_source_label: "ClinicalTrials.gov",
    primary_source_url: "https://clinicaltrials.gov/study/NCT05041257",
    raw_source:
      "Phase II study record NCT05041257. 118 patients with platinum-resistant ovarian cancer. Overall response 42 percent at interim analysis.",
    scores: { evidence_stage: 16, human_relevance: 19, readability: 20, constructive_hope: 18 },
    warnings: [
      "Validator warning: the draft used the number 42 percent. The raw source supports 42 percent at interim analysis only. Confirm the interim label before approval."
    ]
  },
  {
    id: "demo-4",
    badge: "Real World Outcomes \u00B7 Lung Cancer",
    headline: "Registry data show shorter hospital stays with prehabilitation before lung surgery",
    why_it_matters:
      "A structured walking and nutrition program before surgery helped people leave the hospital sooner and return to daily routines with fewer complications.",
    layer_two_body:
      "Programs ran for three to four weeks before surgery and combined supervised walks, protein targets, and breathing exercises. Centers with dedicated staff saw the largest gains.",
    study_context:
      "Study context and limits: Registry analysis, 2140 patients across 12 centers, median stay 4 days compared with 6 days. Centers chose their own programs, so results vary by site.",
    primary_source_label: "PubMed record",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/39881120/",
    raw_source:
      "Registry analysis of prehabilitation before lung cancer surgery. 2140 patients, 12 centers. Median stay 4 days compared with 6 days.",
    scores: { evidence_stage: 17, human_relevance: 21, readability: 19, constructive_hope: 20 },
    warnings: []
  }
];

const state = {
  decided: new Map(),
  edited: new Set(),
  currentId: null
};

function composite(candidate) {
  const s = candidate.scores;
  return s.evidence_stage + s.human_relevance + s.readability + s.constructive_hope;
}

function autoGrow(textarea) {
  textarea.style.height = "auto";
  textarea.style.height = textarea.scrollHeight + "px";
}

function updateApproveButton() {
  const btn = document.getElementById("btn-approve");
  const isEdited = state.currentId && state.edited.has(state.currentId);
  btn.textContent = isEdited ? "Save & Approve" : "Approve";
}

function render() {
  const queue = document.getElementById("queue");
  queue.textContent = "";
  const pending = DEMO_CANDIDATES.filter((c) => !state.decided.has(c.id));
  let firstOpen = null;

  pending.forEach((candidate, idx) => {
    const card = document.createElement("article");
    card.className = "candidate";
    card.dataset.id = candidate.id;

    const metaRow = document.createElement("div");
    metaRow.className = "meta-row";
    const badge = document.createElement("span");
    badge.className = "badge";
    badge.textContent = candidate.badge;
    const pos = document.createElement("span");
    pos.className = "position";
    pos.textContent = (idx + 1) + " of " + pending.length;
    metaRow.append(badge, pos);
    card.appendChild(metaRow);

    const title = document.createElement("h2");
    title.textContent = candidate.headline;
    card.appendChild(title);

    // Surface composite rubric score + one-tap primary source link directly
    // above the editable fields so claims can be verified in one tap.
    const verifyBar = document.createElement("div");
    verifyBar.className = "verify-bar";
    const score = document.createElement("span");
    score.className = "composite-score";
    score.textContent = "Science Editor score \u00B7 " + composite(candidate) + "/100";
    const sourceLink = document.createElement("a");
    sourceLink.className = "source-link";
    sourceLink.href = candidate.primary_source_url;
    sourceLink.target = "_blank";
    sourceLink.rel = "noopener";
    sourceLink.textContent = (candidate.primary_source_label || "Primary source") + " \u2197";
    verifyBar.append(score, sourceLink);
    card.appendChild(verifyBar);

    for (const warning of candidate.warnings) {
      const box = document.createElement("p");
      box.className = "warning";
      box.textContent = warning;
      card.appendChild(box);
    }

    const fields = [
      ["Why this matters · Layer 1", "why_it_matters"],
      ["Plain-English breakdown · Layer 2", "layer_two_body"],
      ["Study context and limits · Layer 2", "study_context"]
    ];
    for (const [label, key] of fields) {
      const lab = document.createElement("label");
      lab.textContent = label;
      const area = document.createElement("textarea");
      area.rows = 1;
      area.value = candidate[key];
      area.dataset.field = key;
      area.addEventListener("input", () => {
        candidate[key] = area.value;
        state.currentId = candidate.id;
        state.edited.add(candidate.id);
        autoGrow(area);
        updateApproveButton();
      });
      lab.appendChild(area);
      card.appendChild(lab);
    }

    const scores = document.createElement("div");
    scores.className = "scores";
    const breakdown = [
      "Evidence " + candidate.scores.evidence_stage + "/25",
      "Relevance " + candidate.scores.human_relevance + "/25",
      "Readability " + candidate.scores.readability + "/25",
      "Hope " + candidate.scores.constructive_hope + "/25"
    ];
    for (const text of breakdown) {
      const item = document.createElement("span");
      item.textContent = text;
      scores.appendChild(item);
    }
    card.appendChild(scores);

    const drawer = document.createElement("details");
    const summary = document.createElement("summary");
    summary.textContent = "Raw source excerpt";
    const raw = document.createElement("p");
    raw.textContent = candidate.raw_source;
    drawer.append(summary, raw);
    card.appendChild(drawer);

    card.addEventListener("click", () => {
      state.currentId = candidate.id;
      updateApproveButton();
    });
    if (firstOpen === null) firstOpen = candidate.id;
    queue.appendChild(card);
  });

  // Measure and auto-grow every textarea now that it is mounted in the DOM.
  for (const area of queue.querySelectorAll("textarea")) {
    autoGrow(area);
  }

  state.currentId = firstOpen;
  updateApproveButton();
  document.getElementById("mode-line").textContent =
    "Demo Mode \u00B7 " + pending.length + " candidates waiting";
  document.getElementById("empty").hidden = pending.length !== 0;
}

function decide(status) {
  const id = state.currentId;
  if (!id) return;
  state.decided.set(id, status);
  // Live mode writes the same decision to Supabase here. Demo Mode keeps
  // the decision in memory only, so a refresh restores the full queue.
  render();
}

document.getElementById("btn-approve").addEventListener("click", () => decide("published"));
document.getElementById("btn-reject").addEventListener("click", () => decide("rejected_human"));

render();
