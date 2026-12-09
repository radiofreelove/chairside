// Lightweight PostgREST + Supabase Auth client for Edge Functions.
//
// Uses Web Standard fetch + AbortSignal.timeout with zero external CDN
// dependencies so Edge Functions stay fast, deterministic, and verifiable.

import { readEnv } from "./edge_auth.ts";

export type FetchLike = typeof fetch;

export interface SupabaseConfig {
  url: string;
  serviceRoleKey: string;
  anonKey?: string;
}

export interface AuthUser {
  id: string;
  email?: string;
  app_metadata?: Record<string, unknown>;
  user_metadata?: Record<string, unknown>;
}

export interface SupabaseAdminClient {
  auth: {
    getUser(jwt: string): Promise<{
      data: { user: AuthUser | null };
      error: string | null;
    }>;
  };
  select<T>(table: string, query?: string): Promise<T[]>;
  insert<T>(
    table: string,
    rows: unknown | unknown[],
    options?: {
      returning?: boolean;
      onConflict?: string;
      ignoreDuplicates?: boolean;
    },
  ): Promise<T[]>;
  upsert<T>(
    table: string,
    rows: unknown | unknown[],
    onConflict: string,
  ): Promise<T[]>;
  update<T>(
    table: string,
    query: string,
    patch: Record<string, unknown>,
  ): Promise<T[]>;
}

export function getSupabaseConfigFromEnv(): SupabaseConfig | null {
  const url = readEnv("SUPABASE_URL")?.replace(/\/+$/, "");
  const serviceRoleKey = readEnv("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = readEnv("SUPABASE_ANON_KEY");
  if (!url || !serviceRoleKey) return null;
  return { url, serviceRoleKey, anonKey };
}

export function createSupabaseAdminClient(
  config: SupabaseConfig,
  fetchImpl: FetchLike = fetch,
): SupabaseAdminClient {
  const baseUrl = config.url.replace(/\/+$/, "");

  async function requestJson<T>(
    path: string,
    init: RequestInit,
  ): Promise<T> {
    const res = await fetchImpl(`${baseUrl}${path}`, {
      ...init,
      signal: AbortSignal.timeout(15000),
    });
    const text = await res.text();
    if (!res.ok) {
      throw new Error(
        `Supabase request failed (${res.status} ${path}): ${text.slice(0, 300)}`,
      );
    }
    if (!text) return [] as unknown as T;
    return JSON.parse(text) as T;
  }

  function serviceHeaders(
    extra: Record<string, string> = {},
  ): Record<string, string> {
    return {
      apikey: config.serviceRoleKey,
      Authorization: `Bearer ${config.serviceRoleKey}`,
      "Content-Type": "application/json",
      ...extra,
    };
  }

  return {
    auth: {
      async getUser(jwt: string) {
        if (!jwt || jwt.trim().length === 0) {
          return { data: { user: null }, error: "Missing bearer token" };
        }
        try {
          const res = await fetchImpl(`${baseUrl}/auth/v1/user`, {
            method: "GET",
            headers: {
              apikey: config.anonKey || config.serviceRoleKey,
              Authorization: `Bearer ${jwt}`,
            },
            signal: AbortSignal.timeout(15000),
          });
          if (!res.ok) {
            const msg = await res.text().catch(() => "");
            return {
              data: { user: null },
              error: `Auth verification failed (${res.status}): ${msg.slice(0, 160)}`,
            };
          }
          const user = (await res.json()) as AuthUser;
          if (!user || !user.id) {
            return { data: { user: null }, error: "Invalid user payload" };
          }
          return { data: { user }, error: null };
        } catch (err) {
          return {
            data: { user: null },
            error: err instanceof Error ? err.message : String(err),
          };
        }
      },
    },

    async select<T>(table: string, query = ""): Promise<T[]> {
      const qs = query ? (query.startsWith("?") ? query : `?${query}`) : "";
      return await requestJson<T[]>(`/rest/v1/${table}${qs}`, {
        method: "GET",
        headers: serviceHeaders(),
      });
    },

    async insert<T>(
      table: string,
      rows: unknown | unknown[],
      options: {
        returning?: boolean;
        onConflict?: string;
        ignoreDuplicates?: boolean;
      } = {},
    ): Promise<T[]> {
      const returning = options.returning ?? true;
      const onConflictQuery = options.onConflict
        ? `?on_conflict=${encodeURIComponent(options.onConflict)}`
        : "";
      const preferParts = [
        options.ignoreDuplicates ? "resolution=ignore-duplicates" : null,
        returning ? "return=representation" : "return=minimal",
      ].filter(Boolean);
      return await requestJson<T[]>(`/rest/v1/${table}${onConflictQuery}`, {
        method: "POST",
        headers: serviceHeaders({
          Prefer: preferParts.join(","),
        }),
        body: JSON.stringify(rows),
      });
    },

    async upsert<T>(
      table: string,
      rows: unknown | unknown[],
      onConflict: string,
    ): Promise<T[]> {
      return await requestJson<T[]>(
        `/rest/v1/${table}?on_conflict=${encodeURIComponent(onConflict)}`,
        {
          method: "POST",
          headers: serviceHeaders({
            Prefer: "resolution=merge-duplicates,return=representation",
          }),
          body: JSON.stringify(rows),
        },
      );
    },

    async update<T>(
      table: string,
      query: string,
      patch: Record<string, unknown>,
    ): Promise<T[]> {
      const qs = query.startsWith("?") ? query : `?${query}`;
      return await requestJson<T[]>(`/rest/v1/${table}${qs}`, {
        method: "PATCH",
        headers: serviceHeaders({
          Prefer: "return=representation",
        }),
        body: JSON.stringify(patch),
      });
    },
  };
}
