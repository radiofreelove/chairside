// Deterministic prefilter for Chairside ingestion.
//
// Runs before any language model or external enrichment API sees a candidate.
// Enforces oncology/supportive-care topic relevance on general feeds, word-
// boundary separation of human clinical cohorts from preclinical markers,
// editorial exclusions (protocols, errata, commentaries, recalls, press wires,
// STAT+ paywalls, epidemiology scare headlines), and recency windows.

export interface PrefilterInput {
  title: string;
  url: string;
  text: string;
  sourceName?: string;
  feedUrl?: string;
  isGeneralFeed?: boolean;
  publishedAt?: string | Date | null;
  now?: Date;
  isGuideline?: boolean;
}

export interface PrefilterResult {
  keep: boolean;
  reasons: string[];
}

const PRESS_WIRE_HOST_RE =
  /(?:^|\.)(prnewswire\.com|businesswire\.com|globenewswire\.com|eurekalert\.org|accesswire\.com)$/i;

const PRESS_WIRE_URL_FALLBACK_RE =
  /\b(prnewswire|businesswire|globenewswire|eurekalert|accesswire)\b/i;

const PAYWALL_STAT_PLUS_RE = /^\s*stat\+\s*:/i;

const GENERAL_FEED_SOURCE_RE =
  /\b(fda\s+press\s+releases|fda\s+biologics|openfda\s+drug\s+approvals|npr\b|stat\s+news|press\s+releases)\b/i;

const GENERAL_FEED_URL_RE =
  /(fda\.gov\/.*(?:press-releases|biologics)|api\.fda\.gov\/drug\/drugsfda\.json|feeds\.npr\.org|statnews\.com\/category\/(?:biotech|pharma|in-the-lab))/i;

const ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE =
  /\b(cancers?|oncolog(?:y|ic|ist|ists)|tumou?rs?|carcinomas?|sarcomas?|melanomas?|leuk(?:a)?emias?|lymphomas?|myelomas?|gliomas?|glioblastomas?|mesotheliomas?|neoplasms?|metastat(?:ic|is)|metastases|chemotherap(?:y|ies)|immunotherap(?:y|ies)|radiotherap(?:y|ies)|radiation\s+therapy|antibody[-\s]drug\s+conjugates?|car[-\s]?t|graft[-\s]versus[-\s]host|gvhd|myelodysplast(?:ic|ia)|myelofibrosis|supportive\s+care|palliative\s+care|chemotherapy[-\s]induced|febrile\s+neutropenia|antiemetic|mucositis|lymphedema|antineoplastic|hematolog(?:y|ic)\s+malignanc(?:y|ies)|solid\s+tumou?rs?|stem\s+cell\s+transplants?)\b/i;

const PRECLINICAL_PATTERNS: RegExp[] = [
  /\bmice\b/i,
  /\bmouse\b/i,
  /\bmurine\b/i,
  /\bxenografts?\b/i,
  /\brats?\b/i,
  /\bcell\s+lines?\b/i,
  /\borganoids?\b/i,
  /\bin\s+vitro\b/i,
  /\bpreclinical\b/i,
  /\bpetri\s+dish(?:es)?\b/i,
];

const HUMAN_COHORT_PATTERNS: RegExp[] = [
  /\bphase\s+(?:i{1,3}|iv|[1-4])(?:\s*\/\s*(?:i{1,3}|iv|[1-4]))?\s+(?:clinical\s+|randomized\s+|randomised\s+|double[-\s]blind\s+|open[-\s]label\s+|multicenter\s+|multi-center\s+|multicentre\s+)?(?:trial|study|studies|cohort|results|data)\b/i,
  /\b(?:randomized|randomised)\s+(?:controlled\s+|double[-\s]blind\s+|open[-\s]label\s+|phase\s+(?:i{1,3}|iv|[1-4])\s+)?(?:trial|study)\b/i,
  /\b(?:multicenter|multi-center|multicentre)\s+(?:clinical\s+)?(?:trial|study)\b/i,
  /\b\d[\d,]*\s+(?:adult\s+|pediatric\s+|enrolled\s+|randomized\s+|randomised\s+|eligible\s+|evaluable\s+|treated\s+)?patients\b/i,
  /\b(?:enrolled|randomized|randomised|treated|evaluated|recruited)\s+\d[\d,]*\s+(?:adult\s+|pediatric\s+)?patients\b/i,
  /\bpatients\s+(?:were\s+)?(?:enrolled|randomized|randomised|assigned|treated)\b/i,
  /\bfda\s+(?:approves?|approved|grants?\s+(?:accelerated\s+|regular\s+|traditional\s+)?approval|cleared)\b/i,
  /\b(?:ema|mhra|health\s+canada)\s+(?:approves?|approved|recommends?\s+approval)\b/i,
  /\b(?:clinical\s+practice\s+guideline|asco\s+guideline|esmo\s+guideline|nccn\s+guideline|mascc\s+guideline)\b/i,
  /\bnct\d{8}\b/i,
];

