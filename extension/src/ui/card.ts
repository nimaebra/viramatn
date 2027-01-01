import {
  errorMessage,
  fillTemplate,
  formatNumber,
  getMessages,
  missingFactsMessage,
  PRONOUN_LEVELS,
  TAAROF_LEVELS,
  TONE_MODES,
  type QuickModifier
} from '../../../packages/core/src/index.ts';
import { button, el, icon, setLabel } from './dom.ts';
import { HeightSpring, reducesMotion, spring } from './motion.ts';
import type { EditingSession, ViewMode } from './session.ts';
import { renderDiff, StreamedText } from './text-view.ts';

const CHIPS: readonly QuickModifier[] = ['proofreadOnly', 'naturalFlow', 'shorter'];
const SETTINGS_ERRORS = new Set(['missingKey', 'invalidBaseURL', 'insecureBaseURL', 'unauthorized', 'modelNotFound']);
const COPIED_MS = 1500;
const MENU_MARGIN = 8;

export interface CardActions {
  /** Puts the finished text back, or copies it when it cannot be put back. */
  apply(): void;
  copy(): Promise<boolean>;
  close(): void;
  openSettings(): void;
  setOfflineOnly(value: boolean): void;
  usedPrompt(prompt: string): void;
}

/** The compact card: the result first, one main action, everything else behind ⋯. */
export class Card {
  readonly root: HTMLDivElement;
  /** Set where the card floats freely. In the popup the browser owns the size. */
  springsHeight = false;
  private readonly session: EditingSession;
  private readonly actions: CardActions;
  private readonly canReplace: boolean;
  private readonly title = el('span', 'title');
  private readonly spinner = el('span', 'spinner');
  private readonly tone = el('select', 'tone');
  private readonly menuButton: HTMLButtonElement;
  private readonly menu = el('div', 'menu');
  private readonly body = el('div', 'body');
  private readonly status = el('div', 'status');
  private readonly chips = el('div', 'chips');
  private readonly footer = el('div', 'footer');
  private readonly live = el('span', 'sr-only');
  private isPromptOpen = false;
  private promptDraft = '';
  private promptIndex = -1;
  private notice: string | null = null;
  private isCopied = false;
  private copiedTimer: number | null = null;
  private wasWorking = false;
  private drawn: Record<string, string> = {};
  private readonly height: HeightSpring;
  private streamed: StreamedText | null = null;

  constructor(session: EditingSession, canReplace: boolean, actions: CardActions) {
    this.session = session;
    this.canReplace = canReplace;
    this.actions = actions;

    const t = this.t;
    const tone = this.tone;
    setLabel(tone, t.card.tone);
    for (const mode of TONE_MODES) tone.append(new Option(t.tones[mode], mode));
    tone.addEventListener('change', () => {
      session.selectTone(TONE_MODES[tone.selectedIndex]);
    });

    this.menuButton = button('icon-button', () => this.setMenuOpen(this.menu.hidden !== false), icon('more', 16));
    setLabel(this.menuButton, t.card.more);
    this.menuButton.setAttribute('aria-expanded', 'false');
    this.menu.hidden = true;

    const close = button('icon-button', () => actions.close(), icon('close', 14, 2.2));
    setLabel(close, t.actions.close);

    const mark = el('span', 'mark', icon('mark', 12, 2.4));
    const header = el(
      'div',
      'header',
      mark,
      this.title,
      this.spinner,
      el('span', 'spacer'),
      el('span', 'select', tone, icon('chevron', 11, 2.4)),
      this.menuButton,
      close
    );

    this.live.setAttribute('role', 'status');
    this.root = el('div', 'card', header, this.menu, this.body, this.status, this.chips, this.footer, this.live);
    this.height = new HeightSpring(this.root);
    this.root.dir = session.settings.language === 'fa' ? 'rtl' : 'ltr';
    this.root.lang = session.settings.language;
    this.root.tabIndex = -1;
    this.root.setAttribute('role', 'dialog');
    this.root.setAttribute('aria-label', t.appName);
    this.root.addEventListener('pointerdown', (event) => {
      const path = event.composedPath();
      if (!this.menu.hidden && !path.includes(this.menu) && !path.includes(this.menuButton)) {
        this.setMenuOpen(false);
      }
    });
    this.update();
  }

