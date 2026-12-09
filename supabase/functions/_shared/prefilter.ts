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
  requirePublishedAt?: boolean;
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

const ARCHIVE_HOST_RE = /(?:^|\.)(archive-it\.org|web\.archive\.org)$/i;

const ARCHIVE_URL_FALLBACK_RE = /\b(?:archive-it\.org|web\.archive\.org)\b/i;

const FDA_HUB_PATH_RE =
  /(?:^|\/)(?:(?:ongoing|verified-clinical-benefit|withdrawn|other)-cancer-accelerated-approvals|oncology-cancerhematologic-malignancies-approval-notifications)\/?$/i;

const GOV_UK_COLLECTIONS_PATH_RE = /\/government\/collections(?:\/|$)/i;

const INDEX_OR_ROUNDUP_TITLE_PATTERNS: RegExp[] = [
  /\bmeeting\s+highlights\s+from\s+the\b.*\b(?:committee|chmp|prac|cat|comp)\b/i,
  /\b(?:a\s+conversation\s+with|q\s*&\s*a\s+with|interview\s+with)\b/i,
  /\b(?:reflections\s+on\s+progress|top\s+priorities\s+from|year\s+in\s+review)\b/i,
  /\b(?:swears\s+in|sworn\s+in\s+as\s+director|named\s+director\s+of|appointed\s+director)\b/i,
  /\b(?:funding\s+opportunity|doubles\s+.*\s+research\s+funding|grant\s+awards?\s+announced)\b/i,
  /#medsafetyweek\b/i,
  /\b(?:regulatory\s+sandbox\s+for\s+ai|work[-\s]sharing\s+initiatives?|innovative\s+devices\s+access\s+pathway|use\s+of\s+real[-\s]world\s+data\s+in\s+clinical\s+studies\s+to\s+support\s+regulatory\s+decisions)\b/i,
];

const PAYWALL_STAT_PLUS_RE = /^\s*stat\+\s*:/i;

const GENERAL_FEED_SOURCE_RE =
  /\b(fda\s+press\s+releases|fda\s+biologics|fda\s+medwatch|openfda\s+drug\s+approvals|european\s+medicines\s+agency|uk\s+mhra|nice\b|npr\b|stat\s+news|press\s+releases)\b/i;

const GENERAL_FEED_URL_RE =
  /(fda\.gov\/.*(?:press-releases|biologics|medwatch)|api\.fda\.gov\/drug\/drugsfda\.json|ema\.europa\.eu|gov\.uk\/drug-safety-update|nice\.org\.uk\/guidance|recalls-rappels\.canada\.ca|feeds\.npr\.org|statnews\.com\/category\/(?:biotech|pharma|in-the-lab))/i;

export const ONCOLOGY_OR_SUPPORTIVE_TOPIC_RE =
  /\b(cancers?|oncolog(?:y|ic|ist|ists)|tumou?rs?|[a-z]*(?:carcinomas?|sarcomas?|blastomas?|gliomas?|mesotheliomas?|astrocytomas?|ependymomas?|meningiomas?|melanomas?|lymphomas?|myelomas?)|leuk(?:a)?emias?|neoplasms?|metastat(?:ic|is)|metastases|chemotherap(?:y|ies)|immunotherap(?:y|ies)|radiotherap(?:y|ies)|radiation\s+therapy|antibody[-\s]drug\s+conjugates?|car[-\s]?t|graft[-\s]versus[-\s]host|gvhd|myelodysplast(?:ic|ia)|myelofibrosis|supportive\s+care|palliative\s+care|chemotherapy[-\s]induced|febrile\s+neutropenia|antiemetic|mucositis|lymphedema|antineoplastic|hematolog(?:y|ic)\s+malignanc(?:y|ies)|solid\s+tumou?rs?|stem\s+cell\s+transplants?)\b/i;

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
const PROTOCOL_BODY_RE =
  /\b(?:this\s+(?:article|paper|manuscript|publication)\s+(?:describes|presents|outlines|reports)\s+(?:the\s+)?(?:study|trial)\s+protocol|(?:study|trial)\s+protocol\s*(?::|for\s+(?:a|an|the)\s+(?:randomized|randomised|phase|multicenter|multi-center|multicentre|clinical|prospective|open-label|double-blind|pragmatic))|protocol\s+for\s+(?:a|an)\s+(?:randomized|randomised|phase|multicenter|multi-center|multicentre|clinical|cochrane|systematic)|trials?\s+in\s+progress)\b/i;

const ERRATUM_TITLE_RE =
  /\b(erratum|errata|corrigendum|retraction\s+note|expression\s+of\s+concern|author\s+correction|publisher\s+correction|published\s+erratum)\b|^\s*retracted\s*:/i;

const COMMENTARY_TITLE_RE =
  /\b(commentary|editorial|viewpoint|opinion|correspondence|letter\s+to\s+the\s+editor|in\s+reply|podcast|webinar|obituary|book\s+review)\b|^\s*perspective\s*:|:\s*(?:a\s+)?perspective\b/i;

