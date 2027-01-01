#!/usr/bin/env node
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');
const CHECK_MODE = process.argv.includes('--check');

function fmtNum(n) {
  return Number.isInteger(n) ? `${n}.0` : String(n);
}

function swiftColorExpr(stop) {
  if (stop.swiftSystemColor) {
    return `NSColor.${stop.swiftSystemColor}.withAlphaComponent(${fmtNum(stop.a)})`;
  }
  if (stop.r === 1 && stop.g === 1 && stop.b === 1 && stop.a < 1) {
    return `NSColor.white.withAlphaComponent(${fmtNum(stop.a)})`;
  }
  if (stop.r === 0 && stop.g === 0 && stop.b === 0 && stop.a < 1) {
    return `NSColor.black.withAlphaComponent(${fmtNum(stop.a)})`;
  }
  return `NSColor(calibratedRed: ${fmtNum(stop.r)}, green: ${fmtNum(stop.g)}, blue: ${fmtNum(stop.b)}, alpha: ${fmtNum(stop.a)})`;
}

function toKebab(name) {
  return name.replace(/([a-z0-9])([A-Z])/g, '$1-$2').toLowerCase();
}

const CSS_NAME_OVERRIDES = {
  inputBackground: 'input-bg',
  diffDeleteBackground: 'diff-delete-bg',
  diffDeleteForeground: 'diff-delete-fg',
  diffInsertBackground: 'diff-insert-bg',
  diffInsertForeground: 'diff-insert-fg',
  successBackground: 'success-bg',
  warningBackground: 'warning-bg',
  errorBackground: 'error-bg',
  errorForeground: 'error-fg'
};

function cssVarName(tokenKey) {
  return `--vira-${CSS_NAME_OVERRIDES[tokenKey] ?? toKebab(tokenKey)}`;
}

function generateSwiftTokens(tokens) {
  const colorEntries = Object.entries(tokens.colors);
  const lines = [
    '// AUTO-GENERATED from shared/design-tokens.json by scripts/sync-shared.mjs',
    '// Do not edit manually; run `node scripts/sync-shared.mjs` after changing shared/design-tokens.json.',
    '',
    'import AppKit',
    'import SwiftUI',
    '',
    'public enum ViraDesignTokens {'
  ];

  for (const [key, pair] of colorEntries) {
    const pascal = key[0].toUpperCase() + key.slice(1);
    lines.push(
      `    public static let ${key}NS = NSColor(name: "Vira${pascal}") { appearance in`,
      `        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua`,
      `        return isDark`,
      `            ? ${swiftColorExpr(pair.dark)}`,
      `            : ${swiftColorExpr(pair.light)}`,
      `    }`,
      '',
      `    public static let ${key} = Color(nsColor: ${key}NS)`,
      ''
    );
  }

  lines.push('}', '');
  lines.push('public enum ViraDesignRadii {');
  for (const [key, value] of Object.entries(tokens.radii)) {
    lines.push(`    public static let ${key}: CGFloat = ${fmtNum(value)}`);
  }
  lines.push('}', '');

  lines.push('public enum ViraDesignSpacing {');
  for (const [key, value] of Object.entries(tokens.spacing)) {
    lines.push(`    public static let ${key}: CGFloat = ${fmtNum(value)}`);
  }
  lines.push('}', '');

  lines.push('public enum ViraDesignMotion {');
  for (const [key, value] of Object.entries(tokens.motion)) {
    if (typeof value === 'number') {
      lines.push(`    public static let ${key}: Double = ${fmtNum(value)}`);
    }
  }
  lines.push('}', '');

  return lines.join('\n');
}

const SPRINGS = ['tactile', 'snappy', 'smooth', 'exit'];

