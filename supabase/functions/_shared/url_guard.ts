// SSRF / private-network URL guard and manual-redirect fetch wrapper.
//
// Validates that all feed, enrichment, and redirect URLs target public HTTPS
// endpoints and never localhost, .local, internal metadata endpoints, or
// private/loopback/link-local/CGNAT IPv4 or IPv6 ranges.

import type { FetchLike } from "./supabase_client.ts";

export class UnsafeUrlError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "UnsafeUrlError";
  }
}

function isPrivateOrReservedIpv4Octets(
  a: number,
  b: number,
  c: number,
  d: number,
): boolean {
  if (
    !Number.isInteger(a) || !Number.isInteger(b) ||
    !Number.isInteger(c) || !Number.isInteger(d) ||
    a < 0 || a > 255 || b < 0 || b > 255 || c < 0 || c > 255 || d < 0 ||
    d > 255
  ) {
    return true;
  }
  // 0.0.0.0/8 ("this network")
  if (a === 0) return true;
  // 10.0.0.0/8 (RFC 1918)
  if (a === 10) return true;
  // 100.64.0.0/10 (RFC 6598 CGNAT)
  if (a === 100 && b >= 64 && b <= 127) return true;
  // 127.0.0.0/8 (Loopback)
  if (a === 127) return true;
  // 169.254.0.0/16 (Link-local & cloud instance metadata)
  if (a === 169 && b === 254) return true;
  // 172.16.0.0/12 (RFC 1918)
  if (a === 172 && b >= 16 && b <= 31) return true;
  // 192.168.0.0/16 (RFC 1918)
  if (a === 192 && b === 168) return true;
  // 224.0.0.0/4 (Multicast, reserved, broadcast 255.255.255.255)
  if (a >= 224) return true;

  return false;
}

function parseIpv4Quad(host: string): [number, number, number, number] | null {
  const match = host.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/);
  if (!match) return null;
  const octets = [
    Number(match[1]),
    Number(match[2]),
    Number(match[3]),
    Number(match[4]),
  ] as [number, number, number, number];
  if (octets.some((o) => o < 0 || o > 255)) return null;
  return octets;
}

function parseIpv6Side(side: string): number[] | null {
  if (side === "") return [];
  const rawParts = side.split(":");
  const hextets: number[] = [];

  for (let i = 0; i < rawParts.length; i += 1) {
    const part = rawParts[i];
    if (part.includes(".")) {
      // Embedded IPv4 only valid at the very end of the IPv6 address.
      if (i !== rawParts.length - 1) return null;
      const quad = parseIpv4Quad(part);
      if (!quad) return null;
      hextets.push((quad[0] << 8) | quad[1]);
      hextets.push((quad[2] << 8) | quad[3]);
      continue;
    }
    if (!/^[0-9a-fA-F]{1,4}$/.test(part)) return null;
    hextets.push(Number.parseInt(part, 16));
  }
  return hextets;
}

function parseIpv6Hextets(rawIpv6: string): number[] | null {
  const withoutBrackets = rawIpv6.replace(/^\[|\]$/g, "");
  const withoutZone = withoutBrackets.split("%")[0];
  if (!withoutZone) return null;

  const compressionParts = withoutZone.split("::");
  if (compressionParts.length > 2) return null;

  if (compressionParts.length === 1) {
    const full = parseIpv6Side(compressionParts[0]);
    return full && full.length === 8 ? full : null;
  }

  const left = parseIpv6Side(compressionParts[0]);
  const right = parseIpv6Side(compressionParts[1]);
  if (!left || !right) return null;

  const missing = 8 - (left.length + right.length);
  if (missing < 1) return null;
  return [...left, ...new Array<number>(missing).fill(0), ...right];
}

function isPrivateOrReservedIpv6(rawIpv6: string): boolean {
  const h = parseIpv6Hextets(rawIpv6);
  if (!h) return true;

  // :: (unspecified) and ::1 (loopback)
  const firstSixZero = h[0] === 0 && h[1] === 0 && h[2] === 0 && h[3] === 0 &&
    h[4] === 0;
  if (firstSixZero && h[5] === 0 && h[6] === 0 && (h[7] === 0 || h[7] === 1)) {
    return true;
  }

  // fc00::/7 (Unique local addresses, fc00:: - fdff::)
  if ((h[0] & 0xfe00) === 0xfc00) return true;

  // fe80::/10 (Link-local unicast)
  if ((h[0] & 0xffc0) === 0xfe80) return true;

  // ff00::/8 (Multicast)
  if ((h[0] & 0xff00) === 0xff00) return true;

  // IPv4-mapped (::ffff:0:0/96), IPv4-compatible (::/96), or NAT64 (64:ff9b::/96)
  const isIpv4Mapped = firstSixZero && h[5] === 0xffff;
  const isIpv4Compatible = firstSixZero && h[5] === 0;
  const isNat64 = h[0] === 0x0064 && h[1] === 0xff9b && h[2] === 0 &&
    h[3] === 0 && h[4] === 0 && h[5] === 0;

  if (isIpv4Mapped || isIpv4Compatible || isNat64) {
    const a = (h[6] >> 8) & 0xff;
    const b = h[6] & 0xff;
    const c = (h[7] >> 8) & 0xff;
    const d = h[7] & 0xff;
    return isPrivateOrReservedIpv4Octets(a, b, c, d);
  }

  return false;
}

