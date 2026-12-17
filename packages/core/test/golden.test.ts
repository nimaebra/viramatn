import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  buildSystemPrompt,
  buildUserPrompt,
  cleanLLMOutput,
  containsPersian,
  diffText,
  isAcceptableProofread,
  isolateEmbeddedLTR,
  normalizerBadge,
  normalizePersian,
  recommendedTemperature,
  tokenizeText,
  totalNormalizerFixes,
  type NormalizerOptions,
  type RefinementRequest
} from '../src/index.ts';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const GOLDEN_DIR = path.resolve(__dirname, '../../../shared/golden-tests');

async function loadGolden(name: string) {
  const raw = await readFile(path.join(GOLDEN_DIR, name), 'utf8');
  return JSON.parse(raw);
}

test('Golden Normalizer cases match Swift behavior', async () => {
  const fixture = (await loadGolden('normalizer.json')) as {
    cases: Array<{
      name: string;
      input: string;
      options: NormalizerOptions;
      expectedText: string;
      expectedStats?: {
        zwnjFixes: number;
        charFixes: number;
        punctuationFixes: number;
        digitFixes: number;
      };
    }>;
    idempotencySamples: string[];
    containsPersianCases: Array<{ input: string; expected: boolean }>;
  };

  for (const c of fixture.cases) {
    const res = normalizePersian(c.input, c.options);
    assert.equal(res.normalizedText, c.expectedText, `Case failed: ${c.name}`);
    if (c.expectedStats) {
      assert.deepEqual(res.stats, c.expectedStats, `Stats mismatch: ${c.name}`);
    }
  }

  for (const sample of fixture.idempotencySamples) {
    const first = normalizePersian(sample);
    const second = normalizePersian(first.normalizedText);
    assert.equal(second.normalizedText, first.normalizedText);
    assert.equal(totalNormalizerFixes(second.stats), 0);
  }

  for (const c of fixture.containsPersianCases) {
    assert.equal(containsPersian(c.input), c.expected, `containsPersian failed: ${c.input}`);
  }
});

test('Golden Diff & BiDi cases match Swift behavior', async () => {
  const fixture = (await loadGolden('diff-bidi.json')) as {
    tokenizeCases: Array<{ input: string; expectedTokens: string[] }>;
    diffCases: Array<{
      name: string;
      original: string;
      revised: string;
      expectedSegments: Array<{ operation: string; text: string }>;
    }>;
    bidiCases: Array<{ input: string; expectedOutput: string }>;
  };

  for (const c of fixture.tokenizeCases) {
    assert.deepEqual(tokenizeText(c.input), c.expectedTokens);
  }

  for (const c of fixture.diffCases) {
    const segments = diffText(c.original, c.revised);
    assert.deepEqual(
      segments.map((s) => ({ operation: s.operation, text: s.text })),
      c.expectedSegments,
      `Diff case failed: ${c.name}`
    );

    const reconOrig = segments
      .filter((s) => s.operation !== 'insert')
      .map((s) => s.text)
      .join('');
    const reconRev = segments
      .filter((s) => s.operation !== 'delete')
      .map((s) => s.text)
      .join('');
    assert.equal(reconOrig, c.original);
    assert.equal(reconRev, c.revised);
  }

  for (const c of fixture.bidiCases) {
    assert.equal(isolateEmbeddedLTR(c.input), c.expectedOutput);
  }
});

test('Golden Prompts, OutputCleaner & ProofreadGuard cases match Swift behavior', async () => {
  const fixture = (await loadGolden('prompts-guard.json')) as {
    outputCleanerCases: Array<{ input: string; expected: string }>;
    proofreadGuardCases: Array<{
      original: string;
      revised: string;
      expectedAcceptable: boolean;
    }>;
    promptCases: Array<{
      name: string;
      request: RefinementRequest;
      expectedTemperature: number;
      mustContainSystem: string[];
      mustNotContainSystem: string[];
      mustContainUser: string[];
      mustNotContainUser: string[];
    }>;
  };

  for (const c of fixture.outputCleanerCases) {
    assert.equal(cleanLLMOutput(c.input), c.expected, `OutputCleaner failed for: ${c.input}`);
  }

  for (const c of fixture.proofreadGuardCases) {
    assert.equal(
      isAcceptableProofread(c.original, c.revised),
      c.expectedAcceptable,
      `ProofreadGuard failed for: ${c.original} -> ${c.revised}`
    );
  }

  for (const c of fixture.promptCases) {
    assert.equal(recommendedTemperature(c.request), c.expectedTemperature, `Temp failed: ${c.name}`);
    const sys = buildSystemPrompt(c.request);
    const usr = buildUserPrompt(c.request);
    for (const needle of c.mustContainSystem) {
      assert.ok(sys.includes(needle), `${c.name}: system missing "${needle}"`);
    }
    for (const needle of c.mustNotContainSystem) {
      assert.ok(!sys.includes(needle), `${c.name}: system unexpectedly contained "${needle}"`);
    }
    for (const needle of c.mustContainUser) {
      assert.ok(usr.includes(needle), `${c.name}: user missing "${needle}"`);
    }
    for (const needle of c.mustNotContainUser) {
      assert.ok(!usr.includes(needle), `${c.name}: user unexpectedly contained "${needle}"`);
    }
  }
});

function estimateTokens(text: string): number {
  let nonAscii = 0;
  let ascii = 0;
  for (const ch of text) {
    if ((ch.codePointAt(0) ?? 0) <= 0x7f) ascii += 1;
    else nonAscii += 1;
  }
  return Math.max(1, Math.ceil(nonAscii / 1.8 + ascii / 4.0));
}

test('Hybrid v3 system prompt stays under token budget and badge separators avoid bullets', () => {
  const sys = buildSystemPrompt({
    text: 'سلام وقت بخیر',
    tone: 'formal',
    pronoun: 'politeYou',
    taarof: 'balanced',
    modifiers: []
  });
  const tokens = estimateTokens(sys);
  assert.ok(tokens < 550, `Expected compact prompt < 550 tokens, got ${tokens}`);

  const stats = { zwnjFixes: 1, charFixes: 2, punctuationFixes: 4, digitFixes: 0 };
  const faBadge = normalizerBadge(stats, 'fa');
  assert.ok(faBadge.includes('، '));
  assert.ok(!faBadge.includes('•'));

  const enBadge = normalizerBadge(stats, 'en');
  assert.ok(enBadge.includes(' · '));
  assert.ok(!enBadge.includes('•'));
});