/** Turns SwiftUI's response and damping into a CSS timing, so both platforms move alike. */
function springTiming(response, damping) {
  const omega = (2 * Math.PI) / response;
  const position = (t) => {
    if (damping >= 1) return 1 - Math.exp(-omega * t) * (1 + omega * t);
    const wd = omega * Math.sqrt(1 - damping * damping);
    const decay = Math.exp(-damping * omega * t);
    return 1 - decay * (Math.cos(wd * t) + ((damping * omega) / wd) * Math.sin(wd * t));
  };
  // The time after which the rest of the movement is too small to see.
  let seconds = 0;
  for (let t = 0; t < response * 4; t += 0.001) if (Math.abs(1 - position(t)) > 0.002) seconds = t;
  const steps = 24;
  const points = Array.from({ length: steps + 1 }, (_, i) =>
    i === steps ? 1 : Number(position((seconds * i) / steps).toFixed(4))
  );
  return { durationMs: Math.round(seconds * 1000), easing: `linear(${points.join(', ')})` };
}

function springTimings(motion) {
  return Object.fromEntries(
    SPRINGS.map((name) => [name, springTiming(motion[`${name}Response`], motion[`${name}Damping`])])
  );
}

function generateCssTokens(tokens) {
  const springs = springTimings(tokens.motion);
  const motionVars = (value) => SPRINGS.map((name) => `--vira-motion-${name}: ${value(name)};`);
  const colorEntries = Object.entries(tokens.colors);
  const persianFontStack = tokens.typography.persianFamilies
    .map((f) => (f.includes(' ') || /^[a-z-]+$/.test(f) === false ? `'${f}'` : f))
    .join(', ');
  const monoFontStack = tokens.typography.monoFamilies
    .map((f) => (f.includes(' ') ? `'${f}'` : f))
    .join(', ');

  const lightVars = colorEntries.map(([k, v]) => `  ${cssVarName(k)}: ${v.light.css};`).join('\n');
  const darkVars = colorEntries.map(([k, v]) => `  ${cssVarName(k)}: ${v.dark.css};`).join('\n');
  const radiiVars = Object.entries(tokens.radii)
    .map(([k, v]) => `  --vira-radius-${toKebab(k)}: ${v}px;`)
    .join('\n');
  const spacingVars = Object.entries(tokens.spacing)
    .map(([k, v]) => `  --vira-space-${toKebab(k)}: ${v}px;`)
    .join('\n');

  return `/* AUTO-GENERATED from shared/design-tokens.json by scripts/sync-shared.mjs */
:host, :root {
${lightVars}
${radiiVars}
${spacingVars}
  --vira-font-persian: ${persianFontStack};
  --vira-font-mono: ${monoFontStack};
  ${motionVars((name) => `${springs[name].durationMs}ms ${springs[name].easing}`).join('\n  ')}
  color-scheme: light;
}

@media (prefers-color-scheme: dark) {
  :host(:not([data-theme="light"])), :root:not([data-theme="light"]) {
${darkVars}
    color-scheme: dark;
  }
}

:host([data-theme="dark"]), :root[data-theme="dark"] {
${darkVars}
  color-scheme: dark;
}

:host([data-theme="light"]), :root[data-theme="light"] {
${lightVars}
  color-scheme: light;
}

@media (prefers-reduced-motion: reduce) {
  :host, :root {
    ${motionVars(() => '0ms linear').join('\n    ')}
  }
}
`;
}

function generateSharedDataTs(presets, providers, i18nFa, i18nEn, motion) {
  return `// AUTO-GENERATED from shared/{presets,providers,i18n,design-tokens} by scripts/sync-shared.mjs
// Do not edit manually; run \`node scripts/sync-shared.mjs\`.

export const SHARED_PRESETS = ${JSON.stringify(presets, null, 2)} as const;

export const SHARED_PROVIDERS = ${JSON.stringify(providers.providers, null, 2)} as const;

export const SHARED_MOTION = ${JSON.stringify({ ...springTimings(motion), fadeMs: motion.fadeMs, revealTotalMs: motion.revealTotalMs, revealFadeMs: motion.revealFadeMs }, null, 2)} as const;

export const SHARED_I18N = {
  fa: ${JSON.stringify(i18nFa, null, 2)},
  en: ${JSON.stringify(i18nEn, null, 2)}
} as const;
`;
}

