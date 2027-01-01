# ViraMatn Design Guideline — "Persian Editorial Glass"

**Canonical Specification for macOS (SwiftUI + AppKit) & Chrome/Edge/Brave Extension (MV3)**

ViraMatn is a Persian-first editorial writing tool. Its interface pairs native translucent glass depth with high-legibility Persian typography, strict RTL/BiDi isolation, and restrained, physical motion. Every visual primitive in `ViraMatn` (Swift) and `extension/` (CSS/DOM) must derive from [`shared/design-tokens.json`](shared/design-tokens.json) and follow this guideline.

---

## 1. Brand & Color Palette

| Token | Light Mode | Dark Mode | Usage |
| :--- | :--- | :--- | :--- |
| `brandPrimary` | `#0D9488` | `#2DD4BF` | Active indicators, focus rings, brand accents |
| `brandDeep` | `#0F766E` | `#14B8A6` | Gradient end stop of the `ViraMark` emblem |
| `brandSolid` / `brandSolidHover` | `#0F766E` / `#115E59` | `#0F766E` / `#115E59` | Primary button fill, with white text |
| `brandText` | `#0F766E` | `#2DD4BF` | Brand-coloured text on a surface |
| `brandIndigo` | `#4F46E5` | `#818CF8` | Subtle ambient corner aura |
| `brandTint` | `rgba(13, 148, 136, 0.12)` | `rgba(45, 212, 191, 0.15)` | Selected chip/card/pill fills |
| `brandBorder` | `rgba(13, 148, 136, 0.36)` | `rgba(45, 212, 191, 0.40)` | Selected state borders & active dock thumb outlines |
| `successEmerald` / `successBackground` | `#059669` / `0.13` alpha | `#33D499` / `0.16` alpha | Connected status, cache hit badge, healthy normalizer |
| `warningAmber` / `warningBackground` | `#D97805` / `0.11` alpha | `#FABF24` / `0.14` alpha | Fallback badge, budget warning, proofread guardrails |
| `errorForeground` / `errorBackground` | `#B81F29` / `0.11` alpha | `#FF8A8A` / `0.18` alpha | Error banners, destructive row hover |

### Surface Elevation Ladder (Light & Dark Contrast)

1. **Window / Overlay Backdrop:**
   - macOS: `NSVisualEffectView` (`.hudWindow` for floating panels, `.windowBackground` for Settings, `.sidebar` for Settings nav) + subtle `brandPrimary` (8%) / `brandIndigo` (3%) radial wash.
   - Extension: `webBackdrop` (`rgba(248, 250, 252, 0.92)` light / `rgba(17, 22, 29, 0.92)` dark) with `backdrop-filter: blur(26px) saturate(170%)`.
2. **Card Surface (`cardSurface`):** `rgba(255, 255, 255, 0.68)` light / `rgba(255, 255, 255, 0.065)` dark — Settings cards, Original text card, breakdown drawer.
3. **Canvas Surface (`canvasSurface`):** `rgba(255, 255, 255, 0.78)` light / `rgba(14, 18, 24, 0.46)` dark — Primary editable output & Word Diff surfaces for maximum text legibility.
4. **Control Track (`controlTrack`):** `rgba(15, 23, 42, 0.05)` light / `rgba(255, 255, 255, 0.065)` dark — Segmented control wells, tone dock track, secondary button fills.
5. **Active Thumb (`activeThumb`):** `rgba(255, 255, 255, 0.98)` light / `rgba(255, 255, 255, 0.16)` dark — Selected segmented pill & active tone segment.
6. **Input Surface (`inputBackground`):** `rgba(255, 255, 255, 0.90)` light / `rgba(0, 0, 0, 0.30)` dark — Prompt bar, API key input, Base URL & model fields.
7. **Edges & Specular Highlight:** `hairlineBorder` (`rgba(15, 23, 42, 0.09)` light / `rgba(255, 255, 255, 0.12)` dark) + `topHighlight` (`rgba(255, 255, 255, 0.88)` light / `rgba(255, 255, 255, 0.16)` dark) on top edges of floating windows and cards.

