import {
  DEFAULT_EXTENSION_SETTINGS,
  DEFAULT_NORMALIZER_OPTIONS,
  type ExtensionSettings
} from '../../../packages/core/src/index.ts';

const STORAGE_KEY = 'viramatn_settings_v1';

export async function loadSettings(): Promise<ExtensionSettings> {
  const stored = await chrome.storage.local.get(STORAGE_KEY);
  const raw = stored[STORAGE_KEY] as Partial<ExtensionSettings> | undefined;
  if (!raw) {
    return structuredClone(DEFAULT_EXTENSION_SETTINGS);
  }
  return {
    ...DEFAULT_EXTENSION_SETTINGS,
    ...raw,
    modelsByProvider: {
      ...DEFAULT_EXTENSION_SETTINGS.modelsByProvider,
      ...(raw.modelsByProvider ?? {})
    },
    apiKeysByProvider: {
      ...DEFAULT_EXTENSION_SETTINGS.apiKeysByProvider,
      ...(raw.apiKeysByProvider ?? {})
    },
    customBaseUrls: {
      ...DEFAULT_EXTENSION_SETTINGS.customBaseUrls,
      ...(raw.customBaseUrls ?? {})
    },
    normalizerOptions: {
      ...DEFAULT_NORMALIZER_OPTIONS,
      ...(raw.normalizerOptions ?? {})
    },
    modifiers: Array.isArray(raw.modifiers) ? raw.modifiers : [],
    disabledHosts: Array.isArray(raw.disabledHosts) ? raw.disabledHosts : [],
    recentPrompts: Array.isArray(raw.recentPrompts) ? raw.recentPrompts : []
  };
}

export async function saveSettings(patch: Partial<ExtensionSettings>): Promise<ExtensionSettings> {
  const current = await loadSettings();
  const next: ExtensionSettings = {
    ...current,
    ...patch,
    modelsByProvider: {
      ...current.modelsByProvider,
      ...(patch.modelsByProvider ?? {})
    },
    apiKeysByProvider: {
      ...current.apiKeysByProvider,
      ...(patch.apiKeysByProvider ?? {})
    },
    customBaseUrls: {
      ...current.customBaseUrls,
      ...(patch.customBaseUrls ?? {})
    },
    normalizerOptions: {
      ...current.normalizerOptions,
      ...(patch.normalizerOptions ?? {})
    }
  };
  await chrome.storage.local.set({ [STORAGE_KEY]: next });
  return next;
}

export async function addRecentPrompt(prompt: string): Promise<void> {
  const trimmed = prompt.trim();
  if (!trimmed || trimmed.length > 240) return;
  const current = await loadSettings();
  const filtered = current.recentPrompts.filter(
    (p) => p.toLowerCase() !== trimmed.toLowerCase()
  );
  const updated = [trimmed, ...filtered].slice(0, 8);
  await saveSettings({ recentPrompts: updated });
}

export async function clearRecentPrompts(): Promise<void> {
  await saveSettings({ recentPrompts: [] });
}

export function isHostDisabled(settings: ExtensionSettings, hostname: string): boolean {
  if (!hostname) return false;
  const lower = hostname.toLowerCase();
  return settings.disabledHosts.some((h) => h.toLowerCase() === lower);
}

export function resolveThemeAttribute(theme: ExtensionSettings['theme']): 'light' | 'dark' | null {
  if (theme === 'light' || theme === 'dark') return theme;
  return null;
}
