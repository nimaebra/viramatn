import {
  getMessages,
  getProviderInfo,
  SHARED_PROVIDERS,
  type AppLanguage,
  type DigitConversionMode,
  type ExtensionSettings,
  type LLMProviderKind,
  type ThemeMode
} from '../../../packages/core/src/index.ts';
import { loadSettings, resolveThemeAttribute, saveSettings } from '../shared/storage.ts';

type SettingsTab = 'general' | 'ai' | 'normalizer' | 'sites';

const root = document.getElementById('app')!;
let settings: ExtensionSettings;
let activeTab: SettingsTab = 'ai';
let testStatus: { ok: boolean; text: string } | null = null;
let ollamaModels: string[] = [];
let savedBanner = false;
let saveDebounceTimer: number | null = null;

function flashSavedIndicator(): void {
  savedBanner = true;
  const el = document.getElementById('saved-indicator');
  if (el && settings) {
    el.textContent = getMessages(settings.language).extension.savedToast;
  }
  window.setTimeout(() => {
    savedBanner = false;
    const target = document.getElementById('saved-indicator');
    if (target) target.textContent = '';
  }, 1500);
}

function scheduleBackgroundSave(patch: Partial<ExtensionSettings>): void {
  if (saveDebounceTimer !== null) {
    window.clearTimeout(saveDebounceTimer);
  }
  saveDebounceTimer = window.setTimeout(() => {
    saveDebounceTimer = null;
    void saveSettings(patch).then((next) => {
      settings = next;
      flashSavedIndicator();
    });
  }, 250);
}

async function flushPendingInputs(
  provider: LLMProviderKind,
  keyInput: HTMLInputElement | null,
  customModelInput: HTMLInputElement | null,
  urlInput: HTMLInputElement | null
): Promise<void> {
  if (saveDebounceTimer !== null) {
    window.clearTimeout(saveDebounceTimer);
    saveDebounceTimer = null;
  }
  const info = getProviderInfo(provider);
  const patch: Partial<ExtensionSettings> = {};
  if (keyInput) {
    patch.apiKeysByProvider = {
      ...settings.apiKeysByProvider,
      [provider]: keyInput.value.trim()
    };
  }
  if (customModelInput) {
    patch.modelsByProvider = {
      ...settings.modelsByProvider,
      [provider]: customModelInput.value.trim() || info.defaultModel
    };
  }
  if (urlInput) {
    patch.customBaseUrls = {
      ...settings.customBaseUrls,
      [provider]: urlInput.value.trim() || info.defaultBaseURL
    };
  }
  settings = await saveSettings(patch);
  flashSavedIndicator();
}

function applyDocSettings(): void {
  const themeAttr = resolveThemeAttribute(settings.theme);
  if (themeAttr) {
    document.documentElement.setAttribute('data-theme', themeAttr);
  } else {
    document.documentElement.removeAttribute('data-theme');
  }
  document.documentElement.lang = settings.language;
  document.documentElement.dir = settings.language === 'fa' ? 'rtl' : 'ltr';
}

