import {
  diffText,
  formatNumber,
  getMessages,
  isolateEmbeddedLTR,
  normalizerBadge,
  PRONOUN_LEVELS,
  QUICK_MODIFIERS,
  TAAROF_LEVELS,
  TONE_MODES,
  totalNormalizerFixes,
  type AppLanguage,
  type ExtensionSettings,
  type NormalizerStats,
  type PronounLevel,
  type QuickModifier,
  type TaarofLevel,
  type ToneMode
} from '../../../packages/core/src/index.ts';
import { OVERLAY_SHADOW_CSS } from '../generated/overlay-css.ts';
import { resolveThemeAttribute } from '../shared/storage.ts';
import type { AnchorRect } from './dom-adapter.ts';

export type ViewMode = 'overview' | 'diff' | 'clean';

export interface OverlayViewState {
  settings: ExtensionSettings;
  originalText: string;
  normalizedText: string;
  refinedText: string;
  normalizerStats: NormalizerStats;
  viewMode: ViewMode;
  editable: boolean;
  isStreaming: boolean;
  errorMessage: string | null;
  missingAPIKey: boolean;
  proofreadGuardNotice: boolean;
  showBreakdown: boolean;
  toastMessage: string | null;
  activeCustomInstruction: string | null;
}

export interface OverlayCallbacks {
  onOpenFromBadge: () => void;
  onDismiss: () => void;
  onOpenSettings: () => void;
  onSelectTone: (tone: ToneMode) => void;
  onSelectPronoun: (pronoun: PronounLevel) => void;
  onSelectTaarof: (taarof: TaarofLevel) => void;
  onToggleModifier: (mod: QuickModifier) => void;
  onSubmitCustomPrompt: (prompt: string) => void;
  onClearCustomPrompt: () => void;
  onRegenerate: () => void;
  onStopStreaming: () => void;
  onCopy: () => void;
  onReplace: () => void;
}

const HOST_ID = 'viramatn-extension-host';

function createCheckSvg(size: number): SVGSVGElement {
  const svgNS = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(svgNS, 'svg');
  svg.setAttribute('width', String(size));
  svg.setAttribute('height', String(size));
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('fill', 'none');
  svg.setAttribute('stroke', 'currentColor');
  svg.setAttribute('stroke-width', '2.3');
  svg.setAttribute('stroke-linecap', 'round');
  svg.setAttribute('stroke-linejoin', 'round');

  const path = document.createElementNS(svgNS, 'path');
  path.setAttribute('d', 'M4 7h11M4 12h7M4 17h5M14 15l2.5 2.5L21 12');
  svg.appendChild(path);
  return svg;
}

function createMark(sizeClass: 'vira-mark-sm' | 'vira-mark-md', svgSize: number): HTMLSpanElement {
  const span = document.createElement('span');
  span.className = `vira-mark ${sizeClass}`;
  span.appendChild(createCheckSvg(svgSize));
  return span;
}

function clamp(val: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, val));
}

export class OverlayController {
  private host: HTMLElement | null = null;
  private shadow: ShadowRoot | null = null;
  private badgeEl: HTMLButtonElement | null = null;
  private badgeCountEl: HTMLSpanElement | null = null;
  private badgeHoverTimer: number | null = null;
  private popoverEl: HTMLDivElement | null = null;
  private callbacks: OverlayCallbacks;
  private state: OverlayViewState | null = null;
  private onOutsidePointerDown: ((e: MouseEvent) => void) | null = null;

  constructor(callbacks: OverlayCallbacks) {
    this.callbacks = callbacks;
  }

