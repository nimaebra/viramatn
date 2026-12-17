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
  disabledHosts: string[];
  recentPrompts: string[];
}

export const DEFAULT_EXTENSION_SETTINGS: ExtensionSettings = {
  language: 'fa',
  theme: 'system',
  provider: 'gemini',
  modelsByProvider: {
    gemini: 'gemini-2.5-flash',
    groq: 'llama-3.3-70b-versatile',
    openRouter: 'meta-llama/llama-3.3-70b-instruct:free',
    deepSeek: 'deepseek-chat',
    ollama: 'qwen2.5:7b',
    custom: 'gpt-4.1-mini'
  },
  apiKeysByProvider: {
    gemini: '',
    groq: '',
    openRouter: '',
    deepSeek: '',
    ollama: '',
    custom: ''
  },
  customBaseUrls: {
    gemini: 'https://generativelanguage.googleapis.com/v1beta/openai',
    groq: 'https://api.groq.com/openai/v1',
    openRouter: 'https://openrouter.ai/api/v1',
    deepSeek: 'https://api.deepseek.com/v1',
    ollama: 'http://localhost:11434/v1',
    custom: 'https://api.openai.com/v1'
  },
  tone: 'friendly',
  pronoun: 'politeYou',
  taarof: 'balanced',
  modifiers: [],
  normalizerOptions: { ...DEFAULT_NORMALIZER_OPTIONS },
  showFloatingBadge: true,
  autoRunAI: true,
  normalizeOnlyMode: false,
  disabledHosts: [],
  recentPrompts: []
};