async function updateAndFlash(patch: Partial<ExtensionSettings>): Promise<void> {
  settings = await saveSettings(patch);
  savedBanner = true;
  render();
  window.setTimeout(() => {
    savedBanner = false;
    const el = document.getElementById('saved-indicator');
    if (el) el.textContent = '';
  }, 1500);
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

function render(): void {
  applyDocSettings();
  const lang = settings.language;
  const msg = getMessages(lang);
  root.replaceChildren();

  // Header
  const header = document.createElement('div');
  header.className = 'row';
  const brand = document.createElement('div');
  brand.className = 'brand-row';
  const mark = document.createElement('div');
  mark.className = 'brand-mark';
  mark.appendChild(createBrandMarkSvg(15));
  const titles = document.createElement('div');
  const h1 = document.createElement('div');
  h1.className = 'brand-title';
  h1.textContent = `${msg.appName} — ${msg.actions.openSettings}`;
  const sub = document.createElement('div');
  sub.className = 'brand-sub';
  sub.textContent = msg.subtitle;
  titles.appendChild(h1);
  titles.appendChild(sub);
  brand.appendChild(mark);
  brand.appendChild(titles);
  header.appendChild(brand);

  const sp = document.createElement('div');
  sp.className = 'spacer';
  header.appendChild(sp);

  const savedEl = document.createElement('span');
  savedEl.id = 'saved-indicator';
  savedEl.className = 'status-ok';
  savedEl.textContent = savedBanner ? msg.extension.savedToast : '';
  header.appendChild(savedEl);
  root.appendChild(header);

  // Tabs
  const tabs = document.createElement('div');
  tabs.className = 'tabs';
  const tabDefs: Array<[SettingsTab, string]> = [
    ['general', msg.extension.generalTab],
    ['ai', msg.extension.aiTab],
    ['normalizer', msg.extension.normalizerTab],
    ['sites', msg.extension.sitesTab]
  ];
  for (const [id, label] of tabDefs) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = `tab-btn ${activeTab === id ? 'active' : ''}`;
    btn.textContent = label;
    btn.addEventListener('click', () => {
      activeTab = id;
      render();
    });
    tabs.appendChild(btn);
  }
  root.appendChild(tabs);

  // Tab Body
  if (activeTab === 'general') {
    root.appendChild(renderGeneralTab());
  } else if (activeTab === 'ai') {
    root.appendChild(renderAITab());
  } else if (activeTab === 'normalizer') {
    root.appendChild(renderNormalizerTab());
  } else {
    root.appendChild(renderSitesTab());
  }
}

function renderGeneralTab(): HTMLElement {
  const msg = getMessages(settings.language);
  const card = document.createElement('div');
  card.className = 'card';

  // Language
  const langField = document.createElement('div');
  langField.className = 'field';
  const langLabel = document.createElement('label');
  langLabel.className = 'field-label';
  langLabel.textContent = msg.extension.languageLabel;
  const langSelect = document.createElement('select');
  langSelect.className = 'select';
  for (const [val, text] of [
    ['fa', 'فارسی'],
    ['en', 'English']
  ]) {
    const opt = document.createElement('option');
    opt.value = val;
    opt.textContent = text;
    opt.selected = settings.language === val;
    langSelect.appendChild(opt);
  }
  langSelect.addEventListener('change', () => {
    void updateAndFlash({ language: langSelect.value as AppLanguage });
  });
  langField.appendChild(langLabel);
  langField.appendChild(langSelect);
  card.appendChild(langField);

  // Theme
  const themeField = document.createElement('div');
  themeField.className = 'field';
  const themeLabel = document.createElement('label');
  themeLabel.className = 'field-label';
  themeLabel.textContent = msg.extension.themeLabel;
  const themeSelect = document.createElement('select');
  themeSelect.className = 'select';
  for (const [val, text] of [
    ['system', msg.extension.themeSystem],
    ['light', msg.extension.themeLight],
    ['dark', msg.extension.themeDark]
  ]) {
    const opt = document.createElement('option');
    opt.value = val;
    opt.textContent = text;
    opt.selected = settings.theme === val;
    themeSelect.appendChild(opt);
  }
  themeSelect.addEventListener('change', () => {
    void updateAndFlash({ theme: themeSelect.value as ThemeMode });
  });
  themeField.appendChild(themeLabel);
  themeField.appendChild(themeSelect);
  card.appendChild(themeField);

  // Floating Badge checkbox
  const badgeRow = document.createElement('label');
  badgeRow.className = 'check-row';
  const badgeCb = document.createElement('input');
  badgeCb.type = 'checkbox';
  badgeCb.checked = settings.showFloatingBadge;
  badgeCb.addEventListener('change', () => {
    void updateAndFlash({ showFloatingBadge: badgeCb.checked });
  });
  const badgeSpan = document.createElement('span');
  badgeSpan.textContent = msg.extension.showBadgeLabel;
  badgeRow.appendChild(badgeCb);
  badgeRow.appendChild(badgeSpan);
  card.appendChild(badgeRow);

  // Auto-run AI checkbox
  const aiRow = document.createElement('label');
  aiRow.className = 'check-row';
  const aiCb = document.createElement('input');
  aiCb.type = 'checkbox';
  aiCb.checked = settings.autoRunAI;
  aiCb.addEventListener('change', () => {
    void updateAndFlash({ autoRunAI: aiCb.checked });
  });
  const aiSpan = document.createElement('span');
  aiSpan.textContent = msg.extension.autoRunAILabel;
  aiRow.appendChild(aiCb);
  aiRow.appendChild(aiSpan);
  card.appendChild(aiRow);

  const hint = document.createElement('div');
  hint.className = 'note-box';
  hint.textContent = msg.extension.shortcutHint;
  card.appendChild(hint);

  const versionRow = document.createElement('div');
  versionRow.className = 'row';
  versionRow.style.marginTop = '4px';
  versionRow.style.fontSize = '11.5px';
  versionRow.style.color = 'var(--vira-web-text-secondary)';
  const manifestVersion = chrome?.runtime?.getManifest?.().version ?? '1.0.0';
  const verText = document.createElement('span');
  verText.textContent =
    settings.language === 'fa'
      ? `نسخهٔ افزونه: v${manifestVersion}`
      : `Extension version: v${manifestVersion}`;
  const sp = document.createElement('div');
  sp.className = 'spacer';
  const releasesLink = document.createElement('a');
  releasesLink.href = 'https://github.com/nimaebra/viramatn/releases/latest';
  releasesLink.target = '_blank';
  releasesLink.rel = 'noopener noreferrer';
  releasesLink.style.color = 'var(--vira-brand-primary)';
  releasesLink.style.textDecoration = 'none';
  releasesLink.textContent =
    settings.language === 'fa'
      ? 'بررسی نسخه‌های جدید در GitHub ↗'
      : 'Check GitHub Releases ↗';
  versionRow.appendChild(verText);
  versionRow.appendChild(sp);
  versionRow.appendChild(releasesLink);
  card.appendChild(versionRow);

  return card;
}