  private ensureHost(theme: ExtensionSettings['theme']): ShadowRoot {
    const mountTarget = document.documentElement || document.body;
    if (!this.host || !mountTarget.contains(this.host)) {
      const existing = document.getElementById(HOST_ID);
      if (existing) existing.remove();

      const host = document.createElement('div');
      host.id = HOST_ID;
      host.style.cssText =
        'position:fixed;inset:0;width:0;height:0;z-index:2147483647;pointer-events:none;overflow:visible;';
      const shadow = host.attachShadow({ mode: 'open' });
      const style = document.createElement('style');
      style.textContent = OVERLAY_SHADOW_CSS;
      shadow.appendChild(style);
      mountTarget.appendChild(host);

      this.host = host;
      this.shadow = shadow;
    }

    const themeAttr = resolveThemeAttribute(theme);
    if (themeAttr) {
      this.host.setAttribute('data-theme', themeAttr);
    } else {
      this.host.removeAttribute('data-theme');
    }

    return this.shadow!;
  }

  private clearHoverDwell(): void {
    if (this.badgeHoverTimer !== null) {
      window.clearTimeout(this.badgeHoverTimer);
      this.badgeHoverTimer = null;
    }
  }

  private computeBadgePosition(anchorRect: AnchorRect): { top: number; left: number } {
    const margin = 8;
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const boxLeft = clamp(anchorRect.left, margin, vw - margin);
    const boxTop = clamp(anchorRect.top, margin, vh - margin);
    const boxBottom = clamp(anchorRect.bottom, margin, vh - margin);
    const boxHeight = Math.max(0, boxBottom - boxTop);

    let top: number;
    let left: number;
    if (boxHeight >= 52) {
      // Multi-line textarea/editor: tuck neatly inside bottom-left corner (away from RTL Persian text on right)
      left = clamp(boxLeft + 8, margin, vw - 104);
      top = clamp(boxBottom - 36, margin, vh - 40);
    } else {
      // Single-line input: place neatly below bottom-left (flip above if near viewport bottom)
      left = clamp(boxLeft + 6, margin, vw - 104);
      const belowTop = boxBottom + 6;
      top = belowTop + 34 <= vh - margin ? belowTop : clamp(boxTop - 36, margin, vh - 40);
    }
    return { top, left };
  }

  public showBadge(
    anchorRect: AnchorRect,
    fixCount: number,
    lang: AppLanguage,
    theme: ExtensionSettings['theme']
  ): void {
    if (this.popoverEl) return;
    const shadow = this.ensureHost(theme);
    const msg = getMessages(lang);
    const { top, left } = this.computeBadgePosition(anchorRect);

    if (this.badgeEl && shadow.contains(this.badgeEl)) {
      this.badgeEl.title = msg.extension.badgeTooltip;
      this.badgeEl.dir = lang === 'fa' ? 'rtl' : 'ltr';
      this.badgeEl.style.top = `${top}px`;
      this.badgeEl.style.left = `${left}px`;

      if (fixCount > 0) {
        if (!this.badgeCountEl) {
          const countSpan = document.createElement('span');
          countSpan.className = 'vira-badge-count';
          const chevron = this.badgeEl.querySelector('.vira-badge-chevron');
          this.badgeEl.insertBefore(countSpan, chevron);
          this.badgeCountEl = countSpan;
        }
        this.badgeCountEl.textContent = formatNumber(fixCount, lang);
      } else if (this.badgeCountEl) {
        this.badgeCountEl.remove();
        this.badgeCountEl = null;
      }
      return;
    }

    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'vira-badge';
    btn.title = msg.extension.badgeTooltip;
    btn.dir = lang === 'fa' ? 'rtl' : 'ltr';

    btn.appendChild(createMark('vira-mark-sm', 12));

    if (fixCount > 0) {
      const countSpan = document.createElement('span');
      countSpan.className = 'vira-badge-count';
      countSpan.textContent = formatNumber(fixCount, lang);
      btn.appendChild(countSpan);
      this.badgeCountEl = countSpan;
    } else {
      this.badgeCountEl = null;
    }

    const chev = document.createElement('span');
    chev.className = 'vira-badge-chevron';
    chev.textContent = '▲';
    btn.appendChild(chev);

    btn.style.top = `${top}px`;
    btn.style.left = `${left}px`;

    btn.addEventListener('mouseenter', () => {
      this.clearHoverDwell();
      this.badgeHoverTimer = window.setTimeout(() => {
        this.badgeHoverTimer = null;
        if (!this.popoverEl) {
          this.callbacks.onOpenFromBadge();
        }
      }, 350);
    });
    btn.addEventListener('mouseleave', () => {
      this.clearHoverDwell();
    });
    btn.addEventListener('mousedown', (e) => {
      e.preventDefault();
      e.stopPropagation();
    });
    btn.addEventListener('click', (e) => {
      e.preventDefault();
      e.stopPropagation();
      this.clearHoverDwell();
      this.callbacks.onOpenFromBadge();
    });

    shadow.appendChild(btn);
    this.badgeEl = btn;
  }

