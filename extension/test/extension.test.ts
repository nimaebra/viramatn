import assert from 'node:assert/strict';
import test, { mock } from 'node:test';
import {
  DEFAULT_EXTENSION_SETTINGS,
  LLMRequestError,
  type RefinementRequest,
  type StreamRefinementParams
} from '../../packages/core/src/index.ts';
import { Refiner, type RefineJob } from '../src/background/refiner.ts';
import { UsageMeter } from '../src/background/usage.ts';
import type { RefineHandlers } from '../src/shared/client.ts';
import type { PublicSettings, RefineOptions } from '../src/shared/messages.ts';
import { isProviderReady, mergeSettings, providerConfig, upgradeSettings } from '../src/shared/storage.ts';
import { EditingSession } from '../src/ui/session.ts';

const SOURCE = 'من می روم به خانه .';
const OFFLINE = 'من می‌روم به خانه.';

// MARK: Session

function makeSession(changes: Partial<PublicSettings> = {}, source = SOURCE) {
  const { apiKeysByProvider: _a, customBaseUrls: _b, modelsByProvider: _c, ...rest } =
    DEFAULT_EXTENSION_SETTINGS;
  const calls: Array<{
    request: RefinementRequest;
    options: RefineOptions;
    handlers: RefineHandlers;
    isCancelled: boolean;
  }> = [];
  const session = new EditingSession(
    source,
    { ...rest, model: 'm', isProviderReady: true, ...changes },
    (request, options, handlers) => {
      const call = { request, options, handlers, isCancelled: false };
      calls.push(call);
      return () => {
        call.isCancelled = true;
      };
    },
    () => {}
  );
  return { session, calls };
}

test('Partial text is shown but can never be applied', () => {
  const { session, calls } = makeSession();
  session.run();
  calls[0].handlers.onDelta('به خانه');
  assert.equal(session.preview, 'به خانه');
  assert.equal(session.canApply, false);
  assert.equal(session.result, OFFLINE);
  session.stop();
  assert.equal(calls[0].isCancelled, true);
  assert.equal(session.canApply, true);
  assert.equal(session.result, OFFLINE);
});

test('A failed answer keeps the offline text; a finished one is cleaned up and applied', () => {
  const { session, calls } = makeSession();
  session.run();
  calls[0].handlers.onDelta('به');
  calls[0].handlers.onError({ code: 'incomplete' });
  assert.equal(session.error?.code, 'incomplete');
  assert.equal(session.result, OFFLINE);
  session.run();
  calls[1].handlers.onDone('به خانه می روم .', false);
  assert.equal(session.error, null);
  assert.equal(session.result, 'به خانه می‌روم.');
  assert.ok(session.usedAI && session.canApply);
});

test('Quick option changes send one request', () => {
  mock.timers.enable({ apis: ['setTimeout'] });
  try {
    const { session, calls } = makeSession();
    session.selectTone('formal');
    session.selectTone('administrative');
    session.toggleModifier('shorter');
    assert.equal(calls.length, 0);
    mock.timers.tick(400);
    assert.equal(calls.length, 1);
    assert.equal(calls[0].request.tone, 'administrative');
    assert.deepEqual(calls[0].request.modifiers, ['shorter']);
  } finally {
    mock.timers.reset();
  }
});

test('Fix-only answers that rewrite the text are rejected', () => {
  const { session, calls } = makeSession();
  session.modifiers = ['proofreadOnly'];
  session.run();
  calls[0].handlers.onDone('یک متن کاملاً متفاوت که هیچ ربطی به متن اول ندارد', false);
  assert.ok(session.rejectedRewrite);
  assert.equal(session.result, OFFLINE);
});

test('A lost number is named, except after a custom instruction', () => {
  const { session, calls } = makeSession({}, 'جلسه ساعت 10 است');
  session.run();
  calls[0].handlers.onDone('جلسه صبح است.', false);
  assert.deepEqual(session.missingFacts, ['۱۰']);
  session.editResult('جلسه ساعت ۱۰ صبح است.');
  assert.deepEqual(session.missingFacts, []);
  session.submitInstruction('بدون ساعت بنویس');
  calls[1].handlers.onDone('جلسه صبح است.', false);
  assert.deepEqual(session.missingFacts, []);
});