function generateSwiftProviders(providers) {
  const str = (v) => (v == null ? 'nil' : JSON.stringify(v));
  const dict = (entries) => (entries.length === 0 ? '[:]' : `[\n${entries.map((e) => `                ${e}`).join(',\n')}\n            ]`);
  const lines = [
    '// AUTO-GENERATED from shared/providers.json by scripts/sync-shared.mjs',
    '// Do not edit manually; run `node scripts/sync-shared.mjs` after changing shared/providers.json.',
    '',
    'enum GeneratedProviders {',
    '    static let all: [String: ProviderMetadata] = ['
  ];
  for (const p of providers.providers) {
    const params = Object.entries(p.modelParams).map(([model, v]) =>
      `${str(model)}: ModelParameters(reasoningEffort: ${str(v.reasoningEffort)}, includeReasoning: ${v.includeReasoning ?? 'nil'}, thinking: ${str(v.thinking)})`
    );
    const retired = Object.entries(p.retiredModels).map(([from, to]) => `${str(from)}: ${str(to)}`);
    lines.push(
      `        ${str(p.id)}: ProviderMetadata(`,
      `            defaultBaseURL: ${str(p.defaultBaseURL)},`,
      `            defaultModel: ${str(p.defaultModel)},`,
      `            recommendedModels: [${p.recommendedModels.map(str).join(', ')}],`,
      `            requiresAPIKey: ${p.requiresAPIKey},`,
      `            supportsCustomBaseURL: ${p.supportsCustomBaseURL},`,
      `            apiKeyHelpURL: ${str(p.apiKeyHelpURL)},`,
      `            modelParameters: ${dict(params)},`,
      `            retiredModels: ${dict(retired)}`,
      '        ),'
    );
  }
  lines.push('    ]', '}', '');
  return lines.join('\n');
}

async function syncFile(relPath, content) {
  const absPath = path.join(ROOT, relPath);
  if (CHECK_MODE) {
    let existing = null;
    try {
      existing = await readFile(absPath, 'utf8');
    } catch {
      return { relPath, status: 'missing' };
    }
    if (existing !== content) {
      return { relPath, status: 'stale' };
    }
    return { relPath, status: 'ok' };
  }

  await mkdir(path.dirname(absPath), { recursive: true });
  await writeFile(absPath, content, 'utf8');
  return { relPath, status: 'written' };
}

async function main() {
  const [tokensRaw, presetsRaw, providersRaw, faRaw, enRaw] = await Promise.all([
    readFile(path.join(ROOT, 'shared/design-tokens.json'), 'utf8'),
    readFile(path.join(ROOT, 'shared/presets.json'), 'utf8'),
    readFile(path.join(ROOT, 'shared/providers.json'), 'utf8'),
    readFile(path.join(ROOT, 'shared/i18n/fa.json'), 'utf8'),
    readFile(path.join(ROOT, 'shared/i18n/en.json'), 'utf8')
  ]);

  const tokens = JSON.parse(tokensRaw);
  const presets = JSON.parse(presetsRaw);
  const providers = JSON.parse(providersRaw);
  const i18nFa = JSON.parse(faRaw);
  const i18nEn = JSON.parse(enRaw);

  const targets = [
    ['ViraMatn/Views/GeneratedTokens.swift', generateSwiftTokens(tokens)],
    ['ViraMatn/Core/GeneratedProviders.swift', generateSwiftProviders(providers)],
    ['ViraMatn/Core/Resources/presets.json', presetsRaw],
    ['extension/src/styles/tokens.css', generateCssTokens(tokens)],
    ['packages/core/src/generated/shared-data.ts', generateSharedDataTs(presets, providers, i18nFa, i18nEn, tokens.motion)]
  ];

  const results = [];
  for (const [relPath, content] of targets) {
    results.push(await syncFile(relPath, content));
  }

  if (CHECK_MODE) {
    const outOfSync = results.filter((r) => r.status !== 'ok');
    if (outOfSync.length > 0) {
      for (const item of outOfSync) {
        console.error(`Out of sync (${item.status}): ${item.relPath}`);
      }
      console.error('Run `node scripts/sync-shared.mjs` to regenerate shared artifacts.');
      process.exit(1);
    }
    console.log('All shared outputs are in sync.');
  } else {
    for (const item of results) {
      console.log(`Synced ${item.relPath}`);
    }
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
