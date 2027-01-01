# Releasing ViraMatn

This document describes the versioning policy, auto-update alignment, and step-by-step release procedure for **ViraMatn**.

---

## Versioning Policy

ViraMatn follows [Semantic Versioning](https://semver.org/):

- **MAJOR (`X.0.0`)**: Breaking preset/config changes or major architectural milestones.
- **MINOR (`1.X.0`)**: New user-facing features, AI providers, normalizer capabilities, or UI enhancements.
- **PATCH (`1.0.X`)**: Bug fixes, normalizer rule refinements, and performance or stability updates.
- **Prereleases (`1.1.0-beta.1`)**: Optional pre-release tags; GitHub automatically marks tags containing `-` as `prerelease: true`.

### Single-Source Version Parity

Three files store the canonical version and are kept synchronized via `scripts/bump-version.mjs`:

1. `ViraMatn/App/Info.plist` (`CFBundleShortVersionString` & `CFBundleVersion` integer build number)
2. `extension/manifest.json` (`version` — uses `X.Y.Z` base for Chrome MV3 compatibility)
3. `packages/core/package.json` (`version`)

---

## How In-App Auto-Update Works

The macOS app's `UpdateChecker` (`ViraMatn/Core/UpdateChecker.swift`) queries:

```text
https://api.github.com/repos/nimaebra/viramatn/releases/latest
```

- Drafts and prereleases (`draft: true` or `prerelease: true`) are ignored.
- Semantic version tags (`vX.Y.Z`) are compared against `CFBundleShortVersionString` in `Info.plist`.
- Asset selection prioritizes **`ViraMatn-<version>-macOS.dmg`**, falling back to a macOS `.zip` (explicitly skipping `ViraMatn-Extension-*.zip`), and otherwise opens the release `html_url`.

---

## Release Checklist & Commands

1. **Ensure `main` is clean and tests pass:**
   ```bash
   git checkout main
   git pull origin main
   make test
   ```

2. **Bump the version across all targets:**
   ```bash
   node scripts/bump-version.mjs 1.1.0
   node scripts/bump-version.mjs --check
   ```

3. **Update `CHANGELOG.md`:**
   - Move items from `## [Unreleased]` under `## [1.1.0] - YYYY-MM-DD`.
   - Update comparison links at the bottom of `CHANGELOG.md`.
   - This section is published on the release page. The release stops if it is missing. Preview it with `node scripts/release-notes.mjs v1.1.0`.

4. **(Optional) Test release packaging locally:**
   ```bash
   make release-pkg
   # Empties dist/ first, so move older packages elsewhere if you want to keep them.
   # Produces dist/ViraMatn-1.1.0-macOS.dmg, .zip, Extension .zip, and SHA256SUMS.txt
   ```

5. **Commit, tag, and push:**
   ```bash
   git add ViraMatn/App/Info.plist extension/manifest.json packages/core/package.json CHANGELOG.md
   git commit -m "chore(release): prepare v1.1.0"
   git tag -a v1.1.0 -m "Release v1.1.0"
   git push origin main v1.1.0
   ```

6. **Record a new GIF when the card looks different:** see [`scripts/demo/README.md`](scripts/demo/README.md).

7. **Verify Automated GitHub Release:**
   - Pushing a `v*` tag triggers [`.github/workflows/release.yml`](.github/workflows/release.yml) on `macos-15`.
   - The workflow checks tag/version parity, runs TypeScript + Swift golden parity tests, fetches Vazirmatn OFL fonts, builds a universal (`arm64` + `x86_64`) `ViraMatn.app`, packages `.dmg`, `.zip`, Chrome Extension `.zip`, and `SHA256SUMS.txt`, and publishes the GitHub Release with this version's changelog, the download table and GitHub's auto-generated notes.
   - Verify the live update endpoint:
     ```bash
     gh api repos/nimaebra/viramatn/releases/latest --jq '{tag_name, assets: [.assets[].name]}'
     ```
