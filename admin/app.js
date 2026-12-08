"use strict";

// Chairside Clinical Review Workbench (The Editor).
//
// Security and clinical invariants:
// - Live mode authenticates against Supabase Auth (email/password or magic link
//   + TOTP MFA challenge) and routes all reads/writes through the admin-stories
//   Edge Function, which verifies public.editor_allowlist and re-runs
//   post_validator server-side.
// - Demo mode (?demo=1) runs strictly offline with an explicit
//   "DEMO MODE - NO CHANGES SAVED" banner and passing demo scores (>= 76).
// - All dynamic DOM rendering uses textContent/createElement (zero innerHTML),
//   and primary_source_url is validated strictly as https: with
//   rel="noopener noreferrer".

const CANCER_TAGS = [
  "Breast",
  "Lung",
  "Colorectal & GI",
  "Blood & Marrow",
  "Prostate",
  "Gynecologic",
  "Melanoma",
  "Kidney & Bladder",
  "Brain & CNS",
  "Head & Neck",
  "Sarcoma",
  "Supportive Care",
  "Other & Multi-Cancer"
];

const EVIDENCE_STAGES = [
  "fda_approval",
  "phase_3_trial",
  "phase_2_trial",
  "phase_1_trial",
  "real_world_outcomes",
  "supportive_care_guideline"
];

const JURISDICTIONS = [
  "US_FDA",
  "GLOBAL_TRIAL",
  "EU_EMA",
  "UK_MHRA",
  "HEALTH_CANADA"
];

const APPROVAL_PATHWAYS = [
  "regular",
  "accelerated",
  "not_applicable"
];

const DEMO_CANDIDATES = [
  {
    id: "demo-1",
    status: "in_review",
    badge: "FDA Approval \u00B7 Melanoma",
    cancer_tag: "Melanoma",
    evidence_stage: "fda_approval",
    jurisdiction: "US_FDA",
    approval_pathway: "accelerated",
    is_supportive_care: false,
    headline: "FDA grants accelerated approval to lifileucel for advanced melanoma",
    why_it_matters:
      "Lifileucel gives adults whose melanoma grew after immunotherapy and targeted therapy a treatment made from their own tumor-infiltrating immune cells. In the study of 153 patients, 31.5% saw tumors shrink or disappear.",
    layer_two_body:
      "Doctors collect immune cells (T cells) from a tumor sample, grow them in a lab, and return them by intravenous infusion after short-course chemotherapy and interleukin-2. Treatment takes place at specialized centers with monitoring for fever, low blood counts, capillary leak syndrome, and heart or lung reactions.",
    study_context:
      "Study context and limits: Open-label Phase II C-144-01 study, 153 patients, objective response rate 31.5% in 73 patients at the recommended dose. Because this accelerated approval relied on tumor response without a control group, confirmatory trials continue.",
    primary_source_label: "U.S. FDA summary",
    primary_source_url:
      "https://www.fda.gov/drugs/resources-information-approved-drugs/fda-grants-accelerated-approval-lifileucel-unresectable-or-metastatic-melanoma",
    raw_source:
      "FDA accelerated approval summary for lifileucel. Phase II study C-144-01, 153 patients, objective response rate 31.5 percent among 73 patients in Cohort 4 after prior therapy.",
    scores: { evidence_stage: 21, human_relevance: 20, readability: 22, constructive_hope: 19 },
    warnings: [],
    correction_note: ""
  },
  {
    id: "demo-2",
    status: "in_review",
    badge: "Phase III Trial \u00B7 Supportive Care",
    cancer_tag: "Supportive Care",
    evidence_stage: "phase_3_trial",
    jurisdiction: "GLOBAL_TRIAL",
    approval_pathway: "not_applicable",
    is_supportive_care: true,
    headline: "Cooling therapy during taxane chemotherapy reduced nerve symptoms in hands and feet",
    why_it_matters:
      "Nerve pain and numbness (peripheral neuropathy) from taxane chemotherapy can last for months. Cooling gloves and socks worn during infusion lowered moderate-to-severe nerve symptoms to 18% compared with 31% in controls.",
    layer_two_body:
      "Cooling narrows blood vessels in the hands and feet while intravenous chemotherapy peaks, reducing how much medicine reaches sensitive nerve endings. Nurses check skin comfort and circulation throughout each infusion session.",
    study_context:
      "Study context and limits: Phase III randomized study, 402 patients, moderate-to-severe neuropathy 18% compared with 31%. Results apply to taxane chemotherapy regimens and do not replace dose adjustments when symptoms emerge.",
    primary_source_label: "PubMed record",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/40201011/",
    raw_source:
      "Phase III study of cryocompression during taxane chemotherapy. 402 patients. Moderate to severe neuropathy 18 percent compared with 31 percent in the control group.",
    scores: { evidence_stage: 20, human_relevance: 24, readability: 21, constructive_hope: 22 },
    warnings: [],
    correction_note: ""
  },
  {
    id: "demo-3",
    status: "in_review",
    badge: "Phase II Trial \u00B7 Gynecologic Cancer",
    cancer_tag: "Gynecologic",
    evidence_stage: "phase_2_trial",
    jurisdiction: "GLOBAL_TRIAL",
    approval_pathway: "not_applicable",
    is_supportive_care: false,
    headline: "Targeted antibody therapy shows responses in recurrent ovarian cancer",
    why_it_matters:
      "People with ovarian cancer that no longer responds to platinum chemotherapy have limited options. In this interim Phase II analysis of 118 patients, 42% experienced tumor shrinkage.",
    layer_two_body:
      "The medicine is an intravenous antibody-drug conjugate directed at folate receptor alpha, a protein present on many ovarian cancer cells. Routine eye exams, lubricating drops, and dose holds help manage blurred vision and nausea.",
    study_context:
      "Study context and limits: Single-arm Phase II study NCT05041257, 118 patients, interim overall response rate 42%. Survival benefit and response durability are still being followed.",
    primary_source_label: "ClinicalTrials.gov",
    primary_source_url: "https://clinicaltrials.gov/study/NCT05041257",
    raw_source:
      "Phase II study record NCT05041257. 118 patients with platinum-resistant ovarian cancer. Overall response 42 percent at interim analysis.",
    scores: { evidence_stage: 19, human_relevance: 20, readability: 20, constructive_hope: 19 },
    warnings: [
      "Validator warning: 42% is from an interim analysis without a comparison arm. Verify interim phrasing before approval."
    ],
    correction_note: ""
  },
  {
    id: "demo-4",
    status: "in_review",
    badge: "Real World Outcomes \u00B7 Lung Cancer",
    cancer_tag: "Lung",
    evidence_stage: "real_world_outcomes",
    jurisdiction: "GLOBAL_TRIAL",
    approval_pathway: "not_applicable",
    is_supportive_care: false,
    headline: "Pre-surgery walking and nutrition program shortened hospital stays for lung cancer",
    why_it_matters:
      "A structured exercise and nutrition program before lung cancer surgery helped patients leave the hospital sooner. Across 2,140 patients at 12 centers, median hospital stay was 4 days compared with 6 days.",
    layer_two_body:
      "Patients participated in supervised walking, breathing exercises, and daily protein goals for 3 to 4 weeks before surgery. Centers with dedicated rehabilitation staff saw the largest reductions in post-operative complications.",
    study_context:
      "Study context and limits: Observational registry analysis of 2,140 patients across 12 hospitals, median stay 4 days vs 6 days. Because centers were not randomized, healthier baseline patients may partly explain differences.",
    primary_source_label: "PubMed record",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/39881120/",
    raw_source:
      "Registry analysis of prehabilitation before lung cancer surgery. 2140 patients, 12 centers, 3 to 4 weeks before surgery. Median stay 4 days compared with 6 days.",
    scores: { evidence_stage: 18, human_relevance: 21, readability: 19, constructive_hope: 20 },
    warnings: [],
    correction_note: ""
  }
];