export function validatePublicHttpsUrl(rawUrl: string): URL {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl.trim());
  } catch {
    throw new UnsafeUrlError(`Invalid URL: ${rawUrl}`);
  }

  if (parsed.protocol !== "https:") {
    throw new UnsafeUrlError(`Only https:// URLs are permitted: ${rawUrl}`);
  }

  if (parsed.username || parsed.password) {
    throw new UnsafeUrlError(
      `URL credentials are not permitted: ${parsed.hostname}`,
    );
  }

  const host = parsed.hostname.toLowerCase().replace(/\.+$/, "");
  if (!host) {
    throw new UnsafeUrlError(`URL hostname is empty: ${rawUrl}`);
  }

  if (
    host === "localhost" ||
    host.endsWith(".localhost") ||
    host === "local" ||
    host.endsWith(".local") ||
    host === "internal" ||
    host.endsWith(".internal")
  ) {
    throw new UnsafeUrlError(`Blocked private/local hostname: ${host}`);
  }

  if (host.startsWith("[") || host.includes(":")) {
    if (isPrivateOrReservedIpv6(host)) {
      throw new UnsafeUrlError(`Blocked private/reserved IPv6 host: ${host}`);
    }
    return parsed;
  }

  // Reject single-label non-FQDN hostnames or raw integer/hex IP representations.
  if (!host.includes(".") || /^\d+$/.test(host)) {
    throw new UnsafeUrlError(`Blocked non-public hostname: ${host}`);
  }

  const ipv4 = parseIpv4Quad(host);
  if (ipv4) {
    if (isPrivateOrReservedIpv4Octets(ipv4[0], ipv4[1], ipv4[2], ipv4[3])) {
      throw new UnsafeUrlError(`Blocked private/reserved IPv4 host: ${host}`);
    }
    return parsed;
  }

  return parsed;
}

export function isPublicHttpsUrl(rawUrl: string): boolean {
  try {
    validatePublicHttpsUrl(rawUrl);
    return true;
  } catch {
    return false;
  }
}

const REDIRECT_STATUSES = new Set([301, 302, 303, 307, 308]);

export interface SafeFetchOptions {
  fetchImpl?: FetchLike;
  maxRedirects?: number;
  timeoutMs?: number;
}

export async function safeFetch(
  url: string,
  init: RequestInit = {},
  options: SafeFetchOptions = {},
): Promise<Response> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const maxRedirects = options.maxRedirects ?? 3;
  const timeoutMs = options.timeoutMs ?? 15000;

  let currentUrl = url;
  const currentInit: RequestInit = { ...init };

  for (let hop = 0; hop <= maxRedirects; hop += 1) {
    const validated = validatePublicHttpsUrl(currentUrl);
    const res = await fetchImpl(validated.toString(), {
      ...currentInit,
      redirect: "manual",
      signal: currentInit.signal ?? AbortSignal.timeout(timeoutMs),
    });

    if (!REDIRECT_STATUSES.has(res.status)) {
      return res;
    }

    const location = res.headers.get("location");
    if (!location) {
      return res;
    }

    await res.body?.cancel?.().catch(() => {});

    if (hop >= maxRedirects) {
      throw new UnsafeUrlError(
        `Exceeded maximum redirect hops (${maxRedirects}) for ${url}`,
      );
    }

    const nextUrl = new URL(location, validated).toString();
    validatePublicHttpsUrl(nextUrl);
    currentUrl = nextUrl;

    const method = (currentInit.method ?? "GET").toUpperCase();
    if (
      res.status === 303 ||
      ((res.status === 301 || res.status === 302) && method === "POST")
    ) {
      currentInit.method = "GET";
      delete currentInit.body;
    }
  }

  throw new UnsafeUrlError(
    `Exceeded maximum redirect hops (${maxRedirects}) for ${url}`,
  );
}
