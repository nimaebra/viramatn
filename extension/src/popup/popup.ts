import {
  diffText,
  getMessages,
  getProviderInfo,
  isolateEmbeddedLTR,
  normalizerBadge,
  normalizePersian,
  providerDisplayName,
  TONE_MODES,
  totalNormalizerFixes,
  type AppLanguage,
  type ExtensionSettings,
  type LLMProviderKind,
  type ToneMode
} from '../../../packages/core/src/index.ts';
import { loadSettings, resolveThemeAttribute, saveSettings } from '../shared/storage.ts';

const root = document.getElementById('app')!;

let settings: ExtensionSettings;
let currentHost = '';
let activeTabId: number | null = null;
let draftText = '';
let refinedText = '';
let isStreaming = false;
let errorMsg: string | null = null;
let toastMsg: string | null = null;
let streamPort: chrome.runtime.Port | null = null;

function currentOutput(): string {
  if (refinedText) return refinedText;
  return normalizePersian(draftText, settings.normalizerOptions).normalizedText;
}

function syncActionButtons(): void {
  const hasDraft = draftText.trim().length > 0;
  const hasOutput = currentOutput().trim().length > 0;

  const normBtn = document.getElementById('popup-norm-btn') as HTMLButtonElement | null;
  if (normBtn) normBtn.disabled = !hasDraft;

  const aiBtn = document.getElementById('popup-ai-btn') as HTMLButtonElement | null;
  if (aiBtn) aiBtn.disabled = isStreaming || !hasDraft;

  const copyBtn = document.getElementById('popup-copy-btn') as HTMLButtonElement | null;
  if (copyBtn) copyBtn.disabled = !hasOutput;
}

function applyDocumentSettings(): void {
  const themeAttr = resolveThemeAttribute(settings.theme);
  if (themeAttr) {
    document.documentElement.setAttribute('data-theme', themeAttr);
  } else {
    document.documentElement.removeAttribute('data-theme');
  }
  document.documentElement.lang = settings.language;
  document.documentElement.dir = settings.language === 'fa' ? 'rtl' : 'ltr';
}

function disconnectStream(): void {
  if (streamPort) {
    try {
      streamPort.postMessage({ type: 'cancel' });
      streamPort.disconnect();
    } catch {
      // ignore
    }
    streamPort = null;
  }
}

function runRefine(): void {
  const norm = normalizePersian(draftText, settings.normalizerOptions);
  const input = norm.normalizedText;
  if (!input.trim()) return;

  const info = getProviderInfo(settings.provider);
  const key = settings.apiKeysByProvider[settings.provider]?.trim() ?? '';
  if (info.requiresAPIKey && !key) {
    errorMsg = getMessages(settings.language).status.missingKeyBanner.replace(
      '{provider}',
      providerDisplayName(settings.provider, settings.language)
    );
    render();
    return;
  }

  disconnectStream();
  isStreaming = true;
  errorMsg = null;
  refinedText = '';
  render();

  const port = chrome.runtime.connect({ name: 'viramatn-stream' });
  streamPort = port;
  const requestId = `popup-${Date.now()}`;

  port.onMessage.addListener((msg: {
    type: string;
    requestId?: string;
    delta?: string;
    text?: string;
    error?: string;
  }) => {
    if (msg.requestId !== requestId) return;
    if (msg.type === 'delta' && msg.delta) {
      refinedText += msg.delta;
      updatePreviewOnly();
      syncActionButtons();
    } else if (msg.type === 'done') {
      isStreaming = false;
      refinedText = (msg.text ?? refinedText).trim() || input;
      disconnectStream();
      render();
    } else if (msg.type === 'error') {
      isStreaming = false;
      errorMsg = msg.error ?? 'Error';
      disconnectStream();
      render();
    }
  });

  port.postMessage({
    type: 'start',
    requestId,
    provider: settings.provider,
    request: {
      text: input,
      tone: settings.tone,
      pronoun: settings.pronoun,
      taarof: settings.taarof,
      modifiers: settings.modifiers
    }
  });
}