---

## 2. Typography Scale

- **Primary Persian & UI Font:** `Vazirmatn` (bundled OFL on macOS, fallback `Vazir`, `Geeza Pro`, `Tahoma`, `sans-serif`).
- **Monospace / Technical Font:** `SF Mono` / system monospaced (`ui-monospace`, `Menlo`, `Consolas`, `monospace`) for model IDs, Base URLs, API keys, and shortcut keycaps.

| Role | Size | Weight | Line Height | Usage |
| :--- | :--- | :--- | :--- | :--- |
| Display / Onboarding Title | `20px` | Bold (700) | `1.3` | Onboarding hero title |
| Window / Tab Heading | `18px` | Bold (700) | `1.3` | Settings detail pane header |
| Popover / Brand Heading | `14–15px` | Bold (700) | `1.35` | Editor popover & popup brand title |
| Card text | `14.5px` (macOS) / `15px` (web) | Regular (400) | `1.35` × font height (macOS) / see `card.css` (web) | Persian editorial input, output & diff text |
| Section / Card Title | `13.5px` | Semibold (600) | `1.4` | Settings card headers |
| Controls & Body | `12–12.5px` | Medium (500) / Semibold (600) | `1.45` | Tone segments, dropdowns, buttons, inputs |
| Micro / Status / Labels | `10.5–11.5px` | Medium (500) / Semibold (600) | `1.4` | Panel subheaders, status pills, chips |
| Badge / Keycap | `9.5–10px` | Semibold (600) | `1.2` | `⌘1`–`⌘4`, `0 tokens`, `Cached`, `Fallback` |

---

## 3. Radii & Spacing Scale

Ad-hoc radii (`8.5`, `9`, `9.5`) and arbitrary padding values are disallowed. Use only the canonical scale:

### Radii (`ViraDesignRadii` / `--vira-radius-*`)
- `window: 16px` — Floating popover & overlay outer container
- `panel: 14px` — Single-panel editor canvas
- `card: 12px` — `SettingsCard`, overview text cards, breakdown drawer
- `dock: 11px` — Tone dock track, step indicator track
- `input: 10px` — Prompt bar, text/secure fields, banners
- `button: 8px` — Primary/secondary buttons, active dock segments, dropdown triggers
- `row: 7px` — Menu/popover rows, inline list items
- `keycap: 4.5px` — Keyboard shortcut badges (`⌘1`, `⌘↵`, `⌥1`)
- `pill: 9999px` — Capsules, status pills, quick modifier chips, segmented controls

### Spacing (`ViraDesignSpacing` / `--vira-space-*`)
- `xxs: 2px` · `xs: 4px` · `sm: 8px` · `md: 12px` · `lg: 16px` · `xl: 24px`

---

## 4. Motion Choreography & Reduced Motion

Motion must feel **fluid, physical, and restrained**—guiding spatial continuity without slowing rapid editing.

Motion comes from springs described once in `shared/design-tokens.json`. SwiftUI uses the values directly; `scripts/sync-shared.mjs` turns the same springs into CSS `linear()` curves.

| Token | Response / damping | Usage |
| :--- | :--- | :--- |
| `tactile` | `0.18` / `0.85` | Hover, press (`scale 0.96`), focus |
| `snappy` | `0.28` / `0.88` | Card and button opening, menus, chips, messages, page changes |
| `smooth` | `0.36` / `1` | Card height |
| `exit` | `0.20` / `1` | Everything that closes |

