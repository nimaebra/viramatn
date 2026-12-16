# Changelog

All notable changes to **ViraMatn (ویرامتن)** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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

[Unreleased]: https://github.com/nimaebra/viramatn/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/nimaebra/viramatn/releases/tag/v1.0.0
