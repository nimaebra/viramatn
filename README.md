<div align="center">

<a href="https://github.com/nimaebra/viramatn">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/banner-light.svg" />
    <img alt="ViraMatn — Privacy-first Persian AI writing assistant" src="docs/assets/banner-light.svg" width="100%" />
  </picture>
</a>

<br />
<br />

<p>
  <a href="https://github.com/nimaebra/viramatn/releases/latest">
    <img src="https://img.shields.io/github/v/release/nimaebra/viramatn?style=for-the-badge&color=0D9488&labelColor=0F172A&logo=apple&logoColor=white" alt="Latest Release" />
  </a>
  <a href="https://github.com/nimaebra/viramatn/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/nimaebra/viramatn/ci.yml?branch=main&style=for-the-badge&label=CI&labelColor=0F172A&logo=githubactions&logoColor=white" alt="CI Status" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B%20(Apple%20Silicon%20%26%20Intel)-0F766E?style=for-the-badge&labelColor=0F172A&logo=macos&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Chrome%20%7C%20Edge%20%7C%20Brave-Manifest%20V3-4F46E5?style=for-the-badge&labelColor=0F172A&logo=googlechrome&logoColor=white" alt="Chrome Extension MV3" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/nimaebra/viramatn?style=for-the-badge&color=059669&labelColor=0F172A" alt="MIT License" />
  </a>
</p>

<h3>
  <strong>Instant offline Persian ZWNJ &amp; orthography normalizer (&lt; 5 ms, 0 tokens) + BYOK / local Ollama AI tone refinement with RTL/BiDi diff — native on macOS &amp; everywhere in Chrome.</strong>
</h3>

<p>
  <a href="#features">Features</a> ·
  <a href="#gallery">Screenshots</a> ·
  <a href="#installation">Install</a> ·
  <a href="#providers">Free BYOK &amp; Local AI</a> ·
  <a href="#chrome-extension">Chrome Extension</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="CONTRIBUTING.md">Contributing</a> ·
  <a href="README.fa.md"><strong>🇮🇷 نسخهٔ فارسی</strong></a>
</p>

</div>

---

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-editor-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-editor-light.png" />
  <img alt="ViraMatn card below selected text, in light and dark mode" src="docs/assets/hero-editor-light.png" width="760" />
</picture>

<p><sub><em>Persian Editorial Glass UI — adapts automatically to macOS &amp; GitHub Light and Dark themes (even this README switches themes!).</em></sub></p>

</div>

---

## Why ViraMatn?

Writing clean Persian across macOS apps, emails, Slack, Notion, and browsers usually breaks in three places: missing **half-spaces (ZWNJ)**, mixed **Arabic `ي`/`ك` characters**, and **broken English/URL ordering** inside RTL text. Existing tools either require paid subscriptions, ship your text to third-party servers, or strip technical tokens.

**ViraMatn (ویرامتن)** runs deterministically on your Mac or browser first, then optionally connects directly to **your own API key** (stored in **macOS Keychain**) or **100% local Ollama**—with zero telemetry and zero middleman servers.

| Input (Raw Persian + Mixed English) | Output (`< 5 ms` Normalizer + Formal Tone) | What ViraMatn Fixed |
| :--- | :--- | :--- |
| <div dir="rtl">`سلام ,من امروز مي خواهم گزارش پروژه SwiftUI را در https://viramatn.ir ارسال كنم تا بررسی بشه .`</div> | <div dir="rtl">`سلام، امروز می‌خواهم گزارش پروژهٔ SwiftUI را در https://viramatn.ir ارسال کنم تا بررسی شود.`</div> | ✅ `مي خواهم` → `می‌خواهم` (ZWNJ)<br/>✅ `كنم` → `کنم` (Arabic → Persian)<br/>✅ `,` / `.` spacing normalized<br/>✅ `SwiftUI` & URL preserved via BiDi LRI/PDI |

---