const PROTOCOL_TITLE_RE =
  /\b(study\s+protocol|trials?\s+in\s+progress|protocol\s+for\s+a\b|cochrane\s+protocol)\b|\(\s*protocol\s*\)/i;
const PROTOCOL_BODY_RE = /\b(study\s+protocol|trials?\s+in\s+progress)\b/i;

const ERRATUM_TITLE_RE =
  /\b(erratum|errata|corrigendum|retraction\s+note|expression\s+of\s+concern|author\s+correction|publisher\s+correction|published\s+erratum)\b|^\s*retracted\s*:/i;

const COMMENTARY_TITLE_RE =
  /\b(commentary|editorial|viewpoint|opinion|correspondence|letter\s+to\s+the\s+editor|in\s+reply|podcast|webinar|obituary|book\s+review)\b|^\s*perspective\s*:|:\s*(?:a\s+)?perspective\b/i;

const RECALL_TITLE_RE =
  /\b(voluntary\s+recall|recalls?|class\s+i+\s+recall|warning\s+letter|import\s+alert|counterfeit|contaminated|outbreak\s+investigation)\b/i;

const SCARE_HEADLINE_RE =
  /\b(increases?\s+(?:the\s+)?risk\s+of\s+cancer|linked\s+to\s+(?:higher\s+)?cancer\s+risk|causes?\s+cancer|cancer[-\s]causing)\b/i;

const GUIDELINE_RE =
  /\b(guideline|guidelines|practice\s+guideline|consensus\s+statement|cochrane\s+(?:review|database)|systematic\s+review)\b/i;

function isPressWireUrl(rawUrl: string): boolean {
  try {
    const parsed = new URL(rawUrl);
    if (PRESS_WIRE_HOST_RE.test(parsed.hostname)) return true;
  } catch {
    // Fall through to lexical host check when URL is malformed.
  }
  return PRESS_WIRE_URL_FALLBACK_RE.test(rawUrl);
}

function isGeneralFeedItem(input: PrefilterInput): boolean {
  if (input.isGeneralFeed === true) return true;
  if (input.isGeneralFeed === false) return false;
  const sourceLabel = `${input.sourceName ?? ""} ${input.feedUrl ?? ""}`;
  return GENERAL_FEED_SOURCE_RE.test(sourceLabel) ||
    GENERAL_FEED_URL_RE.test(sourceLabel) ||
    GENERAL_FEED_URL_RE.test(input.url);
}

function hasAnyMatch(text: string, patterns: RegExp[]): boolean {
  return patterns.some((pattern) => pattern.test(text));
}

function parseDateValue(
  value: string | Date | null | undefined,
): Date | null {
  if (!value) return null;
  if (value instanceof Date) {
    return Number.isNaN(value.getTime()) ? null : value;
  }
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

export function prefilter(input: PrefilterInput): PrefilterResult {
  const reasons: string[] = [];
  const title = input.title ?? "";
  const url = input.url ?? "";
  const text = input.text ?? "";
  const haystack = `${title} ${text}`.trim();

  if (PAYWALL_STAT_PLUS_RE.test(title)) {
    reasons.push("paywalled_stat_plus");
  }

  if (isPressWireUrl(url)) {
    reasons.push("press_wire");
  }

  if (SCARE_HEADLINE_RE.test(title)) {
    reasons.push("epidemiology_scare_headline");
  }

  if (PROTOCOL_TITLE_RE.test(title) || PROTOCOL_BODY_RE.test(haystack)) {
    reasons.push("blocked_protocol");
  }

  if (ERRATUM_TITLE_RE.test(title)) {
    reasons.push("blocked_erratum");
  }

  if (COMMENTARY_TITLE_RE.test(title)) {
    reasons.push("blocked_commentary");
  }

  if (RECALL_TITLE_RE.test(title)) {
    reasons.push("blocked_recall");
  }

  if (
    isGeneralFeedItem(input) &&
    !ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE.test(haystack)
  ) {
    reasons.push("non_oncology_general_feed");
  }

  const titlePreclinical = hasAnyMatch(title, PRECLINICAL_PATTERNS);
  const titleHuman = hasAnyMatch(title, HUMAN_COHORT_PATTERNS);
  const haystackPreclinical = hasAnyMatch(haystack, PRECLINICAL_PATTERNS);
  const haystackHuman = hasAnyMatch(haystack, HUMAN_COHORT_PATTERNS);

  if (titlePreclinical && !titleHuman) {
    reasons.push("preclinical_title");
  } else if (haystackPreclinical && !haystackHuman) {
    reasons.push("preclinical_no_human_markers");
  }

  const publishedDate = parseDateValue(input.publishedAt);
  if (publishedDate) {
    const now = input.now ?? new Date();
    const ageDays = (now.getTime() - publishedDate.getTime()) / 86_400_000;
    const isGuideline = input.isGuideline === true ||
      GUIDELINE_RE.test(haystack);
    const maxAgeDays = isGuideline ? 90 : 30;
    if (ageDays > maxAgeDays) {
      reasons.push(
        isGuideline ? "stale_guideline_over_90d" : "stale_item_over_30d",
      );
    }
  }

  return { keep: reasons.length === 0, reasons };
}