const DEMO_PUBLISHED = [
  {
    id: "demo-pub-1",
    status: "published",
    badge: "Phase III Trial \u00B7 Supportive Care",
    cancer_tag: "Supportive Care",
    evidence_stage: "phase_3_trial",
    jurisdiction: "GLOBAL_TRIAL",
    approval_pathway: "not_applicable",
    is_supportive_care: true,
    headline: "Low-dose 5 mg olanzapine reduced delayed nausea after cisplatin chemotherapy",
    why_it_matters:
      "In a randomized Phase III trial of 710 enrolled patients, adding a low 5 mg evening dose of olanzapine to standard three-drug anti-nausea medicine improved complete nausea control to 79% compared with 66% with placebo.",
    layer_two_body:
      "Olanzapine tablets taken on days 1 to 4 target multiple nausea signals that peak 24 to 120 hours after cisplatin infusion. Using 5 mg instead of 10 mg kept severe sleepiness rare while preserving symptom control.",
    study_context:
      "Study context and limits: Phase III double-blind J-FORCE trial, 705 evaluable patients (280/354 [79%] vs 231/351 [66%]; p < 0.0001). Applies to cisplatin solid-tumor regimens.",
    primary_source_label: "PubMed record",
    primary_source_url: "https://pubmed.ncbi.nlm.nih.gov/31838011/",
    raw_source:
      "J-FORCE randomized Phase III trial, 710 enrolled, 705 analyzed, delayed complete response 79% (280/354) vs 66% (231/351).",
    scores: { evidence_stage: 23, human_relevance: 24, readability: 22, constructive_hope: 23 },
    warnings: [],
    correction_note: ""
  }
];

const IS_DEMO = new URLSearchParams(window.location.search).get("demo") === "1";

const state = {
  tab: "queue",
  archiveFilter: "published",
  stories: [],
  editedIds: new Set(),
  selectedId: null,
  previewLayer: "layer1",
  editionQuota: null,
  session: null,
  mfaFactorId: null,
  pendingConfirm: null,
  busy: false
};

function getMetaContent(name) {
  const el = document.querySelector('meta[name="' + name + '"]');
  return el ? (el.getAttribute("content") || "").trim() : "";
}