## <a id="features"></a>✨ Features

- **⚡ Instant Offline Persian Normalizer (`< 5 ms`, 0 tokens):**
  - Converts Arabic letters (`ي`/`ى` → `ی`, `ك` → `ک`, `ۀ` → `ه‌ی`) and removes Tatweel / stray zero-width artifacts while preserving `ئ`.
  - Smart **ZWNJ (`\u{200C}`) Engine** for prefixes (`می‌` / `نمی‌`), suffixes (`ها`, `های`, `تر`, `ترین`, `ام`, `ای`, `اش`, `مان`, `تان`, `شان`, `گر`, `گان`), and common compounds—with false-positive guards (e.g., *«می ناب»*, *«ای دوست»*).
  - Standard Persian punctuation (`،`, `؛`, `؟`, `«»`) and contextual number conversion (`0-9` ↔ `۰-۹`, `1,250.5` ↔ `۱٬۲۵۰٫۵`) that **never** corrupts URLs, emails, file paths, code, semver strings, or identifiers like `GPT-4o` and `UTF-8`.
- **🎭 Precision Persian Tone, Pronoun & Ta'arof Matrix (BYOK / Local AI):**
  - **4 Tones:** Colloquial (`⌘1`), Friendly (`⌘2`), Formal (`⌘3`), Administrative (`⌘4`).
  - **Pronoun Level:** `تو` (Informal) / `شما` (Polite) / `محترمانه — بفرمایید` (Respectful).
  - **Ta'arof Level:** Simple & Direct / Balanced / Polite & Ceremonial.
  - **Quick chips:** *Fix errors* (no rewriting), *Smoother* and *Shorter*. An **Offline only** switch in the ⋯ menu keeps the card at zero tokens.
  - **Custom Prompt & Scratchpad (`⌘L`):** Run arbitrary follow-up instructions or draft brand-new Persian text from scratch when nothing is selected, with `↑`/`↓` prompt history.
- **🔀 Word-Level RTL + BiDi Diff Preview:**
  - Myers token diff rendered natively in AppKit `NSTextView` with Unicode BiDi isolation (`\u{2066}...\u{2069}`) so inline English phrases, URLs, and code never jump around.
- **✨ Grammarly-Style Floating Assistant & Global Hotkey:**
  - Press `⌥⇧Space` (or `⌘⇧E`, configurable) in any macOS app—or select Persian text and click the small button beside it. A compact card opens next to your text; press `Enter` to replace. Selecting text never calls the AI, and unfinished AI text can never replace yours.
- **🔒 Privacy-First & Cost-Guarded:**
  - API keys live in **macOS Keychain** (`Security` framework). Built-in response cache, circuit breaker with model fallback, streaming runaway detector, and daily token budget.
- **🌐 Cross-Platform Chrome / Edge / Brave Extension:**
  - Manifest V3 extension sharing the exact same design tokens, prompt presets, i18n strings, and golden-tested TypeScript core (`@viramatn/core`).
- **🔄 Built-in GitHub Releases Update Checker:**
  - Native `UpdateChecker` checks `nimaebra/viramatn` releases daily (or manually from the menu bar & Settings) and points straight to the latest `.dmg`.

---

## <a id="gallery"></a>🎨 Adaptive Theme Gallery (Light & Dark)

<details open>
<summary><strong>Click to expand / collapse Light &amp; Dark UI previews</strong></summary>
<br />

<table>
  <tr>
    <td align="center" width="50%">
      <strong>Changes and custom instruction</strong><br />
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/diff-mode-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/assets/diff-mode-light.png" />
        <img alt="ViraMatn Diff Mode" src="docs/assets/diff-mode-light.png" width="100%" />
      </picture>
    </td>
    <td align="center" width="50%">
      <strong>Essentials: provider, tone and selection</strong><br />
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/settings-ai-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/assets/settings-ai-light.png" />
        <img alt="ViraMatn AI Provider Settings" src="docs/assets/settings-ai-light.png" width="100%" />
      </picture>
    </td>
  </tr>
  <tr>
    <td align="center" colspan="2">
      <strong>Two-step welcome</strong><br />
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/onboarding-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/assets/onboarding-light.png" />
        <img alt="ViraMatn Onboarding" src="docs/assets/onboarding-light.png" width="560" />
      </picture>
    </td>
  </tr>
