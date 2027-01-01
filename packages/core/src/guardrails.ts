import type { LLMProviderKind, RefinementRequest, TokenUsage } from './models.ts';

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

/** The highest output limit for the chosen input length, so a full-length answer always fits. */
export function outputCeiling(maxInputCharacters: number): number {
  return Math.max(MAX_OUTPUT_TOKENS, Math.floor((maxInputCharacters * MAX_OUTPUT_TOKENS) / 4000));
}

/** An output limit in proportion to the input, so a short edit cannot turn into a long, costly answer. */
export function recommendedMaxOutputTokens(
  input: string,
  options: {
    ceiling?: number;
    /** For drafts and custom instructions, whose answer may be much longer than the input. */
    isOpenEnded?: boolean;
    /** The last answer hit the limit; the same limit would only be billed and cut off again. */
    afterCutOff?: boolean;
  } = {}
): number {
  const tokens = estimateTokens(input);
  const limit = Math.min(
    options.ceiling ?? MAX_OUTPUT_TOKENS,
    options.isOpenEnded ? Math.max(1024, tokens * 6 + 512) : Math.max(256, tokens * 3 + 128)
  );
  return options.afterCutOff ? Math.max(2048, limit * 2) : limit;
}

/** What was used on one calendar day. Local (Ollama) requests cost nothing and do not count towards the budget. */
export interface DailyUsage {
  date: string;
  tokens: number;
  requests: number;
  localRequests: number;
}

function dateKey(now: Date): string {
  const two = (value: number) => String(value).padStart(2, '0');
  return `${now.getFullYear()}-${two(now.getMonth() + 1)}-${two(now.getDate())}`;
}

/** The stored usage if it is from today, otherwise a fresh day. */
export function usageToday(stored: DailyUsage | undefined, now = new Date()): DailyUsage {
  const date = dateKey(now);
  return stored?.date === date ? stored : { date, tokens: 0, requests: 0, localRequests: 0 };
}

export function addUsage(
  stored: DailyUsage | undefined,
  usage: TokenUsage,
  isLocal: boolean,
  now = new Date()
): DailyUsage {
  const today = usageToday(stored, now);
  return isLocal
    ? { ...today, localRequests: today.localRequests + 1 }
    : { ...today, tokens: today.tokens + usage.totalTokens, requests: today.requests + 1 };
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