function getSupabaseConfig() {
  const url =
    getMetaContent("chairside-supabase-url") ||
    window.sessionStorage.getItem("chairside_supabase_url") ||
    document.getElementById("supabase-url").value.trim();
  const anonKey =
    getMetaContent("chairside-supabase-anon-key") ||
    window.sessionStorage.getItem("chairside_supabase_anon_key") ||
    document.getElementById("supabase-anon-key").value.trim();
  return {
    url: url.replace(/\/+$/, ""),
    anonKey
  };
}

function saveSupabaseConfig(url, anonKey) {
  if (url) window.sessionStorage.setItem("chairside_supabase_url", url);
  if (anonKey) window.sessionStorage.setItem("chairside_supabase_anon_key", anonKey);
}

function safeHttpsUrl(rawUrl) {
  if (!rawUrl || typeof rawUrl !== "string") return null;
  try {
    const parsed = new URL(rawUrl.trim());
    if (parsed.protocol !== "https:" || !parsed.hostname) return null;
    return parsed.href;
  } catch {
    return null;
  }
}

function buildSourceLink(rawUrl, label) {
  const validHref = safeHttpsUrl(rawUrl);
  if (!validHref) {
    const blocked = document.createElement("span");
    blocked.className = "blocked-url";
    blocked.textContent = "Blocked unsafe source URL (HTTPS required)";
    return blocked;
  }
  const link = document.createElement("a");
  link.className = "source-link";
  link.href = validHref;
  link.target = "_blank";
  link.rel = "noopener noreferrer";
  link.textContent = (label || "Primary source") + " \u2197";
  return link;
}

function showNotice(message, tone) {
  const box = document.getElementById("workbench-notice");
  if (!message) {
    box.hidden = true;
    box.textContent = "";
    box.className = "workbench-notice";
    return;
  }
  box.textContent = message;
  box.className = "workbench-notice" + (tone ? " is-" + tone : "");
  box.hidden = false;
}

function setAuthStatus(message) {
  document.getElementById("auth-status").textContent = message || "";
}

function compositeScore(story) {
  if (typeof story.composite_score === "number") return story.composite_score;
  const s = story.scores;
  if (!s) return null;
  return s.evidence_stage + s.human_relevance + s.readability + s.constructive_hope;
}

function autoGrow(textarea) {
  textarea.style.height = "auto";
  textarea.style.height = textarea.scrollHeight + "px";
}

function getVisibleStories() {
  if (IS_DEMO) {
    if (state.tab === "queue") {
      return state.stories.filter((s) => s.status === "in_review");
    }
    return state.stories.filter((s) => s.status === state.archiveFilter);
  }
  return state.stories;
}

function getSelectedStory() {
  return getVisibleStories().find((s) => s.id === state.selectedId) || null;
}

function updateSelectedBarAndButtons() {
  const selected = getSelectedStory();
  const titleEl = document.getElementById("selected-title");
  titleEl.textContent = selected ? selected.headline : "None selected";

  const queueActions = document.getElementById("queue-actions");
  const archiveActions = document.getElementById("archive-actions");
  const isQueue = state.tab === "queue";
  queueActions.hidden = !isQueue;
  archiveActions.hidden = isQueue;

  const approveBtn = document.getElementById("btn-approve");
  const rejectBtn = document.getElementById("btn-reject");
  const saveCorrBtn = document.getElementById("btn-save-correction");
  const archiveBtn = document.getElementById("btn-archive");

  const hasSelection = Boolean(selected) && !state.busy;
  approveBtn.disabled = !hasSelection;
  rejectBtn.disabled = !hasSelection;
  saveCorrBtn.disabled = !hasSelection;
  archiveBtn.disabled = !hasSelection;

  const isEdited = selected && state.editedIds.has(selected.id);
  approveBtn.textContent = isEdited ? "Save & Approve" : "Approve";
}

function renderMobilePreview() {
  const frame = document.getElementById("mobile-preview");
  frame.textContent = "";
  const story = getSelectedStory();

  if (!story) {
    const empty = document.createElement("p");
    empty.className = "preview-placeholder";
    empty.textContent =
      "Select a story card to preview how it appears in the infusion-chair reader.";
    frame.appendChild(empty);
    return;
  }

  const badge = document.createElement("p");
  badge.className = "preview-badge";
  badge.textContent = story.badge || "";
  frame.appendChild(badge);

  const pills = document.createElement("div");
  pills.className = "preview-pills";
  for (const text of [
    story.cancer_tag,
    story.jurisdiction,
    story.approval_pathway !== "not_applicable"
      ? "Pathway: " + story.approval_pathway
      : null,
    story.is_supportive_care ? "Supportive Care Slot" : null
  ]) {
    if (!text) continue;
    const pill = document.createElement("span");
    pill.className = "preview-pill";
    pill.textContent = text;
    pills.appendChild(pill);
  }
  frame.appendChild(pills);

  const headline = document.createElement("h3");
  headline.className = "preview-headline";
  headline.textContent = story.headline || "";
  frame.appendChild(headline);

  if (story.correction_note && story.correction_note.trim()) {
    const corr = document.createElement("div");
    corr.className = "preview-correction";
    corr.textContent = "Editorial note: " + story.correction_note.trim();
    frame.appendChild(corr);
  }

  const l1Title = document.createElement("p");
  l1Title.className = "preview-section-title";
  l1Title.textContent = "Why it matters (Layer 1)";
  const l1Body = document.createElement("p");
  l1Body.className = "preview-body";
  l1Body.textContent = story.why_it_matters || "";
  frame.append(l1Title, l1Body);

  if (state.previewLayer === "layer2") {
    const l2Title = document.createElement("p");
    l2Title.className = "preview-section-title";
    l2Title.textContent = "How it works & side effects (Layer 2)";
    const l2Body = document.createElement("p");
    l2Body.className = "preview-body";
    l2Body.textContent = story.layer_two_body || "";

    const ctx = document.createElement("div");
    ctx.className = "preview-context";
    ctx.textContent = story.study_context || "";
    frame.append(l2Title, l2Body, ctx);
  }

  frame.appendChild(
    buildSourceLink(story.primary_source_url, story.primary_source_label)
  );
}

