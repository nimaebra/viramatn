# Changelog

All notable changes to **ViraMatn (ویرامتن)** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.3.0] - 2027-01-02

### Added
- **Lost details are pointed out.** If a rewrite drops a number, a link, an email address or a Latin name, the card names it and offers a new answer. The check runs on your device and uses no tokens.
- **Access to chosen apps only (macOS 27.3 and later).** You can let ViraMatn work in the apps you pick instead of your whole Mac. Setup now names the right page for your macOS version, and the card tells you when an app is not allowed yet. Permission you gave earlier keeps working.
- **Smooth motion.** The card opens out of your text, grows with the answer and closes the way it came. New words fade in, changes appear in reading order, and a tick confirms Copy and Replace. Reduce Motion is respected.
- **Extension: daily limit and usage.** The settings page shows today's tokens and lets you set a daily limit, as on macOS. The default is 100,000 tokens.

### Changed
- **Custom instructions have room to answer.** Short texts no longer limit the answer to 256 tokens, and long texts get a limit that fits them.
- **New answer** and **Retry** respect the daily limit. Only **Continue anyway** goes past it.
- Change marking stops at the word, so neighbouring words no longer look joined.
- The extension card matches the app more closely, including the ⏎ hint.

### Fixed
- An answer that was cut off is no longer sent to a backup model with the same limit, which cost tokens for nothing.
- Tokens used before a switch to a backup model are now counted.
- A line break inside a change no longer colours the rest of the line.
- In the extension, letters of a deleted and an added word no longer join.
- The window background of Settings and setup now reaches the top edge.
- A scroll bar no longer flashes, or moves words to another line, while the card changes size.

### Security
- An API key is never sent to an unencrypted `http://` address, except on your own computer.
- The update check opens only links to GitHub.
- Release builds verify the bundled font files, pin GitHub Actions to exact versions and run checks with read-only access.

## [1.2.0] - 2026-12-29

### Added
- **Small button on selection.** Selecting Persian text shows a small button beside it. Click it, or press the hotkey, to open the card. In Settings you can open the card directly instead, or turn this off.
- **Persian rules:** `خانه ی ما` → `خانه‌ی ما`; `1,250,000` → `۱٬۲۵۰٬۰۰۰` and `3.14` → `۳٫۱۴` (version and section numbers keep their dot); `علی(دوست من)آمد` → `علی (دوست من) آمد`; more safe joins such as `هم‌کلاسی` and `بی‌ادب`. Ambiguous pairs such as `پیش رفت` stay as written.
- **Extension:** answer cache, request limit, a cap on output length, and shared duplicate requests, as on macOS.
- **Tests:** streaming, sessions, settings migration, placement and the extension, plus a TypeScript type check in CI.

### Changed
- **Compact card** on macOS and in the extension: changes in the text, one tone menu, one main button, and everything else behind ⋯. It opens next to your text and stays in place as it grows.
- **Fewer tokens.** Selecting or hovering never calls the AI. Quick tone changes are grouped into one request.
- **Provider models.** Retired models were replaced, and saved settings that point to one move to its successor. The model list now comes only from `shared/providers.json`.
- **Settings** start with one Essentials page (provider, tone, selection); the rest is under Advanced. Onboarding is two short steps.
- A tone or quick option picked on the card applies to that text only. Defaults are in Settings.
- **Offline only** stays on until you turn it off.

### Fixed
- Text that is still streaming, was stopped, was cut off or failed can no longer replace your text.
- If you switch apps before replacing, the result is copied instead of being pasted into the wrong app.
- Opening two texts within 1.5 seconds no longer blocks the second one.
- Card shortcuts work with a Persian keyboard layout.
- The extension no longer exposes API keys to web page scripts, and typing in the card no longer triggers page shortcuts.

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

[Unreleased]: https://github.com/nimaebra/viramatn/compare/v1.3.0...HEAD
[1.3.0]: https://github.com/nimaebra/viramatn/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/nimaebra/viramatn/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/nimaebra/viramatn/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/nimaebra/viramatn/releases/tag/v1.0.0
