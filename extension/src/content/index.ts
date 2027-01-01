import {
  cardTop,
  chooseCardPlacement,
  containsPersian,
  getMessages,
  normalizePersian,
  totalNormalizerFixes,
  type CardPlacement,
  type Rect
} from '../../../packages/core/src/index.ts';
import { isExtensionAlive, sendRequest, startRefinement } from '../shared/client.ts';
import type { PublicSettings, TabMessage } from '../shared/messages.ts';
import { Card } from '../ui/card.ts';
import { enter, leave } from '../ui/motion.ts';
import { EditingSession } from '../ui/session.ts';
import { captureTarget, isWorthMarking, looseTarget, type CapturedTarget } from './dom-adapter.ts';
import { applyTheme, isInsideHost, shadowRoot } from './host.ts';
import { SelectionButton } from './selection-button.ts';

const CARD_WIDTH = 440;
const CARD_MAX_HEIGHT = 460;
const MARGIN = 12;
const SETTLE_MS = 160;
const MAX_MARKED_LENGTH = 20_000;

interface OpenCard {
  card: Card;
  session: EditingSession;
  target: CapturedTarget;
  anchor: Rect;
  placement: CardPlacement;
  resizes: ResizeObserver;
}

const page = window as unknown as { __viramatnLoaded?: boolean; __viramatnLastUsed?: number };

if (!page.__viramatnLoaded) {
  page.__viramatnLoaded = true;
  page.__viramatnLastUsed = 0;
  start();
}

