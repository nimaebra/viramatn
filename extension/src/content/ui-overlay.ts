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

export type ViewMode = 'diff' | 'clean' | 'overview';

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
  onChangeViewMode: (mode: ViewMode) => void;
  onSelectTone: (tone: ToneMode) => void;
  onSelectPronoun: (pronoun: PronounLevel) => void;
  onSelectTaarof: (taarof: TaarofLevel) => void;
  onToggleModifier: (mod: QuickModifier) => void;
  onToggleNormalizeOnly: () => void;
  onSubmitCustomPrompt: (prompt: string) => void;
  onClearCustomPrompt: () => void;
  onClearRecentPrompts: () => void;
  onEditRefinedText: (text: string) => void;
  onRegenerate: () => void;
  onStopStreaming: () => void;
  onCopy: () => void;
  onReplace: () => void;
}

interface GlassDropdownRefs<T extends string> {
  wrapper: HTMLDivElement;
  trigger: HTMLButtonElement;
  labelEl: HTMLSpanElement;
  menu: HTMLDivElement;
  items: Map<T, HTMLButtonElement>;
}

interface OverlayRefs {
  pop: HTMLDivElement;
  titleSpan: HTMLSpanElement;
  badgeBtn: HTMLButtonElement;
  badgeText: HTMLSpanElement;
  segTrack: HTMLDivElement;
  segThumb: HTMLDivElement;
  segButtons: Map<ViewMode, HTMLButtonElement>;
  settingsBtn: HTMLButtonElement;
  closeBtn: HTMLButtonElement;

  breakdownCard: HTMLDivElement;
  breakdownTitle: HTMLSpanElement;
  breakdownZeroTok: HTMLSpanElement;
  breakdownRows: Array<{
    titleEl: HTMLSpanElement;
    exEl: HTMLSpanElement;
    countEl: HTMLSpanElement;
  }>;

  tonesRow: HTMLDivElement;
  toneThumb: HTMLDivElement;
  toneButtons: Map<ToneMode, { btn: HTMLButtonElement; label: HTMLSpanElement; keycap: HTMLSpanElement }>;

  pronounDropdown: GlassDropdownRefs<PronounLevel>;
  taarofDropdown: GlassDropdownRefs<TaarofLevel>;
  chipButtons: Map<QuickModifier, { btn: HTMLButtonElement; checkEl: HTMLSpanElement; labelEl: HTMLSpanElement }>;
  normChipBtn: HTMLButtonElement;
  normChipCheck: HTMLSpanElement;
  normChipLabel: HTMLSpanElement;
  normNoAIBadge: HTMLSpanElement;

  promptRow: HTMLDivElement;
  promptInput: HTMLInputElement;
  historyWrap: HTMLDivElement;
  historyBtn: HTMLButtonElement;
  historyMenu: HTMLDivElement;
  sendBtn: HTMLButtonElement;

  activePromptBar: HTMLDivElement;
  activePromptText: HTMLSpanElement;
  activePromptResetBtn: HTMLButtonElement;

  canvas: HTMLDivElement;
  overviewTri: HTMLDivElement;
  origLabel: HTMLSpanElement;
  origBox: HTMLDivElement;
  fixedLabel: HTMLSpanElement;
  fixedWordCount: HTMLSpanElement;
  fixedTextarea: HTMLTextAreaElement;
  diffLabel: HTMLSpanElement;
  diffCountsWrap: HTMLDivElement;
  overviewDiffBox: HTMLDivElement;
  diffSingleBox: HTMLDivElement;
  cleanTextarea: HTMLTextAreaElement;
  canvasBar: HTMLDivElement;
  localStatusPill: HTMLSpanElement;
  singleDiffCounts: HTMLDivElement;
  canvasWordCount: HTMLSpanElement;

  bannerEl: HTMLDivElement;
  bannerText: HTMLSpanElement;
  bannerActionBtn: HTMLButtonElement;

  statusText: HTMLSpanElement;
  stopBtn: HTMLButtonElement;
  toastEl: HTMLSpanElement;
  regenBtn: HTMLButtonElement;
  copyBtn: HTMLButtonElement;
  replaceBtn: HTMLButtonElement;
  replaceLabel: HTMLSpanElement;
  replaceKeycap: HTMLSpanElement;
}

const HOST_ID = 'viramatn-extension-host';
const SVG_NS = 'http://www.w3.org/2000/svg';

function createSvgIcon(pathData: string, size: number, strokeWidth = '2'): SVGSVGElement {
  const svg = document.createElementNS(SVG_NS, 'svg');
  svg.setAttribute('width', String(size));
  svg.setAttribute('height', String(size));
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('fill', 'none');
  svg.setAttribute('stroke', 'currentColor');
  svg.setAttribute('stroke-width', strokeWidth);
  svg.setAttribute('stroke-linecap', 'round');
  svg.setAttribute('stroke-linejoin', 'round');

  const path = document.createElementNS(SVG_NS, 'path');
  path.setAttribute('d', pathData);
  svg.appendChild(path);
  return svg;
}

function createMark(sizeClass: 'vira-mark-sm' | 'vira-mark-md', svgSize: number): HTMLSpanElement {
  const span = document.createElement('span');
  span.className = `vira-mark ${sizeClass}`;
  span.appendChild(createSvgIcon('M4 7h11M4 12h7M4 17h5M14 15l2.5 2.5L21 12', svgSize, '2.3'));
  return span;
}

function clamp(val: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, val));
}

function prefersReducedMotion(): boolean {
  return typeof window !== 'undefined'
    && typeof window.matchMedia === 'function'
    && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}

export class OverlayController {
  private host: HTMLElement | null = null;
  private shadow: ShadowRoot | null = null;
  private badgeEl: HTMLButtonElement | null = null;
  private badgeCountEl: HTMLSpanElement | null = null;
  private badgeHoverTimer: number | null = null;
  private popoverEl: HTMLDivElement | null = null;
  private refs: OverlayRefs | null = null;
  private callbacks: OverlayCallbacks;
  private state: OverlayViewState | null = null;
  private onOutsidePointerDown: ((e: MouseEvent) => void) | null = null;
  private closeTimer: number | null = null;
  private canvasRaf: number | null = null;
  private thumbRaf: number | null = null;
  private positionRaf: number | null = null;
  private lastRenderedCanvasKey = '';
  private promptHistoryCursor: number | null = null;
  private stashedPromptDraft = '';
  private openMenuKind: 'pronoun' | 'taarof' | 'history' | null = null;
  private lastAnchorRect: AnchorRect | null = null;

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