  private get t() {
    return getMessages(this.session.settings.language);
  }

  showNotice(text: string): void {
    this.notice = text;
    this.update();
  }

  dispose(): void {
    if (this.copiedTimer !== null) window.clearTimeout(this.copiedTimer);
  }

  async copy(): Promise<void> {
    if (!this.session.canApply) return;
    if (!(await this.actions.copy())) {
      this.showNotice(this.t.card.copyFailed);
      return;
    }
    this.isCopied = true;
    this.live.textContent = this.t.card.copied;
    this.update();
    if (this.copiedTimer !== null) window.clearTimeout(this.copiedTimer);
    this.copiedTimer = window.setTimeout(() => {
      this.isCopied = false;
      this.update();
    }, COPIED_MS);
  }

  private runMainAction(): void {
    if (!this.session.canApply) return;
    if (!this.canReplace) void this.copy();
    else if (this.session.hasChanges) this.actions.apply();
    else this.actions.close();
  }

  /** Handles a key pressed while the card is open. Returns true when the key was used. */
  handleKey(event: KeyboardEvent): boolean {
    const path = event.composedPath();
    const isInCard = path.includes(this.root);
    const target = isInCard ? (path[0] as HTMLElement) : null;
    const isTyping = target?.matches?.('input, textarea') ?? false;
    const command = event.metaKey || event.ctrlKey;

    if (event.isComposing) return false;
    if (event.key === 'Escape') {
      if (!this.menu.hidden) {
        this.setMenuOpen(false);
        this.menuButton.focus();
      } else if (this.isPromptOpen) {
        this.setPromptOpen(false);
      } else {
        this.actions.close();
      }
      return true;
    }
    if (!isInCard) return false;
    if (event.key === 'Tab') return this.keepFocusInside(event.shiftKey, target);
    if (event.key === 'Enter' && target?.matches('.prompt input')) {
      this.submitPrompt();
      return true;
    }
    if ((event.key === 'ArrowUp' || event.key === 'ArrowDown') && target?.matches('.prompt input')) {
      this.recallPrompt(event.key === 'ArrowUp' ? 1 : -1);
      return true;
    }
    if (event.key === 'Enter' && (command || !target?.matches('textarea, button, select, a'))) {
      this.runMainAction();
      return true;
    }
    if (command && event.code === 'KeyC' && !isTyping && !this.hasSelectedText()) {
      void this.copy();
      return true;
    }
    if (event.altKey && !command) return this.handleShortcut(event.code);
    return false;
  }

  // Physical keys, so shortcuts also work with a Persian keyboard layout.
  private handleShortcut(code: string): boolean {
    const { session } = this;
    const digit = /^Digit([1-4])$/.exec(code);
    if (digit) {
      if (session.canUseAI) session.selectTone(TONE_MODES[Number(digit[1]) - 1]);
      return true;
    }
    switch (code) {
      case 'KeyR':
        if (session.canUseAI) session.run(true);
        return true;
      case 'KeyL':
        if (session.canUseAI) this.setPromptOpen(true);
        return true;
      case 'KeyD': {
        const views: ViewMode[] = ['diff', 'clean', 'compare'];
        session.selectView(views[(views.indexOf(session.view) + 1) % views.length]);
        return true;
      }
      default:
        return false;
    }
  }

  private hasSelectedText(): boolean {
    const root = this.root.getRootNode() as ShadowRoot & { getSelection?: () => Selection | null };
    const selection = root.getSelection ? root.getSelection() : document.getSelection();
    return Boolean(selection?.toString());
  }

  private keepFocusInside(backwards: boolean, target: HTMLElement | null): boolean {
    const stops = [
      ...this.root.querySelectorAll<HTMLElement>('button, select, input, textarea')
    ].filter((node) => !(node as HTMLButtonElement).disabled && node.getClientRects().length > 0);
    if (stops.length === 0) return false;
    const edge = backwards ? stops[0] : stops[stops.length - 1];
    if (target !== edge && target !== this.root) return false;
    (backwards ? stops[stops.length - 1] : stops[0]).focus();
    return true;
  }

