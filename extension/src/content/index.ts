import {
  containsPersian,
  getMessages,
  getProviderInfo,
  isAcceptableProofread,
  normalizePersian,
  TONE_MODES,
  totalNormalizerFixes,
  type ExtensionSettings,
  type PronounLevel,
  type QuickModifier,
  type RefinementRequest,
  type TaarofLevel,
  type ToneMode
} from '../../../packages/core/src/index.ts';
import { addRecentPrompt, isHostDisabled, loadSettings, saveSettings } from '../shared/storage.ts';
import {
  captureCurrentContext,
  detectActiveTypingContext,
  replaceCapturedText,
  type CapturedTarget
} from './dom-adapter.ts';
import { OverlayController, type OverlayViewState } from './ui-overlay.ts';

const GLOBAL_FLAG = '__viramatnContentLoaded';
const winAny = window as unknown as Record<string, unknown>;

if (!winAny[GLOBAL_FLAG]) {
  winAny[GLOBAL_FLAG] = true;

  let activeTarget: CapturedTarget | null = null;
  let lastBadgeTarget: CapturedTarget | null = null;
  let viewState: OverlayViewState | null = null;
  let streamPort: chrome.runtime.Port | null = null;
  let activeRequestId = '';
  let detectTimer: number | null = null;
  let focusOutTimer: number | null = null;
  let toastTimer: number | null = null;

  function disconnectStream(): void {
    if (streamPort) {
      try {
        streamPort.postMessage({ type: 'cancel' });
        streamPort.disconnect();
      } catch {
        // ignore already disconnected port
      }
      streamPort = null;
    }
  }

  function showTransientToast(message: string): void {
    if (!viewState) return;
    viewState.toastMessage = message;
    overlay.updatePopover(viewState);
    if (toastTimer !== null) window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => {
      if (viewState) {
        viewState.toastMessage = null;
        overlay.updatePopover(viewState);
      }
    }, 1800);
  }

  function runAIRefinement(): void {
    if (!viewState) return;
    const st = viewState;
    const info = getProviderInfo(st.settings.provider);
    const key = st.settings.apiKeysByProvider[st.settings.provider]?.trim() ?? '';

    if (info.requiresAPIKey && !key) {
      st.missingAPIKey = true;
      st.isStreaming = false;
      overlay.updatePopover(st);
      return;
    }

    st.missingAPIKey = false;
    st.errorMessage = null;
    st.proofreadGuardNotice = false;
    st.isStreaming = true;
    st.refinedText = '';
    overlay.updatePopover(st);

    disconnectStream();
    streamPort = chrome.runtime.connect({ name: 'viramatn-stream' });
    const requestId = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
    activeRequestId = requestId;
    let rawAccumulated = '';

    const request: RefinementRequest = {
      text: st.normalizedText,
      tone: st.settings.tone,
      pronoun: st.settings.pronoun,
      taarof: st.settings.taarof,
      modifiers: st.settings.modifiers,
      customInstruction: st.activeCustomInstruction
    };

    streamPort.onMessage.addListener((msg: {
      type: string;
      requestId?: string;
      delta?: string;
      text?: string;
      error?: string;
    }) => {
      if (!viewState || msg.requestId !== activeRequestId) return;

      if (msg.type === 'delta' && msg.delta) {
        rawAccumulated += msg.delta;
        viewState.refinedText = rawAccumulated;
        overlay.updatePopover(viewState);
      } else if (msg.type === 'done') {
        viewState.isStreaming = false;
        const finalText = (msg.text ?? rawAccumulated).trim() || viewState.normalizedText;
        if (
          viewState.settings.modifiers.includes('proofreadOnly') &&
          !viewState.activeCustomInstruction &&
          !isAcceptableProofread(viewState.normalizedText, finalText)
        ) {
          viewState.refinedText = viewState.normalizedText;
          viewState.proofreadGuardNotice = true;
        } else {
          viewState.refinedText = finalText;
        }
        overlay.updatePopover(viewState);
        disconnectStream();
      } else if (msg.type === 'error') {
        viewState.isStreaming = false;
        viewState.errorMessage = msg.error ?? 'Unknown error';
        overlay.updatePopover(viewState);
        disconnectStream();
      }
    });

    streamPort.postMessage({
      type: 'start',
      requestId,
      provider: st.settings.provider,
      request
    });
  }

  async function openPopoverForTarget(target: CapturedTarget): Promise<void> {
    const settings = await loadSettings();
    activeTarget = target;

    const norm = normalizePersian(target.text, settings.normalizerOptions);
    const info = getProviderInfo(settings.provider);
    const key = settings.apiKeysByProvider[settings.provider]?.trim() ?? '';
    const missingKey = info.requiresAPIKey && !key;

    viewState = {
      settings,
      originalText: target.text,
      normalizedText: norm.normalizedText,
      refinedText: norm.normalizedText,
      normalizerStats: norm.stats,
      viewMode: 'diff',
      editable: target.editable,
      isStreaming: false,
      errorMessage: null,
      missingAPIKey: missingKey,
      proofreadGuardNotice: false,
      showBreakdown: false,
      toastMessage: null,
      activeCustomInstruction: null
    };

    overlay.showPopover(viewState, target.anchorRect);

    if (settings.autoRunAI && !missingKey) {
      runAIRefinement();
    }
  }

  async function persistSettings(patch: Partial<ExtensionSettings>): Promise<void> {
    const next = await saveSettings(patch);
    if (viewState) {
      viewState.settings = next;
    }
  }

  const overlay = new OverlayController({
    onOpenFromBadge: () => {
      const liveTarget = captureCurrentContext();
      const target =
        liveTarget && liveTarget.editable ? liveTarget : lastBadgeTarget ?? liveTarget;
      if (target) {
        void openPopoverForTarget(target);
      }
    },
    onDismiss: () => {
      disconnectStream();
      overlay.hidePopover();
      viewState = null;
      activeTarget = null;
      scheduleBadgeEvaluation(80);
    },
    onOpenSettings: () => {
      void chrome.runtime.sendMessage({ type: 'OPEN_OPTIONS' });
    },
    onSelectTone: (tone: ToneMode) => {
      if (!viewState) return;
      const mods = viewState.settings.modifiers.filter((m) => m !== 'proofreadOnly');
      void persistSettings({ tone, modifiers: mods }).then(() => {
        runAIRefinement();
      });
    },
    onSelectPronoun: (pronoun: PronounLevel) => {
      if (!viewState) return;
      void persistSettings({ pronoun }).then(() => {
        runAIRefinement();
      });
    },
    onSelectTaarof: (taarof: TaarofLevel) => {
      if (!viewState) return;
      void persistSettings({ taarof }).then(() => {
        runAIRefinement();
      });
    },
    onToggleModifier: (mod: QuickModifier) => {
      if (!viewState) return;
      let mods = [...viewState.settings.modifiers];
      if (mods.includes(mod)) {
        mods = mods.filter((m) => m !== mod);
      } else if (mod === 'proofreadOnly') {
        mods = ['proofreadOnly'];
      } else {
        mods = mods.filter((m) => m !== 'proofreadOnly');
        mods.push(mod);
      }
      void persistSettings({ modifiers: mods }).then(() => {
        runAIRefinement();
      });
    },
    onSubmitCustomPrompt: (prompt: string) => {
      if (!viewState) return;
      viewState.activeCustomInstruction = prompt;
      void addRecentPrompt(prompt);
      runAIRefinement();
    },
    onClearCustomPrompt: () => {
      if (!viewState) return;
      viewState.activeCustomInstruction = null;
      runAIRefinement();
    },
    onRegenerate: () => {
      runAIRefinement();
    },
    onStopStreaming: () => {
      disconnectStream();
      if (viewState) {
        viewState.isStreaming = false;
        overlay.updatePopover(viewState);
      }
    },
    onCopy: () => {
      if (!viewState) return;
      const text = viewState.refinedText || viewState.normalizedText;
      const msg = getMessages(viewState.settings.language);
      void navigator.clipboard.writeText(text).then(() => {
        showTransientToast(msg.status.copied);
      });
    },
    onReplace: () => {
      if (!viewState || !activeTarget) return;
      const text = viewState.refinedText || viewState.normalizedText;
      const ok = replaceCapturedText(activeTarget, text);
      if (ok) {
        disconnectStream();
        overlay.hidePopover();
        viewState = null;
        activeTarget = null;
        lastBadgeTarget = null;
        scheduleBadgeEvaluation(120);
      } else {
        const msg = getMessages(viewState.settings.language);
        void navigator.clipboard.writeText(text).then(() => {
          showTransientToast(msg.status.copied);
        });
      }
    }
  });

  async function evaluateTypingBadge(): Promise<void> {
    if (overlay.isPopoverOpen()) return;
    const settings = await loadSettings();
    if (!settings.showFloatingBadge || isHostDisabled(settings, window.location.hostname)) {
      lastBadgeTarget = null;
      overlay.hideBadge();
      return;
    }

    const target = detectActiveTypingContext();
    if (!target || !containsPersian(target.text)) {
      lastBadgeTarget = null;
      overlay.hideBadge();
      return;
    }

    lastBadgeTarget = target;
    const norm = normalizePersian(target.text, settings.normalizerOptions);
    const fixCount = totalNormalizerFixes(norm.stats);
    overlay.showBadge(target.anchorRect, fixCount, settings.language, settings.theme);
  }

  function scheduleBadgeEvaluation(delayMs = 180): void {
    if (focusOutTimer !== null) {
      window.clearTimeout(focusOutTimer);
      focusOutTimer = null;
    }
    if (detectTimer !== null) window.clearTimeout(detectTimer);
    detectTimer = window.setTimeout(() => {
      void evaluateTypingBadge();
    }, delayMs);
  }

  document.addEventListener('selectionchange', () => scheduleBadgeEvaluation(180), true);
  document.addEventListener('input', () => scheduleBadgeEvaluation(120), true);
  document.addEventListener('keyup', () => scheduleBadgeEvaluation(140), true);
  document.addEventListener('paste', () => scheduleBadgeEvaluation(80), true);
  document.addEventListener('mouseup', () => scheduleBadgeEvaluation(160), true);
  document.addEventListener('focusin', () => scheduleBadgeEvaluation(80), true);
  document.addEventListener(
    'focusout',
    () => {
      if (overlay.isPopoverOpen()) return;
      if (focusOutTimer !== null) window.clearTimeout(focusOutTimer);
      focusOutTimer = window.setTimeout(() => {
        focusOutTimer = null;
        const target = detectActiveTypingContext();
        if (!target || !containsPersian(target.text)) {
          lastBadgeTarget = null;
          overlay.hideBadge();
        }
      }, 180);
    },
    true
  );

  window.addEventListener('scroll', () => scheduleBadgeEvaluation(80), true);
  window.addEventListener('resize', () => scheduleBadgeEvaluation(100), true);

  if (typeof chrome !== 'undefined' && chrome.storage?.onChanged) {
    chrome.storage.onChanged.addListener((changes, areaName) => {
      if (areaName !== 'local' || !changes.viramatn_settings_v1) return;
      void loadSettings().then((nextSettings) => {
        if (viewState) {
          viewState.settings = nextSettings;
          const info = getProviderInfo(nextSettings.provider);
          const key = nextSettings.apiKeysByProvider[nextSettings.provider]?.trim() ?? '';
          viewState.missingAPIKey = info.requiresAPIKey && !key;
          overlay.updatePopover(viewState);
        } else {
          void evaluateTypingBadge();
        }
      });
    });
  }

  window.addEventListener(
    'keydown',
    (e: KeyboardEvent) => {
      if (!overlay.isPopoverOpen() || !viewState) return;

      if (e.key === 'Escape') {
        e.preventDefault();
        disconnectStream();
        overlay.hidePopover();
        viewState = null;
        activeTarget = null;
        return;
      }

      if ((e.metaKey || e.ctrlKey) && e.key === 'Enter') {
        e.preventDefault();
        if (viewState.editable && activeTarget) {
          const text = viewState.refinedText || viewState.normalizedText;
          if (replaceCapturedText(activeTarget, text)) {
            disconnectStream();
            overlay.hidePopover();
            viewState = null;
            activeTarget = null;
            lastBadgeTarget = null;
          }
        }
        return;
      }

      if (e.altKey && !e.metaKey && !e.ctrlKey) {
        if (e.key >= '1' && e.key <= '4') {
          e.preventDefault();
          const tone = TONE_MODES[Number(e.key) - 1];
          if (tone) {
            const mods = viewState.settings.modifiers.filter((m) => m !== 'proofreadOnly');
            void persistSettings({ tone, modifiers: mods }).then(() => runAIRefinement());
          }
        } else if (e.key.toLowerCase() === 'r') {
          e.preventDefault();
          runAIRefinement();
        } else if (e.key.toLowerCase() === 'l') {
          e.preventDefault();
          overlay.focusPromptBar();
        }
      }
    },
    true
  );

  chrome.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
    if (msg?.type === 'VIRAMATN_OPEN_OVERLAY') {
      const target = captureCurrentContext(String(msg.selectionText ?? ''));
      if (target) {
        void openPopoverForTarget(target);
        sendResponse({ ok: true });
      } else {
        sendResponse({ ok: false, reason: 'no_text' });
      }
      return false;
    }
    return false;
  });

  // Evaluate immediately in case user already has text focused when injected
  scheduleBadgeEvaluation(120);
}