function start(): void {
  const listeners = new AbortController();
  let settings: PublicSettings | null = null;
  let open: OpenCard | null = null;
  let marked: CapturedTarget | null = null;
  let settleTimer: number | null = null;
  let followFrame: number | null = null;

  const selectionButton = new SelectionButton(() => {
    // The page may have changed since the button appeared.
    const target = captureTarget() ?? marked;
    if (target) void openCard(target);
  });

  // MARK: Card

  async function openCard(target: CapturedTarget): Promise<void> {
    settings ??= (await sendRequest<PublicSettings>({ type: 'GET_SETTINGS' })) ?? null;
    if (!settings) return;
    closeCard(false);
    selectionButton.hide();
    applyTheme(settings.theme);

    const session = new EditingSession(target.text, settings, startRefinement, () => card.update());
    const card: Card = new Card(session, target.isEditable, {
      apply: () => apply(target, session, card),
      copy: () => copyText(session.result),
      close: () => closeCard(true),
      openSettings: () => void sendRequest({ type: 'OPEN_OPTIONS' }),
      setOfflineOnly: (value) => {
        void sendRequest({ type: 'SET_OFFLINE_ONLY', value });
        session.setOfflineOnly(value);
      },
      usedPrompt: (prompt) => void sendRequest({ type: 'ADD_RECENT_PROMPT', prompt })
    });
    const anchor = target.rect() ?? { left: 0, right: 0, top: 0, bottom: 0 };
    open = {
      card,
      session,
      target,
      anchor,
      placement: placementFor(anchor),
      resizes: new ResizeObserver(place)
    };
    shadowRoot().append(card.root);
    place();
    card.springsHeight = true;
    // The card grows out of the corner nearest its text.
    const { left } = open.placement;
    const isRight = Math.abs(anchor.right - left - cardWidth()) < Math.abs(anchor.left - left);
    const isAbove = card.root.getBoundingClientRect().top < anchor.top;
    card.root.style.transformOrigin = `${isRight ? 'right' : 'left'} ${isAbove ? 'bottom' : 'top'}`;
    enter(card.root, 0.94);
    open.resizes.observe(card.root);
    card.root.focus({ preventScroll: true });
    if (settings.autoRunAI && session.canUseAI) session.run();
  }

  function apply(target: CapturedTarget, session: EditingSession, card: Card): void {
    if (target.replace(session.result)) {
      marked = null;
      closeCard(false);
      const rect = target.rect();
      if (rect) selectionButton.showDone(rect, session.settings.language);
      return;
    }
    const t = getMessages(session.settings.language).card;
    void copyText(session.result).then((ok) => card.showNotice(ok ? t.copiedInstead : t.copyFailed));
  }

  function closeCard(restoreFocus: boolean): void {
    if (!open) return;
    const { card, session, target, resizes } = open;
    open = null;
    session.dispose();
    card.dispose();
    resizes.disconnect();
    leave(card.root, 0.97);
    if (restoreFocus) target.restoreFocus();
  }

  function cardWidth(): number {
    return Math.min(CARD_WIDTH, window.innerWidth - MARGIN * 2);
  }

  function placementFor(anchor: Rect): CardPlacement {
    return chooseCardPlacement({
      anchor,
      viewport: { width: window.innerWidth, height: window.innerHeight },
      width: cardWidth(),
      maxHeight: CARD_MAX_HEIGHT,
      rtl: settings?.language === 'fa'
    });
  }

  function place(): void {
    if (!open) return;
    const { root } = open.card;
    root.style.width = `${cardWidth()}px`;
    root.style.maxHeight = `${open.placement.maxHeight}px`;
    root.style.left = `${Math.round(open.placement.left)}px`;
    root.style.top = `${Math.round(cardTop(open.placement, open.anchor, root.offsetHeight, window.innerHeight))}px`;
  }

  /** Keeps the card beside its text. While scrolling it stays on the same side of the text. */
  function follow(mayChangeSide: boolean): void {
    if (!open) return;
    const rect = open.target.rect();
    if (rect) {
      const next = placementFor(rect);
      open.anchor = rect;
      open.placement = mayChangeSide ? next : { ...open.placement, left: next.left };
    }
    place();
  }

  async function copyText(text: string): Promise<boolean> {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {
      // Pages served over http, and some frames, have no clipboard API.
      const field = document.createElement('textarea');
      field.value = text;
      field.style.cssText = 'position:fixed;top:0;opacity:0';
      shadowRoot().append(field);
      field.select();
      const ok = document.execCommand('copy');
      field.remove();
      open?.card.root.focus({ preventScroll: true });
      return ok;
    }
  }

  // MARK: Selection button

  function updateButton(): void {
    if (!isExtensionAlive()) {
      stop();
      return;
    }
    if (open || !settings) return;
    if (selectionButton.isConfirming) {
      updateButtonSoon();
      return;
    }
    const host = window.location.hostname.toLowerCase();
    const isAllowed =
      settings.showFloatingBadge && !settings.disabledHosts.some((h) => h.toLowerCase() === host);
    const target = isAllowed ? captureTarget() : null;
    const rect =
      target && containsPersian(target.text) && isWorthMarking(target) ? target.rect() : null;
    if (!target || !rect || !settings) {
      marked = null;
      selectionButton.hide();
      return;
    }
    marked = target;
    applyTheme(settings.theme);
    const fixes =
      target.text.length > MAX_MARKED_LENGTH
        ? 0
        : totalNormalizerFixes(normalizePersian(target.text, settings.normalizerOptions).stats);
    selectionButton.show(rect, target.isSelection, fixes, settings.language);
  }

  function updateButtonSoon(): void {
    if (settleTimer !== null) window.clearTimeout(settleTimer);
    settleTimer = window.setTimeout(updateButton, SETTLE_MS);
  }

  function stop(): void {
    listeners.abort();
    closeCard(false);
    selectionButton.hide();
  }

  // MARK: Page events

  const on = (target: EventTarget, types: string[], handler: (event: Event) => void) => {
    for (const type of types) {
      target.addEventListener(type, handler, { capture: true, passive: true, signal: listeners.signal });
    }
  };

  on(document, ['selectionchange', 'input', 'mouseup', 'keyup', 'focusin', 'focusout'], (event) => {
    if (isInsideHost(event)) return;
    page.__viramatnLastUsed = Date.now();
    updateButtonSoon();
  });
  on(window, ['scroll', 'resize'], (event) => {
    if (isInsideHost(event)) return;
    if (open) {
      const mayChangeSide = event.type === 'resize';
      followFrame ??= window.requestAnimationFrame(() => {
        followFrame = null;
        follow(mayChangeSide);
      });
    } else {
      selectionButton.hide();
      updateButtonSoon();
    }
  });
  on(window, ['pointerdown'], (event) => {
    if (open && !isInsideHost(event)) closeCard(false);
  });
  window.addEventListener(
    'keydown',
    (event) => {
      if (!open) return;
      const isOnCard = isInsideHost(event);
      if (open.card.handleKey(event)) event.preventDefault();
      else if (!isOnCard) return;
      event.stopImmediatePropagation();
    },
    { capture: true, signal: listeners.signal }
  );

  chrome.runtime.onMessage.addListener((message: TabMessage, _sender, sendResponse) => {
    if (message.type === 'SETTINGS_CHANGED') {
      settings = message.settings;
      if (open) {
        open.session.settings = settings;
        open.card.update();
      } else {
        updateButton();
      }
    } else if (message.type === 'OPEN_CARD') {
      const target = captureTarget() ?? looseTarget(message.selectionText);
      if (target) void openCard(target);
      sendResponse({ ok: target !== null });
    }
  });

  void sendRequest<PublicSettings>({ type: 'GET_SETTINGS' }).then((loaded) => {
    settings = loaded ?? null;
    updateButton();
  });
}