</table>

</details>

---

## <a id="installation"></a>📥 Installation

### Option 1: macOS App (Recommended — Universal Binary)

1. Download **`ViraMatn-1.2.0-macOS.dmg`** (or `.zip`) from the [**Latest GitHub Release**](https://github.com/nimaebra/viramatn/releases/latest).
2. Open the `.dmg` and drag **ViraMatn.app** into **Applications**.
3. **First Launch (Gatekeeper Notice):** Because ViraMatn is open-source and ad-hoc signed without a paid Apple Developer ID certificate, macOS blocks the first launch with a message that it could not verify the app or its developer. You need to allow it once for each version you download:
   - **macOS 15 or later:** Open **ViraMatn.app**, then click **Done** in the warning (not **Move to Trash**). Go to **System Settings → Privacy & Security**, scroll down to **Security**, click **Open Anyway** next to ViraMatn, and confirm.
   - **macOS 14:** Right-click **ViraMatn.app** in Applications → click **Open** → click **Open**.
   - **Terminal method (any version):**
     ```bash
     xattr -cr /Applications/ViraMatn.app
     ```
4. Grant **Accessibility** permission when prompted (`System Settings → Privacy & Security → Accessibility`) so ViraMatn can capture selected text and paste your approved revision back in place.

---

### <a id="chrome-extension"></a>Option 2: Chrome / Edge / Brave Extension (macOS, Windows & Linux)

1. Download **`ViraMatn-Extension-1.2.0.zip`** from the [**Latest GitHub Release**](https://github.com/nimaebra/viramatn/releases/latest) and unzip it (or build locally with `node scripts/build-extension.mjs`).
2. Open `chrome://extensions` (or `edge://extensions` / `brave://extensions`).
3. Enable **Developer mode**.
4. Click **Load unpacked** and select the extracted folder (or `extension/dist/`).
5. Press `Alt+Shift+E`, right-click selected text → **ویرایش با ویرامتن**, or click the floating badge inside any editable Persian text field.

---

### Option 3: Build from Source

Requires **macOS 14+**, **Swift 6+**, and **Node.js 24+** (zero npm dependencies needed).

```bash
git clone https://github.com/nimaebra/viramatn.git
cd viramatn

# Run all cross-platform parity tests & Swift unit tests
make test

# Optional: download Vazirmatn OFL font into ViraMatn/App/Resources/Fonts/
bash scripts/fetch-fonts.sh

# Build standalone macOS .app bundle
make app
open build/ViraMatn.app
```

To package `.dmg`, `.zip`, Chrome extension `.zip`, and `SHA256SUMS.txt` into `dist/`:

```bash
make release-pkg
```

---

## <a id="providers"></a>🤖 Free-Tier BYOK & 100% Local AI Setup

ViraMatn sends requests directly from your device to your chosen provider—never through a proxy.

| Provider | Cost / Privacy | Recommended Default Model | Setup Link |
| :--- | :--- | :--- | :--- |
| **Google Gemini** | Free tier available | `gemini-3.5-flash-lite` | [Google AI Studio](https://aistudio.google.com/apikey) |
| **Groq** | Fast free tier | `openai/gpt-oss-120b` | [Groq Console](https://console.groq.com/keys) |
| **OpenRouter** | `:free` models supported | `google/gemma-4-31b-it:free` | [OpenRouter Keys](https://openrouter.ai/keys) |
| **DeepSeek** | Low-cost pay-as-you-go | `deepseek-flash` | [DeepSeek Platform](https://platform.deepseek.com/api_keys) |
| **Ollama (Local)** | **100% offline on your Mac** | `qwen2.5:7b` / `gemma3:12b` | [ollama.com](https://ollama.com/download) |
| **Custom** | Any OpenAI-compatible API | User-defined Base URL & model | Local vLLM / LM Studio / Proxy |

> **Tip:** ViraMatn works **100% without any AI key** as an instant `< 5 ms` offline Persian ZWNJ, character, punctuation, and smart digit normalizer!

---

## <a id="keyboard-shortcuts"></a>⌨️ Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>Space</kbd> | Open the card for the selected text (or an empty card if nothing is selected) |
| <kbd>Enter</kbd> / <kbd>⌘</kbd> <kbd>Enter</kbd> | Replace text in place and restore previous clipboard |
| <kbd>⌘</kbd> <kbd>C</kbd> | Copy refined text to clipboard |
| <kbd>⌘</kbd> <kbd>R</kbd> | Ask the AI for a new answer |
| <kbd>⌘</kbd> <kbd>D</kbd> | Switch between changes, final text and both |
| <kbd>⌘</kbd> <kbd>1</kbd> – <kbd>⌘</kbd> <kbd>4</kbd> | Switch tone (`محاوره‌ای` / `صمیمی` / `رسمی` / `اداری`) |
| <kbd>⌘</kbd> <kbd>L</kbd> | Write a custom instruction (<kbd>↑</kbd> <kbd>↓</kbd> recalls history) |
| <kbd>Esc</kbd> | Close the card |

---

## <a id="architecture"></a>🏗️ Shared Source-of-Truth Architecture

ViraMatn keeps the **native macOS Swift app** and the **TypeScript browser extension** (plus future desktop targets) byte-for-byte consistent through a single canonical `shared/` directory and cross-language golden tests:

```mermaid
flowchart LR
    S["shared/<br/>design-tokens.json · presets.json<br/>providers.json · i18n · golden-tests"] -->|node scripts/sync-shared.mjs| SW["ViraMatn (macOS Swift 6)<br/>SwiftUI + AppKit + Keychain"]
    S -->|node scripts/sync-shared.mjs| TS["packages/core (@viramatn/core)<br/>Zero-dependency TypeScript"]
    TS -->|node scripts/build-extension.mjs| EXT["extension/ (Manifest V3)<br/>Chrome · Edge · Brave"]
    S -->|Golden Parity Tests| TEST["make test<br/>Swift Testing + node --test"]
```

### Customizing Presets (`presets.json`)
- **Users:** Customize system prompts, tones, pronoun levels, and ta'arof instructions live without recompiling via **Settings → Advanced → Model prompts → Reveal in Finder** (`~/Library/Application Support/ViraMatn/presets.json`).
- **Contributors:** Edit [`shared/presets.json`](shared/presets.json) and run `node scripts/sync-shared.mjs`.

---

## 🗺️ Roadmap

- **v1.2.0 (Current):** Compact card and small selection button, no AI calls before you ask, unfinished AI text never replaces yours, updated provider models, simpler settings, and new Persian rules.
- **v1.x+ (Planned):** Chrome Web Store & Homebrew Cask distribution, expanded Persian compound lexicon, and Windows/Linux desktop clients powered by `@viramatn/core`.

---

## 🤝 Contributing, Releases & Security

- **Contributing:** See [CONTRIBUTING.md](CONTRIBUTING.md) for the `shared/` sync workflow, Persian normalizer rules, golden test vectors, and PR guidelines.
- **Release Process:** See [RELEASING.md](RELEASING.md) and [CHANGELOG.md](CHANGELOG.md) for SemVer bumping, universal `.dmg` packaging, and automated GitHub Releases.
- **Code of Conduct:** See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
- **Security & Privacy:** See [SECURITY.md](SECURITY.md).

## 📄 License

MIT License — see [LICENSE](LICENSE).
