import {
  errorMessage,
  exposesKey,
  fillTemplate,
  formatCount,
  formatNumber,
  getMessages,
  getProviderMeta,
  PRONOUN_LEVELS,
  providerDisplayName,
  SHARED_PROVIDERS,
  TAAROF_LEVELS,
  TONE_MODES,
  type DailyUsage,
  type DigitConversionMode,
  type ExtensionSettings,
  type LLMProviderKind
} from '../../../packages/core/src/index.ts';
import { loadUsage, onUsageChanged } from '../background/usage.ts';
import { sendRequest } from '../shared/client.ts';
import { applyDocumentAppearance, type RefineFailure } from '../shared/messages.ts';
import { loadSettings, mergeSettings, updateSettings } from '../shared/storage.ts';
import { button, el, icon } from '../ui/dom.ts';

const app = document.getElementById('app')!;
const RELEASES_URL = 'https://github.com/nimaebra/viramatn/releases/latest';
const OTHER = '__other__';
const SAVE_DELAY_MS = 300;
const BUDGETS = [0, 25_000, 50_000, 100_000, 250_000, 500_000];

let settings: ExtensionSettings;
let usage: DailyUsage;
let ollamaModels: string[] = [];
let isAdvancedOpen = false;
let isTypingModel = false;
let testResult: { ok: boolean; text: string } | null = null;
let savedTimer: number | null = null;
let pending: Partial<ExtensionSettings> = {};
let pendingTimer: number | null = null;

const saved = el('span', 'saved');
saved.setAttribute('role', 'status');
const t = () => getMessages(settings.language);

// MARK: Saving

async function save(patch: Partial<ExtensionSettings>): Promise<void> {
  settings = mergeSettings(settings, patch);
  settings = await updateSettings(patch);
  saved.textContent = t().extension.savedToast;
  if (savedTimer !== null) window.clearTimeout(savedTimer);
  savedTimer = window.setTimeout(() => (saved.textContent = ''), 1500);
}

async function saveAndRender(patch: Partial<ExtensionSettings>): Promise<void> {
  await flush();
  await save(patch);
  render();
}

/** For text fields: waits for a pause in typing. */
function saveSoon(patch: Partial<ExtensionSettings>): void {
  settings = mergeSettings(settings, patch);
  const merged = mergeSettings(settings, { ...pending, ...patch });
  pending = Object.fromEntries(
    Object.keys({ ...pending, ...patch }).map((key) => [key, merged[key as keyof ExtensionSettings]])
  );
  if (pendingTimer !== null) window.clearTimeout(pendingTimer);
  pendingTimer = window.setTimeout(() => void flush(), SAVE_DELAY_MS);
}

async function flush(): Promise<void> {
  if (pendingTimer !== null) window.clearTimeout(pendingTimer);
  pendingTimer = null;
  if (Object.keys(pending).length === 0) return;
  const patch = pending;
  pending = {};
  await save(patch);
}

window.addEventListener('pagehide', () => void flush());

// MARK: Controls

let fieldCount = 0;

function field(label: string, control: HTMLElement, extra?: HTMLElement | null): HTMLElement {
  const id = `field-${(fieldCount += 1)}`;
  const input = control.matches('input, select') ? control : control.querySelector('input, select');
  if (input) input.id = id;
  const name = el('label', '', label);
  name.htmlFor = id;
  return el('div', 'field', el('div', 'field-label', name, extra ?? null), control);
}

function select<T extends string>(
  options: ReadonlyArray<readonly [T, string]>,
  value: T,
  onChange: (value: T) => void
): HTMLElement {
  const node = el('select');
  for (const [id, title] of options) node.append(new Option(title, id, false, id === value));
  node.addEventListener('change', () => onChange(node.value as T));
  return el('span', 'select', node, icon('chevron', 12, 2.4));
}

function textInput(value: string, onInput: (value: string) => void, type = 'text'): HTMLInputElement {
  const node = el('input', 'input');
  node.type = type;
  node.dir = 'ltr';
  node.value = value;
  node.autocomplete = 'off';
  node.spellcheck = false;
  node.addEventListener('input', () => onInput(node.value.trim()));
  node.addEventListener('change', () => void flush());
  return node;
}

