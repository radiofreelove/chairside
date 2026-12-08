// Constant-time edge authentication for cron-invoked Edge Functions.
//
// Enforces POST-only requests and constant-time comparison of the
// X-Chairside-Cron-Secret header against CHAIRSIDE_CRON_SECRET. Requests
// carrying only SUPABASE_ANON_KEY or unprivileged user JWTs are explicitly
// rejected with 401/403.

export function readEnv(name: string): string | undefined {
  try {
    const deno = (globalThis as {
      Deno?: { env?: { get?: (key: string) => string | undefined } };
    }).Deno;
    return deno?.env?.get?.(name);
  } catch {
    return undefined;
  }
}

export function jsonResponse(
  body: unknown,
  status = 200,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      ...extraHeaders,
    },
  });
}

export function constantTimeEqual(a: string, b: string): boolean {
  const encoder = new TextEncoder();
  const aBytes = encoder.encode(a);
  const bBytes = encoder.encode(b);
  const maxLen = Math.max(aBytes.length, bBytes.length);
  let diff = aBytes.length ^ bBytes.length;
  for (let i = 0; i < maxLen; i += 1) {
    diff |= (aBytes[i] ?? 0) ^ (bBytes[i] ?? 0);
  }
  return diff === 0 && aBytes.length > 0;
}

export type CronAuthResult =
  | { ok: true }
  | { ok: false; response: Response };

export function verifyCronRequest(
  req: Request,
  expectedSecret?: string | null,
): CronAuthResult {
  if (req.method !== "POST") {
    return {
      ok: false,
      response: jsonResponse(
        { error: "Method not allowed. POST required." },
        405,
        { Allow: "POST" },
      ),
    };
  }

  const secret = expectedSecret === undefined
    ? readEnv("CHAIRSIDE_CRON_SECRET")
    : expectedSecret;

  if (!secret || secret.trim().length === 0) {
    return {
      ok: false,
      response: jsonResponse(
        { error: "CHAIRSIDE_CRON_SECRET is not configured." },
        500,
      ),
    };
  }

  const provided = req.headers.get("X-Chairside-Cron-Secret");
  if (provided === null || provided.length === 0) {
    const hasBearerOrApiKey = req.headers.has("authorization") ||
      req.headers.has("apikey");
    if (hasBearerOrApiKey) {
      return {
        ok: false,
        response: jsonResponse(
          {
            error:
              "Forbidden: X-Chairside-Cron-Secret is required; SUPABASE_ANON_KEY and user JWTs are rejected.",
          },
          403,
        ),
      };
    }
    return {
      ok: false,
      response: jsonResponse(
        { error: "Unauthorized: missing X-Chairside-Cron-Secret header." },
        401,
      ),
    };
  }

  if (!constantTimeEqual(provided, secret)) {
    return {
      ok: false,
      response: jsonResponse(
        { error: "Forbidden: invalid X-Chairside-Cron-Secret header." },
        403,
      ),
    };
  }

  return { ok: true };
}
