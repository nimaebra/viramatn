#!/usr/bin/env node
// Prints one version's section of CHANGELOG.md, for the GitHub release page.
// Usage: node scripts/release-notes.mjs <vX.Y.Z> [changelog path]
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const [tag, file = fileURLToPath(new URL('../CHANGELOG.md', import.meta.url))] = process.argv.slice(2);
if (!tag) {
  console.error('Usage: node scripts/release-notes.mjs <vX.Y.Z> [changelog path]');
  process.exit(1);
}

const version = tag.replace(/^v/, '');
const lines = readFileSync(file, 'utf8').split(/\r?\n/);
const start = lines.findIndex((line) => line.startsWith(`## [${version}]`));
const rest = start < 0 ? [] : lines.slice(start + 1);
// The section ends at the next version, or at the link list at the bottom of the file.
const end = rest.findIndex((line) => /^## |^\[[^\]]+\]: /.test(line));
const notes = (end < 0 ? rest : rest.slice(0, end)).join('\n').replace(/\n---\s*$/, '').trim();

if (!notes) {
  console.error(`CHANGELOG.md has no notes for ${version}. Add a "## [${version}] - YYYY-MM-DD" section before releasing.`);
  process.exit(1);
}
console.log(`## What's new\n\n${notes}\n\n---\n`);
