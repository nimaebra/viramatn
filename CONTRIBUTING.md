# Contributing to ViraMatn (ویرامتن)

Thank you for helping make **ViraMatn** better! This repository uses a **shared source-of-truth** architecture so the native **macOS Swift app** and the **cross-platform Chrome/Edge/Brave Extension** (plus future desktop builds) stay byte-for-byte consistent in Persian orthography, AI prompts, bilingual copy, and design tokens.

---

## Table of Contents

- [Repository Layout](#repository-layout)
- [Prerequisites](#prerequisites)
- [Development Workflow](#development-workflow)
- [Adding or Updating Persian Normalization Rules](#adding-or-updating-persian-normalization-rules)
- [Contributing Presets & Prompts (`presets.json`)](#contributing-presets--prompts-presetsjson)
- [Pull Request Checklist](#pull-request-checklist)

---

## Repository Layout

- `shared/` — Canonical source of truth:
  - `design-tokens.json` — Palette, light/dark RGBA values, radii, typography, and motion timings (*"Persian Editorial Glass"*).
  - `presets.json` — System prompts, tones, pronoun levels, ta'arof levels, and quick modifiers.
  - `providers.json` — Supported BYOK & local Ollama provider metadata.
  - `i18n/{fa,en}.json` — Bilingual UI strings.
  - `golden-tests/` — Language-agnostic JSON test vectors executed by **both** Swift and TypeScript.
  - `assets/icons/` — Shared PNG icons used by the browser extension.
- `packages/core/` — Zero-dependency TypeScript core (`@viramatn/core`) used by the browser extension and future clients.
- `ViraMatn/` — Native macOS 14+ Swift 6 + SwiftUI/AppKit menu bar app (`ViraMatnCore`, `ViraMatnUI`, `ViraMatn`, `ViraMatnTests`).
- `extension/` — Manifest V3 Chrome/Edge/Brave extension with Shadow DOM UI.
- `scripts/` — Sync, build, test, version check/bump, and `.dmg`/`.zip` release packaging scripts.

---

## Prerequisites

- **macOS 14+** with **Swift 6+** (Xcode or Apple Command Line Tools) for native macOS builds and tests.
- **Node.js 24+** (uses native TypeScript type stripping — **no `npm install` required**).

---

## Development Workflow

### 1. Editing Shared Tokens, Prompts, Providers, or Copy

1. Edit the canonical JSON inside `shared/` (e.g., `shared/presets.json`, `shared/design-tokens.json`, `shared/i18n/fa.json`).
2. Regenerate all Swift, CSS, and TypeScript targets:
   ```bash
   node scripts/sync-shared.mjs
   ```
3. Verify sync and run all cross-platform tests:
   ```bash
   make test
   ```
   (`make test` runs `sync-shared.mjs --check`, `bump-version.mjs --check`, Node golden parity tests, and Swift unit tests.)

### 2. Building Locally

- **Chrome / Edge / Brave Extension:**
  ```bash
  make extension
  # Load extension/dist/ via chrome://extensions -> Developer mode -> Load unpacked
  ```
- **macOS App Bundle (Debug / Release):**
  ```bash
  bash scripts/fetch-fonts.sh   # optional: bundles Vazirmatn OFL font
  make run                      # builds debug ViraMatn.app and opens it
  make app                      # builds release ViraMatn.app
  ```

---

## Adding or Updating Persian Normalization Rules

Because ViraMatn guarantees identical offline normalization across macOS and browsers:

1. Implement the rule in **both**:
   - `ViraMatn/Core/PersianNormalizer.swift`
   - `packages/core/src/normalizer.ts`
2. Add regression and edge-case vectors (including false-positive guards and mixed Persian/English/URL cases) to `shared/golden-tests/normalizer.json`.
3. Run `make test` to verify Swift and TypeScript produce identical outputs and pass idempotency checks.

---

## Contributing Presets & Prompts (`presets.json`)

All tone, pronoun, ta'arof, and modifier system prompts live in `shared/presets.json`.

- **End users** can test custom prompts locally without recompiling via *Settings → قالب‌ها (Presets) → Open in Finder* (`~/Library/Application Support/ViraMatn/presets.json`).
- **Contributors** can submit PRs improving `shared/presets.json`, then run `node scripts/sync-shared.mjs` and `make test`.

---

## Pull Request Checklist

- [ ] Changes to `shared/` are synced via `node scripts/sync-shared.mjs` (`sync-shared.mjs --check` passes).
- [ ] Any normalizer, diff, or prompt-guard behavior change updates both Swift & TypeScript plus `shared/golden-tests/`.
- [ ] `make test` passes cleanly (`sync-check`, `version-check`, `test-core`, `test-swift`).
- [ ] `make extension` builds cleanly with zero errors.
- [ ] Commit messages follow Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `refactor:`) so release notes categorize cleanly.
