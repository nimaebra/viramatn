#!/usr/bin/env node
import { execFileSync } from 'node:child_process';
import { cp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');
const EXT_DIR = path.join(ROOT, 'extension');
const DIST_DIR = path.join(EXT_DIR, 'dist');

function transformModuleToFactory(jsCode, resolveDep) {
  const deps = [];
  let code = jsCode;

  // Handle: export * from './foo.ts';
  code = code.replace(
    /^\s*export\s+\*\s+from\s+(['"])([^'"]+)\1\s*;?/gm,
    (_m, _q, spec) => {
      const depId = resolveDep(spec);
      deps.push(depId);
      return `Object.assign(exports, __req(${JSON.stringify(depId)}));`;
    }
  );

  // Handle: export { a, b as c } from './foo.ts';
  code = code.replace(
    /^\s*export\s+\{([^}]+)\}\s+from\s+(['"])([^'"]+)\2\s*;?/gm,
    (_m, specList, _q, spec) => {
      const depId = resolveDep(spec);
      deps.push(depId);
      const items = specList
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean);
      const lines = [`{ const __m = __req(${JSON.stringify(depId)});`];
      for (const item of items) {
        const asMatch = item.match(/^(\w+)\s+as\s+(\w+)$/);
        if (asMatch) {
          lines.push(`  exports.${asMatch[2]} = __m.${asMatch[1]};`);
        } else {
          lines.push(`  exports.${item} = __m.${item};`);
        }
      }
      lines.push('}');
      return lines.join('\n');
    }
  );

  // Handle: import * as ns from './foo.ts';
  code = code.replace(
    /^\s*import\s+\*\s+as\s+(\w+)\s+from\s+(['"])([^'"]+)\2\s*;?/gm,
    (_m, ns, _q, spec) => {
      const depId = resolveDep(spec);
      deps.push(depId);
      return `const ${ns} = __req(${JSON.stringify(depId)});`;
    }
  );

  // Handle: import { a, b as c } from './foo.ts'; (single or multiline)
  code = code.replace(
    /^\s*import\s+\{([\s\S]*?)\}\s+from\s+(['"])([^'"]+)\2\s*;?/gm,
    (_m, specList, _q, spec) => {
      const depId = resolveDep(spec);
      deps.push(depId);
      const cleaned = specList
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean)
        .map((s) => s.replace(/^(\w+)\s+as\s+(\w+)$/, '$1: $2'))
        .join(', ');
      if (!cleaned) return '';
      return `const { ${cleaned} } = __req(${JSON.stringify(depId)});`;
    }
  );

  // Handle: import './side-effect.ts';
  code = code.replace(
    /^\s*import\s+(['"])([^'"]+)\1\s*;?/gm,
    (_m, _q, spec) => {
      const depId = resolveDep(spec);
      deps.push(depId);
      return `__req(${JSON.stringify(depId)});`;
    }
  );

  // Handle: export async function name(...) / export function name(...)
  code = code.replace(
    /^export\s+(async\s+)?function\s+(\w+)/gm,
    (_m, asyncKw, name) => `${asyncKw ?? ''}function ${name}`
  );
  // Collect exported function/class/var names cleanly via post-scan
  const exportedNames = new Set();

  // Re-run cleanly on original stripped lines for export declarations
  const fnMatches = [...jsCode.matchAll(/^export\s+(?:async\s+)?function\s+(\w+)/gm)];
  for (const m of fnMatches) exportedNames.add(m[1]);

  const classMatches = [...jsCode.matchAll(/^export\s+class\s+(\w+)/gm)];
  for (const m of classMatches) exportedNames.add(m[1]);
  code = code.replace(/^export\s+class\s+(\w+)/gm, 'class $1');

  const varMatches = [...jsCode.matchAll(/^export\s+(?:const|let|var)\s+(\w+)/gm)];
  for (const m of varMatches) exportedNames.add(m[1]);
  code = code.replace(/^export\s+(const|let|var)\s+(\w+)/gm, '$1 $2');

  // Handle: export { a, b as c };
  code = code.replace(/^\s*export\s+\{([^}]+)\}\s*;?/gm, (_m, specList) => {
    const items = specList
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
    const assigns = [];
    for (const item of items) {
      const asMatch = item.match(/^(\w+)\s+as\s+(\w+)$/);
      if (asMatch) {
        assigns.push(`exports.${asMatch[2]} = ${asMatch[1]};`);
      } else {
        assigns.push(`exports.${item} = ${item};`);
      }
    }
    return assigns.join('\n');
  });

  const exportLines = Array.from(exportedNames).map((name) => `exports.${name} = ${name};`);
  const body = `${code}\n${exportLines.join('\n')}`;

  return { deps, body };
}

async function bundleEntry(entryAbsPath, outAbsPath) {
  const modules = new Map();

  async function visit(absPath) {
    const relId = path.relative(ROOT, absPath).split(path.sep).join('/');
    if (modules.has(relId)) return relId;

    const tsSource = await readFile(absPath, 'utf8');
    const stripped = stripTypeScriptTypes(tsSource, {
      mode: 'transform',
      sourceUrl: absPath
    });

    const resolvedDeps = [];
    const { body } = transformModuleToFactory(stripped, (spec) => {
      if (!spec.startsWith('.')) {
        throw new Error(`Unsupported bare import "${spec}" in ${relId}`);
      }
      const targetAbs = path.resolve(path.dirname(absPath), spec);
      resolvedDeps.push(targetAbs);
      return path.relative(ROOT, targetAbs).split(path.sep).join('/');
    });

    modules.set(relId, body);
    for (const depAbs of resolvedDeps) {
      await visit(depAbs);
    }
    return relId;
  }

  const entryId = await visit(entryAbsPath);

  const chunks = [
    '// Built by scripts/build-extension.mjs',
    '(() => {',
    '  "use strict";',
    '  const __mods = Object.create(null);',
    '  const __cache = Object.create(null);',
    '  function __req(id) {',
    '    if (__cache[id]) return __cache[id].exports;',
    '    const mod = { exports: Object.create(null) };',
    '    __cache[id] = mod;',
    '    if (!__mods[id]) throw new Error("Missing module: " + id);',
    '    __mods[id](mod.exports, __req);',
    '    return mod.exports;',
    '  }'
  ];

  for (const [id, body] of modules.entries()) {
    chunks.push(`  __mods[${JSON.stringify(id)}] = function(exports, __req) {\n${body}\n  };`);
  }

  chunks.push(`  __req(${JSON.stringify(entryId)});`);
  chunks.push('})();');

  await mkdir(path.dirname(outAbsPath), { recursive: true });
  await writeFile(outAbsPath, chunks.join('\n'), 'utf8');
}

async function main() {
  // 1. Sync shared tokens/presets/i18n/providers
  execFileSync(process.execPath, [path.join(ROOT, 'scripts/sync-shared.mjs')], {
    stdio: 'inherit'
  });

  // 2. Generate Shadow DOM combined CSS module for content script
  const tokensCss = await readFile(path.join(EXT_DIR, 'src/styles/tokens.css'), 'utf8');
  const overlayCss = await readFile(path.join(EXT_DIR, 'src/styles/overlay.css'), 'utf8');
  const cardCss = await readFile(path.join(EXT_DIR, 'src/styles/card.css'), 'utf8');
  const hostReset = ':host { all: initial; display: block; }\n';
  const overlayModulePath = path.join(EXT_DIR, 'src/generated/overlay-css.ts');
  await mkdir(path.dirname(overlayModulePath), { recursive: true });
  await writeFile(
    overlayModulePath,
    `// AUTO-GENERATED by scripts/build-extension.mjs\nexport const OVERLAY_SHADOW_CSS = ${JSON.stringify(
      `${hostReset}${tokensCss}\n${cardCss}\n${overlayCss}`
    )};\n`,
    'utf8'
  );

  // 3. Clean & recreate extension/dist
  await rm(DIST_DIR, { recursive: true, force: true });
  await mkdir(path.join(DIST_DIR, 'styles'), { recursive: true });
  await mkdir(path.join(DIST_DIR, 'icons'), { recursive: true });

  // 4. Bundle all 4 entry points
  const entries = [
    ['extension/src/background/service-worker.ts', 'extension/dist/background.js'],
    ['extension/src/content/index.ts', 'extension/dist/content.js'],
    ['extension/src/popup/popup.ts', 'extension/dist/popup.js'],
    ['extension/src/options/options.ts', 'extension/dist/options.js']
  ];

  for (const [srcRel, outRel] of entries) {
    const outAbs = path.join(ROOT, outRel);
    await bundleEntry(path.join(ROOT, srcRel), outAbs);
    execFileSync(process.execPath, ['--check', outAbs], { stdio: 'inherit' });
    console.log(`Bundled & syntax-checked ${outRel}`);
  }

  // 5. Copy manifest, HTML, CSS, and shared icons
  await cp(path.join(EXT_DIR, 'manifest.json'), path.join(DIST_DIR, 'manifest.json'));
  await cp(path.join(EXT_DIR, 'src/popup/popup.html'), path.join(DIST_DIR, 'popup.html'));
  await cp(path.join(EXT_DIR, 'src/options/options.html'), path.join(DIST_DIR, 'options.html'));
  await cp(path.join(EXT_DIR, 'src/styles/tokens.css'), path.join(DIST_DIR, 'styles/tokens.css'));
  await cp(path.join(EXT_DIR, 'src/styles/card.css'), path.join(DIST_DIR, 'styles/card.css'));
  await cp(path.join(EXT_DIR, 'src/styles/pages.css'), path.join(DIST_DIR, 'styles/pages.css'));

  for (const size of [16, 32, 48, 128]) {
    await cp(
      path.join(ROOT, `shared/assets/icons/icon-${size}.png`),
      path.join(DIST_DIR, `icons/icon-${size}.png`)
    );
  }

  console.log(`Chrome extension built at: ${path.relative(ROOT, DIST_DIR)}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
