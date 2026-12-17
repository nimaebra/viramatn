# Changelog

All notable changes to **ViraMatn (ویرامتن)** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2026-12-18

### Added
- **Unified Design Guideline (`DESIGN.md`):** Formalized the *Persian Editorial Glass* design system covering Light/Dark surface elevations, typography scale, strict radii/spacing scales, motion choreography, RTL/BiDi isolation, and component inventory across macOS and the Chrome Extension.
- **Expanded Token Pipeline (`shared/design-tokens.json`):** Added semantic status/tint tokens, `panel`/`input`/`row` radii, `xxs` spacing, and spring timing constants synced into both `ViraDesignTokens`/`ViraDesignSpacing`/`ViraDesignMotion` (Swift) and `tokens.css` (Extension).
- **Persistent `Normalize Only (No AI)` Mode (`فقط نرمال‌سازی · بدون AI`):** Promoted offline-only normalization into a persistent toggle chip persisted across sessions (`AppSettings.normalizeOnlyMode` & `ExtensionSettings.normalizeOnlyMode`) with a zero-token local status bar indicator.
- **Chrome Extension Overview, Custom Glass Controls & Prompt History:**
  - Added macOS-matching 3-panel Overview (`کامل`) with editable fixed output, plus `Alt+D` view-mode cycling across `Diff` → `Clean` → `All`.
  - Replaced native `<select>` controls for Pronoun and Ta'arof with custom Shadow DOM glass dropdowns using compact trigger labels.
  - Added `↑`/`↓` prompt recall and a recent-prompts popover in the extension overlay prompt bar.
- **Slack RTL Text Capture Policy (`TextCapturePolicy` & `AccessibilityText`):** Added Accessibility marker-range / tree-order reconciliation for Slack so split RTL visual runs restore true logical word order before normalization and diffing.

### Changed
- **Compact Changes-Only Default & Badge-Pinned Placement:**
  - Defaulted captured-text editing on both macOS (`600×380`) and the Chrome Extension (`min(585px, ...)`) to the focused **Diff** (`تغییرات`) view while smoothly expanding to **All** (`کامل`, `640×525`) on toggle or `⌘D`/`Alt+D`.
  - Anchored the floating popover cleanly above the hovered badge (`PopoverPlacement.effectiveAnchor`, `gap: 20`) so it stays horizontally pinned to the badge while clearing single- and multi-line input boxes without occluding user text.
  - Moved the streaming status (`در حال بازنویسی...` + `توقف`), manual AI CTA, and copy toast out of the canvas overlay into the footer bar so word-level changes remain completely unobstructed.
- **Hybrid Concise System Prompts (`presets.json` v3):** Replaced verbose system instructions with concise English structural rules paired with exact Persian micro-examples, cutting ~55–65% of prompt tokens per request while eliminating Tone/Pronoun/Ta'arof clashes and improving non-Persian passthrough.
- **Offline `PersianNormalizer` Upgrades (Swift & TypeScript):** Added placeholder-protected span isolation (preserving filenames, domains, ports, model tags, C++ operators, checkboxes, and English quotes), NBSP & decomposed Alef+Maddah normalization, stray ZWNJ boundary guards, `می‌شد`/`می‌بود` handling, `این‌ها`/`آن‌ها` & colloquial plural ZWNJ support, and Latin-ZWNJ boundary cleanup.
- **Non-Destructive Extension Overlay & Fluid Motion:** Replaced full Shadow DOM teardown during updates with incremental DOM patching and `requestAnimationFrame`-throttled streaming updates, added sliding segmented/tone indicators and smooth enter/exit transitions, and unified Popup/Options with the SVG `ViraMark` and 2×3 provider selector grid.
- **RTL/BiDi & Diff Readability Polish:**
  - Rendered rounded pill diff highlights (`ViraDiffLayoutManager`), reliable scrolling on long text, and visual separation between adjacent deleted/inserted tokens on both macOS (stripped cleanly on copy) and Chrome Extension.
  - Replaced `•` with `، ` (Persian) and ` · ` (English) in the normalizer badge to prevent visual confusion with Persian `۰`.
  - Isolated Latin brand names in Persian provider labels (`Ollama`, `OpenAI`) with Unicode LRI/PDI so parentheses render properly in RTL Settings.
- **Refreshed Provider Model Presets:** Updated recommended and default models in `shared/providers.json`, `Models.swift`, and `packages/core/src/models.ts` (while preserving existing user overrides).

## [1.0.0] - 2026-12-16

### Added
- **Native macOS 14+ Menu Bar App (`ViraMatn.app`):**
  - Global hotkey (`⌥⇧Space` default, customizable) with Accessibility-backed text capture and non-destructive clipboard snapshot/restore.
  - Grammarly-style floating badge near editable Persian text fields and passive selection trigger.
  - *Persian Editorial Glass* SwiftUI + AppKit interface with full RTL/LTR bilingual support (`فارسی` / `English`), Light & Dark Mode, and bundled Vazirmatn OFL font support.
  - 3-panel Overview (`کامل`), focused RTL/BiDi word-level Diff (`تغییرات`), Clean Preview (`نهایی`), and Scratchpad draft mode.
  - Built-in **GitHub Releases Update Checker** (`UpdateChecker`) checking `nimaebra/viramatn` releases and linking directly to the latest `.dmg` installer.
- **Instant Offline Persian Normalizer (`< 5 ms`, 0 tokens):**
  - Arabic-to-Persian character normalization (`ي`/`ى` → `ی`, `ك` → `ک`, `ۀ` → `ه‌ی`, Tatweel removal, `ئ` preservation).
  - Context-aware ZWNJ (`\u{200C}`) engine for `می‌`/`نمی‌`, suffixes, and compounds with false-positive protection.
  - Persian punctuation, guillemets (`«»`), spacing, and smart digit conversion preserving URLs, emails, paths, versions, and code tokens.
- **BYOK & Local AI Refinement:**
  - Direct streaming clients for **Google Gemini**, **Groq**, **OpenRouter**, **DeepSeek**, **Ollama (100% local)**, and custom OpenAI-compatible endpoints.
  - API keys stored exclusively in **macOS Keychain**.
  - Tone (`محاوره‌ای`, `صمیمی`, `رسمی`, `اداری`), pronoun (`تو`, `شما`, `محترمانه`), ta'arof (`ساده`, `متعادل`, `مؤدبانه`), quick chips, custom prompt bar (`⌘L`) with prompt history, response cache, circuit breaker with model fallback, and daily token budget guardrails.
- **Cross-Platform Chrome / Edge / Brave Extension (Manifest V3):**
  - Zero-dependency Shadow DOM overlay, popup, and options page powered by `@viramatn/core` and `shared/`.
- **Release & CI Infrastructure:**
  - Golden parity tests verified across both Swift and TypeScript (`make test`).
  - Automated `.dmg`, `.zip`, Chrome Extension `.zip`, and `SHA256SUMS.txt` release pipeline via GitHub Actions.

[Unreleased]: https://github.com/nimaebra/viramatn/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/nimaebra/viramatn/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/nimaebra/viramatn/releases/tag/v1.0.0