function toggle(label: string, isOn: boolean, onChange: (value: boolean) => void, hint?: string): HTMLElement {
  const input = el('input');
  input.type = 'checkbox';
  input.checked = isOn;
  input.addEventListener('change', () => onChange(input.checked));
  return el(
    'label',
    'switch-row',
    el('span', '', label, hint ? el('small', '', hint) : null),
    input
  );
}

function section(title: string, ...children: Array<HTMLElement | null>): HTMLElement {
  return el('section', 'group', el('h2', '', title), ...children);
}

// MARK: Sections

function aiSection(): HTMLElement {
  const { provider } = settings;
  const meta = getProviderMeta(provider);
  const model = settings.modelsByProvider[provider] || meta.defaultModel;
  const models = [...new Set([...(provider === 'ollama' ? ollamaModels : []), ...meta.recommendedModels])];
  const isOther = isTypingModel || !models.includes(model);
  const setModel = (value: string) => ({
    modelsByProvider: { ...settings.modelsByProvider, [provider]: value || meta.defaultModel }
  });

  const parts: Array<HTMLElement | null> = [
    field(
      t().extension.providerLabel,
      select(
        SHARED_PROVIDERS.map((p) => [p.id, providerDisplayName(p.id, settings.language)] as const),
        provider,
        (value: LLMProviderKind) => {
          testResult = null;
          isTypingModel = false;
          void saveAndRender({ provider: value });
        }
      )
    )
  ];

  if (meta.requiresAPIKey || provider === 'custom') {
    const key = textInput(
      settings.apiKeysByProvider[provider] ?? '',
      (value) => saveSoon({ apiKeysByProvider: { ...settings.apiKeysByProvider, [provider]: value } }),
      'password'
    );
    key.placeholder = t().extension.apiKeyPlaceholder;
    let help: HTMLElement | null = null;
    if (meta.apiKeyHelpURL) {
      const link = el('a', '', t().options.getKey);
      link.href = meta.apiKeyHelpURL;
      link.target = '_blank';
      link.rel = 'noopener noreferrer';
      help = link;
    }
    parts.push(field(t().extension.apiKeyLabel, key, help));
  }

  if (meta.supportsCustomBaseURL) {
    const address = settings.customBaseUrls[provider] || meta.defaultBaseURL;
    const warning = el('p', 'problem', t().options.insecureAddress);
    warning.setAttribute('role', 'alert');
    const check = (value: string) => (warning.hidden = provider === 'ollama' || !exposesKey(value));
    check(address);
    parts.push(
      field(
        t().extension.baseUrlLabel,
        textInput(
          address,
          (value) => {
            check(value);
            saveSoon({
              customBaseUrls: { ...settings.customBaseUrls, [provider]: value || meta.defaultBaseURL }
            });
          },
          'url'
        )
      ),
      warning
    );
  }

  parts.push(
    field(
      t().extension.modelLabel,
      select(
        [...models.map((m) => [m, m] as const), [OTHER, t().options.otherModel] as const],
        isOther ? OTHER : model,
        (value) => {
          testResult = null;
          isTypingModel = value === OTHER;
          if (isTypingModel) {
            render();
            app.querySelector<HTMLInputElement>('[name="other-model"]')?.focus();
          } else {
            void saveAndRender(setModel(value));
          }
        }
      )
    )
  );
  if (isOther) {
    const other = textInput(model, (value) => saveSoon(setModel(value)));
    other.name = 'other-model';
    parts.push(field(t().options.modelName, other));
  }

  const test = button('page-button primary', () => void testConnection(test), t().actions.testConnection);
  const actions = el('div', 'actions', test);
  if (provider === 'ollama') {
    actions.append(button('page-button', () => void findOllamaModels(), t().actions.fetchOllamaModels));
  }
  if (testResult) {
    const result = el('span', testResult.ok ? 'result ok' : 'result problem', testResult.text);
    result.setAttribute('role', 'status');
    actions.append(result);
  }
  parts.push(actions, el('p', 'hint', t().extension.privacyNote));
  return section(t().options.ai, ...parts);
}

