import {
  currentModel,
  DEFAULT_EXTENSION_SETTINGS,
  getProviderMeta,
  type ExtensionSettings,
  type LLMConfiguration,
  type LLMProviderKind
} from '../../../packages/core/src/index.ts';

// Only the background worker and the extension's own pages may use this module:
// the store holds API keys, and content scripts are denied access to it.

const STORAGE_KEY = 'viramatn_settings_v1';
const MAX_RECENT_PROMPTS = 8;
const MAX_RECENT_PROMPT_LENGTH = 240;

const GROUPS = [
  'modelsByProvider',
  'apiKeysByProvider',
  'customBaseUrls',
  'normalizerOptions'
] as const;

export function mergeSettings(
  base: ExtensionSettings,
  patch: Partial<ExtensionSettings>
): ExtensionSettings {
  const next = { ...base, ...patch };
  for (const group of GROUPS) {
    Object.assign(next, { [group]: { ...base[group], ...patch[group] } });
  }
  return next;
}

/** Fills in defaults, repairs damaged lists and replaces models that providers have shut down. */
export function upgradeSettings(raw: Partial<ExtensionSettings> | undefined): ExtensionSettings {
  const settings = mergeSettings(structuredClone(DEFAULT_EXTENSION_SETTINGS), raw ?? {});
  for (const list of ['modifiers', 'disabledHosts', 'recentPrompts'] as const) {
    if (!Array.isArray(settings[list])) settings[list] = [];
  }
  for (const provider of Object.keys(settings.modelsByProvider) as LLMProviderKind[]) {
    settings.modelsByProvider[provider] = currentModel(
      provider,
      settings.modelsByProvider[provider],
      settings.customBaseUrls[provider]
    );
  }
  return settings;
}

export async function loadSettings(): Promise<ExtensionSettings> {
  const stored = await chrome.storage.local.get(STORAGE_KEY);
  return upgradeSettings(stored[STORAGE_KEY] as Partial<ExtensionSettings> | undefined);
}

let writing: Promise<unknown> = Promise.resolve();

/** Changes are applied one after another, so two quick edits cannot undo each other. */
export function updateSettings(
  change: Partial<ExtensionSettings> | ((current: ExtensionSettings) => Partial<ExtensionSettings>)
): Promise<ExtensionSettings> {
  const result = writing.then(async () => {
    const current = await loadSettings();
    const next = mergeSettings(current, typeof change === 'function' ? change(current) : change);
    await chrome.storage.local.set({ [STORAGE_KEY]: next });
    return next;
  });
  writing = result.catch(() => {});
  return result;
}

export function onSettingsChanged(listener: () => void): void {
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area === 'local' && changes[STORAGE_KEY]) listener();
  });
}

export function addRecentPrompt(prompt: string): Promise<unknown> {
  const text = prompt.trim();
  if (!text || text.length > MAX_RECENT_PROMPT_LENGTH) return Promise.resolve();
  return updateSettings(({ recentPrompts }) => ({
    recentPrompts: [
      text,
      ...recentPrompts.filter((p) => p.toLowerCase() !== text.toLowerCase())
    ].slice(0, MAX_RECENT_PROMPTS)
  }));
}

export function providerConfig(
  settings: ExtensionSettings,
  provider: LLMProviderKind = settings.provider
): { config: LLMConfiguration; apiKey: string } {
  const meta = getProviderMeta(provider);
  const savedURL = meta.supportsCustomBaseURL ? settings.customBaseUrls[provider]?.trim() : '';
  return {
    config: {
      provider,
      baseURL: savedURL || meta.defaultBaseURL,
      model: settings.modelsByProvider[provider]?.trim() || meta.defaultModel
    },
    apiKey: settings.apiKeysByProvider[provider]?.trim() ?? ''
  };
}

/** Whether the chosen provider can be called: it has a key or does not need one. */
export function isProviderReady(settings: ExtensionSettings): boolean {
  return !getProviderMeta(settings.provider).requiresAPIKey || providerConfig(settings).apiKey !== '';
}