function selectCard(storyId) {
  if (state.selectedId === storyId) {
    updateSelectedBarAndButtons();
    return;
  }
  state.selectedId = storyId;
  for (const card of document.querySelectorAll(".candidate")) {
    const isMatch = card.dataset.id === storyId;
    card.classList.toggle("is-selected", isMatch);
    if (isMatch) {
      card.setAttribute("aria-current", "true");
    } else {
      card.removeAttribute("aria-current");
    }
  }
  updateSelectedBarAndButtons();
  renderMobilePreview();
}

function buildSelectField(labelText, options, currentValue, onChange) {
  const wrap = document.createElement("div");
  const label = document.createElement("label");
  const select = document.createElement("select");
  label.textContent = labelText;

  for (const optVal of options) {
    const opt = document.createElement("option");
    opt.value = optVal;
    opt.textContent = optVal;
    if (optVal === currentValue) opt.selected = true;
    select.appendChild(opt);
  }

  select.addEventListener("change", () => onChange(select.value));
  wrap.append(label, select);
  return wrap;
}

function renderStatusLines(visibleCount) {
  const modeLine = document.getElementById("mode-line");
  const viewName = state.tab === "queue" ? "in review" : state.archiveFilter;
  if (IS_DEMO) {
    modeLine.textContent =
      "Demo Mode \u00B7 " + visibleCount + " stories (" + viewName + ")";
  } else {
    modeLine.textContent =
      "Live Mode \u00B7 " + visibleCount + " stories (" + viewName + ")";
  }

  const quotaLine = document.getElementById("quota-line");
  if (state.editionQuota) {
    const q = state.editionQuota;
    quotaLine.hidden = false;
    quotaLine.textContent =
      "Edition " + q.editionDate + ": " + q.publishedTotal + "/" + q.cap +
      " published \u00B7 Supportive care: " + q.publishedSupportiveCare +
      "/2 (" + q.reservedSupportiveRemaining + " reserved)";
  } else if (IS_DEMO) {
    quotaLine.hidden = false;
    const demoPub = state.stories.filter((s) => s.status === "published");
    const demoSupp = demoPub.filter((s) => s.is_supportive_care).length;
    quotaLine.textContent =
      "Demo Edition Quota: " + demoPub.length + "/6 published \u00B7 Supportive care: " +
      demoSupp + "/2";
  } else {
    quotaLine.hidden = true;
  }
}