  private setMenuOpen(isOpen: boolean): void {
    this.menu.hidden = !isOpen;
    this.menuButton.setAttribute('aria-expanded', String(isOpen));
    if (!isOpen) return;
    const { session, t } = this;
    const row = <T extends string>(
      label: string,
      values: readonly T[],
      titles: Record<T, string>,
      value: T,
      isEnabled: boolean,
      onSelect: (value: T) => void
    ) => {
      const select = el('select');
      for (const item of values) select.append(new Option(titles[item], item, false, item === value));
      select.disabled = !isEnabled;
      select.addEventListener('change', () => onSelect(values[select.selectedIndex]));
      return el('label', 'menu-row', el('span', '', label), el('span', 'select', select, icon('chevron', 11, 2.4)));
    };
    const offline = el('input');
    offline.type = 'checkbox';
    offline.checked = session.settings.normalizeOnlyMode;
    offline.addEventListener('change', () => {
      this.actions.setOfflineOnly(offline.checked);
      this.setMenuOpen(false);
      this.menuButton.focus();
    });

    this.menu.replaceChildren(
      row(
        t.card.view,
        ['diff', 'clean', 'compare'] as const,
        { diff: t.card.viewDiff, clean: t.card.viewClean, compare: t.card.viewCompare },
        session.view,
        true,
        (view) => session.selectView(view)
      ),
      row(t.card.pronoun, PRONOUN_LEVELS, t.pronouns, session.pronoun, session.canUseAI, (v) =>
        session.selectPronoun(v)
      ),
      row(t.card.taarof, TAAROF_LEVELS, t.taarof, session.taarof, session.canUseAI, (v) =>
        session.selectTaarof(v)
      ),
      el('label', 'menu-row menu-divided', el('span', '', t.card.offlineOnly), offline),
      button('menu-row menu-button', () => this.actions.openSettings(), t.actions.openSettings)
    );
    // A short card near the bottom of the window would push the menu off screen.
    this.menu.style.removeProperty('top');
    // Measured from layout, because the menu is still growing at this point.
    const bottom = this.root.getBoundingClientRect().top + this.menu.offsetTop + this.menu.offsetHeight;
    const overflow = bottom - (window.innerHeight - MENU_MARGIN);
    if (overflow > 0) this.menu.style.top = `${this.menu.offsetTop - overflow}px`;
    this.menu.querySelector('select')?.focus({ preventScroll: true });
  }

  private setPromptOpen(isOpen: boolean): void {
    this.isPromptOpen = isOpen;
    this.promptIndex = -1;
    if (!isOpen) this.promptDraft = '';
    this.update();
    if (isOpen) this.chips.querySelector('input')?.focus();
    else this.root.focus();
  }

  private submitPrompt(): void {
    const prompt = this.promptDraft.trim();
    if (!prompt || this.session.isWorking) return;
    this.actions.usedPrompt(prompt);
    this.setPromptOpen(false);
    this.session.submitInstruction(prompt);
  }

  private recallPrompt(step: number): void {
    const recent = this.session.settings.recentPrompts;
    this.promptIndex = Math.max(-1, Math.min(recent.length - 1, this.promptIndex + step));
    this.promptDraft = this.promptIndex < 0 ? '' : recent[this.promptIndex];
    const input = this.chips.querySelector('input');
    if (input) {
      input.value = this.promptDraft;
      input.dispatchEvent(new Event('input'));
    }
  }

  // MARK: Drawing

  /** Redraws a part only when what it shows has changed, which keeps focus and scrolling in place. */
  private draw(part: string, state: unknown, render: () => void): void {
    const key = JSON.stringify(state);
    if (this.drawn[part] === key) return;
    this.drawn[part] = key;
    render();
  }

  update(): void {
    if (this.springsHeight) this.height.around(() => this.redraw());
    else this.redraw();
  }

  private setTitle(title: string): void {
    if (this.title.textContent === title) return;
    const isFirst = !this.title.textContent;
    this.title.textContent = title;
    if (isFirst) return;
    const from = { opacity: 0, ...(reducesMotion() ? {} : { transform: 'translateY(5px)' }) };
    this.title.animate([from, {}], spring('snappy'));
  }