function renderAITab(): HTMLElement {
  const lang = settings.language;
  const msg = getMessages(lang);
  const provider = settings.provider;
  const info = getProviderInfo(provider);
  const card = document.createElement('div');
  card.className = 'card';

  // Provider 2x3 Card Grid
  const provField = document.createElement('div');
  provField.className = 'field';
  const provLabel = document.createElement('label');
  provLabel.className = 'field-label';
  provLabel.textContent = msg.extension.providerLabel;
  const provGrid = document.createElement('div');
  provGrid.className = 'provider-grid';
  for (const p of SHARED_PROVIDERS) {
    const isSelected = p.id === provider;
    const hasKey = (settings.apiKeysByProvider[p.id as LLMProviderKind] ?? '').trim().length > 0;
    const provBtn = document.createElement('button');
    provBtn.type = 'button';
    provBtn.className = `provider-card ${isSelected ? 'active' : ''}`;

    const top = document.createElement('div');
    top.className = 'provider-card-top';
    const nameEl = document.createElement('span');
    nameEl.className = 'provider-card-name';
    nameEl.textContent = lang === 'fa' ? p.displayNameFa : p.displayNameEn;
    top.appendChild(nameEl);

    if (p.id === 'ollama') {
      const tag = document.createElement('span');
      tag.className = 'provider-card-tag';
      tag.textContent = lang === 'fa' ? 'آفلاین' : 'Local';
      top.appendChild(tag);
    } else if (hasKey) {
      const dot = document.createElement('span');
      dot.className = 'provider-card-dot';
      top.appendChild(dot);
    }

    provBtn.appendChild(top);
    provBtn.addEventListener('click', () => {
      testStatus = null;
      void updateAndFlash({ provider: p.id as LLMProviderKind });
    });
    provGrid.appendChild(provBtn);
  }
  provField.appendChild(provLabel);
  provField.appendChild(provGrid);
  card.appendChild(provField);

  // API Key
  let keyInputEl: HTMLInputElement | null = null;
  if (info.requiresAPIKey || provider === 'custom') {
    const keyField = document.createElement('div');
    keyField.className = 'field';
    const keyLabelRow = document.createElement('div');
    keyLabelRow.className = 'row';
    const keyLabel = document.createElement('label');
    keyLabel.className = 'field-label';
    keyLabel.textContent = msg.extension.apiKeyLabel;
    keyLabelRow.appendChild(keyLabel);

    if (info.apiKeyHelpURL) {
      const sp = document.createElement('div');
      sp.className = 'spacer';
      keyLabelRow.appendChild(sp);
      const helpLink = document.createElement('a');
      helpLink.href = info.apiKeyHelpURL;
      helpLink.target = '_blank';
      helpLink.rel = 'noopener noreferrer';
      helpLink.textContent = info.apiKeyHelpURL.replace('https://', '');
      helpLink.style.fontSize = '11px';
      helpLink.style.color = 'var(--vira-brand-primary)';
      keyLabelRow.appendChild(helpLink);
    }

    const keyInput = document.createElement('input');
    keyInputEl = keyInput;
    keyInput.type = 'password';
    keyInput.className = 'input';
    keyInput.dir = 'ltr';
    keyInput.placeholder = msg.extension.apiKeyPlaceholder;
    keyInput.value = settings.apiKeysByProvider[provider] ?? '';
    keyInput.addEventListener('input', () => {
      const apiKeysByProvider = {
        ...settings.apiKeysByProvider,
        [provider]: keyInput.value.trim()
      };
      settings = { ...settings, apiKeysByProvider };
      scheduleBackgroundSave({ apiKeysByProvider });
    });
    keyInput.addEventListener('change', () => {
      void flushPendingInputs(provider, keyInputEl, customModelInput, urlInputEl);
    });

    keyField.appendChild(keyLabelRow);
    keyField.appendChild(keyInput);
    card.appendChild(keyField);
  }

  // Model
  const modelField = document.createElement('div');
  modelField.className = 'field';
  const modelLabel = document.createElement('label');
  modelLabel.className = 'field-label';
  modelLabel.textContent = msg.extension.modelLabel;

  const modelChoices = Array.from(
    new Set([
      ...(provider === 'ollama' ? ollamaModels : []),
      ...info.recommendedModels,
      settings.modelsByProvider[provider] || info.defaultModel
    ])
  ).filter(Boolean);

  const modelSelect = document.createElement('select');
  modelSelect.className = 'select';
  for (const m of modelChoices) {
    const opt = document.createElement('option');
    opt.value = m;
    opt.textContent = m;
    opt.selected = (settings.modelsByProvider[provider] || info.defaultModel) === m;
    modelSelect.appendChild(opt);
  }
  modelSelect.addEventListener('change', () => {
    void updateAndFlash({
      modelsByProvider: {
        ...settings.modelsByProvider,
        [provider]: modelSelect.value
      }
    });
  });

  const customModelInput = document.createElement('input');
  customModelInput.type = 'text';
  customModelInput.className = 'input';
  customModelInput.dir = 'ltr';
  customModelInput.placeholder = msg.extension.customModelPlaceholder;
  customModelInput.value = settings.modelsByProvider[provider] || info.defaultModel;
  customModelInput.addEventListener('input', () => {
    const val = customModelInput.value.trim() || info.defaultModel;
    const modelsByProvider = {
      ...settings.modelsByProvider,
      [provider]: val
    };
    settings = { ...settings, modelsByProvider };
    scheduleBackgroundSave({ modelsByProvider });
  });
  customModelInput.addEventListener('change', () => {
    void flushPendingInputs(provider, keyInputEl, customModelInput, urlInputEl);
  });

  modelField.appendChild(modelLabel);
  modelField.appendChild(modelSelect);
  modelField.appendChild(customModelInput);
  card.appendChild(modelField);

  // Base URL (Ollama / Custom)
  let urlInputEl: HTMLInputElement | null = null;
  if (info.supportsCustomBaseURL) {
    const urlField = document.createElement('div');
    urlField.className = 'field';
    const urlLabel = document.createElement('label');
    urlLabel.className = 'field-label';
    urlLabel.textContent = msg.extension.baseUrlLabel;
    const urlInput = document.createElement('input');
    urlInputEl = urlInput;
    urlInput.type = 'url';
    urlInput.className = 'input';
    urlInput.dir = 'ltr';
    urlInput.value = settings.customBaseUrls[provider] || info.defaultBaseURL;
    urlInput.addEventListener('input', () => {
      const customBaseUrls = {
        ...settings.customBaseUrls,
        [provider]: urlInput.value.trim() || info.defaultBaseURL
      };
      settings = { ...settings, customBaseUrls };
      scheduleBackgroundSave({ customBaseUrls });
    });
    urlInput.addEventListener('change', () => {
      void flushPendingInputs(provider, keyInputEl, customModelInput, urlInputEl);
    });
    urlField.appendChild(urlLabel);
    urlField.appendChild(urlInput);
    card.appendChild(urlField);
  }

  // Test + Ollama Fetch buttons
  const actionRow = document.createElement('div');
  actionRow.className = 'row';

  const testBtn = document.createElement('button');
  testBtn.type = 'button';
  testBtn.className = 'btn btn-primary';
  testBtn.textContent = msg.actions.testConnection;
  testBtn.addEventListener('click', () => {
    testStatus = null;
    testBtn.disabled = true;
    void flushPendingInputs(provider, keyInputEl, customModelInput, urlInputEl).then(() => {
      const config = {
        provider,
        baseURL: settings.customBaseUrls[provider] || info.defaultBaseURL,
        model: settings.modelsByProvider[provider] || info.defaultModel
      };
      const apiKey = settings.apiKeysByProvider[provider] ?? '';
      chrome.runtime.sendMessage(
        { type: 'TEST_CONNECTION', config, apiKey },
        (res: { ok: boolean; reply?: string; error?: string } | undefined) => {
          testBtn.disabled = false;
          if (res?.ok) {
            testStatus = { ok: true, text: `${msg.extension.connectionOk} (${res.reply ?? 'OK'})` };
          } else {
            testStatus = { ok: false, text: res?.error ?? 'Connection failed' };
          }
          render();
        }
      );
    });
  });
  actionRow.appendChild(testBtn);

  if (provider === 'ollama') {
    const fetchBtn = document.createElement('button');
    fetchBtn.type = 'button';
    fetchBtn.className = 'btn';
    fetchBtn.textContent = msg.actions.fetchOllamaModels;
    fetchBtn.addEventListener('click', () => {
      fetchBtn.disabled = true;
      void flushPendingInputs(provider, keyInputEl, customModelInput, urlInputEl).then(() => {
        const baseURL = settings.customBaseUrls.ollama || info.defaultBaseURL;
        chrome.runtime.sendMessage(
          { type: 'FETCH_OLLAMA_MODELS', baseURL },
          (res: { ok: boolean; models?: string[]; error?: string } | undefined) => {
            fetchBtn.disabled = false;
            if (res?.ok && Array.isArray(res.models)) {
              ollamaModels = res.models;
              if (res.models.length > 0 && !res.models.includes(settings.modelsByProvider.ollama)) {
                void updateAndFlash({
                  modelsByProvider: {
                    ...settings.modelsByProvider,
                    ollama: res.models[0]
                  }
                });
              }
              testStatus = { ok: true, text: `Found ${res.models.length} Ollama models` };
            } else {
              testStatus = { ok: false, text: res?.error ?? 'Failed to fetch Ollama models' };
            }
            render();
          }
        );
      });
    });
    actionRow.appendChild(fetchBtn);
  }

  card.appendChild(actionRow);

  if (testStatus) {
    const statusEl = document.createElement('div');
    statusEl.className = testStatus.ok ? 'status-ok' : 'status-err';
    statusEl.textContent = testStatus.text;
    card.appendChild(statusEl);
  }

  const privacy = document.createElement('div');
  privacy.className = 'note-box';
  privacy.textContent = msg.extension.privacyNote;
  card.appendChild(privacy);

  return card;
}