  public hideBadge(): void {
    this.clearHoverDwell();
    this.badgeCountEl = null;
    if (this.badgeEl) {
      this.badgeEl.remove();
      this.badgeEl = null;
    }
  }

  public isPopoverOpen(): boolean {
    return this.popoverEl !== null;
  }

  public showPopover(state: OverlayViewState, anchorRect: AnchorRect): void {
    this.hideBadge();
    this.state = state;
    const shadow = this.ensureHost(state.settings.theme);

    if (!this.popoverEl) {
      const pop = document.createElement('div');
      pop.className = 'vira-popover';
      shadow.appendChild(pop);
      this.popoverEl = pop;

      this.onOutsidePointerDown = (e: MouseEvent) => {
        if (!this.host) return;
        const path = e.composedPath();
        if (!path.includes(this.host)) {
          this.callbacks.onDismiss();
        }
      };
      window.addEventListener('mousedown', this.onOutsidePointerDown, true);
    }

    this.positionPopover(this.popoverEl, anchorRect);
    this.renderPopoverContent();
  }

  public updatePopover(state: OverlayViewState): void {
    if (!this.popoverEl) return;
    this.state = state;
    this.ensureHost(state.settings.theme);
    this.renderPopoverContent();
  }

  public hidePopover(): void {
    if (this.onOutsidePointerDown) {
      window.removeEventListener('mousedown', this.onOutsidePointerDown, true);
      this.onOutsidePointerDown = null;
    }
    if (this.popoverEl) {
      this.popoverEl.remove();
      this.popoverEl = null;
    }
    this.state = null;
  }

  public focusPromptBar(): void {
    const input = this.popoverEl?.querySelector<HTMLInputElement>('.vira-prompt-input');
    input?.focus();
  }

  private positionPopover(pop: HTMLDivElement, anchorRect: AnchorRect): void {
    const width = Math.min(640, window.innerWidth - 24);
    const estHeight = Math.min(540, window.innerHeight - 24);
    const spaceBelow = window.innerHeight - anchorRect.bottom - 12;
    let top: number;
    if (spaceBelow >= estHeight || spaceBelow >= anchorRect.top) {
      top = clamp(anchorRect.bottom + 8, 12, window.innerHeight - estHeight - 12);
    } else {
      top = clamp(anchorRect.top - estHeight - 8, 12, window.innerHeight - estHeight - 12);
    }
    const left = clamp(anchorRect.left, 12, window.innerWidth - width - 12);
    pop.style.top = `${top}px`;
    pop.style.left = `${left}px`;
  }