  private redraw(): void {
    const { session, t } = this;
    const lang = session.settings.language;
    const focused = (this.root.getRootNode() as Document | ShadowRoot).activeElement;

    const title = session.isWorking
      ? t.card.working
      : !session.hasChanges
        ? t.card.noChanges
        : session.changeCount === 1
          ? t.card.oneChange
          : fillTemplate(t.card.changes, { count: formatNumber(session.changeCount, lang) });
    this.setTitle(title);
    this.title.title = session.usedAI ? session.settings.model : t.card.offlineOnly;
    this.spinner.hidden = !session.isWorking;
    this.tone.value = session.tone;
    this.tone.disabled = !session.canUseAI;
    this.root.setAttribute('aria-busy', String(session.isWorking));
    if (this.wasWorking && !session.isWorking && !session.error) this.live.textContent = title;
    this.wasWorking = session.isWorking;

    this.draw('body', [session.view, session.isWorking, session.preview, session.segments], () =>
      this.drawBody()
    );
    this.draw(
      'status',
      [this.notice, session.error, session.rejectedRewrite, session.missingFacts, session.settings.normalizeOnlyMode, session.canUseAI, session.instruction, session.isWorking],
      () => this.drawStatus()
    );
    this.draw('chips', [session.canUseAI, this.isPromptOpen, session.modifiers], () => this.drawChips());
    this.draw(
      'footer',
      [session.isWorking, session.canApply, session.hasChanges, session.usedAI, session.canUseAI, session.error, this.isCopied],
      () => this.drawFooter()
    );

    // A redraw may replace the button that had focus; keep keyboard use inside the card.
    if (focused && !focused.isConnected) {
      const modifier = (focused as HTMLElement).dataset.modifier;
      const same = modifier && this.chips.querySelector<HTMLElement>(`[data-modifier="${modifier}"]`);
      (same || this.root).focus();
    }
  }

  private textField(): HTMLTextAreaElement {
    const field = el('textarea', 'text');
    field.value = this.session.result;
    field.dir = 'auto';
    field.setAttribute('aria-label', this.t.edited);
    field.addEventListener('input', () => {
      this.session.editResult(field.value);
      // The field already shows the new text, so mark it as drawn.
      this.drawn.body = JSON.stringify([this.session.view, false, null, this.session.segments]);
      this.update();
    });
    return field;
  }

  private drawBody(): void {
    const { session, t } = this;
    if (session.isWorking && session.preview && this.streamed) {
      this.streamed.show(session.preview);
      this.body.scrollTop = this.body.scrollHeight;
      return;
    }
    const text = el('div', 'text');
    text.dir = 'auto';
    if (session.isWorking) {
      // The answer starts shorter than the text it replaces, so the card keeps its size until it is done.
      if (!this.body.style.minHeight) this.body.style.minHeight = `${this.body.offsetHeight}px`;
      if (session.preview) {
        this.streamed = new StreamedText(text);
        this.streamed.show(session.preview);
      } else {
        this.streamed = null;
        text.classList.add('is-waiting');
        text.textContent = session.result;
      }
      this.body.replaceChildren(text);
      this.body.scrollTop = this.body.scrollHeight;
      return;
    }
    this.streamed = null;
    this.body.style.removeProperty('min-height');
    if (session.view === 'diff') {
      renderDiff(text, session.segments);
      this.body.replaceChildren(text);
    } else if (session.view === 'clean') {
      this.body.replaceChildren(this.textField());
    } else {
      text.textContent = session.original;
      this.body.replaceChildren(
        el('div', 'caption', t.original),
        text,
        el('div', 'caption', t.edited),
        this.textField()
      );
    }
    this.body.scrollTop = 0;
  }