async function testConnection(control: HTMLButtonElement): Promise<void> {
  control.disabled = true;
  control.textContent = t().options.testing;
  await flush();
  const { provider } = settings;
  const failure = await sendRequest<RefineFailure | null>({ type: 'TEST_CONNECTION' });
  if (provider !== settings.provider) return;
  testResult =
    failure === null
      ? { ok: true, text: t().options.connected }
      : { ok: false, text: describe(failure ?? { code: 'network' }) };
  render();
}

async function findOllamaModels(): Promise<void> {
  await flush();
  const reply = await sendRequest<{ models?: string[]; error?: RefineFailure }>({
    type: 'FETCH_OLLAMA_MODELS'
  });
  if (!reply?.models) {
    testResult = { ok: false, text: describe(reply?.error ?? { code: 'ollamaNotRunning' }) };
    render();
    return;
  }
  ollamaModels = reply.models;
  const count = formatNumber(ollamaModels.length, settings.language);
  testResult = ollamaModels.length
    ? { ok: true, text: fillTemplate(t().options.ollamaFound, { count }) }
    : { ok: false, text: t().options.ollamaNone };
  if (ollamaModels.length > 0 && !ollamaModels.includes(settings.modelsByProvider.ollama)) {
    await saveAndRender({
      modelsByProvider: { ...settings.modelsByProvider, ollama: ollamaModels[0] }
    });
  } else {
    render();
  }
}

function describe(failure: RefineFailure): string {
  return errorMessage(failure, settings.provider, settings.language);
}

function usageSummary(): HTMLElement {
  const { language, dailyTokenBudget: budget } = settings;
  const values = { used: formatCount(usage.tokens, language), budget: formatCount(budget, language) };
  const text = fillTemplate(budget > 0 ? t().options.usageOfBudget : t().options.usageTotal, values);
  const summary = el('div', 'usage', el('strong', '', text));
  if (budget > 0) {
    const bar = el('progress');
    bar.max = budget;
    bar.value = Math.min(usage.tokens, budget);
    bar.setAttribute('aria-label', text);
    summary.append(bar);
  }
  const counts = {
    requests: formatCount(usage.requests, language),
    local: formatCount(usage.localRequests, language)
  };
  summary.append(el('small', '', fillTemplate(t().options.usageRequests, counts)));
  return summary;
}

function usageSection(): HTMLElement {
  const title = (budget: number) =>
    budget === 0
      ? t().options.noBudget
      : fillTemplate(t().options.budgetTokens, { count: formatCount(budget, settings.language) });
  return section(
    t().options.usage,
    usageSummary(),
    field(
      t().options.dailyBudget,
      select(
        [...new Set([...BUDGETS, settings.dailyTokenBudget])].map((b) => [String(b), title(b)] as const),
        String(settings.dailyTokenBudget),
        (value) => void saveAndRender({ dailyTokenBudget: Number(value) })
      )
    ),
    el('p', 'hint', t().options.usageHint)
  );
}

function writingSection(): HTMLElement {
  return section(
    t().options.writing,
    field(
      t().options.defaultTone,
      select(TONE_MODES.map((m) => [m, t().tones[m]] as const), settings.tone, (tone) => void save({ tone }))
    ),
    toggle(t().options.showButton, settings.showFloatingBadge, (value) => void save({ showFloatingBadge: value })),
    toggle(
      t().options.autoRun,
      settings.autoRunAI,
      (value) => void save({ autoRunAI: value }),
      t().options.autoRunHint
    ),
    el('p', 'hint', t().extension.shortcutHint)
  );
}

