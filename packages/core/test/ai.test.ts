import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import {
  buildChatBody,
  cardTop,
  ChatStreamReader,
  chooseCardPlacement,
  currentModel,
  LLMRequestError,
  nextAdaptation,
  rateLimitWaitSeconds,
  recommendedMaxOutputTokens,
  ResponseCache,
  SHARED_PROVIDERS,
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

test('The output limit follows the length of the text', () => {
  assert.equal(recommendedMaxOutputTokens('سلام'), 256);
  assert.equal(recommendedMaxOutputTokens('سلام '.repeat(2000)), 4096);
});