function renderQueue() {
  const queue = document.getElementById("queue");
  queue.textContent = "";

  const visible = getVisibleStories();
  if (!visible.some((s) => s.id === state.selectedId)) {
    state.selectedId = visible.length > 0 ? visible[0].id : null;
  }

  visible.forEach((story, idx) => {
    const card = document.createElement("article");
    card.className = "candidate" + (story.id === state.selectedId ? " is-selected" : "");
    card.dataset.id = story.id;
    card.tabIndex = 0;
    if (story.id === state.selectedId) {
      card.setAttribute("aria-current", "true");
    }

    const metaRow = document.createElement("div");
    metaRow.className = "meta-row";

    const badgeGroup = document.createElement("div");
    badgeGroup.className = "badge-group";
    const badge = document.createElement("span");
    badge.className = "badge";
    badge.textContent = story.badge || "";
    const selectedPill = document.createElement("span");
    selectedPill.className = "selected-pill";
    selectedPill.textContent = "SELECTED";
    badgeGroup.append(badge, selectedPill);

    const pos = document.createElement("span");
    pos.className = "position";
    pos.textContent = (idx + 1) + " of " + visible.length;
    metaRow.append(badgeGroup, pos);
    card.appendChild(metaRow);

    const title = document.createElement("h2");
    title.textContent = story.headline || "";
    card.appendChild(title);

    const verifyBar = document.createElement("div");
    verifyBar.className = "verify-bar";
    const scoreEl = document.createElement("span");
    scoreEl.className = "composite-score";
    const comp = compositeScore(story);
    scoreEl.textContent = comp !== null
      ? "Science Editor score \u00B7 " + comp + "/100"
      : "Verified source";
    verifyBar.append(
      scoreEl,
      buildSourceLink(story.primary_source_url, story.primary_source_label)
    );
    card.appendChild(verifyBar);

    for (const warning of story.warnings || story.validator_warnings || []) {
      const box = document.createElement("p");
      box.className = "warning";
      box.textContent = warning;
      card.appendChild(box);
    }

    const markEdited = () => {
      state.editedIds.add(story.id);
      selectCard(story.id);
      updateSelectedBarAndButtons();
      renderMobilePreview();
    };

    const textInputs = [
      ["Headline", "headline", "input"],
      ["Badge", "badge", "input"],
      ["Why this matters \u00B7 Layer 1", "why_it_matters", "textarea"],
      ["Plain-English breakdown \u00B7 Layer 2", "layer_two_body", "textarea"],
      ["Study context and limits \u00B7 Layer 2", "study_context", "textarea"],
      ["Correction / editorial note (optional)", "correction_note", "textarea"]
    ];

    for (const [labelText, key, kind] of textInputs) {
      const lab = document.createElement("label");
      lab.textContent = labelText;
      let ctrl;
      if (kind === "input") {
        ctrl = document.createElement("input");
        ctrl.type = "text";
        ctrl.value = story[key] || "";
        ctrl.addEventListener("input", () => {
          story[key] = ctrl.value;
          if (key === "headline") title.textContent = ctrl.value;
          if (key === "badge") badge.textContent = ctrl.value;
          markEdited();
        });
      } else {
        ctrl = document.createElement("textarea");
        ctrl.rows = 1;
        ctrl.value = story[key] || "";
        ctrl.addEventListener("input", () => {
          story[key] = ctrl.value;
          autoGrow(ctrl);
          markEdited();
        });
      }
      lab.appendChild(ctrl);
      card.appendChild(lab);
    }

    const metaGrid = document.createElement("div");
    metaGrid.className = "meta-grid";
    metaGrid.append(
      buildSelectField("Cancer category", CANCER_TAGS, story.cancer_tag, (val) => {
        story.cancer_tag = val;
        markEdited();
      }),
      buildSelectField("Evidence stage", EVIDENCE_STAGES, story.evidence_stage, (val) => {
        story.evidence_stage = val;
        markEdited();
      }),
      buildSelectField("Jurisdiction", JURISDICTIONS, story.jurisdiction, (val) => {
        story.jurisdiction = val;
        markEdited();
      }),
      buildSelectField("Approval pathway", APPROVAL_PATHWAYS, story.approval_pathway, (val) => {
        story.approval_pathway = val;
        markEdited();
      })
    );
    card.appendChild(metaGrid);

    const suppRow = document.createElement("div");
    suppRow.className = "checkbox-row";
    const suppCheck = document.createElement("input");
    suppCheck.type = "checkbox";
    suppCheck.id = "supp-" + story.id;
    suppCheck.checked = Boolean(story.is_supportive_care);
    suppCheck.addEventListener("change", () => {
      story.is_supportive_care = suppCheck.checked;
      markEdited();
    });
    const suppLabel = document.createElement("label");
    suppLabel.htmlFor = suppCheck.id;
    suppLabel.textContent = "Supportive care slot (counts toward reserved 2/6 edition cap)";
    suppRow.append(suppCheck, suppLabel);
    card.appendChild(suppRow);

    if (story.scores) {
      const scores = document.createElement("div");
      scores.className = "scores";
      const breakdown = [
        "Evidence " + story.scores.evidence_stage + "/25",
        "Relevance " + story.scores.human_relevance + "/25",
        "Readability " + story.scores.readability + "/25",
        "Hope " + story.scores.constructive_hope + "/25"
      ];
      for (const text of breakdown) {
        const item = document.createElement("span");
        item.textContent = text;
        scores.appendChild(item);
      }
      card.appendChild(scores);
    }

    const drawer = document.createElement("details");
    const summary = document.createElement("summary");
    summary.textContent = "Raw source excerpt";
    const raw = document.createElement("p");
    raw.textContent = story.raw_source || "No raw source excerpt attached (seeded sample story).";
    drawer.append(summary, raw);
    card.appendChild(drawer);

    card.addEventListener("click", () => selectCard(story.id));
    card.addEventListener("focusin", () => selectCard(story.id));

    queue.appendChild(card);
  });

  for (const area of queue.querySelectorAll("textarea")) {
    autoGrow(area);
  }

  document.getElementById("empty").hidden = visible.length !== 0;
  renderStatusLines(visible.length);
  updateSelectedBarAndButtons();
  renderMobilePreview();
}

async function supabaseAuthRequest(path, options) {
  const cfg = getSupabaseConfig();
  if (!safeHttpsUrl(cfg.url) || !cfg.anonKey) {
    throw new Error("Enter a valid HTTPS Supabase URL and anon key.");
  }
  const res = await fetch(cfg.url + path, {
    ...options,
    headers: {
      apikey: cfg.anonKey,
      "Content-Type": "application/json",
      ...(options.headers || {})
    }
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data.error_description || data.msg || data.error || ("Auth HTTP " + res.status));
  }
  return data;
}

