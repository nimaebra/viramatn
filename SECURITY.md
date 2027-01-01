# Security & Privacy Policy

## Privacy Architecture

ViraMatn is built around a strict local-first privacy model:

- **Zero Telemetry:** ViraMatn collects no analytics, crash telemetry, usage pings, or writing samples.
- **API keys, macOS app:** Keys are stored only in the system **macOS Keychain**, never in `UserDefaults`, plists, or plain files on disk.
- **API keys, browser extension:** Browsers give extensions no access to the Keychain, so keys are kept in `chrome.storage.local` on your device. Web pages and the script ViraMatn adds to them cannot read this storage; only the extension's own background and settings pages can. It is not encrypted, so anyone who can use your browser profile could read it. Use a key with a spending limit where your provider offers one.
- **Encrypted connections:** A key is never sent to an `http://` address, unless that address is on your own computer.
- **Recent edits:** The macOS app keeps your last 10 edits on your Mac so you can copy them again. Clear them from the menu bar under **Recent Edits**.
- **Direct Requests Only:** Text sent for AI refinement goes directly from your device to the provider you configured (or `http://localhost:11434` when using local Ollama).
- **Least access:** From macOS 27.3, ViraMatn works with access to only the apps you choose. It checks that access before it reads anything, and never asks by itself while you work.
- **Clipboard Safety:** When capturing selected text via the global hotkey, ViraMatn snapshots your existing pasteboard items and restores them immediately after capture/replacement.

## Supported Versions

| Version | Supported |
| --- | --- |
| Latest release (`1.3.x`) | :white_check_mark: Yes |
| Older releases | :x: Please update first |

## Reporting a Vulnerability

If you discover a security or privacy vulnerability (such as Keychain handling, Accessibility/pasteboard handling, XSS in the browser extension Shadow DOM, or API key leakage):

1. **Do not open a public GitHub issue** with exploit details.
2. Report it privately using [**GitHub Private Vulnerability Reporting / Security Advisories**](https://github.com/nimaebra/viramatn/security/advisories/new).
3. Include steps to reproduce, affected component (`macOS app` or `Chrome extension`), and potential impact.

We aim to acknowledge reports within 48 hours and coordinate a fix and release promptly.