function appearanceSection(): HTMLElement {
  return section(
    t().options.appearance,
    field(
      t().extension.languageLabel,
      select(
        [['fa', 'فارسی'], ['en', 'English']] as const,
        settings.language,
        (language) => void saveAndRender({ language })
      )
    ),
    field(
      t().extension.themeLabel,
      select(
        [
          ['system', t().extension.themeSystem],
          ['light', t().extension.themeLight],
          ['dark', t().extension.themeDark]
        ] as const,
        settings.theme,
        (theme) => void saveAndRender({ theme })
      )
    )
  );
}

function advancedSection(): HTMLElement {
  const options = settings.normalizerOptions;
  const rule = (key: 'normalizeCharacters' | 'fixHalfSpace' | 'fixPunctuation', label: string) =>
    toggle(label, options[key], (value) =>
      void save({ normalizerOptions: { ...settings.normalizerOptions, [key]: value } })
    );
  const digitModes: DigitConversionMode[] = ['none', 'toPersian', 'toLatin'];

  const details = el(
    'details',
    'group',
    el('summary', '', el('h2', '', t().options.advanced), icon('chevron', 14)),
    toggle(
      t().card.offlineOnly,
      settings.normalizeOnlyMode,
      (value) => void save({ normalizeOnlyMode: value }),
      t().options.offlineHint
    ),
    field(
      t().options.defaultPronoun,
      select(PRONOUN_LEVELS.map((p) => [p, t().pronouns[p]] as const), settings.pronoun, (pronoun) =>
        void save({ pronoun })
      )
    ),
    field(
      t().options.defaultTaarof,
      select(TAAROF_LEVELS.map((v) => [v, t().taarof[v]] as const), settings.taarof, (taarof) =>
        void save({ taarof })
      )
    ),
    el('h3', '', t().options.offlineRules),
    rule('normalizeCharacters', t().extension.normChars),
    rule('fixHalfSpace', t().extension.normHalfSpace),
    rule('fixPunctuation', t().extension.normPunctuation),
    field(
      t().extension.normDigits,
      select(digitModes.map((m) => [m, t().digitModes[m]] as const), options.digitConversion, (value) =>
        void save({ normalizerOptions: { ...settings.normalizerOptions, digitConversion: value } })
      )
    ),
    el('h3', '', t().extension.disabledHostsLabel)
  );
  if (settings.disabledHosts.length === 0) {
    details.append(el('p', 'hint', t().extension.disabledHostsEmpty));
  }
  for (const host of settings.disabledHosts) {
    const name = el('span', '', host);
    name.dir = 'ltr';
    const remove = button(
      'page-button quiet',
      () => void saveAndRender({ disabledHosts: settings.disabledHosts.filter((h) => h !== host) }),
      t().extension.removeSite
    );
    remove.setAttribute('aria-label', `${t().extension.removeSite} ${host}`);
    details.append(el('div', 'switch-row', name, remove));
  }
  details.open = isAdvancedOpen;
  details.addEventListener('toggle', () => (isAdvancedOpen = details.open));
  return details;
}

function render(): void {
  applyDocumentAppearance(settings.language, settings.theme);
  fieldCount = 0;
  const focusedId = document.activeElement?.id;
  const releases = el('a', '', t().options.releases);
  releases.href = RELEASES_URL;
  releases.target = '_blank';
  releases.rel = 'noopener noreferrer';
  const version = formatVersion(chrome.runtime.getManifest().version);

  app.replaceChildren(
    el('header', 'page-header', el('span', 'mark', icon('mark', 16, 2.4)), el('h1', '', t().appName), saved),
    aiSection(),
    usageSection(),
    writingSection(),
    appearanceSection(),
    advancedSection(),
    el('footer', '', el('span', '', fillTemplate(t().options.version, { version })), releases)
  );
  if (focusedId) document.getElementById(focusedId)?.focus();
}

function formatVersion(version: string): string {
  return version
    .split('.')
    .map((part) => formatNumber(Number(part), settings.language))
    .join('.');
}

void Promise.all([loadSettings(), loadUsage()]).then(([loaded, today]) => {
  settings = loaded;
  usage = today;
  render();
  onUsageChanged((changed) => {
    usage = changed;
    app.querySelector('.usage')?.replaceWith(usageSummary());
  });
});