  private renderPopoverContent(): void {
    if (!this.popoverEl || !this.state) return;
    const st = this.state;
    const lang = st.settings.language;
    const msg = getMessages(lang);
    const pop = this.popoverEl;
    pop.dir = lang === 'fa' ? 'rtl' : 'ltr';

    // Preserve prompt input text & cursor if focused during re-render
    const existingInput = pop.querySelector<HTMLInputElement>('.vira-prompt-input');
    const savedPromptVal = existingInput?.value ?? '';
    const wasPromptFocused = this.shadow?.activeElement === existingInput;

    pop.replaceChildren();

    // 1. Header
    const header = document.createElement('div');
    header.className = 'vira-header';

    const brand = document.createElement('div');
    brand.className = 'vira-brand';
    brand.appendChild(createMark('vira-mark-md', 14));
    const titleSpan = document.createElement('span');
    titleSpan.textContent = msg.appName;
    brand.appendChild(titleSpan);
    header.appendChild(brand);

    const fixTotal = totalNormalizerFixes(st.normalizerStats);
    const badgeBtn = document.createElement('button');
    badgeBtn.type = 'button';
    badgeBtn.className = `vira-pill-btn ${fixTotal > 0 ? 'has-fixes' : ''}`;
    const dot = document.createElement('span');
    dot.className = 'vira-dot';
    badgeBtn.appendChild(dot);
    const badgeText = document.createElement('span');
    badgeText.textContent = normalizerBadge(st.normalizerStats, lang);
    badgeBtn.appendChild(badgeText);
    badgeBtn.addEventListener('click', () => {
      st.showBreakdown = !st.showBreakdown;
      this.renderPopoverContent();
    });
    header.appendChild(badgeBtn);

    const spacer = document.createElement('div');
    spacer.className = 'vira-spacer';
    header.appendChild(spacer);

    const seg = document.createElement('div');
    seg.className = 'vira-segmented';
    const modes: Array<[ViewMode, string]> = [
      ['overview', msg.tabs.overview],
      ['diff', msg.tabs.diff],
      ['clean', msg.tabs.clean]
    ];
    for (const [mode, label] of modes) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = `vira-seg-btn ${st.viewMode === mode ? 'active' : ''}`;
      btn.textContent = label;
      btn.addEventListener('click', () => {
        st.viewMode = mode;
        this.renderPopoverContent();
      });
      seg.appendChild(btn);
    }
    header.appendChild(seg);

    const settingsBtn = document.createElement('button');
    settingsBtn.type = 'button';
    settingsBtn.className = 'vira-icon-btn';
    settingsBtn.title = msg.actions.openSettings;
    settingsBtn.textContent = '⚙';
    settingsBtn.addEventListener('click', () => this.callbacks.onOpenSettings());
    header.appendChild(settingsBtn);

    const closeBtn = document.createElement('button');
    closeBtn.type = 'button';
    closeBtn.className = 'vira-icon-btn';
    closeBtn.title = msg.actions.close;
    closeBtn.textContent = '✕';
    closeBtn.addEventListener('click', () => this.callbacks.onDismiss());
    header.appendChild(closeBtn);

    pop.appendChild(header);

    // Optional Breakdown Card
    if (st.showBreakdown) {
      pop.appendChild(this.buildBreakdownCard(st.normalizerStats, lang));
    }

    // 2. Controls Dock
    const dock = document.createElement('div');
    dock.className = 'vira-dock';
    const proofreadOnly = st.settings.modifiers.includes('proofreadOnly');

    const tonesRow = document.createElement('div');
    tonesRow.className = `vira-tones ${proofreadOnly ? 'dimmed' : ''}`;
    TONE_MODES.forEach((tone, idx) => {
      const isSelected = st.settings.tone === tone && !proofreadOnly;
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = `vira-tone-btn ${isSelected ? 'active' : ''}`;

      const lbl = document.createElement('span');
      lbl.textContent = msg.tones[tone];
      btn.appendChild(lbl);

      const kc = document.createElement('span');
      kc.className = 'vira-keycap';
      kc.textContent = `⌥${formatNumber(idx + 1, lang)}`;
      btn.appendChild(kc);

      btn.addEventListener('click', () => this.callbacks.onSelectTone(tone));
      tonesRow.appendChild(btn);
    });
    dock.appendChild(tonesRow);

    const subRow = document.createElement('div');
    subRow.className = 'vira-subcontrols';

