import { SHARED_PROVIDERS } from './generated/shared-data.ts';

export type AppLanguage = 'fa' | 'en';

export type ThemeMode = 'system' | 'light' | 'dark';

export type DigitConversionMode = 'none' | 'toPersian' | 'toLatin';

export interface NormalizerOptions {
  normalizeCharacters: boolean;
  fixHalfSpace: boolean;
  fixPunctuation: boolean;
  digitConversion: DigitConversionMode;
}

export const DEFAULT_NORMALIZER_OPTIONS: NormalizerOptions = {
  normalizeCharacters: true,
  fixHalfSpace: true,
  fixPunctuation: true,
  digitConversion: 'toPersian'
};

export interface NormalizerStats {
  zwnjFixes: number;
  charFixes: number;
  punctuationFixes: number;
  digitFixes: number;
}

export function totalNormalizerFixes(stats: NormalizerStats): number {
  return stats.zwnjFixes + stats.charFixes + stats.punctuationFixes + stats.digitFixes;
}

export interface NormalizerResult {
  originalText: string;
  normalizedText: string;
  stats: NormalizerStats;
}

export type ToneMode = 'colloquial' | 'friendly' | 'formal' | 'administrative';

export const TONE_MODES: readonly ToneMode[] = [
  'colloquial',
  'friendly',
  'formal',
  'administrative'
];

export type PronounLevel = 'informalYou' | 'politeYou' | 'respectful';

export const PRONOUN_LEVELS: readonly PronounLevel[] = [
  'informalYou',
  'politeYou',
  'respectful'
];

export type TaarofLevel = 'minimal' | 'balanced' | 'polite';

export const TAAROF_LEVELS: readonly TaarofLevel[] = [
  'minimal',
  'balanced',
  'polite'
];

export type QuickModifier = 'proofreadOnly' | 'shorter' | 'naturalFlow';

export const QUICK_MODIFIERS: readonly QuickModifier[] = [
  'proofreadOnly',
  'shorter',
  'naturalFlow'
];

export interface RefinementRequest {
  text: string;
  tone: ToneMode;
  pronoun: PronounLevel;
  taarof: TaarofLevel;
  modifiers: readonly QuickModifier[];
  customInstruction?: string | null;
  isDraftFromPrompt?: boolean;
}

export function recommendedTemperature(request: RefinementRequest): number {
  if (request.isDraftFromPrompt) {
    return 0.5;
  }
  if (request.customInstruction != null && request.customInstruction.trim().length > 0) {
    return 0.3;
  }
  return request.modifiers.includes('proofreadOnly') ? 0.1 : 0.3;
}

export type LLMProviderKind =
  | 'gemini'
  | 'groq'
  | 'openRouter'
  | 'deepSeek'
  | 'ollama'
  | 'custom';

export interface LLMConfiguration {
  provider: LLMProviderKind;
  baseURL: string;
  model: string;
  timeoutSeconds?: number;
  maxOutputTokens?: number | null;
}

export interface TokenUsage {
  promptTokens: number;
  completionTokens: number;
  totalTokens: number;
  isEstimated: boolean;
}

export interface ExtensionSettings {
  language: AppLanguage;
  theme: ThemeMode;
  provider: LLMProviderKind;
  modelsByProvider: Record<LLMProviderKind, string>;
  apiKeysByProvider: Record<LLMProviderKind, string>;
  customBaseUrls: Record<LLMProviderKind, string>;
  tone: ToneMode;
  pronoun: PronounLevel;
  taarof: TaarofLevel;
  modifiers: QuickModifier[];
  normalizerOptions: NormalizerOptions;
  showFloatingBadge: boolean;
  autoRunAI: boolean;
  normalizeOnlyMode: boolean;
  /** Cloud tokens per day before asking; 0 means no limit. */
  dailyTokenBudget: number;
  disabledHosts: string[];
  recentPrompts: string[];
}

export interface ModelParameters {
  reasoningEffort?: string;
  includeReasoning?: boolean;
  thinking?: string;
}

export interface ProviderMeta {
  id: LLMProviderKind;
  displayNameEn: string;
  displayNameFa: string;
  defaultBaseURL: string;
  defaultModel: string;
  recommendedModels: readonly string[];
  requiresAPIKey: boolean;
  supportsCustomBaseURL: boolean;
  apiKeyHelpURL: string | null;
  modelParams: Readonly<Record<string, ModelParameters>>;
  retiredModels: Readonly<Record<string, string>>;
}

const PROVIDERS = SHARED_PROVIDERS as unknown as readonly ProviderMeta[];

export function getProviderMeta(provider: LLMProviderKind): ProviderMeta {
  return PROVIDERS.find((p) => p.id === provider) ?? PROVIDERS[0];
}

/**
 * Replaces a model its provider has shut down with that provider's successor.
 * A custom endpoint may still serve the old name, so there it only applies to the default (OpenAI) URL.
 */
export function currentModel(provider: LLMProviderKind, model: string, baseURL: string): string {
  const meta = getProviderMeta(provider);
  if (provider === 'custom' && baseURL !== meta.defaultBaseURL) return model;
  return Object.hasOwn(meta.retiredModels, model) ? meta.retiredModels[model] : model;
}

function perProvider<T>(value: (meta: ProviderMeta) => T): Record<LLMProviderKind, T> {
  return Object.fromEntries(PROVIDERS.map((p) => [p.id, value(p)])) as Record<LLMProviderKind, T>;
}

export const DEFAULT_EXTENSION_SETTINGS: ExtensionSettings = {
  language: 'fa',
  theme: 'system',
  provider: 'gemini',
  modelsByProvider: perProvider((p) => p.defaultModel),
  apiKeysByProvider: perProvider(() => ''),
  customBaseUrls: perProvider((p) => p.defaultBaseURL),
  tone: 'friendly',
  pronoun: 'politeYou',
  taarof: 'balanced',
  modifiers: [],
  normalizerOptions: { ...DEFAULT_NORMALIZER_OPTIONS },
  showFloatingBadge: true,
  autoRunAI: true,
  normalizeOnlyMode: false,
  dailyTokenBudget: 100_000,
  disabledHosts: [],
  recentPrompts: []
};