- **Card:** opens out of the edge nearest its text and closes the way it came, faster than it opened. macOS unfolds the window from `84%` of its height with an `8px` lift, which keeps the blur steady. The extension scales from `0.94`.
- **Height:** springs to the new height. The edge near the text stays still and the buttons travel with the other edge. While an answer arrives the card never gets shorter.
- **Waiting:** a soft light crosses the dimmed text in its reading direction. New words fade in over `200ms`.
- **Changes:** fade in one after another in reading order, all within `450ms`.
- **Done:** a tick pops in where the text was replaced, or on the Copy button.
- **Always interruptible:** a new movement starts from what is on screen. No animation holds back typing, Enter or Escape.
- **Reduce Motion:** movement becomes a short fade, and the moving light becomes plain dimming.

---

## 5. RTL, BiDi & Diff Readability Rules

1. **Embedded Latin Isolation:** Isolate URLs, emails, model names, and Latin phrases inside RTL prose using Unicode LRI/PDI (`\u{2066}...\u{2069}`).
2. **Bilingual Provider Labels:** Wrap Latin brand names inside Persian strings with LRI/PDI so trailing parentheses never flip in RTL layouts (e.g., `\u{2066}Ollama\u{2069} (محلی / آفلاین)` and `سفارشی (سازگار با \u{2066}OpenAI\u{2069})`).
3. **Numeral-Safe Separators:** Never use `•` adjacent to Persian digits (`۰–۹`), as it visually resembles Persian zero `۰`. Use `"، "` in Persian (`fa`) and `" · "` in English (`en`) inside `normalizerBadge`.
4. **Word Diff Pill Separation:** Render deleted and inserted runs as rounded pills (`4px` radius). Whenever a delete segment immediately touches an insert segment (or vice versa), enforce a `4px` horizontal gap (`NSTextAttachment` spacer on macOS stripped on copy; `margin-inline` and a ZWNJ on Web) so Persian letters never join. Marking stops at the word: surrounding spaces and line breaks stay plain.

---

## 6. The Card

- `440px` wide. Its height follows the text up to `460px`, then the text scrolls.
- Order: status and tone menu, text with changes, at most one message, quick options, main button.
- One main button. Pronoun, ta'arof, view, offline only and settings are behind ⋯. Token counts are in Settings only.
- Position: `8px` below the selected text, above it when there is no room, and right-aligned for Persian. The edge nearest the text stays still while the card grows. `shared/golden-tests/placement.json` holds the exact cases.
- The main button works only on finished text: the offline result or a complete AI answer.

---

## 7. Component Inventory & States

| Component | macOS Primitive | Extension Primitive | Interactive States |
| :--- | :--- | :--- | :--- |
| Brand Mark | `ViraMark` | `.mark` (SVG) | Static gradient badge (`20–46px`) |
| Card | `EditorCardView` | `ui/card.ts` + `card.css` | Working, Changes, No changes, Offline, Missing key, Error, Empty |
| Selection button | `FloatingBadgeController` | `content/selection-button.ts` | Default, Hover, Done (tick) |
| Glass Dropdown | `ViraDropdownSelect` | native `<select>` | Closed, Hover, Open (chevron 180° + menu), Option Selected |
| Quick Chip | `QuickModifier` capsule | `.chip` | Inactive, Hover, Active (`brandTint` + `brandBorder` + checkmark) |
| Prompt field | `CardChips` | `ui/card.ts` | Idle, Focused (`brandPrimary` + `inputFocusRing`), Sending disabled |
| Status Pill | `ViraStatusPill` | — | Neutral, Brand, Success, Warning, Diff Insert/Delete |
| Banner | `ViraBanner` | status row in `card.css` | Info (`controlTrack`), Warning (`warningBackground`), Error (`errorBackground`) |
| Settings group | `SettingsCard` | `pages.css` | Static container |
| Primary / Secondary Button | `ViraPrimaryButtonStyle` / `ViraSecondaryButtonStyle` | `.primary` / `.quiet` | Default, Hover, Pressed (`scale 0.965–0.97`), Disabled (`0.45` opacity) |