test('Instructions build on the shown text, and a new answer repeats the same request', () => {
  const { session, calls } = makeSession();
  session.run();
  calls[0].handlers.onDone('به خانه می‌روم.', false);
  session.submitInstruction('رسمی کن');
  assert.equal(calls[1].request.text, 'به خانه می‌روم.');
  calls[1].handlers.onDone('به منزل می‌روم.', false);
  session.run(true);
  assert.deepEqual(calls[2].request, calls[1].request);
  assert.equal(calls[2].options.fresh, true);
});

test('Offline only and a missing key send nothing', () => {
  const offline = makeSession({ normalizeOnlyMode: true });
  offline.session.run();
  offline.session.selectTone('formal');
  assert.equal(offline.calls.length, 0);
  assert.equal(offline.session.isWorking, false);
  const noKey = makeSession({ isProviderReady: false });
  noKey.session.run();
  assert.equal(noKey.calls.length, 0);
  assert.equal(noKey.session.error?.code, 'missingKey');
});

// MARK: Refiner

const request: RefinementRequest = {
  text: OFFLINE,
  tone: 'friendly',
  pronoun: 'politeYou',
  taarof: 'balanced',
  modifiers: []
};

function makeRefiner(memory = {}) {
  const calls: Array<StreamRefinementParams & { finish(text: string): void; fail(err: Error): void }> = [];
  let saved = {};
  const usage = new UsageMeter(undefined, () => {});
  const refiner = new Refiner(
    memory,
    (m) => {
      saved = m;
    },
    usage,
    (params) =>
      new Promise<string>((finish, fail) => {
        calls.push({ ...params, finish, fail });
      })
  );
  const job = (changes: Partial<RefineJob> = {}): RefineJob => ({
    request,
    config: { provider: 'groq', baseURL: 'https://x', model: 'm' },
    apiKey: 'k',
    options: {},
    dailyTokenBudget: 100_000,
    signal: new AbortController().signal,
    onDelta: () => {},
    ...changes
  });
  return { refiner, usage, calls, job, saved: () => saved };
}

test('A repeated text costs nothing, also after the worker restarts', async () => {
  const { refiner, calls, job, saved } = makeRefiner();
  const first = refiner.refine(job());
  calls[0].finish('پاسخ');
  assert.deepEqual(await first, { text: 'پاسخ', cached: false });
  assert.deepEqual(await refiner.refine(job()), { text: 'پاسخ', cached: true });
  assert.equal(calls.length, 1);
  assert.equal(calls[0].config.maxOutputTokens, 256);

  const restarted = makeRefiner(saved());
  assert.equal((await restarted.refiner.refine(restarted.job())).cached, true);
  void restarted.refiner.refine(restarted.job({ options: { fresh: true } }));
  assert.equal(restarted.calls.length, 1);
});

test('Failed answers are not cached', async () => {
  const { refiner, calls, job } = makeRefiner();
  const first = refiner.refine(job());
  calls[0].fail(new LLMRequestError('incomplete', ''));
  await assert.rejects(first, { code: 'incomplete' });
  void refiner.refine(job());
  assert.equal(calls.length, 2);
});

test('Identical requests share one answer until the last reader leaves', async () => {
  const { refiner, calls, job } = makeRefiner();
  const [a, b] = [new AbortController(), new AbortController()];
  const seen: string[] = [];
  const first = refiner.refine(job({ signal: a.signal }));
  calls[0].onDelta('سلام');
  const second = refiner.refine(job({ signal: b.signal, onDelta: (d) => seen.push(d) }));
  assert.equal(calls.length, 1);
  assert.deepEqual(seen, ['سلام']);
  a.abort();
  await assert.rejects(first, { code: 'cancelled' });
  assert.equal(calls[0].signal?.aborted, false);
  b.abort();
  await assert.rejects(second, { code: 'cancelled' });
  assert.equal(calls[0].signal?.aborted, true);
});