    const pronounSelect = document.createElement('select');
    pronounSelect.className = 'vira-select';
    for (const p of PRONOUN_LEVELS) {
      const opt = document.createElement('option');
      opt.value = p;
      opt.textContent = msg.pronouns[p];
      opt.selected = st.settings.pronoun === p;
      pronounSelect.appendChild(opt);
    }
    pronounSelect.addEventListener('change', () => {
      this.callbacks.onSelectPronoun(pronounSelect.value as PronounLevel);
    });
    subRow.appendChild(pronounSelect);

    const taarofSelect = document.createElement('select');
    taarofSelect.className = 'vira-select';
    for (const ta of TAAROF_LEVELS) {
      const opt = document.createElement('option');
      opt.value = ta;
      opt.textContent = msg.taarof[ta];
      opt.selected = st.settings.taarof === ta;
      taarofSelect.appendChild(opt);
    }
    taarofSelect.addEventListener('change', () => {
      this.callbacks.onSelectTaarof(taarofSelect.value as TaarofLevel);
    });
    subRow.appendChild(taarofSelect);

    const subSpacer = document.createElement('div');
    subSpacer.className = 'vira-spacer';
    subRow.appendChild(subSpacer);

    for (const mod of QUICK_MODIFIERS) {
      const active = st.settings.modifiers.includes(mod);
      const chip = document.createElement('button');
      chip.type = 'button';
      chip.className = `vira-chip ${active ? 'active' : ''}`;
      chip.textContent = active ? `✓ ${msg.modifiers[mod]}` : msg.modifiers[mod];
      chip.addEventListener('click', () => this.callbacks.onToggleModifier(mod));
      subRow.appendChild(chip);
    }
    dock.appendChild(subRow);

    // Custom Prompt Bar
    const promptRow = document.createElement('div');
    promptRow.className = 'vira-prompt-row';

    const promptInput = document.createElement('input');
    promptInput.type = 'text';
    promptInput.className = 'vira-prompt-input';
    promptInput.placeholder = msg.promptBar.placeholderEdit;
    promptInput.value = savedPromptVal;

    const sendBtn = document.createElement('button');
    sendBtn.type = 'button';
    sendBtn.className = 'vira-send-btn';
    sendBtn.textContent = '↵';
    sendBtn.disabled = st.isStreaming || !savedPromptVal.trim();

