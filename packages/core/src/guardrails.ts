import type { LLMProviderKind, RefinementRequest } from './models.ts';

/** Estimates tokens: about 1.8 characters per token in Persian script and 4 in ASCII. */
export function estimateTokens(text: string): number {
  if (!text) return 0;
  let ascii = 0;
  let other = 0;
  for (const ch of text) {
    if (ch.codePointAt(0)! < 128) ascii += 1;
    else other += 1;
  }
  return Math.max(1, Math.ceil(other / 1.8 + ascii / 4));
}

export const MAX_INPUT_CHARACTERS = 4000;
export const MAX_REQUESTS_PER_MINUTE = 12;
const MAX_OUTPUT_TOKENS = 4096;

/** Output ceiling in proportion to the input, so a short edit cannot turn into a long, costly answer. */
export function recommendedMaxOutputTokens(input: string): number {
  return Math.min(MAX_OUTPUT_TOKENS, Math.max(256, estimateTokens(input) * 3 + 128));
}

export function refinementCacheKey(
  request: RefinementRequest,
  provider: LLMProviderKind,
  model: string
): string {
  return JSON.stringify([
    provider,
    model,
    request.text,
    request.tone,
    request.pronoun,
    request.taarof,
    [...request.modifiers].sort(),
    request.customInstruction?.trim() || null,
    request.isDraftFromPrompt ?? false
  ]);
}

export type CacheEntry = [key: string, text: string, savedAt: number];

/** Least-recently-used answers with a time limit. `entries` can be stored and passed back in. */
export class ResponseCache {
  private map: Map<string, { text: string; savedAt: number }>;
  private readonly maxEntries: number;
  private readonly ttlMs: number;

  constructor(entries: readonly CacheEntry[] = [], maxEntries = 40, ttlMs = 15 * 60_000) {
    this.map = new Map(entries.map(([key, text, savedAt]) => [key, { text, savedAt }]));
    this.maxEntries = maxEntries;
    this.ttlMs = ttlMs;
  }

  get(key: string, now = Date.now()): string | null {
    const entry = this.map.get(key);
    if (!entry) return null;
    this.map.delete(key);
    if (now - entry.savedAt > this.ttlMs) return null;
    this.map.set(key, entry);
    return entry.text;
  }

  set(key: string, text: string, now = Date.now()): void {
    this.map.delete(key);
    this.map.set(key, { text, savedAt: now });
    while (this.map.size > this.maxEntries) {
      this.map.delete(this.map.keys().next().value!);
    }
  }

  get entries(): CacheEntry[] {
    return [...this.map].map(([key, { text, savedAt }]) => [key, text, savedAt]);
  }
}

/** Seconds to wait before another request is allowed, or 0. `timestamps` are past request times in ms. */
export function rateLimitWaitSeconds(
  timestamps: readonly number[],
  now = Date.now(),
  maxPerMinute = MAX_REQUESTS_PER_MINUTE
): number {
  const recent = timestamps.filter((t) => t > now - 60_000);
  if (recent.length < maxPerMinute) return 0;
  return Math.max(1, Math.ceil((recent[recent.length - maxPerMinute] + 60_000 - now) / 1000));
}
