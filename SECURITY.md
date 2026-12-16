# Security & Privacy Policy

## Privacy Architecture

ViraMatn is built around a strict local-first privacy model:

- **Zero Telemetry:** ViraMatn collects no analytics, crash telemetry, usage pings, or writing samples.
- **macOS Keychain Storage:** All provider API keys in the macOS app are stored exclusively in the system **macOS Keychain** (`Security` framework), never in `UserDefaults`, plists, or plain files on disk.
- **Direct Requests Only:** Text sent for AI refinement goes directly from your device to the provider you configured (or `http://localhost:11434` when using local Ollama).
- **Clipboard Safety:** When capturing selected text via the global hotkey, ViraMatn snapshots your existing pasteboard items and restores them immediately after capture/replacement.

## Supported Versions

| Version | Supported |
| --- | --- |
| `1.0.x` | :white_check_mark: Yes |

## Reporting a Vulnerability

If you discover a security or privacy vulnerability (such as Keychain handling, Accessibility/pasteboard handling, XSS in the browser extension Shadow DOM, or API key leakage):

1. **Do not open a public GitHub issue** with exploit details.
2. Report it privately using [**GitHub Private Vulnerability Reporting / Security Advisories**](https://github.com/nimaebra/viramatn/security/advisories/new).
3. Include steps to reproduce, affected component (`macOS app` or `Chrome extension`), and potential impact.

We aim to acknowledge reports within 48 hours and coordinate a fix and release promptly.
