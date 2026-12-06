// Deterministic prefilter for Chairside ingestion.
//
// This filter runs before any language model sees a candidate. It drops
// paywalled items, press wires, preclinical animal or cell work with no
// human clinical markers, and epidemiological scare headlines.

export interface PrefilterInput {
  title: string;
  url: string;
  text: string;
}

export interface PrefilterResult {
  keep: boolean;
  reasons: string[];
}

const PRESS_WIRE_HOSTS = [
  "prnewswire",
  "businesswire",
  "globenewswire",
  "eurekalert",
];

const PRECLINICAL_MARKERS = [
  "xenograft",
  "murine",
  "mouse model",
  "mice",
  "in vitro",
  "organoid",
  "petri",
];

const HUMAN_CLINICAL_MARKERS = [
  "phase i",
  "phase ii",
  "phase iii",
  "phase 1",
  "phase 2",
  "phase 3",
  "patients",
  "fda approv",
];

const SCARE_PHRASES = [
  "increases risk of cancer",
  "linked to cancer risk",
  "causes cancer",
];

export function prefilter(input: PrefilterInput): PrefilterResult {
  const reasons: string[] = [];
  const title = input.title.toLowerCase();
  const url = input.url.toLowerCase();
  const haystack = `${input.title} ${input.text}`.toLowerCase();

  if (title.startsWith("stat+:")) {
    reasons.push("paywalled_stat_plus");
  }
  if (PRESS_WIRE_HOSTS.some((host) => url.includes(host))) {
    reasons.push("press_wire");
  }
  const hasPreclinical = PRECLINICAL_MARKERS.some((m) => haystack.includes(m));
  const hasHuman = HUMAN_CLINICAL_MARKERS.some((m) => haystack.includes(m));
  if (hasPreclinical && !hasHuman) {
    reasons.push("preclinical_no_human_markers");
  }
  if (SCARE_PHRASES.some((phrase) => title.includes(phrase))) {
    reasons.push("epidemiology_scare_headline");
  }

  return { keep: reasons.length === 0, reasons };
}