  private cancelCloseTimer(): void {
    if (this.closeTimer !== null) {
      window.clearTimeout(this.closeTimer);
      this.closeTimer = null;
    }
  }

  private cancelScheduledCanvas(): void {
    if (this.canvasRaf !== null) {
      window.cancelAnimationFrame(this.canvasRaf);
      this.canvasRaf = null;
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
      left = clamp(boxLeft + 8, margin, vw - 104);
      top = clamp(boxBottom - 36, margin, vh - 40);
    } else {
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
    chev.appendChild(createSvgIcon('M18 15l-6-6-6 6', 11, '2.4'));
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
    return this.popoverEl !== null && !this.popoverEl.classList.contains('vira-closing');
  }

  public getBadgeRect(): AnchorRect | null {
    if (!this.badgeEl || !this.badgeEl.isConnected) return null;
    const rect = this.badgeEl.getBoundingClientRect();
    if (rect.width <= 0 && rect.height <= 0) return null;
    return {
      left: rect.left,
      top: rect.top,
      right: rect.right,
      bottom: rect.bottom,
      width: rect.width,
      height: rect.height
    };
  }

  public closeOpenMenus(): boolean {
    if (!this.openMenuKind) return false;
    this.setOpenMenu(null);
    return true;
  }

  private setOpenMenu(kind: 'pronoun' | 'taarof' | 'history' | null): void {
    this.openMenuKind = kind;
    if (!this.refs) return;
    this.refs.pronounDropdown.wrapper.classList.toggle('open', kind === 'pronoun');
    this.refs.taarofDropdown.wrapper.classList.toggle('open', kind === 'taarof');
    this.refs.historyWrap.classList.toggle('open', kind === 'history');
  }

  public showPopover(state: OverlayViewState, anchorRect: AnchorRect): void {
    this.hideBadge();
    this.cancelCloseTimer();
    this.state = state;
    this.promptHistoryCursor = null;
    this.stashedPromptDraft = '';
    this.lastRenderedCanvasKey = '';
    const shadow = this.ensureHost(state.settings.theme);

    if (this.popoverEl && this.popoverEl.classList.contains('vira-closing')) {
      this.popoverEl.remove();
      this.popoverEl = null;
      this.refs = null;
    }

    if (!this.popoverEl || !this.refs) {
      const refs = this.buildPopoverSkeleton();
      shadow.appendChild(refs.pop);
      this.popoverEl = refs.pop;
      this.refs = refs;

      this.onOutsidePointerDown = (e: MouseEvent) => {
        if (!this.host) return;
        const path = e.composedPath();
        if (!path.includes(this.host)) {
          this.callbacks.onDismiss();
          return;
        }
        if (this.openMenuKind && this.refs) {
          const activeAnchor =
            this.openMenuKind === 'pronoun'
              ? this.refs.pronounDropdown.wrapper
              : this.openMenuKind === 'taarof'
                ? this.refs.taarofDropdown.wrapper
                : this.refs.historyWrap;
          if (!path.includes(activeAnchor)) {
            this.setOpenMenu(null);
          }
        }
      };
      window.addEventListener('mousedown', this.onOutsidePointerDown, true);
    }

    this.lastAnchorRect = anchorRect;
    this.setOpenMenu(null);
    this.patchPopover(state, true);
    this.positionPopover(this.popoverEl, anchorRect);
    this.scheduleReposition();
  }

  private scheduleReposition(): void {
    if (this.positionRaf !== null) {
      window.cancelAnimationFrame(this.positionRaf);
    }
    this.positionRaf = window.requestAnimationFrame(() => {
      this.positionRaf = null;
      if (this.popoverEl && !this.popoverEl.classList.contains('vira-closing') && this.lastAnchorRect) {
        this.positionPopover(this.popoverEl, this.lastAnchorRect);
      }
    });
  }

  public updatePopover(state: OverlayViewState): void {
    if (!this.popoverEl || !this.refs) return;
    const prevMode = this.state?.viewMode;
    this.state = state;
    this.ensureHost(state.settings.theme);
    this.patchPopover(state, false);
    if (prevMode !== state.viewMode && this.lastAnchorRect) {
      this.scheduleReposition();
    }
  }

  public hidePopover(): void {
    this.cancelScheduledCanvas();
    if (this.thumbRaf !== null) {
      window.cancelAnimationFrame(this.thumbRaf);
      this.thumbRaf = null;
    }
    if (this.positionRaf !== null) {
      window.cancelAnimationFrame(this.positionRaf);
      this.positionRaf = null;
    }
    if (this.onOutsidePointerDown) {
      window.removeEventListener('mousedown', this.onOutsidePointerDown, true);
      this.onOutsidePointerDown = null;
    }
    this.setOpenMenu(null);
    this.state = null;
    this.lastRenderedCanvasKey = '';

    const pop = this.popoverEl;
    if (!pop) return;

    const finalizeRemove = () => {
      this.cancelCloseTimer();
      pop.remove();
      if (this.popoverEl === pop) {
        this.popoverEl = null;
        this.refs = null;
      }
    };

    if (prefersReducedMotion()) {
      finalizeRemove();
      return;
    }

    pop.classList.add('vira-closing');
    pop.addEventListener('animationend', finalizeRemove, { once: true });
    this.cancelCloseTimer();
    this.closeTimer = window.setTimeout(finalizeRemove, 180);
  }

  public focusPromptBar(): void {
    this.refs?.promptInput.focus();
  }

  private positionPopover(pop: HTMLDivElement, anchorRect: AnchorRect): void {
    const margin = 12;
    const gap = 20;
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const width = pop.offsetWidth || Math.min(this.state?.viewMode === 'overview' ? 640 : 585, vw - margin * 2);
    const height = pop.offsetHeight || Math.min(this.state?.viewMode === 'overview' ? 540 : 390, vh - margin * 2);

    const boxLeft = clamp(anchorRect.left, margin, vw - margin);
    const boxRight = clamp(anchorRect.right, margin, vw - margin);
    const boxTop = clamp(anchorRect.top, margin, vh - margin);
    const boxBottom = clamp(anchorRect.bottom, margin, vh - margin);

    const minLeft = margin;
    const maxLeft = Math.max(minLeft, vw - width - margin);
    const alignedLeft = clamp(boxLeft, minLeft, maxLeft);

    const minTop = margin;
    const maxTop = Math.max(minTop, vh - height - margin);

    let top: number;
    let left: number = alignedLeft;

    // 1. Prefer directly above the anchor (badge or selection), keeping it anchored cleanly
    const aboveTop = boxTop - gap - height;
    if (aboveTop >= minTop) {
      top = aboveTop;
    } else if (boxBottom + gap + height <= vh - margin) {
      // 2. Fall back directly below the text box
      top = boxBottom + gap;
    } else {
      // 3. Fall back beside a tall text box (left or right)
      const leftSpace = boxLeft - margin - gap;
      const rightSpace = vw - margin - boxRight - gap;
      const fitsLeft = leftSpace >= width;
      const fitsRight = rightSpace >= width;
      if (fitsLeft || fitsRight) {
        if (fitsLeft && fitsRight) {
          left = rightSpace >= leftSpace ? boxRight + gap : boxLeft - width - gap;
        } else if (fitsRight) {
          left = boxRight + gap;
        } else {
          left = boxLeft - width - gap;
        }
        left = clamp(left, minLeft, maxLeft);
        top = clamp(boxTop, minTop, maxTop);
      } else {
        // 4. Least-overlap fallback for huge/full-screen text areas
        const spaceAbove = boxTop - margin;
        const spaceBelow = vh - margin - boxBottom;
        top = spaceAbove >= spaceBelow ? minTop : maxTop;
      }
    }

    pop.style.top = `${Math.round(top)}px`;
    pop.style.left = `${Math.round(left)}px`;
  }

  private createGlassDropdown<T extends string>(
    menuKind: 'pronoun' | 'taarof',
    iconPath: string,
    options: readonly T[],
    onSelect: (value: T) => void
  ): GlassDropdownRefs<T> {
    const wrapper = document.createElement('div');
    wrapper.className = 'vira-dropdown';

    const trigger = document.createElement('button');
    trigger.type = 'button';
    trigger.className = 'vira-dropdown-trigger';

    const leadIcon = document.createElement('span');
    leadIcon.className = 'vira-dropdown-icon';
    leadIcon.appendChild(createSvgIcon(iconPath, 12, '2'));

    const labelEl = document.createElement('span');
    labelEl.className = 'vira-dropdown-label';

    const chev = document.createElement('span');
    chev.className = 'vira-dropdown-chevron';
    chev.appendChild(createSvgIcon('M6 9l6 6 6-6', 11, '2.2'));

    trigger.appendChild(leadIcon);
    trigger.appendChild(labelEl);
    trigger.appendChild(chev);

    trigger.addEventListener('click', (e) => {
      e.stopPropagation();
      this.setOpenMenu(this.openMenuKind === menuKind ? null : menuKind);
    });

    const menu = document.createElement('div');
    menu.className = 'vira-dropdown-menu';

    const items = new Map<T, HTMLButtonElement>();
    for (const opt of options) {
      const item = document.createElement('button');
      item.type = 'button';
      item.className = 'vira-dropdown-item';

      const textSpan = document.createElement('span');
      textSpan.className = 'vira-dropdown-item-text';

      const checkSpan = document.createElement('span');
      checkSpan.className = 'vira-dropdown-check';
      checkSpan.appendChild(createSvgIcon('M20 6L9 17l-5-5', 11, '2.5'));

      item.appendChild(textSpan);
      item.appendChild(checkSpan);

      item.addEventListener('click', (e) => {
        e.stopPropagation();
        this.setOpenMenu(null);
        onSelect(opt);
      });

      menu.appendChild(item);
      items.set(opt, item);
    }

    wrapper.appendChild(trigger);
    wrapper.appendChild(menu);

    return { wrapper, trigger, labelEl, menu, items };
  }

  private buildPopoverSkeleton(): OverlayRefs {
    const pop = document.createElement('div');
    pop.className = 'vira-popover';

    // 1. Header
    const header = document.createElement('div');
    header.className = 'vira-header';

    const brand = document.createElement('div');
    brand.className = 'vira-brand';
    brand.appendChild(createMark('vira-mark-md', 14));
    const titleSpan = document.createElement('span');
    brand.appendChild(titleSpan);
    header.appendChild(brand);

    const badgeBtn = document.createElement('button');
    badgeBtn.type = 'button';
    badgeBtn.className = 'vira-pill-btn';
    const dot = document.createElement('span');
    dot.className = 'vira-dot';
    const badgeText = document.createElement('span');
    badgeBtn.appendChild(dot);
    badgeBtn.appendChild(badgeText);
    badgeBtn.addEventListener('click', () => {
      if (!this.state) return;
      this.state.showBreakdown = !this.state.showBreakdown;
      this.patchPopover(this.state, false);
    });
    header.appendChild(badgeBtn);

    const spacer = document.createElement('div');
    spacer.className = 'vira-spacer';
    header.appendChild(spacer);

    const segTrack = document.createElement('div');
    segTrack.className = 'vira-segmented';
    const segThumb = document.createElement('div');
    segThumb.className = 'vira-seg-thumb';
    segTrack.appendChild(segThumb);

    const segButtons = new Map<ViewMode, HTMLButtonElement>();
    const modes: ViewMode[] = ['diff', 'clean', 'overview'];
    for (const mode of modes) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'vira-seg-btn';
      btn.addEventListener('click', () => {
        this.callbacks.onChangeViewMode(mode);
      });
      segTrack.appendChild(btn);
      segButtons.set(mode, btn);
    }
    header.appendChild(segTrack);

    const settingsBtn = document.createElement('button');
    settingsBtn.type = 'button';
    settingsBtn.className = 'vira-icon-btn';
    settingsBtn.appendChild(
      createSvgIcon(
        'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.604.852.997 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z',
        14,
        '1.8'
      )
    );
    settingsBtn.addEventListener('click', () => this.callbacks.onOpenSettings());
    header.appendChild(settingsBtn);

    const closeBtn = document.createElement('button');
    closeBtn.type = 'button';
    closeBtn.className = 'vira-icon-btn';
    closeBtn.appendChild(createSvgIcon('M18 6L6 18M6 6l12 12', 13, '2.2'));
    closeBtn.addEventListener('click', () => this.callbacks.onDismiss());
    header.appendChild(closeBtn);
    pop.appendChild(header);

    // Breakdown Drawer
    const breakdownCard = document.createElement('div');
    breakdownCard.className = 'vira-breakdown hidden';
    const bHead = document.createElement('div');
    bHead.className = 'vira-breakdown-head';
    const breakdownTitle = document.createElement('span');
    const breakdownZeroTok = document.createElement('span');
    breakdownZeroTok.className = 'vira-zero-tok';
    bHead.appendChild(breakdownTitle);
    bHead.appendChild(breakdownZeroTok);
    breakdownCard.appendChild(bHead);

    const breakdownRows: OverlayRefs['breakdownRows'] = [];
    for (let i = 0; i < 4; i += 1) {
      const row = document.createElement('div');
      row.className = 'vira-breakdown-row';
      const left = document.createElement('span');
      const titleEl = document.createElement('span');
      const exEl = document.createElement('span');
      exEl.className = 'vira-breakdown-ex';
      left.appendChild(titleEl);
      left.appendChild(exEl);
      const countEl = document.createElement('span');
      countEl.className = 'vira-breakdown-count';
      row.appendChild(left);
      row.appendChild(countEl);
      breakdownCard.appendChild(row);
      breakdownRows.push({ titleEl, exEl, countEl });
    }
    pop.appendChild(breakdownCard);

    // 2. Controls Dock
    const dock = document.createElement('div');
    dock.className = 'vira-dock';

    const tonesRow = document.createElement('div');
    tonesRow.className = 'vira-tones';
    const toneThumb = document.createElement('div');
    toneThumb.className = 'vira-tone-thumb';
    tonesRow.appendChild(toneThumb);

    const toneButtons = new Map<
      ToneMode,
      { btn: HTMLButtonElement; label: HTMLSpanElement; keycap: HTMLSpanElement }
    >();
    for (const tone of TONE_MODES) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'vira-tone-btn';
      const label = document.createElement('span');
      const keycap = document.createElement('span');
      keycap.className = 'vira-keycap';
      btn.appendChild(label);
      btn.appendChild(keycap);
      btn.addEventListener('click', () => this.callbacks.onSelectTone(tone));
      tonesRow.appendChild(btn);
      toneButtons.set(tone, { btn, label, keycap });
    }
    dock.appendChild(tonesRow);

