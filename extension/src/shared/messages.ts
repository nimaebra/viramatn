import type {
  AppLanguage,
  ExtensionSettings,
  LLMErrorCode,
  RefinementRequest,
  ThemeMode
} from '../../../packages/core/src/index.ts';

/** What web pages' content scripts get to see: no API keys and no server addresses. */
export type PublicSettings = Omit<
  ExtensionSettings,
  'apiKeysByProvider' | 'customBaseUrls' | 'modelsByProvider'
> & {
  model: string;
  isProviderReady: boolean;
};

export type AppRequest =
  | { type: 'GET_SETTINGS' }
  | { type: 'SET_OFFLINE_ONLY'; value: boolean }
  | { type: 'ADD_RECENT_PROMPT'; prompt: string }
  | { type: 'OPEN_OPTIONS' };

/** Sent only by the extension's own pages. */
export type PageRequest =
  | { type: 'OPEN_ON_ACTIVE_TAB' }
  | { type: 'TEST_CONNECTION' }
  | { type: 'FETCH_OLLAMA_MODELS' };

/** Sent by the background worker to content scripts. */
export type TabMessage =
  | { type: 'OPEN_CARD'; selectionText: string }
  | { type: 'SETTINGS_CHANGED'; settings: PublicSettings };

export const REFINE_PORT = 'viramatn-refine';

export interface RefineOptions {
  /** Skips the cache, for "new answer". */
  fresh?: boolean;
  /** The user chose to continue past the daily token budget. */
  overBudget?: boolean;
  /** The last answer to this request was cut off, so it needs a higher output limit. */
  afterCutOff?: boolean;
}

export type RefinePortRequest = { type: 'start'; request: RefinementRequest; options: RefineOptions };

export interface RefineFailure {
  code: LLMErrorCode;
  detail?: string;
  waitSeconds?: number;
  used?: number;
  budget?: number;
}

export type RefinePortEvent =
  | { type: 'delta'; delta: string }
  | { type: 'done'; text: string; cached: boolean }
  | { type: 'error'; error: RefineFailure };

export function applyDocumentAppearance(language: AppLanguage, theme: ThemeMode): void {
  const root = document.documentElement;
  root.lang = language;
  root.dir = language === 'fa' ? 'rtl' : 'ltr';
  if (theme === 'system') root.removeAttribute('data-theme');
  else root.setAttribute('data-theme', theme);
}
