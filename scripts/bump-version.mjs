#!/usr/bin/env node
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');

const INFO_PLIST_PATH = path.join(ROOT, 'ViraMatn/App/Info.plist');
const MANIFEST_PATH = path.join(ROOT, 'extension/manifest.json');
const CORE_PKG_PATH = path.join(ROOT, 'packages/core/package.json');

const SEMVER_RE = /^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$/;

function parsePlistString(plist, key) {
  const re = new RegExp(`<key>${key}<\\/key>\\s*<string>([^<]*)<\\/string>`);
  const match = plist.match(re);
  return match ? match[1].trim() : null;
}

function replacePlistString(plist, key, newValue) {
  const re = new RegExp(`(<key>${key}<\\/key>\\s*<string>)([^<]*)(<\\/string>)`);
  if (!re.test(plist)) {
    throw new Error(`Could not find key "${key}" in Info.plist`);
  }
  return plist.replace(re, `$1${newValue}$3`);
}

function stripPrerelease(version) {
  const match = version.match(SEMVER_RE);
  if (!match) return null;
  return `${match[1]}.${match[2]}.${match[3]}`;
}

async function readVersions() {
  const [plistRaw, manifestRaw, corePkgRaw] = await Promise.all([
    readFile(INFO_PLIST_PATH, 'utf8'),
    readFile(MANIFEST_PATH, 'utf8'),
    readFile(CORE_PKG_PATH, 'utf8')
  ]);

  const plistVersion = parsePlistString(plistRaw, 'CFBundleShortVersionString');
  const plistBuild = parsePlistString(plistRaw, 'CFBundleVersion');
  const manifest = JSON.parse(manifestRaw);
  const corePkg = JSON.parse(corePkgRaw);

  return {
    plistRaw,
    plistVersion,
    plistBuild,
    manifest,
    manifestVersion: manifest.version,
    corePkg,
    coreVersion: corePkg.version
  };
}

function printUsage() {
  console.log(`Usage:
  node scripts/bump-version.mjs --check [--tag vX.Y.Z]
  node scripts/bump-version.mjs <X.Y.Z[-prerelease]> [--build <N>]`);
}

async function main() {
  const args = process.argv.slice(2);
  if (args.length === 0 || args.includes('--help') || args.includes('-h')) {
    printUsage();
    process.exit(args.length === 0 ? 1 : 0);
  }

  if (args.includes('--check')) {
    const tagIdx = args.indexOf('--tag');
    const tagArg = tagIdx !== -1 ? args[tagIdx + 1] : null;
    if (tagIdx !== -1 && !tagArg) {
      throw new Error('--tag requires a value like v1.0.0');
    }

    const { plistVersion, plistBuild, manifestVersion, coreVersion } = await readVersions();
    if (!plistVersion || !SEMVER_RE.test(plistVersion)) {
      throw new Error(`Invalid CFBundleShortVersionString in Info.plist: "${plistVersion}"`);
    }
    if (!plistBuild || !/^\d+$/.test(plistBuild)) {
      throw new Error(`Invalid CFBundleVersion in Info.plist: "${plistBuild}"`);
    }
    if (!coreVersion || !SEMVER_RE.test(coreVersion)) {
      throw new Error(`Invalid version in packages/core/package.json: "${coreVersion}"`);
    }

    const expectedManifestVersion = stripPrerelease(plistVersion);
    if (plistVersion !== coreVersion) {
      throw new Error(
        `Version mismatch: Info.plist (${plistVersion}) !== packages/core/package.json (${coreVersion})`
      );
    }
    if (manifestVersion !== expectedManifestVersion) {
      throw new Error(
        `Version mismatch: extension/manifest.json (${manifestVersion}) !== expected (${expectedManifestVersion})`
      );
    }

    if (tagArg) {
      const normalizedTag = tagArg.startsWith('v') ? tagArg.slice(1) : tagArg;
      if (normalizedTag !== plistVersion) {
        throw new Error(
          `Tag "${tagArg}" does not match repository version "${plistVersion}"`
        );
      }
    }

    console.log(
      `Version check OK: v${plistVersion} (build ${plistBuild}, manifest ${manifestVersion})`
    );
    return;
  }

  const nextVersion = args[0].replace(/^v/, '');
  if (!SEMVER_RE.test(nextVersion)) {
    throw new Error(`Invalid SemVer "${args[0]}". Expected X.Y.Z or X.Y.Z-prerelease`);
  }

  const buildIdx = args.indexOf('--build');
  const explicitBuild = buildIdx !== -1 ? args[buildIdx + 1] : null;
  if (explicitBuild !== null && !/^\d+$/.test(explicitBuild)) {
    throw new Error(`--build must be a positive integer, got "${explicitBuild}"`);
  }

  const { plistRaw, plistBuild, manifest, corePkg } = await readVersions();
  const nextBuild = explicitBuild ?? String((parseInt(plistBuild || '0', 10) || 0) + 1);
  const nextManifestVersion = stripPrerelease(nextVersion);

  let updatedPlist = replacePlistString(plistRaw, 'CFBundleShortVersionString', nextVersion);
  updatedPlist = replacePlistString(updatedPlist, 'CFBundleVersion', nextBuild);

  manifest.version = nextManifestVersion;
  corePkg.version = nextVersion;

  await Promise.all([
    writeFile(INFO_PLIST_PATH, updatedPlist, 'utf8'),
    writeFile(MANIFEST_PATH, `${JSON.stringify(manifest, null, 2)}\n`, 'utf8'),
    writeFile(CORE_PKG_PATH, `${JSON.stringify(corePkg, null, 2)}\n`, 'utf8')
  ]);

  console.log(
    `Bumped ViraMatn to ${nextVersion} (build ${nextBuild}, extension manifest ${nextManifestVersion})`
  );
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