    const subRow = document.createElement('div');
    subRow.className = 'vira-subcontrols';

    const pronounDropdown = this.createGlassDropdown<PronounLevel>(
      'pronoun',
      'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2 M9 7a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M22 21v-2a4 4 0 0 0-3-3.87 M16 3.13a4 4 0 0 1 0 7.75',
      PRONOUN_LEVELS,
      (val) => this.callbacks.onSelectPronoun(val)
    );
    subRow.appendChild(pronounDropdown.wrapper);

    const taarofDropdown = this.createGlassDropdown<TaarofLevel>(
      'taarof',
      'M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z',
      TAAROF_LEVELS,
      (val) => this.callbacks.onSelectTaarof(val)
    );
    subRow.appendChild(taarofDropdown.wrapper);

    const subSpacer = document.createElement('div');
    subSpacer.className = 'vira-spacer';
    subRow.appendChild(subSpacer);

    const chipButtons = new Map<
      QuickModifier,
      { btn: HTMLButtonElement; checkEl: HTMLSpanElement; labelEl: HTMLSpanElement }
    >();
    for (const mod of QUICK_MODIFIERS) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'vira-chip';
      const checkEl = document.createElement('span');
      checkEl.className = 'vira-chip-check';
      checkEl.appendChild(createSvgIcon('M20 6L9 17l-5-5', 10, '2.6'));
      const labelEl = document.createElement('span');
      btn.appendChild(checkEl);
      btn.appendChild(labelEl);
      btn.addEventListener('click', () => this.callbacks.onToggleModifier(mod));
      subRow.appendChild(btn);
      chipButtons.set(mod, { btn, checkEl, labelEl });
    }

    const normChipBtn = document.createElement('button');
    normChipBtn.type = 'button';
    normChipBtn.className = 'vira-chip normalize';
    const normChipCheck = document.createElement('span');
    normChipCheck.className = 'vira-chip-check';
    normChipCheck.appendChild(createSvgIcon('M20 6L9 17l-5-5', 10, '2.6'));
    const normChipLabel = document.createElement('span');
    const normNoAIBadge = document.createElement('span');
    normNoAIBadge.className = 'vira-no-ai-badge';
    normChipBtn.appendChild(normChipCheck);
    normChipBtn.appendChild(normChipLabel);
    normChipBtn.appendChild(normNoAIBadge);
    normChipBtn.addEventListener('click', () => this.callbacks.onToggleNormalizeOnly());
    subRow.appendChild(normChipBtn);

    dock.appendChild(subRow);

    // Custom Prompt Bar + History
    const promptRow = document.createElement('div');
    promptRow.className = 'vira-prompt-row';

    const promptLead = document.createElement('span');
    promptLead.className = 'vira-prompt-lead';
    promptLead.appendChild(createSvgIcon('M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z', 13, '2'));
    promptRow.appendChild(promptLead);

    const promptInput = document.createElement('input');
    promptInput.type = 'text';
    promptInput.className = 'vira-prompt-input';

    const historyWrap = document.createElement('div');
    historyWrap.className = 'vira-history-wrap';
    const historyBtn = document.createElement('button');
    historyBtn.type = 'button';
    historyBtn.className = 'vira-history-btn';
    historyBtn.appendChild(createSvgIcon('M3 12a9 9 0 1 0 3-6.7L3 8 M3 3v5h5 M12 7v5l3 2', 12.5, '2'));
    historyBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      this.setOpenMenu(this.openMenuKind === 'history' ? null : 'history');
    });
    const historyMenu = document.createElement('div');
    historyMenu.className = 'vira-history-menu';
    historyWrap.appendChild(historyBtn);
    historyWrap.appendChild(historyMenu);

    const sendBtn = document.createElement('button');
    sendBtn.type = 'button';
    sendBtn.className = 'vira-send-btn';
    sendBtn.disabled = true;
    sendBtn.appendChild(createSvgIcon('M12 19V5M5 12l7-7 7 7', 13, '2.4'));

    const submitPrompt = () => {
      const val = promptInput.value.trim();
      if (!val || this.state?.isStreaming) return;
      promptInput.value = '';
      this.promptHistoryCursor = null;
      this.stashedPromptDraft = '';
      sendBtn.disabled = true;
      this.callbacks.onSubmitCustomPrompt(val);
    };

    promptInput.addEventListener('input', () => {
      sendBtn.disabled = Boolean(this.state?.isStreaming) || !promptInput.value.trim();
    });

    promptInput.addEventListener('keydown', (e) => {
      const history = this.state?.settings.recentPrompts ?? [];
      if (e.key === 'ArrowUp' && history.length > 0) {
        e.preventDefault();
        if (this.promptHistoryCursor === null) {
          this.stashedPromptDraft = promptInput.value;
          this.promptHistoryCursor = 0;
        } else {
          this.promptHistoryCursor = Math.min(this.promptHistoryCursor + 1, history.length - 1);
        }
        promptInput.value = history[this.promptHistoryCursor] ?? '';
        sendBtn.disabled = Boolean(this.state?.isStreaming) || !promptInput.value.trim();
        return;
      }
      if (e.key === 'ArrowDown' && this.promptHistoryCursor !== null) {
        e.preventDefault();
        if (this.promptHistoryCursor > 0) {
          this.promptHistoryCursor -= 1;
          promptInput.value = history[this.promptHistoryCursor] ?? '';
        } else {
          this.promptHistoryCursor = null;
          promptInput.value = this.stashedPromptDraft;
        }
        sendBtn.disabled = Boolean(this.state?.isStreaming) || !promptInput.value.trim();
        return;
      }
      if (e.key === 'Enter' && !e.shiftKey) {
        e.preventDefault();
        submitPrompt();
      }
    });

    sendBtn.addEventListener('click', submitPrompt);

    promptRow.appendChild(promptInput);
    promptRow.appendChild(historyWrap);
    promptRow.appendChild(sendBtn);
    dock.appendChild(promptRow);

    const activePromptBar = document.createElement('div');
    activePromptBar.className = 'vira-banner vira-active-prompt hidden';
    const activePromptText = document.createElement('span');
    activePromptText.className = 'vira-active-prompt-text';
    const activePromptResetBtn = document.createElement('button');
    activePromptResetBtn.type = 'button';
    activePromptResetBtn.className = 'vira-link-btn';
    activePromptResetBtn.addEventListener('click', () => this.callbacks.onClearCustomPrompt());
    activePromptBar.appendChild(activePromptText);
    activePromptBar.appendChild(activePromptResetBtn);
    dock.appendChild(activePromptBar);

    pop.appendChild(dock);

    // 3. Editor Canvas
    const canvas = document.createElement('div');
    canvas.className = 'vira-canvas';

    // Overview tri-panel (Original + Editable Fixed on top, Word Diff underneath)
    const overviewTri = document.createElement('div');
    overviewTri.className = 'vira-overview-tri';

    const topPair = document.createElement('div');
    topPair.className = 'vira-overview-pair';

    const origCard = document.createElement('div');
    origCard.className = 'vira-card-box';
    const origHeader = document.createElement('div');
    origHeader.className = 'vira-card-header';
    const origLabel = document.createElement('span');
    origHeader.appendChild(origLabel);
    const origBox = document.createElement('div');
    origBox.className = 'vira-card-body vira-readonly-text';
    origCard.appendChild(origHeader);
    origCard.appendChild(origBox);

    const fixedCard = document.createElement('div');
    fixedCard.className = 'vira-card-box vira-card-accent';
    const fixedHeader = document.createElement('div');
    fixedHeader.className = 'vira-card-header';
    const fixedLabel = document.createElement('span');
    fixedLabel.className = 'vira-card-accent-title';
    const fixedWordCount = document.createElement('span');
    fixedWordCount.className = 'vira-word-count';
    fixedHeader.appendChild(fixedLabel);
    fixedHeader.appendChild(fixedWordCount);
    const fixedTextarea = document.createElement('textarea');
    fixedTextarea.className = 'vira-editable-area';
    fixedTextarea.spellcheck = false;
    fixedTextarea.addEventListener('input', () => {
      this.callbacks.onEditRefinedText(fixedTextarea.value);
    });
    fixedCard.appendChild(fixedHeader);
    fixedCard.appendChild(fixedTextarea);

    topPair.appendChild(origCard);
    topPair.appendChild(fixedCard);

    const diffCard = document.createElement('div');
    diffCard.className = 'vira-card-box vira-diff-card';
    const diffHeader = document.createElement('div');
    diffHeader.className = 'vira-card-header';
    const diffLabel = document.createElement('span');
    const diffCountsWrap = document.createElement('div');
    diffCountsWrap.className = 'vira-diff-counts';
    diffHeader.appendChild(diffLabel);
    diffHeader.appendChild(diffCountsWrap);
    const overviewDiffBox = document.createElement('div');
    overviewDiffBox.className = 'vira-card-body vira-diff-body';
    diffCard.appendChild(diffHeader);
    diffCard.appendChild(overviewDiffBox);

    overviewTri.appendChild(topPair);
    overviewTri.appendChild(diffCard);

    // Single-panel Diff & Clean
    const diffSingleBox = document.createElement('div');
    diffSingleBox.className = 'vira-single-diff';

    const cleanTextarea = document.createElement('textarea');
    cleanTextarea.className = 'vira-editable-area vira-clean-textarea';
    cleanTextarea.spellcheck = false;
    cleanTextarea.addEventListener('input', () => {
      this.callbacks.onEditRefinedText(cleanTextarea.value);
    });

    const canvasBar = document.createElement('div');
    canvasBar.className = 'vira-canvas-bar';
    const localStatusPill = document.createElement('span');
    localStatusPill.className = 'vira-local-pill hidden';
    const singleDiffCounts = document.createElement('div');
    singleDiffCounts.className = 'vira-diff-counts';
    const canvasBarSpacer = document.createElement('div');
    canvasBarSpacer.className = 'vira-spacer';
    const canvasWordCount = document.createElement('span');
    canvasWordCount.className = 'vira-word-count';
    canvasBar.appendChild(localStatusPill);
    canvasBar.appendChild(singleDiffCounts);
    canvasBar.appendChild(canvasBarSpacer);
    canvasBar.appendChild(canvasWordCount);

    canvas.appendChild(overviewTri);
    canvas.appendChild(diffSingleBox);
    canvas.appendChild(cleanTextarea);
    canvas.appendChild(canvasBar);
    pop.appendChild(canvas);

    // 4. Status Banner
    const bannerEl = document.createElement('div');
    bannerEl.className = 'vira-banner hidden';
    const bannerText = document.createElement('span');
    const bannerActionBtn = document.createElement('button');
    bannerActionBtn.type = 'button';
    bannerActionBtn.className = 'vira-link-btn';
    bannerEl.appendChild(bannerText);
    bannerEl.appendChild(bannerActionBtn);
    pop.appendChild(bannerEl);

    // 5. Footer
    const footer = document.createElement('div');
    footer.className = 'vira-footer';

    const statusText = document.createElement('span');
    statusText.className = 'vira-status-text hidden';
    footer.appendChild(statusText);

    const stopBtn = document.createElement('button');
    stopBtn.type = 'button';
    stopBtn.className = 'vira-btn hidden';
    stopBtn.addEventListener('click', () => this.callbacks.onStopStreaming());
    footer.appendChild(stopBtn);

    const toastEl = document.createElement('span');
    toastEl.className = 'vira-toast hidden';
    footer.appendChild(toastEl);

    const fSpacer = document.createElement('div');
    fSpacer.className = 'vira-spacer';
    footer.appendChild(fSpacer);

    const regenBtn = document.createElement('button');
    regenBtn.type = 'button';
    regenBtn.className = 'vira-btn';
    regenBtn.addEventListener('click', () => {
      if (this.state?.missingAPIKey) {
        this.callbacks.onOpenSettings();
      } else {
        this.callbacks.onRegenerate();
      }
    });
    footer.appendChild(regenBtn);

    const copyBtn = document.createElement('button');
    copyBtn.type = 'button';
    copyBtn.className = 'vira-btn';
    copyBtn.addEventListener('click', () => this.callbacks.onCopy());
    footer.appendChild(copyBtn);

    const replaceBtn = document.createElement('button');
    replaceBtn.type = 'button';
    replaceBtn.className = 'vira-btn vira-btn-primary';
    const replaceLabel = document.createElement('span');
    const replaceKeycap = document.createElement('span');
    replaceKeycap.className = 'vira-keycap prominent';
    replaceKeycap.textContent = '⌘↵';
    replaceBtn.appendChild(replaceLabel);
    replaceBtn.appendChild(replaceKeycap);
    replaceBtn.addEventListener('click', () => this.callbacks.onReplace());
    footer.appendChild(replaceBtn);

    pop.appendChild(footer);

    return {
      pop,
      titleSpan,
      badgeBtn,
      badgeText,
      segTrack,
      segThumb,
      segButtons,
      settingsBtn,
      closeBtn,
      breakdownCard,
      breakdownTitle,
      breakdownZeroTok,
      breakdownRows,
      tonesRow,
      toneThumb,
      toneButtons,
      pronounDropdown,
      taarofDropdown,
      chipButtons,
      normChipBtn,
      normChipCheck,
      normChipLabel,
      normNoAIBadge,
      promptRow,
      promptInput,
      historyWrap,
      historyBtn,
      historyMenu,
      sendBtn,
      activePromptBar,
      activePromptText,
      activePromptResetBtn,
      canvas,
      overviewTri,
      origLabel,
      origBox,
      fixedLabel,
      fixedWordCount,
      fixedTextarea,
      diffLabel,
      diffCountsWrap,
      overviewDiffBox,
      diffSingleBox,
      cleanTextarea,
      canvasBar,
      localStatusPill,
      singleDiffCounts,
      canvasWordCount,
      bannerEl,
      bannerText,
      bannerActionBtn,
      statusText,
      stopBtn,
      toastEl,
      regenBtn,
      copyBtn,
      replaceBtn,
      replaceLabel,
      replaceKeycap
    };
  }

  private scheduleSlidingThumbs(): void {
    if (this.thumbRaf !== null) {
      window.cancelAnimationFrame(this.thumbRaf);
    }
    this.thumbRaf = window.requestAnimationFrame(() => {
      this.thumbRaf = null;
      if (!this.refs) return;
      this.positionThumb(
        this.refs.segTrack,
        this.refs.segTrack.querySelector<HTMLButtonElement>('.vira-seg-btn.active'),
        this.refs.segThumb
      );
      this.positionThumb(
        this.refs.tonesRow,
        this.refs.tonesRow.querySelector<HTMLButtonElement>('.vira-tone-btn.active'),
        this.refs.toneThumb
      );
    });
  }

  private positionThumb(
    track: HTMLElement,
    activeBtn: HTMLElement | null,
    thumb: HTMLElement
  ): void {
    if (!activeBtn || activeBtn.offsetWidth === 0) {
      thumb.style.opacity = '0';
      return;
    }
    thumb.style.opacity = '1';
    thumb.style.width = `${activeBtn.offsetWidth}px`;
    thumb.style.transform = `translateX(${activeBtn.offsetLeft}px)`;
    // Keep vertical sizing consistent with track padding
    void track;
  }

  private patchPopover(st: OverlayViewState, forceImmediateCanvas: boolean): void {
    const r = this.refs;
    if (!r) return;
    const lang = st.settings.language;
    const msg = getMessages(lang);

    r.pop.dir = lang === 'fa' ? 'rtl' : 'ltr';
    r.pop.classList.toggle('overview-mode', st.viewMode === 'overview');
    r.titleSpan.textContent = msg.appName;

    // Header badge & breakdown
    const fixTotal = totalNormalizerFixes(st.normalizerStats);
    r.badgeBtn.className = `vira-pill-btn ${fixTotal > 0 ? 'has-fixes' : ''}`;
    r.badgeText.textContent = normalizerBadge(st.normalizerStats, lang);
    r.settingsBtn.title = msg.actions.openSettings;
    r.closeBtn.title = msg.actions.close;

    const segLabels: Record<ViewMode, string> = {
      overview: msg.tabs.overview,
      diff: msg.tabs.diff,
      clean: msg.tabs.clean
    };
    for (const [mode, btn] of r.segButtons.entries()) {
      btn.textContent = segLabels[mode];
      btn.classList.toggle('active', st.viewMode === mode);
    }

    r.breakdownCard.classList.toggle('hidden', !st.showBreakdown);
    if (st.showBreakdown) {
      r.breakdownTitle.textContent = msg.normalizerBreakdownTitle;
      r.breakdownZeroTok.textContent = msg.zeroTokens;
      const rows: Array<[string, string, number]> = [
        [msg.normalizerRows.zwnjTitle, msg.normalizerRows.zwnjExample, st.normalizerStats.zwnjFixes],
        [msg.normalizerRows.charsTitle, msg.normalizerRows.charsExample, st.normalizerStats.charFixes],
        [msg.normalizerRows.punctTitle, msg.normalizerRows.punctExample, st.normalizerStats.punctuationFixes],
        [msg.normalizerRows.digitsTitle, msg.normalizerRows.digitsExample, st.normalizerStats.digitFixes]
      ];
      rows.forEach(([title, ex, count], i) => {
        const rowRef = r.breakdownRows[i];
        rowRef.titleEl.textContent = `${title} `;
        rowRef.exEl.textContent = `(${ex})`;
        rowRef.countEl.className = `vira-breakdown-count ${count > 0 ? 'active' : ''}`;
        rowRef.countEl.textContent = formatNumber(count, lang);
      });
    }

    // Tone dock
    const proofreadOnly = st.settings.modifiers.includes('proofreadOnly');
    const normalizeOnly = Boolean(st.settings.normalizeOnlyMode);
    const aiDimmed = proofreadOnly || normalizeOnly;
    r.tonesRow.classList.toggle('dimmed', aiDimmed);
    TONE_MODES.forEach((tone, idx) => {
      const entry = r.toneButtons.get(tone);
      if (!entry) return;
      const isSelected = st.settings.tone === tone && !aiDimmed;
      entry.btn.classList.toggle('active', isSelected);
      entry.label.textContent = msg.tones[tone];
      entry.keycap.textContent = `⌥${formatNumber(idx + 1, lang)}`;
    });

    // Pronoun & Ta'arof glass dropdowns
    r.pronounDropdown.wrapper.classList.toggle('dimmed', normalizeOnly);
    r.pronounDropdown.labelEl.textContent = msg.pronounsCompact[st.settings.pronoun];
    for (const [val, item] of r.pronounDropdown.items.entries()) {
      const textSpan = item.querySelector('.vira-dropdown-item-text');
      if (textSpan) textSpan.textContent = msg.pronouns[val];
      item.classList.toggle('selected', st.settings.pronoun === val);
    }

    r.taarofDropdown.wrapper.classList.toggle('dimmed', normalizeOnly);
    r.taarofDropdown.labelEl.textContent = msg.taarofCompact[st.settings.taarof];
    for (const [val, item] of r.taarofDropdown.items.entries()) {
      const textSpan = item.querySelector('.vira-dropdown-item-text');
      if (textSpan) textSpan.textContent = msg.taarof[val];
      item.classList.toggle('selected', st.settings.taarof === val);
    }

    // Quick chips
    for (const [mod, entry] of r.chipButtons.entries()) {
      const active = !normalizeOnly && st.settings.modifiers.includes(mod);
      entry.btn.classList.toggle('active', active);
      entry.btn.classList.toggle('dimmed', normalizeOnly);
      entry.checkEl.classList.toggle('hidden', !active);
      entry.labelEl.textContent = msg.modifiers[mod];
    }

    r.normChipBtn.classList.toggle('active', normalizeOnly);
    r.normChipCheck.classList.toggle('hidden', !normalizeOnly);
    r.normChipLabel.textContent = msg.actions.normalizeOnly;
    r.normNoAIBadge.textContent = msg.actions.noAIBadge;
    r.normChipBtn.title = msg.status.localNormalizerBanner;

    // Prompt bar & recent prompts
    r.promptInput.placeholder = msg.promptBar.placeholderEdit;
    r.sendBtn.disabled = st.isStreaming || !r.promptInput.value.trim();

    const recentPrompts = st.settings.recentPrompts ?? [];
    r.historyWrap.classList.toggle('hidden', recentPrompts.length === 0);
    r.historyBtn.title = msg.promptBar.recentTooltip;
    if (recentPrompts.length > 0) {
      r.historyMenu.replaceChildren();
      for (const prompt of recentPrompts) {
        const item = document.createElement('button');
        item.type = 'button';
        item.className = 'vira-history-item';
        item.textContent = prompt;
        item.addEventListener('click', (e) => {
          e.stopPropagation();
          this.setOpenMenu(null);
          r.promptInput.value = '';
          this.promptHistoryCursor = null;
          this.stashedPromptDraft = '';
          this.callbacks.onSubmitCustomPrompt(prompt);
        });
        r.historyMenu.appendChild(item);
      }
      const sep = document.createElement('div');
      sep.className = 'vira-history-sep';
      r.historyMenu.appendChild(sep);

      const clearBtn = document.createElement('button');
      clearBtn.type = 'button';
      clearBtn.className = 'vira-history-item destructive';
      clearBtn.textContent = msg.promptBar.clearRecent;
      clearBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        this.setOpenMenu(null);
        this.callbacks.onClearRecentPrompts();
      });
      r.historyMenu.appendChild(clearBtn);
    } else if (this.openMenuKind === 'history') {
      this.setOpenMenu(null);
    }

    if (st.activeCustomInstruction) {
      r.activePromptBar.classList.remove('hidden');
      r.activePromptText.textContent = `${msg.promptBar.activePrefix} ${st.activeCustomInstruction}`;
      r.activePromptResetBtn.textContent = msg.actions.reset;
    } else {
      r.activePromptBar.classList.add('hidden');
    }

    // Banner
    if (st.errorMessage) {
      r.bannerEl.className = 'vira-banner error';
      r.bannerText.textContent = st.errorMessage;
      r.bannerActionBtn.textContent = msg.actions.retry;
      r.bannerActionBtn.classList.remove('hidden');
      r.bannerActionBtn.onclick = () => this.callbacks.onRegenerate();
    } else if (st.proofreadGuardNotice) {
      r.bannerEl.className = 'vira-banner warning';
      r.bannerText.textContent = msg.status.proofreadGuardWarning;
      r.bannerActionBtn.classList.add('hidden');
      r.bannerActionBtn.onclick = null;
    } else if (st.missingAPIKey && !normalizeOnly) {
      r.bannerEl.className = 'vira-banner';
      r.bannerText.textContent = msg.status.missingKeyBanner.replace(
        '{provider}',
        st.settings.provider.toUpperCase()
      );
      r.bannerActionBtn.textContent = msg.actions.openSettings;
      r.bannerActionBtn.classList.remove('hidden');
      r.bannerActionBtn.onclick = () => this.callbacks.onOpenSettings();
    } else if (!st.editable) {
      r.bannerEl.className = 'vira-banner';
      r.bannerText.textContent = msg.status.readOnlyHint;
      r.bannerActionBtn.classList.add('hidden');
      r.bannerActionBtn.onclick = null;
    } else {
      r.bannerEl.className = 'vira-banner hidden';
      r.bannerActionBtn.onclick = null;
    }

    // Footer
    r.statusText.textContent = msg.status.streaming;
    r.statusText.classList.toggle('hidden', !st.isStreaming);
    r.stopBtn.textContent = msg.actions.stop;
    r.stopBtn.classList.toggle('hidden', !st.isStreaming);

    r.toastEl.textContent = st.toastMessage ?? '';
    r.toastEl.classList.toggle('hidden', st.isStreaming || !st.toastMessage);

    r.regenBtn.textContent = st.missingAPIKey ? msg.actions.refineWithAI : msg.actions.regenerate;
    r.regenBtn.disabled = st.isStreaming;

    r.copyBtn.textContent = msg.actions.copy;
    r.copyBtn.className = st.editable ? 'vira-btn' : 'vira-btn vira-btn-primary';

    r.replaceBtn.classList.toggle('hidden', !st.editable);
    r.replaceLabel.textContent = msg.actions.replace;

    // Canvas streaming glow + rAF throttled body update
    r.canvas.classList.toggle('streaming', st.isStreaming);
    this.scheduleSlidingThumbs();

    if (st.isStreaming && !forceImmediateCanvas) {
      if (this.canvasRaf === null) {
        this.canvasRaf = window.requestAnimationFrame(() => {
          this.canvasRaf = null;
          if (this.state) {
            this.renderCanvas(this.state);
          }
        });
      }
    } else {
      this.cancelScheduledCanvas();
      this.renderCanvas(st);
    }
  }

  private renderCanvas(st: OverlayViewState): void {
    const r = this.refs;
    if (!r) return;
    const lang = st.settings.language;
    const msg = getMessages(lang);
    const currentOutput = st.refinedText || st.normalizedText;

    r.overviewTri.classList.toggle('hidden', st.viewMode !== 'overview');
    r.diffSingleBox.classList.toggle('hidden', st.viewMode !== 'diff');
    r.cleanTextarea.classList.toggle('hidden', st.viewMode !== 'clean');

    const renderKey = `${st.viewMode}|${lang}|${Boolean(st.settings.normalizeOnlyMode)}|${st.originalText}|${currentOutput}`;
    if (renderKey === this.lastRenderedCanvasKey) return;
    this.lastRenderedCanvasKey = renderKey;

    const words = currentOutput.trim().split(/\s+/).filter(Boolean).length;
    const wordText = words > 0
      ? (lang === 'fa' ? `${formatNumber(words, lang)} واژه` : `${words} words`)
      : '';
    const isNormOnly = Boolean(st.settings.normalizeOnlyMode);

    r.localStatusPill.textContent = msg.status.localNormalizerBanner;
    r.localStatusPill.classList.toggle('hidden', !isNormOnly);

    if (st.viewMode === 'overview') {
      r.origLabel.textContent = msg.sections.original;
      r.origBox.textContent = isolateEmbeddedLTR(st.originalText);

      r.fixedLabel.textContent = msg.sections.fixed;
      r.fixedWordCount.textContent = wordText;

      if (this.shadow?.activeElement !== r.fixedTextarea && r.fixedTextarea.value !== currentOutput) {
        r.fixedTextarea.value = currentOutput;
      }

      r.diffLabel.textContent = msg.sections.wordDiff;
      this.renderDiffInto(r.overviewDiffBox, st.originalText, currentOutput, r.diffCountsWrap, lang);
      r.singleDiffCounts.replaceChildren();
      r.canvasWordCount.textContent = '';
      r.canvasBar.classList.toggle('hidden', !isNormOnly);
    } else if (st.viewMode === 'diff') {
      this.renderDiffInto(r.diffSingleBox, st.originalText, currentOutput, r.singleDiffCounts, lang);
      r.canvasWordCount.textContent = wordText;
      r.canvasBar.classList.remove('hidden');
    } else {
      if (this.shadow?.activeElement !== r.cleanTextarea && r.cleanTextarea.value !== currentOutput) {
        r.cleanTextarea.value = currentOutput;
      }
      r.singleDiffCounts.replaceChildren();
      r.canvasWordCount.textContent = wordText;
      r.canvasBar.classList.toggle('hidden', !isNormOnly && !wordText);
    }
  }

  private renderDiffInto(
    container: HTMLElement,
    original: string,
    revised: string,
    countsWrap: HTMLElement | null,
    lang: AppLanguage
  ): void {
    const segments = diffText(original, revised);
    const frag = document.createDocumentFragment();
    let additions = 0;
    let deletions = 0;

    for (const seg of segments) {
      const span = document.createElement('span');
      if (seg.operation === 'delete') {
        span.className = 'vira-diff-del';
        deletions += seg.text.trim().split(/\s+/).filter(Boolean).length;
      } else if (seg.operation === 'insert') {
        span.className = 'vira-diff-ins';
        additions += seg.text.trim().split(/\s+/).filter(Boolean).length;
      }
      span.textContent = isolateEmbeddedLTR(seg.text);
      frag.appendChild(span);
    }
    container.replaceChildren(frag);

    if (countsWrap) {
      countsWrap.replaceChildren();
      if (additions > 0) {
        const pill = document.createElement('span');
        pill.className = 'vira-count-pill ins';
        pill.textContent = `+${formatNumber(additions, lang)}`;
        countsWrap.appendChild(pill);
      }
      if (deletions > 0) {
        const pill = document.createElement('span');
        pill.className = 'vira-count-pill del';
        pill.textContent = `−${formatNumber(deletions, lang)}`;
        countsWrap.appendChild(pill);
      }
    }
  }
}