async function callAdminStories(payload) {
  const cfg = getSupabaseConfig();
  if (!safeHttpsUrl(cfg.url) || !cfg.anonKey || !state.session?.access_token) {
    throw new Error("Missing active authenticated editor session.");
  }
  const res = await fetch(cfg.url + "/functions/v1/admin-stories", {
    method: "POST",
    headers: {
      apikey: cfg.anonKey,
      Authorization: "Bearer " + state.session.access_token,
      "Content-Type": "application/json"
    },
    body: JSON.stringify(payload)
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const details = Array.isArray(data.errors) && data.errors.length
      ? " (" + data.errors.join("; ") + ")"
      : "";
    throw new Error((data.error || ("HTTP " + res.status)) + details);
  }
  return data;
}

async function loadLiveStories() {
  state.busy = true;
  updateSelectedBarAndButtons();
  try {
    const status = state.tab === "queue" ? "in_review" : state.archiveFilter;
    const data = await callAdminStories({ action: "list", status });
    state.stories = data.stories || [];
    state.editionQuota = data.editionQuota || null;
    state.editedIds.clear();
    state.selectedId = state.stories[0]?.id ?? null;
    showNotice("", null);
    renderQueue();
  } catch (err) {
    showNotice("Could not load stories: " + err.message, "error");
  } finally {
    state.busy = false;
    updateSelectedBarAndButtons();
  }
}

async function checkMfaOrEnterWorkbench(authData) {
  state.session = authData;
  try {
    const aal = await supabaseAuthRequest("/auth/v1/factors", {
      method: "GET",
      headers: { Authorization: "Bearer " + authData.access_token }
    });
    const verifiedTotp = Array.isArray(aal)
      ? aal.find((f) => f.factor_type === "totp" && f.status === "verified")
      : null;

    if (verifiedTotp && authData.aal !== "aal2") {
      const challenge = await supabaseAuthRequest(
        "/auth/v1/factors/" + encodeURIComponent(verifiedTotp.id) + "/challenge",
        {
          method: "POST",
          headers: { Authorization: "Bearer " + authData.access_token },
          body: JSON.stringify({})
        }
      );
      state.mfaFactorId = { factorId: verifiedTotp.id, challengeId: challenge.id };
      document.getElementById("login-form").hidden = true;
      document.getElementById("mfa-form").hidden = false;
      setAuthStatus("TOTP factor detected. Enter your 6-digit code to finish signing in.");
      document.getElementById("mfa-code").focus();
      return;
    }
  } catch {
    // Factors endpoint is optional if MFA is not enabled for this user.
  }
  enterLiveWorkbench();
}

function enterLiveWorkbench() {
  document.getElementById("auth-panel").hidden = true;
  document.getElementById("mfa-form").hidden = true;
  document.getElementById("login-form").hidden = false;
  document.getElementById("session-controls").hidden = false;
  document.getElementById("session-email").textContent =
    state.session?.user?.email || "Authenticated editor";
  document.getElementById("workbench-tabs").hidden = false;
  document.getElementById("workbench").hidden = false;
  document.getElementById("action-bar").hidden = false;
  loadLiveStories();
}

function showAuthPanel() {
  state.session = null;
  state.mfaFactorId = null;
  document.getElementById("auth-panel").hidden = false;
  document.getElementById("session-controls").hidden = true;
  document.getElementById("workbench-tabs").hidden = true;
  document.getElementById("archive-controls").hidden = true;
  document.getElementById("workbench").hidden = true;
  document.getElementById("action-bar").hidden = true;
  document.getElementById("mode-line").textContent = "Live Mode \u00B7 Sign-in required";

  const cfg = getSupabaseConfig();
  if (cfg.url) document.getElementById("supabase-url").value = cfg.url;
  if (cfg.anonKey) document.getElementById("supabase-anon-key").value = cfg.anonKey;
  if (!cfg.url || !cfg.anonKey) {
    document.getElementById("supabase-config-drawer").open = true;
  }
}

function buildEditsPayload(story) {
  return {
    headline: story.headline,
    badge: story.badge,
    layer1: story.why_it_matters,
    layer2: story.layer_two_body,
    study_context: story.study_context,
    cancer_tag: story.cancer_tag,
    evidence_stage: story.evidence_stage,
    jurisdiction: story.jurisdiction,
    approval_pathway: story.approval_pathway,
    is_supportive_care: Boolean(story.is_supportive_care),
    correction_note: story.correction_note ? story.correction_note.trim() : null
  };
}

function openConfirmDialog(actionType) {
  const story = getSelectedStory();
  if (!story) return;

  const labels = {
    approve: state.editedIds.has(story.id)
      ? "Save edits and publish this story to today's edition"
      : "Approve and publish this story to today's edition",
    reject: "Reject this story (removes from Review Queue)",
    archive: "Archive this published story",
    add_correction: "Save editorial correction note on this published story"
  };

  state.pendingConfirm = { actionType, storyId: story.id };
  document.getElementById("confirm-action-line").textContent = labels[actionType];
  document.getElementById("confirm-story-meta").textContent =
    (story.badge || "") + " \u00B7 " + (story.cancer_tag || "") +
    (story.is_supportive_care ? " \u00B7 Supportive Care" : "");
  document.getElementById("confirm-story-headline").textContent = story.headline || "";

  const warningEl = document.getElementById("confirm-warning");
  const allWarnings = story.warnings || story.validator_warnings || [];
  if ((actionType === "approve") && allWarnings.length > 0) {
    warningEl.hidden = false;
    warningEl.textContent = "Note: " + allWarnings[0];
  } else {
    warningEl.hidden = true;
    warningEl.textContent = "";
  }

  const submitBtn = document.getElementById("confirm-submit-btn");
  submitBtn.className = actionType === "reject" || actionType === "archive"
    ? "danger-btn"
    : "primary";

  const dialog = document.getElementById("confirm-dialog");
  dialog.returnValue = "";
  dialog.showModal();
}

async function executeConfirmedDecision() {
  const pending = state.pendingConfirm;
  state.pendingConfirm = null;
  if (!pending) return;

  const story = state.stories.find((s) => s.id === pending.storyId);
  if (!story) return;

  if (IS_DEMO) {
    if (pending.actionType === "approve") {
      story.status = "published";
      showNotice("Demo Mode: moved \"" + story.headline + "\" to Published Archive (not saved).", "success");
    } else if (pending.actionType === "reject") {
      story.status = "rejected_human";
      showNotice("Demo Mode: rejected \"" + story.headline + "\" (not saved).", "success");
    } else if (pending.actionType === "archive") {
      story.status = "archived";
      showNotice("Demo Mode: archived \"" + story.headline + "\" (not saved).", "success");
    } else if (pending.actionType === "add_correction") {
      showNotice("Demo Mode: updated correction note locally (not saved).", "success");
    }
    state.editedIds.delete(story.id);
    renderQueue();
    return;
  }

  state.busy = true;
  updateSelectedBarAndButtons();
  try {
    let payload;
    if (pending.actionType === "approve") {
      payload = state.editedIds.has(story.id)
        ? { action: "edit_and_approve", storyId: story.id, edits: buildEditsPayload(story) }
        : { action: "approve", storyId: story.id };
    } else if (pending.actionType === "add_correction") {
      payload = {
        action: "add_correction",
        storyId: story.id,
        correctionNote: story.correction_note || "",
        edits: buildEditsPayload(story)
      };
    } else {
      payload = { action: pending.actionType, storyId: story.id };
    }

    const res = await callAdminStories(payload);
    if (res.editionQuota) state.editionQuota = res.editionQuota;
    showNotice("Saved decision for \"" + story.headline + "\".", "success");
    await loadLiveStories();
  } catch (err) {
    showNotice("Action rejected by server: " + err.message, "error");
  } finally {
    state.busy = false;
    updateSelectedBarAndButtons();
  }
}

function switchTab(nextTab) {
  state.tab = nextTab;
  const isQueue = nextTab === "queue";

  const tabQueue = document.getElementById("tab-queue");
  const tabArchive = document.getElementById("tab-archive");
  tabQueue.classList.toggle("is-active", isQueue);
  tabQueue.setAttribute("aria-selected", String(isQueue));
  tabArchive.classList.toggle("is-active", !isQueue);
  tabArchive.setAttribute("aria-selected", String(!isQueue));

  document.getElementById("archive-controls").hidden = isQueue;

  if (IS_DEMO) {
    renderQueue();
  } else {
    loadLiveStories();
  }
}

function wireEvents() {
  document.getElementById("tab-queue").addEventListener("click", () => switchTab("queue"));
  document.getElementById("tab-archive").addEventListener("click", () => switchTab("archive"));

  document.getElementById("archive-filter").addEventListener("change", (e) => {
    state.archiveFilter = e.target.value;
    if (IS_DEMO) {
      renderQueue();
    } else {
      loadLiveStories();
    }
  });

  document.getElementById("btn-refresh").addEventListener("click", () => {
    if (!IS_DEMO) loadLiveStories();
  });

  document.getElementById("preview-layer1-btn").addEventListener("click", () => {
    state.previewLayer = "layer1";
    document.getElementById("preview-layer1-btn").classList.add("is-active");
    document.getElementById("preview-layer1-btn").setAttribute("aria-pressed", "true");
    document.getElementById("preview-layer2-btn").classList.remove("is-active");
    document.getElementById("preview-layer2-btn").setAttribute("aria-pressed", "false");
    renderMobilePreview();
  });

  document.getElementById("preview-layer2-btn").addEventListener("click", () => {
    state.previewLayer = "layer2";
    document.getElementById("preview-layer2-btn").classList.add("is-active");
    document.getElementById("preview-layer2-btn").setAttribute("aria-pressed", "true");
    document.getElementById("preview-layer1-btn").classList.remove("is-active");
    document.getElementById("preview-layer1-btn").setAttribute("aria-pressed", "false");
    renderMobilePreview();
  });

  document.getElementById("btn-approve").addEventListener("click", () => openConfirmDialog("approve"));
  document.getElementById("btn-reject").addEventListener("click", () => openConfirmDialog("reject"));
  document.getElementById("btn-archive").addEventListener("click", () => openConfirmDialog("archive"));
  document.getElementById("btn-save-correction").addEventListener("click", () => openConfirmDialog("add_correction"));

  const dialog = document.getElementById("confirm-dialog");
  dialog.addEventListener("close", () => {
    const decision = dialog.returnValue;
    dialog.returnValue = "";
    if (decision === "confirm") {
      executeConfirmedDecision();
    } else {
      state.pendingConfirm = null;
    }
  });

  const pwdInput = document.getElementById("login-password");
  const togglePwdBtn = document.getElementById("toggle-password");
  togglePwdBtn.addEventListener("click", () => {
    const showing = pwdInput.type === "text";
    pwdInput.type = showing ? "password" : "text";
    togglePwdBtn.setAttribute("aria-pressed", String(!showing));
    togglePwdBtn.textContent = showing ? "Show" : "Hide";
  });

  document.getElementById("login-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const url = document.getElementById("supabase-url").value.trim().replace(/\/+$/, "");
    const anonKey = document.getElementById("supabase-anon-key").value.trim();
    const email = document.getElementById("login-email").value.trim();
    const password = document.getElementById("login-password").value;

    saveSupabaseConfig(url, anonKey);
    if (!email || !password) {
      setAuthStatus("Enter both email and password.");
      return;
    }

    setAuthStatus("Signing in...");
    try {
      const data = await supabaseAuthRequest("/auth/v1/token?grant_type=password", {
        method: "POST",
        body: JSON.stringify({ email, password })
      });
      await checkMfaOrEnterWorkbench(data);
    } catch (err) {
      setAuthStatus("Sign-in failed: " + err.message);
    }
  });

  document.getElementById("btn-magic-link").addEventListener("click", async () => {
    const url = document.getElementById("supabase-url").value.trim().replace(/\/+$/, "");
    const anonKey = document.getElementById("supabase-anon-key").value.trim();
    const email = document.getElementById("login-email").value.trim();
    saveSupabaseConfig(url, anonKey);

    if (!email) {
      setAuthStatus("Enter your editor email first.");
      document.getElementById("login-email").focus();
      return;
    }

    setAuthStatus("Sending magic link...");
    try {
      await supabaseAuthRequest("/auth/v1/otp", {
        method: "POST",
        body: JSON.stringify({
          email,
          create_user: false,
          options: { emailRedirectTo: window.location.origin + window.location.pathname }
        })
      });
      setAuthStatus("Magic link sent. Open the link from your email in this browser.");
    } catch (err) {
      setAuthStatus("Could not send magic link: " + err.message);
    }
  });

  document.getElementById("mfa-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    if (!state.mfaFactorId || !state.session?.access_token) return;
    const code = document.getElementById("mfa-code").value.trim();
    if (!/^\d{6}$/.test(code)) {
      setAuthStatus("Enter a 6-digit authenticator code.");
      return;
    }

    setAuthStatus("Verifying TOTP code...");
    try {
      const verified = await supabaseAuthRequest(
        "/auth/v1/factors/" + encodeURIComponent(state.mfaFactorId.factorId) + "/verify",
        {
          method: "POST",
          headers: { Authorization: "Bearer " + state.session.access_token },
          body: JSON.stringify({
            challenge_id: state.mfaFactorId.challengeId,
            code
          })
        }
      );
      state.session = { ...state.session, ...verified, aal: "aal2" };
      state.mfaFactorId = null;
      enterLiveWorkbench();
    } catch (err) {
      setAuthStatus("TOTP verification failed: " + err.message);
    }
  });

  document.getElementById("btn-mfa-cancel").addEventListener("click", () => {
    state.mfaFactorId = null;
    document.getElementById("mfa-form").hidden = true;
    document.getElementById("login-form").hidden = false;
    setAuthStatus("");
  });

  document.getElementById("btn-signout").addEventListener("click", async () => {
    if (state.session?.access_token) {
      await supabaseAuthRequest("/auth/v1/logout", {
        method: "POST",
        headers: { Authorization: "Bearer " + state.session.access_token }
      }).catch(() => {});
    }
    showAuthPanel();
  });
}