const RECALL_TITLE_RE =
  /\b(voluntary\s+recall|recalls?|class\s+i+\s+recall|warning\s+letter|import\s+alert|counterfeit|contaminated|outbreak\s+investigation)\b/i;

const SCARE_HEADLINE_RE =
  /\b(increases?\s+(?:the\s+)?risk\s+of\s+cancer|linked\s+to\s+(?:higher\s+)?cancer\s+risk|causes?\s+cancer|cancer[-\s]causing)\b/i;

const PAYWALL_SNIPPET_RE =
  /\b(purchase\s+access|subscribe\s+to\s+read\s+full|subscribe\s+to\s+continue\s+reading|buy\s+this\s+article|rent\s+or\s+buy\s+this\s+article|get\s+full\s+access\s+to\s+this\s+article|sign\s+in\s+to\s+(?:read|view)\s+(?:the\s+)?full|log\s+in\s+to\s+(?:read|view)\s+(?:the\s+)?full|you\s+do\s+not\s+currently\s+have\s+access|institutional\s+access\s+required)\b/i;

const HOSPITAL_MARKETING_RE =
  /\b(schedule\s+an\s+appointment\s+at|ranked\s+#\s*1\s+cancer\s+center|ranked\s+no\.?\s*1\s+cancer\s+center|call\s+our\s+clinic\s+today|request\s+an\s+appointment\s+(?:at|with)\s+our|book\s+a\s+consultation\s+(?:at|with)\s+our|our\s+award[-\s]winning\s+cancer\s+center)\b/i;

const GUIDELINE_RE =
  /\b(guideline|guidelines|practice\s+guideline|consensus\s+statement|cochrane\s+(?:review|database)|systematic\s+review)\b/i;

export function countSubstantiveWords(text: string): number {
  const withoutUrls = text.replace(/https?:\/\/\S+/gi, " ");
  const matches = withoutUrls.match(/[a-zA-Z0-9]+(?:[-'.][a-zA-Z0-9]+)*/g);
  return matches ? matches.length : 0;
}

function isPressWireUrl(rawUrl: string): boolean {
  try {
    const parsed = new URL(rawUrl);
    if (PRESS_WIRE_HOST_RE.test(parsed.hostname)) return true;
  } catch {
    // Fall through to lexical host check when URL is malformed.
  }
  return PRESS_WIRE_URL_FALLBACK_RE.test(rawUrl);
}

function isBlockedIndexOrRoundupUrl(rawUrl: string): boolean {
  const trimmed = rawUrl.trim();
  if (!trimmed) return false;
  try {
    const parsed = new URL(trimmed);
    if (ARCHIVE_HOST_RE.test(parsed.hostname)) return true;
    const path = parsed.pathname;
    if (FDA_HUB_PATH_RE.test(path) || GOV_UK_COLLECTIONS_PATH_RE.test(path)) {
      return true;
    }
    return false;
  } catch {
    const pathOnly = trimmed.split(/[?#]/)[0] ?? "";
    return ARCHIVE_URL_FALLBACK_RE.test(trimmed) ||
      FDA_HUB_PATH_RE.test(pathOnly) ||
      GOV_UK_COLLECTIONS_PATH_RE.test(pathOnly);
  }
}

export function isGeneralFeedItem(input: PrefilterInput): boolean {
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

  if (PAYWALL_SNIPPET_RE.test(haystack) || countSubstantiveWords(text) < 40) {
    reasons.push("paywall_or_stub_snippet");
  }

  if (HOSPITAL_MARKETING_RE.test(haystack)) {
    reasons.push("hospital_promotional_marketing");
  }

  if (isPressWireUrl(url)) {
    reasons.push("press_wire");
  }

  if (
    isBlockedIndexOrRoundupUrl(url) ||
    hasAnyMatch(title, INDEX_OR_ROUNDUP_TITLE_PATTERNS)
  ) {
    reasons.push("blocked_index_or_roundup");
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

  const requirePublishedAt = input.requirePublishedAt ?? true;
  const publishedDate = parseDateValue(input.publishedAt);
  if (requirePublishedAt && !publishedDate) {
    reasons.push("missing_published_date");
  } else if (publishedDate) {
    const now = input.now ?? new Date();
    const ageDays = (now.getTime() - publishedDate.getTime()) / 86_400_000;
    const isGuideline = input.isGuideline === true ||
      GUIDELINE_RE.test(haystack);
    const maxAgeDays = isGuideline ? 90 : 30;
    if (ageDays < -60) {
      reasons.push("invalid_future_published_date");
    } else if (ageDays > maxAgeDays) {
      reasons.push(
        isGuideline ? "stale_guideline_over_90d" : "stale_item_over_30d",
      );
    }
  }

  return { keep: reasons.length === 0, reasons };
}