test('Long texts and bursts of requests are stopped before they cost anything', async () => {
  const long = makeRefiner();
  await assert.rejects(
    long.refiner.refine(long.job({ request: { ...request, text: 'س'.repeat(4001) } })),
    { code: 'inputTooLong' }
  );
  assert.equal(long.calls.length, 0);
  const busy = makeRefiner({ requestTimes: Array(12).fill(Date.now()) });
  await assert.rejects(busy.refiner.refine(busy.job()), { code: 'rateLimitGuard' });
  assert.equal(busy.calls.length, 0);
});

test('The daily budget stops cloud requests until the user continues', async () => {
  const { refiner, usage, calls, job } = makeRefiner();
  const first = refiner.refine(job({ request: { ...request, customInstruction: 'نامهٔ کامل بنویس' } }));
  assert.equal(calls[0].config.maxOutputTokens, 1024);
  calls[0].onUsage?.({ promptTokens: 90_000, completionTokens: 10_000, totalTokens: 100_000, isEstimated: false });
  calls[0].finish('نامه');
  await first;
  assert.equal(usage.today.tokens, 100_000);

  await assert.rejects(refiner.refine(job()), { code: 'budgetReached', used: 100_000, budget: 100_000 });
  await assert.rejects(refiner.refine(job({ options: { fresh: true } })), { code: 'budgetReached' });
  assert.equal(calls.length, 1);
  void refiner.refine(job({ options: { overBudget: true, afterCutOff: true } }));
  assert.equal(calls[1].config.maxOutputTokens, 2048);
  void refiner.refine(job({ config: { provider: 'ollama', baseURL: 'http://localhost', model: 'm' } }));
  void refiner.refine(job({ request: { ...request, tone: 'formal' }, dailyTokenBudget: 0 }));
  assert.equal(calls.length, 4);
});

test('Continue anyway repeats the stopped request, and a retry after a cut-off asks for more room', () => {
  const { session, calls } = makeSession();
  session.run(true);
  calls[0].handlers.onError({ code: 'budgetReached', used: 5, budget: 5 });
  session.continuePastBudget();
  assert.deepEqual(calls[1].request, calls[0].request);
  assert.deepEqual(calls[1].options, { fresh: true, overBudget: true, afterCutOff: false });
  calls[1].handlers.onError({ code: 'incomplete' });
  session.run();
  assert.deepEqual(calls[2].options, { fresh: false, overBudget: false, afterCutOff: true });
});

// MARK: Settings

test('Saved settings from 1.1 are upgraded', () => {
  const settings = upgradeSettings({
    provider: 'deepSeek',
    modelsByProvider: { groq: 'llama-3.3-70b-versatile', openRouter: 'mine' } as never,
    customBaseUrls: { deepSeek: 'https://api.deepseek.com/v1' } as never,
    apiKeysByProvider: { deepSeek: ' key ' } as never,
    recentPrompts: 'broken' as never
  });
  assert.equal(settings.modelsByProvider.groq, 'openai/gpt-oss-120b');
  assert.equal(settings.modelsByProvider.openRouter, 'mine');
  assert.deepEqual(settings.recentPrompts, []);
  assert.deepEqual(providerConfig(settings), {
    config: { provider: 'deepSeek', baseURL: 'https://api.deepseek.com', model: 'deepseek-flash' },
    apiKey: 'key'
  });
  assert.equal(isProviderReady(settings), true);
  assert.equal(isProviderReady({ ...settings, provider: 'gemini' }), false);
});

test('Changing one key keeps the others', () => {
  const base = upgradeSettings({ apiKeysByProvider: { groq: 'g' } as never });
  const next = mergeSettings(base, { apiKeysByProvider: { gemini: 'x' } as never });
  assert.equal(next.apiKeysByProvider.groq, 'g');
  assert.equal(next.apiKeysByProvider.gemini, 'x');
});
