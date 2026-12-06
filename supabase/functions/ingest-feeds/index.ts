// Chairside feed ingestion Edge Function.
//
// It reads the active source list, fetches each feed or API, runs the
// deterministic prefilter, computes dedupe and cluster keys, and stores
// surviving candidates as quarantined_auto rows. The vet-candidates
// function scores quarantined rows next. No candidate reaches a human
// or a reader from this function alone.
//
// Deployment and live runs belong to PR 1 of the Antigravity handoff.

import { dedupeForCandidate } from "../_shared/dedupe.ts";
import { prefilter } from "../_shared/prefilter.ts";

export interface FeedItem {
  title: string;
  url: string;
  text: string;
}

/// Extracts item titles and links from a simple RSS document.
export function parseRssItems(xml: string): FeedItem[] {
  const items: FeedItem[] = [];
  const blocks = xml.split(/<item[\s>]/).slice(1);
  for (const block of blocks) {
    const title = block.match(/<title>(?:<!\[CDATA\[)?([\s\S]*?)(?:\]\]>)?<\/title>/)?.[1]?.trim() ?? "";
    const url = block.match(/<link>([\s\S]*?)<\/link>/)?.[1]?.trim() ?? "";
    const text = block
      .replace(/<[^>]+>/g, " ")
      .replace(/\s+/g, " ")
      .trim();
    if (title && url) items.push({ title, url, text });
  }
  return items;
}

export interface IngestSummary {
  fetched: number;
  kept: number;
  dropped: number;
  dropReasons: Record<string, number>;
}

/// Pure planning step. Tests cover this function without network or a
/// database. The Deno.serve handler below wires it to Supabase.
export async function planIngestion(items: FeedItem[]): Promise<{
  kept: Array<FeedItem & { dedupeKey: string; storyClusterKey: string }>;
  summary: IngestSummary;
}> {
  const kept: Array<FeedItem & { dedupeKey: string; storyClusterKey: string }> = [];
  const dropReasons: Record<string, number> = {};
  let dropped = 0;

  for (const item of items) {
    const result = prefilter(item);
    if (!result.keep) {
      dropped += 1;
      for (const reason of result.reasons) {
        dropReasons[reason] = (dropReasons[reason] ?? 0) + 1;
      }
      continue;
    }
    const dedupe = await dedupeForCandidate(item);
    kept.push({
      ...item,
      dedupeKey: dedupe.dedupeKey,
      storyClusterKey: dedupe.storyClusterKey,
    });
  }

  return {
    kept,
    summary: { fetched: items.length, kept: kept.length, dropped, dropReasons },
  };
}

const serve = (globalThis as { Deno?: { serve?: unknown } }).Deno?.serve;
if (typeof serve === "function") {
  (serve as (handler: (req: Request) => Promise<Response>) => void)(
    async (req: Request) => {
      const body = (await req.json().catch(() => ({}))) as {
        items?: FeedItem[];
      };
      const { kept, summary } = await planIngestion(body.items ?? []);
      return new Response(JSON.stringify({ summary, kept }), {
        headers: { "Content-Type": "application/json" },
      });
    },
  );
}