function updatePreviewOnly(): void {
  const box = document.getElementById('popup-preview');
  if (!box) return;
  const target = currentOutput();
  box.replaceChildren();
  for (const seg of diffText(draftText, target)) {
    const span = document.createElement('span');
    if (seg.operation === 'delete') span.className = 'diff-del';
    if (seg.operation === 'insert') span.className = 'diff-ins';
    span.textContent = isolateEmbeddedLTR(seg.text);
    box.appendChild(span);
  }
}

function createBrandMarkSvg(size = 15): SVGSVGElement {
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

function shortProviderLabel(provider: LLMProviderKind, lang: AppLanguage): string {
  switch (provider) {
    case 'gemini':
      return 'Gemini';
    case 'groq':
      return 'Groq';
    case 'openRouter':
      return 'OpenRouter';
    case 'deepSeek':
      return 'DeepSeek';
    case 'ollama':
      return 'Ollama';
    case 'custom':
      return lang === 'fa' ? 'سفارشی' : 'Custom';
  }
}

function render(): void {
  applyDocumentSettings();
  const lang = settings.language;
  const msg = getMessages(lang);
  const norm = normalizePersian(draftText, settings.normalizerOptions);
  const fixCount = totalNormalizerFixes(norm.stats);

  const existingTextarea = document.getElementById('popup-input') as HTMLTextAreaElement | null;
  const hadFocus = document.activeElement === existingTextarea;
  const selStart = existingTextarea?.selectionStart ?? draftText.length;
  const selEnd = existingTextarea?.selectionEnd ?? draftText.length;

  root.replaceChildren();

  // Header
  const header = document.createElement('div');
  header.className = 'row popup-header';

  const brand = document.createElement('div');
  brand.className = 'brand-row';
  const mark = document.createElement('div');
  mark.className = 'brand-mark';
  mark.appendChild(createBrandMarkSvg(15));
  const titles = document.createElement('div');
  titles.className = 'brand-titles';
  const t1 = document.createElement('div');
  t1.className = 'brand-title';
  t1.textContent = msg.appName;
  const t2 = document.createElement('div');
  t2.className = 'brand-sub';
  t2.textContent = msg.subtitle;
  titles.appendChild(t1);
  titles.appendChild(t2);
  brand.appendChild(mark);
  brand.appendChild(titles);
  header.appendChild(brand);

  const sp = document.createElement('div');
  sp.className = 'spacer';
  header.appendChild(sp);

  // Provider readiness pill
  const info = getProviderInfo(settings.provider);
  const apiKey = settings.apiKeysByProvider[settings.provider]?.trim() ?? '';
  const isProviderReady = !info.requiresAPIKey || apiKey.length > 0;
  const activeModel = settings.modelsByProvider[settings.provider] || info.defaultModel;

  const readyBtn = document.createElement('button');
  readyBtn.type = 'button';
  readyBtn.id = 'popup-provider-pill';
  readyBtn.className = `pill ${isProviderReady ? 'has-fixes' : ''}`;
  readyBtn.style.cursor = 'pointer';
  readyBtn.title = `${providerDisplayName(settings.provider, lang)} — ${activeModel}`;

  const readyDot = document.createElement('span');
  readyDot.className = 'pill-dot';
  readyDot.style.background = isProviderReady ? 'var(--vira-success-emerald)' : 'var(--vira-warning-amber)';
  readyBtn.appendChild(readyDot);

  const readyLabel = document.createElement('span');
  readyLabel.className = 'pill-label';
  readyLabel.textContent = isProviderReady
    ? shortProviderLabel(settings.provider, lang)
    : lang === 'fa'
      ? 'کلید API'
      : 'API key';
  readyBtn.appendChild(readyLabel);
  readyBtn.addEventListener('click', () => {
    void chrome.runtime.openOptionsPage();
  });
  header.appendChild(readyBtn);

  const settingsBtn = document.createElement('button');
  settingsBtn.type = 'button';
  settingsBtn.className = 'btn';
  settingsBtn.textContent = msg.actions.openSettings;
  settingsBtn.addEventListener('click', () => {
    void chrome.runtime.openOptionsPage();
  });
  header.appendChild(settingsBtn);
  root.appendChild(header);

  // Active-page trigger button on http/https tabs
  if (currentHost && activeTabId !== null) {
    const pageTriggerBtn = document.createElement('button');
    pageTriggerBtn.type = 'button';
    pageTriggerBtn.id = 'popup-trigger-page-btn';
    pageTriggerBtn.className = 'btn btn-primary';
    pageTriggerBtn.style.width = '100%';
    pageTriggerBtn.textContent =
      lang === 'fa' ? 'ویرایش فیلد فعال در صفحه' : 'Edit active field on page';
    pageTriggerBtn.addEventListener('click', () => {
      chrome.runtime.sendMessage(
        { type: 'VIRAMATN_TRIGGER_ACTIVE_TAB', tabId: activeTabId },
        (res: { ok?: boolean } | undefined) => {
          if (res?.ok) {
            window.close();
          } else {
            errorMsg =
              lang === 'fa'
                ? 'ابتدا روی یک کادر متنی در صفحه کلیک کنید یا متنی را انتخاب کنید.'
                : 'Focus a text field or select text on the page first.';
            render();
          }
        }
      );
    });
    root.appendChild(pageTriggerBtn);
  }

  // Scratchpad Card
  const card = document.createElement('div');
  card.className = 'card';

  const topRow = document.createElement('div');
  topRow.className = 'row';
  const pill = document.createElement('span');
  pill.id = 'popup-norm-pill';
  pill.className = `pill ${fixCount > 0 ? 'has-fixes' : ''}`;
  pill.textContent = draftText.trim() ? normalizerBadge(norm.stats, lang) : msg.noFixes;
  topRow.appendChild(pill);

  const sp2 = document.createElement('div');
  sp2.className = 'spacer';
  topRow.appendChild(sp2);

  const clearBtn = document.createElement('button');
  clearBtn.type = 'button';
  clearBtn.className = 'btn';
  clearBtn.textContent = msg.actions.clear;
  clearBtn.addEventListener('click', () => {
    draftText = '';
    refinedText = '';
    errorMsg = null;
    render();
  });
  topRow.appendChild(clearBtn);
  card.appendChild(topRow);

  const textarea = document.createElement('textarea');
  textarea.id = 'popup-input';
  textarea.className = 'textarea';
  textarea.placeholder = msg.scratchpadHint;
  textarea.value = draftText;
  textarea.addEventListener('input', () => {
    draftText = textarea.value;
    refinedText = '';
    errorMsg = null;
    const updatedNorm = normalizePersian(draftText, settings.normalizerOptions);
    const updatedFixes = totalNormalizerFixes(updatedNorm.stats);
    const pillEl = document.getElementById('popup-norm-pill');
    if (pillEl) {
      pillEl.className = `pill ${updatedFixes > 0 ? 'has-fixes' : ''}`;
      pillEl.textContent = draftText.trim()
        ? normalizerBadge(updatedNorm.stats, lang)
        : msg.noFixes;
    }
    updatePreviewOnly();
    syncActionButtons();
  });
  card.appendChild(textarea);

  // Tone selector
  const tones = document.createElement('div');
  tones.className = 'tones-grid';
  for (const tone of TONE_MODES) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = `tone-btn ${settings.tone === tone ? 'active' : ''}`;
    b.textContent = msg.tones[tone];
    b.addEventListener('click', async () => {
      settings = await saveSettings({ tone: tone as ToneMode });
      render();
    });
    tones.appendChild(b);
  }
  card.appendChild(tones);

  // Preview Box
  const preview = document.createElement('div');
  preview.id = 'popup-preview';
  preview.className = 'output-preview';
  card.appendChild(preview);

  if (errorMsg) {
    const err = document.createElement('div');
    err.className = 'status-err';
    err.textContent = errorMsg;
    card.appendChild(err);
  }

  // Action buttons
  const actions = document.createElement('div');
  actions.className = 'row';

  const normOnlyBtn = document.createElement('button');
  normOnlyBtn.id = 'popup-norm-btn';
  normOnlyBtn.type = 'button';
  normOnlyBtn.className = 'btn';
  normOnlyBtn.textContent = msg.actions.normalizeOnly;
  normOnlyBtn.addEventListener('click', () => {
    const res = normalizePersian(draftText, settings.normalizerOptions);
    refinedText = res.normalizedText;
    render();
  });
  actions.appendChild(normOnlyBtn);

  const aiBtn = document.createElement('button');
  aiBtn.id = 'popup-ai-btn';
  aiBtn.type = 'button';
  aiBtn.className = 'btn btn-primary';
  aiBtn.textContent = isStreaming ? msg.status.streaming : msg.actions.refineWithAI;
  aiBtn.addEventListener('click', () => runRefine());
  actions.appendChild(aiBtn);

  const sp3 = document.createElement('div');
  sp3.className = 'spacer';
  actions.appendChild(sp3);

  const copyBtn = document.createElement('button');
  copyBtn.id = 'popup-copy-btn';
  copyBtn.type = 'button';
  copyBtn.className = 'btn';
  copyBtn.textContent = msg.actions.copy;
  copyBtn.addEventListener('click', () => {
    const output = currentOutput();
    if (!output.trim()) return;
    void navigator.clipboard.writeText(output).then(() => {
      toastMsg = msg.status.copied;
      render();
      window.setTimeout(() => {
        toastMsg = null;
        render();
      }, 1500);
    });
  });
  actions.appendChild(copyBtn);
  card.appendChild(actions);

  if (toastMsg) {
    const toast = document.createElement('div');
    toast.className = 'status-ok';
    toast.textContent = toastMsg;
    card.appendChild(toast);
  }

  root.appendChild(card);

  // Current site toggle + shortcut hint
  if (currentHost) {
    const siteCard = document.createElement('div');
    siteCard.className = 'card';
    const check = document.createElement('label');
    check.className = 'check-row';
    const cb = document.createElement('input');
    cb.type = 'checkbox';
    const isDisabled = settings.disabledHosts.some(
      (h) => h.toLowerCase() === currentHost.toLowerCase()
    );
    cb.checked = !isDisabled;
    cb.addEventListener('change', async () => {
      const nextHosts = cb.checked
        ? settings.disabledHosts.filter((h) => h.toLowerCase() !== currentHost.toLowerCase())
        : [...settings.disabledHosts, currentHost];
      settings = await saveSettings({ disabledHosts: nextHosts });
      render();
    });
    const span = document.createElement('span');
    span.textContent = `${msg.extension.enableOnSite} (${currentHost})`;
    check.appendChild(cb);
    check.appendChild(span);
    siteCard.appendChild(check);
    root.appendChild(siteCard);
  }

  const hint = document.createElement('div');
  hint.className = 'note-box';
  hint.textContent = msg.extension.shortcutHint;
  root.appendChild(hint);

  updatePreviewOnly();
  syncActionButtons();

  if (hadFocus) {
    const nextTextarea = document.getElementById('popup-input') as HTMLTextAreaElement | null;
    if (nextTextarea) {
      nextTextarea.focus();
      nextTextarea.setSelectionRange(selStart, selEnd);
    }
  }
}

async function init(): Promise<void> {
  settings = await loadSettings();
  try {
    const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
    if (tab?.id !== undefined) {
      activeTabId = tab.id;
    }
    if (tab?.url) {
      const url = new URL(tab.url);
      if (url.protocol === 'http:' || url.protocol === 'https:') {
        currentHost = url.hostname;
      }
    }
  } catch {
    // ignore
  }
  render();
}

void init();