  /** At most one message at a time, the most urgent first. */
  private drawStatus(): void {
    const { session, t } = this;
    const show = (kind: 'info' | 'warning', text: string, action?: [string, () => void]) => {
      const banner = el('div', `banner ${kind}`, el('span', 'banner-text', text));
      if (action) banner.append(button('button small', action[1], action[0]));
      if (kind === 'warning') banner.setAttribute('role', 'alert');
      this.status.replaceChildren(banner);
    };
    const settings: [string, () => void] = [t.actions.openSettings, () => this.actions.openSettings()];

    if (session.error) {
      show(
        'warning',
        errorMessage(session.error, session.settings.provider, session.settings.language),
        SETTINGS_ERRORS.has(session.error.code)
          ? settings
          : session.error.code === 'inputTooLong'
            ? undefined
            : session.error.code === 'budgetReached'
              ? [t.card.continueAnyway, () => session.continuePastBudget()]
              : [t.actions.retry, () => session.run()]
      );
    } else if (this.notice) {
      show('info', this.notice);
    } else if (session.rejectedRewrite) {
      show('warning', t.card.proofreadGuard);
    } else if (session.missingFacts.length > 0 && !session.isWorking) {
      show('warning', missingFactsMessage(session.missingFacts, session.settings.language), [
        t.card.newAnswer,
        () => session.run(true)
      ]);
    } else if (session.settings.normalizeOnlyMode) {
      show('info', t.card.offlineNotice, [t.card.turnOn, () => this.actions.setOfflineOnly(false)]);
    } else if (!session.canUseAI) {
      show('info', errorMessage({ code: 'missingKey' }, session.settings.provider, session.settings.language), settings);
    } else if (session.instruction && !session.isWorking) {
      show('info', session.instruction, [t.actions.reset, () => session.clearInstruction()]);
    } else {
      this.status.replaceChildren();
    }
  }

  private drawChips(): void {
    const { session, t } = this;
    if (!session.canUseAI) {
      this.chips.replaceChildren();
      return;
    }
    if (this.isPromptOpen) {
      const input = el('input');
      input.type = 'text';
      input.dir = 'auto';
      input.maxLength = 240;
      input.value = this.promptDraft;
      input.placeholder = t.promptBar.placeholderEdit;
      input.setAttribute('aria-label', t.card.custom);
      const send = button('icon-button send', () => this.submitPrompt(), icon('send', 14, 2.4));
      setLabel(send, t.card.send);
      send.disabled = !this.promptDraft.trim();
      input.addEventListener('input', () => {
        this.promptDraft = input.value;
        send.disabled = !input.value.trim();
      });
      this.chips.replaceChildren(el('div', 'prompt', input, send));
      return;
    }
    const shown = [...this.chips.querySelectorAll<HTMLElement>('[data-modifier]')];
    if (shown.length === CHIPS.length) {
      // Changing the chips that are there lets their colours move instead of jumping.
      for (const chip of shown) {
        const isOn = session.modifiers.includes(chip.dataset.modifier as QuickModifier);
        chip.classList.toggle('is-on', isOn);
        chip.setAttribute('aria-pressed', String(isOn));
      }
      return;
    }
    const custom = button('chip', () => this.setPromptOpen(true), icon('pencil', 12), t.card.custom);
    this.chips.replaceChildren(
      ...CHIPS.map((modifier) => {
        const isOn = session.modifiers.includes(modifier);
        const chip = button(`chip${isOn ? ' is-on' : ''}`, () => session.toggleModifier(modifier), t.card.chips[modifier]);
        chip.dataset.modifier = modifier;
        chip.setAttribute('aria-pressed', String(isOn));
        return chip;
      }),
      custom
    );
  }

  private drawFooter(): void {
    const { session, t } = this;
    const copyTitle = this.isCopied ? t.card.copied : t.actions.copy;
    const mainTitle = !this.canReplace
      ? copyTitle
      : session.hasChanges || session.isWorking
        ? t.actions.replace
        : t.actions.close;
    const tick = () => this.isCopied && el('span', 'tick', icon('check', 12, 3));
    const key = el('kbd', '', '⏎');
    key.setAttribute('aria-hidden', 'true');
    const main = button('button primary', () => this.runMainAction(), !this.canReplace && tick(), mainTitle, key);
    main.disabled = !session.canApply;
    const parts: Node[] = [main];

    if (this.canReplace) {
      const copy = button('button quiet', () => void this.copy(), tick(), copyTitle);
      copy.disabled = !session.canApply;
      parts.push(copy);
    }
    if (session.usedAI && session.canUseAI && !session.isWorking) {
      const again = button('icon-button', () => session.run(true), icon('refresh', 14));
      setLabel(again, t.card.newAnswer);
      parts.push(again);
    }
    parts.push(el('span', 'spacer'));
    if (session.isWorking) {
      parts.push(button('button', () => session.stop(), t.actions.stop));
    } else if (!session.usedAI && session.canUseAI && !session.error) {
      parts.push(button('button', () => session.run(), t.actions.refineWithAI));
    }
    this.footer.replaceChildren(...parts);
  }
}
