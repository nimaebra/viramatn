import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import {
  addUsage,
  buildChatBody,
  cardTop,
  ChatStreamReader,
  chooseCardPlacement,
  currentModel,
  exposesKey,
  LLMRequestError,
  missingFacts,
  nextAdaptation,
  outputCeiling,
  rateLimitWaitSeconds,
  recommendedMaxOutputTokens,
  ResponseCache,
  SHARED_PROVIDERS,
  streamRefinement,
  usageToday,
  type LLMProviderKind,
  type RequestAdaptation
} from '../src/index.ts';

function golden<T>(name: string): T {
  const url = new URL(`../../../shared/golden-tests/${name}`, import.meta.url);
  return JSON.parse(readFileSync(url, 'utf8')) as T;
}

test('Stream outcomes match the shared golden cases', () => {
  const { cases } = golden<{
    cases: Array<{ name: string; lines: string[]; outcome: string; text: string }>;
  }>('chat-stream.json');
  for (const item of cases) {
    const reader = new ChatStreamReader();
    let outcome = 'complete';
    try {
      item.lines.forEach((line) => reader.push(line));
      reader.assertComplete();
    } catch (err) {
      assert.ok(err instanceof LLMRequestError);
      outcome = err.code === 'incomplete' || err.code === 'empty' ? err.code : 'error';
    }
    assert.equal(outcome, item.outcome, item.name);
    if (outcome === 'complete') assert.equal(reader.text, item.text, item.name);
  }
});

test('Card placement matches the shared golden cases', () => {
  const { cases } = golden<{
    cases: Array<{
      name: string;
      anchor: [number, number, number, number];
      viewport: [number, number];
      width: number;
      maxHeight: number;
      height: number;
      rtl: boolean;
      side: string;
      left: number;
      top: number;
      cap: number;
    }>;
  }>('placement.json');
  for (const item of cases) {
    const [left, top, right, bottom] = item.anchor;
    const anchor = { left, top, right, bottom };
    const [width, height] = item.viewport;
    const placement = chooseCardPlacement({
      anchor,
      viewport: { width, height },
      width: item.width,
      maxHeight: item.maxHeight,
      rtl: item.rtl
    });
    assert.deepEqual(
      { ...placement, top: cardTop(placement, anchor, item.height, height) },
      { side: item.side, left: item.left, maxHeight: item.cap, top: item.top },
      item.name
    );
  }
});

function body(provider: LLMProviderKind, model: string, adaptations: RequestAdaptation[] = []) {
  return buildChatBody({
    config: { provider, baseURL: '', model, maxOutputTokens: 500 },
    systemPrompt: 's',
    userPrompt: 'u',
    temperature: 0.3,
    stream: true,
    adaptations: new Set(adaptations)
  });
}

test('Reasoning is kept short, with room for it in the token limit', () => {
  const groq = body('groq', 'openai/gpt-oss-120b');
  assert.equal(groq.reasoning_effort, 'low');
  assert.equal(groq.max_tokens, 1524);
  const deepSeek = body('deepSeek', 'deepseek-flash');
  assert.deepEqual(deepSeek.thinking, { type: 'disabled' });
  assert.equal(deepSeek.max_tokens, 500);
});

test('A rejected optional parameter is changed; other errors are not retried', () => {
  const request = body('groq', 'openai/gpt-oss-120b');
  assert.equal(nextAdaptation(request, 'Use max_completion_tokens, not max_tokens'), 'completionTokensKey');
  assert.equal(nextAdaptation(request, 'temperature is not supported'), 'dropTemperature');
  assert.equal(nextAdaptation(request, 'reasoning_effort: invalid value'), 'dropReasoning');
  assert.equal(nextAdaptation(body('custom', 'my-model'), 'bad request'), null);
});

test('Retired models move on; custom servers keep their own names', () => {
  assert.equal(currentModel('groq', 'llama-3.3-70b-versatile', ''), 'openai/gpt-oss-120b');
  assert.equal(currentModel('groq', 'my-model', ''), 'my-model');
  assert.equal(currentModel('custom', 'gpt-4.1-mini', 'https://ai.example.com/v1'), 'gpt-4.1-mini');
  for (const { retiredModels, recommendedModels } of SHARED_PROVIDERS) {
    const listed = [...recommendedModels, ...Object.values(retiredModels)] as string[];
    assert.ok(listed.every((model) => !(model in retiredModels)));
  }
});

test('The cache forgets the least recently used and expired answers', () => {
  const cache = new ResponseCache([], 2, 1000);
  cache.set('a', '1', 0);
  cache.set('b', '2', 0);
  assert.equal(cache.get('a', 10), '1');
  cache.set('c', '3', 10);
  assert.equal(cache.get('b', 10), null);
  assert.equal(new ResponseCache(cache.entries, 2, 1000).get('a', 20), '1');
  assert.equal(cache.get('a', 1001), null);
});

test('The rate limit opens again once the oldest request is a minute old', () => {
  assert.equal(rateLimitWaitSeconds([0, 1000], 2000, 3), 0);
  assert.equal(rateLimitWaitSeconds([0, 1000, 2000], 2000, 3), 58);
  assert.equal(rateLimitWaitSeconds([0, 1000, 2000], 60_001, 3), 0);
});

test('Output limits match the shared golden cases', () => {
  const { cases } = golden<{
    cases: Array<{
      name: string;
      text: string;
      repeat: number;
      maxInputCharacters: number;
      isOpenEnded: boolean;
      afterCutOff: boolean;
      expected: number;
    }>;
  }>('output-limits.json');
  for (const item of cases) {
    const limit = recommendedMaxOutputTokens(item.text.repeat(item.repeat), {
      ceiling: outputCeiling(item.maxInputCharacters),
      isOpenEnded: item.isOpenEnded,
      afterCutOff: item.afterCutOff
    });
    assert.equal(limit, item.expected, item.name);
  }
});

test('A key is never sent over an unencrypted connection', async (t) => {
  const { cases } = golden<{ cases: Array<{ url: string; exposesKey: boolean }> }>('key-safety.json');
  for (const item of cases) assert.equal(exposesKey(item.url), item.exposesKey, item.url);

  const fetched = t.mock.method(globalThis, 'fetch', async () => new Response('', { status: 500 }));
  await assert.rejects(
    streamRefinement({
      request: { text: 'سلام', tone: 'formal', pronoun: 'politeYou', taarof: 'balanced', modifiers: [] },
      config: { provider: 'custom', baseURL: 'http://ai.example.com/v1', model: 'm' },
      apiKey: 'k',
      onDelta: () => {}
    }),
    { code: 'insecureBaseURL' }
  );
  assert.equal(fetched.mock.callCount(), 0);
});

test('Lost facts match the shared golden cases', () => {
  const { cases } = golden<{
    cases: Array<{ name: string; original: string; revised: string; missing: string[] }>;
  }>('fact-guard.json');
  for (const item of cases) {
    assert.deepEqual(missingFacts(item.original, item.revised), item.missing, item.name);
  }
});

test('Usage adds up during a day and starts again the next day', () => {
  const tokens = { promptTokens: 30, completionTokens: 12, totalTokens: 42, isEstimated: false };
  const noon = new Date(2026, 4, 1, 12);
  const day = addUsage(addUsage(undefined, tokens, false, noon), tokens, true, noon);
  assert.deepEqual(day, { date: '2026-05-01', tokens: 42, requests: 1, localRequests: 1 });
  assert.equal(usageToday(day, new Date(2026, 4, 1, 23)).tokens, 42);
  assert.equal(usageToday(day, new Date(2026, 4, 2, 0)).tokens, 0);
});