function renderNormalizerTab(): HTMLElement {
  const msg = getMessages(settings.language);
  const opts = settings.normalizerOptions;
  const card = document.createElement('div');
  card.className = 'card';

  const makeCheck = (checked: boolean, label: string, onChange: (val: boolean) => void) => {
    const row = document.createElement('label');
    row.className = 'check-row';
    const cb = document.createElement('input');
    cb.type = 'checkbox';
    cb.checked = checked;
    cb.addEventListener('change', () => onChange(cb.checked));
    const span = document.createElement('span');
    span.textContent = label;
    row.appendChild(cb);
    row.appendChild(span);
    return row;
  };

  card.appendChild(
    makeCheck(opts.normalizeCharacters, msg.extension.normChars, (val) => {
      void updateAndFlash({ normalizerOptions: { ...opts, normalizeCharacters: val } });
    })
  );
  card.appendChild(
    makeCheck(opts.fixHalfSpace, msg.extension.normHalfSpace, (val) => {
      void updateAndFlash({ normalizerOptions: { ...opts, fixHalfSpace: val } });
    })
  );
  card.appendChild(
    makeCheck(opts.fixPunctuation, msg.extension.normPunctuation, (val) => {
      void updateAndFlash({ normalizerOptions: { ...opts, fixPunctuation: val } });
    })
  );

  const digitField = document.createElement('div');
  digitField.className = 'field';
  const digitLabel = document.createElement('label');
  digitLabel.className = 'field-label';
  digitLabel.textContent = msg.extension.normDigits;
  const digitSelect = document.createElement('select');
  digitSelect.className = 'select';
  const modes: DigitConversionMode[] = ['none', 'toPersian', 'toLatin'];
  for (const m of modes) {
    const opt = document.createElement('option');
    opt.value = m;
    opt.textContent = msg.digitModes[m];
    opt.selected = opts.digitConversion === m;
    digitSelect.appendChild(opt);
  }
  digitSelect.addEventListener('change', () => {
    void updateAndFlash({
      normalizerOptions: { ...opts, digitConversion: digitSelect.value as DigitConversionMode }
    });
  });
  digitField.appendChild(digitLabel);
  digitField.appendChild(digitSelect);
  card.appendChild(digitField);

  return card;
}

function renderSitesTab(): HTMLElement {
  const msg = getMessages(settings.language);
  const card = document.createElement('div');
  card.className = 'card';

  const title = document.createElement('div');
  title.className = 'field-label';
  title.textContent = msg.extension.disabledHostsLabel;
  card.appendChild(title);

  if (settings.disabledHosts.length === 0) {
    const empty = document.createElement('div');
    empty.className = 'note-box';
    empty.textContent = msg.extension.disabledHostsEmpty;
    card.appendChild(empty);
    return card;
  }

  for (const host of settings.disabledHosts) {
    const row = document.createElement('div');
    row.className = 'site-row';
    const hostSpan = document.createElement('span');
    hostSpan.textContent = host;
    const rmBtn = document.createElement('button');
    rmBtn.type = 'button';
    rmBtn.className = 'btn';
    rmBtn.textContent = msg.extension.removeSite;
    rmBtn.addEventListener('click', () => {
      void updateAndFlash({
        disabledHosts: settings.disabledHosts.filter((h) => h !== host)
      });
    });
    row.appendChild(hostSpan);
    row.appendChild(rmBtn);
    card.appendChild(row);
  }

  return card;
}

async function init(): Promise<void> {
  settings = await loadSettings();
  render();
}

void init();