    promptInput.addEventListener('input', () => {
      sendBtn.disabled = st.isStreaming || !promptInput.value.trim();
    });
    promptInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' && !e.shiftKey) {
        e.preventDefault();
        const val = promptInput.value.trim();
        if (val && !st.isStreaming) {
          promptInput.value = '';
          this.callbacks.onSubmitCustomPrompt(val);
        }
      }
    });
    sendBtn.addEventListener('click', () => {
      const val = promptInput.value.trim();
      if (val && !st.isStreaming) {
        promptInput.value = '';
        this.callbacks.onSubmitCustomPrompt(val);
      }
    });

    promptRow.appendChild(promptInput);
    promptRow.appendChild(sendBtn);
    dock.appendChild(promptRow);

    if (st.activeCustomInstruction) {
      const activeBar = document.createElement('div');
      activeBar.className = 'vira-banner';
      const txt = document.createElement('span');
      txt.textContent = `${msg.promptBar.activePrefix} ${st.activeCustomInstruction}`;
      activeBar.appendChild(txt);
      const clearBtn = document.createElement('button');
      clearBtn.type = 'button';
      clearBtn.className = 'vira-link-btn';
      clearBtn.textContent = msg.actions.reset;
      clearBtn.addEventListener('click', () => this.callbacks.onClearCustomPrompt());
      activeBar.appendChild(clearBtn);
      dock.appendChild(activeBar);
    }

    pop.appendChild(dock);

    // 3. Editor Canvas
    const canvas = document.createElement('div');
    canvas.className = 'vira-canvas';
    const currentOutput = st.refinedText || st.normalizedText;

    if (st.viewMode === 'overview') {
      const grid = document.createElement('div');
      grid.className = 'vira-overview-grid';

      const origLabel = document.createElement('div');
      origLabel.className = 'vira-section-label';
      origLabel.textContent = msg.sections.original;
      const origBox = document.createElement('div');
      origBox.className = 'vira-section-box';
      origBox.textContent = isolateEmbeddedLTR(st.originalText);

      const diffLabel = document.createElement('div');
      diffLabel.className = 'vira-section-label';
      diffLabel.textContent = msg.sections.wordDiff;
      const diffBox = document.createElement('div');
      diffBox.className = 'vira-section-box';
      this.appendDiffSegments(diffBox, st.originalText, currentOutput);

      grid.appendChild(origLabel);
      grid.appendChild(origBox);
      grid.appendChild(diffLabel);
      grid.appendChild(diffBox);
      canvas.appendChild(grid);
    } else if (st.viewMode === 'diff') {
      this.appendDiffSegments(canvas, st.originalText, currentOutput);
    } else {
      canvas.textContent = isolateEmbeddedLTR(currentOutput);
    }
    pop.appendChild(canvas);

    // 4. Status Banners
    if (st.errorMessage) {
      const errBanner = document.createElement('div');
      errBanner.className = 'vira-banner error';
      const msgSpan = document.createElement('span');
      msgSpan.textContent = st.errorMessage;
      errBanner.appendChild(msgSpan);
      const retryBtn = document.createElement('button');
      retryBtn.type = 'button';
      retryBtn.className = 'vira-link-btn';
      retryBtn.textContent = msg.actions.retry;
      retryBtn.addEventListener('click', () => this.callbacks.onRegenerate());
      errBanner.appendChild(retryBtn);
      pop.appendChild(errBanner);
    } else if (st.proofreadGuardNotice) {
      const warn = document.createElement('div');
      warn.className = 'vira-banner warning';
      const span = document.createElement('span');
      span.textContent = msg.status.proofreadGuardWarning;
      warn.appendChild(span);
      pop.appendChild(warn);
    } else if (st.missingAPIKey) {
      const miss = document.createElement('div');
      miss.className = 'vira-banner';
      const span = document.createElement('span');
      span.textContent = msg.status.missingKeyBanner.replace(
        '{provider}',
        st.settings.provider.toUpperCase()
      );
      miss.appendChild(span);
      const goBtn = document.createElement('button');
      goBtn.type = 'button';
      goBtn.className = 'vira-link-btn';
      goBtn.textContent = msg.actions.openSettings;
      goBtn.addEventListener('click', () => this.callbacks.onOpenSettings());
      miss.appendChild(goBtn);
      pop.appendChild(miss);
    } else if (!st.editable) {
      const roBanner = document.createElement('div');
      roBanner.className = 'vira-banner';
      const span = document.createElement('span');
      span.textContent = msg.status.readOnlyHint;
      roBanner.appendChild(span);
      pop.appendChild(roBanner);
    }

    // 5. Footer
    const footer = document.createElement('div');
    footer.className = 'vira-footer';

    if (st.isStreaming) {
      const status = document.createElement('span');
      status.className = 'vira-status-text';
      status.textContent = msg.status.streaming;
      footer.appendChild(status);

      const stopBtn = document.createElement('button');
      stopBtn.type = 'button';
      stopBtn.className = 'vira-btn';
      stopBtn.textContent = msg.actions.stop;
      stopBtn.addEventListener('click', () => this.callbacks.onStopStreaming());
      footer.appendChild(stopBtn);
    } else if (st.toastMessage) {
      const toast = document.createElement('span');
      toast.className = 'vira-toast';
      toast.textContent = st.toastMessage;
      footer.appendChild(toast);
    }

    const fSpacer = document.createElement('div');
    fSpacer.className = 'vira-spacer';
    footer.appendChild(fSpacer);

    const regenBtn = document.createElement('button');
    regenBtn.type = 'button';
    regenBtn.className = 'vira-btn';
    regenBtn.textContent = st.missingAPIKey ? msg.actions.refineWithAI : msg.actions.regenerate;
    regenBtn.disabled = st.isStreaming;
    regenBtn.addEventListener('click', () => {
      if (st.missingAPIKey) {
        this.callbacks.onOpenSettings();
      } else {
        this.callbacks.onRegenerate();
      }
    });
    footer.appendChild(regenBtn);

    const copyBtn = document.createElement('button');
    copyBtn.type = 'button';
    copyBtn.className = st.editable ? 'vira-btn' : 'vira-btn vira-btn-primary';
    copyBtn.textContent = msg.actions.copy;
    copyBtn.addEventListener('click', () => this.callbacks.onCopy());
    footer.appendChild(copyBtn);

    if (st.editable) {
      const replaceBtn = document.createElement('button');
      replaceBtn.type = 'button';
      replaceBtn.className = 'vira-btn vira-btn-primary';
      const lbl = document.createElement('span');
      lbl.textContent = msg.actions.replace;
      const kc = document.createElement('span');
      kc.className = 'vira-keycap prominent';
      kc.textContent = '⌘↵';
      replaceBtn.appendChild(lbl);
      replaceBtn.appendChild(kc);
      replaceBtn.addEventListener('click', () => this.callbacks.onReplace());
      footer.appendChild(replaceBtn);
    }

    pop.appendChild(footer);

    if (wasPromptFocused) {
      promptInput.focus();
    }
  }

  private buildBreakdownCard(stats: NormalizerStats, lang: AppLanguage): HTMLDivElement {
    const msg = getMessages(lang);
    const card = document.createElement('div');
    card.className = 'vira-breakdown';

    const head = document.createElement('div');
    head.className = 'vira-breakdown-head';
    const t = document.createElement('span');
    t.textContent = msg.normalizerBreakdownTitle;
    const z = document.createElement('span');
    z.className = 'vira-zero-tok';
    z.textContent = msg.zeroTokens;
    head.appendChild(t);
    head.appendChild(z);
    card.appendChild(head);

    const rows: Array<[string, string, number]> = [
      [msg.normalizerRows.zwnjTitle, msg.normalizerRows.zwnjExample, stats.zwnjFixes],
      [msg.normalizerRows.charsTitle, msg.normalizerRows.charsExample, stats.charFixes],
      [msg.normalizerRows.punctTitle, msg.normalizerRows.punctExample, stats.punctuationFixes],
      [msg.normalizerRows.digitsTitle, msg.normalizerRows.digitsExample, stats.digitFixes]
    ];

    for (const [title, example, count] of rows) {
      const row = document.createElement('div');
      row.className = 'vira-breakdown-row';

      const left = document.createElement('span');
      left.textContent = `${title} `;
      const ex = document.createElement('span');
      ex.className = 'vira-breakdown-ex';
      ex.textContent = `(${example})`;
      left.appendChild(ex);

      const badge = document.createElement('span');
      badge.className = `vira-breakdown-count ${count > 0 ? 'active' : ''}`;
      badge.textContent = formatNumber(count, lang);

      row.appendChild(left);
      row.appendChild(badge);
      card.appendChild(row);
    }

    return card;
  }

  private appendDiffSegments(container: HTMLElement, original: string, revised: string): void {
    const segments = diffText(original, revised);
    for (const seg of segments) {
      const span = document.createElement('span');
      if (seg.operation === 'delete') {
        span.className = 'vira-diff-del';
      } else if (seg.operation === 'insert') {
        span.className = 'vira-diff-ins';
      }
      span.textContent = isolateEmbeddedLTR(seg.text);
      container.appendChild(span);
    }
  }
}