async function init() {
  wireEvents();

  if (IS_DEMO) {
    document.getElementById("demo-banner").hidden = false;
    document.getElementById("workbench-tabs").hidden = false;
    document.getElementById("workbench").hidden = false;
    document.getElementById("action-bar").hidden = false;
    state.stories = [
      ...DEMO_CANDIDATES.map((c) => ({ ...c, scores: { ...c.scores }, warnings: [...c.warnings] })),
      ...DEMO_PUBLISHED.map((c) => ({ ...c, scores: { ...c.scores }, warnings: [...c.warnings] }))
    ];
    renderQueue();
    return;
  }

  // Handle Supabase magic-link fragment callback and immediately scrub tokens from URL.
  if (window.location.hash && window.location.hash.includes("access_token=")) {
    const params = new URLSearchParams(window.location.hash.slice(1));
    const accessToken = params.get("access_token");
    window.history.replaceState(null, "", window.location.pathname + window.location.search);
    if (accessToken) {
      try {
        const user = await supabaseAuthRequest("/auth/v1/user", {
          method: "GET",
          headers: { Authorization: "Bearer " + accessToken }
        });
        await checkMfaOrEnterWorkbench({ access_token: accessToken, user });
        return;
      } catch (err) {
        setAuthStatus("Magic link sign-in failed: " + err.message);
      }
    }
  }

  showAuthPanel();
}

init();
