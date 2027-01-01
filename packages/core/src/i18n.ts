import { MAX_INPUT_CHARACTERS } from './guardrails.ts';
import type { LLMErrorCode } from './llm.ts';
import { SHARED_I18N } from './generated/shared-data.ts';
import {
  getProviderMeta,
  totalNormalizerFixes,
  type AppLanguage,
  type LLMProviderKind,
  type NormalizerStats
} from './models.ts';

const PERSIAN_DIGITS = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

export function formatNumber(value: number, lang: AppLanguage): string {
  const raw = String(value);
  if (lang !== 'fa') {
    return raw;
  }
  return raw.replace(/\d/g, (d) => PERSIAN_DIGITS[Number(d)] ?? d);
}

/** A large count with separators: 100,000 or ۱۰۰٬۰۰۰. */
export function formatCount(value: number, lang: AppLanguage): string {
  return value.toLocaleString(lang === 'fa' ? 'fa-IR' : 'en-US');
}

export function getMessages(lang: AppLanguage) {
  return SHARED_I18N[lang];
}

export function providerDisplayName(kind: LLMProviderKind, lang: AppLanguage): string {
  const info = getProviderMeta(kind);
  return lang === 'fa' ? info.displayNameFa : info.displayNameEn;
}

export function normalizerBadge(stats: NormalizerStats, lang: AppLanguage): string {
  const msg = getMessages(lang);
  if (totalNormalizerFixes(stats) === 0) {
    return msg.noFixes;
  }
  const parts: string[] = [];
  if (stats.zwnjFixes > 0) {
    parts.push(`${formatNumber(stats.zwnjFixes, lang)} ${msg.normalizerTokens.zwnj}`);
  }
  if (stats.charFixes > 0) {
    parts.push(`${formatNumber(stats.charFixes, lang)} ${msg.normalizerTokens.arabicChars}`);
  }
  if (stats.punctuationFixes > 0) {
    parts.push(`${formatNumber(stats.punctuationFixes, lang)} ${msg.normalizerTokens.punctuation}`);
  }
  if (stats.digitFixes > 0) {
    parts.push(`${formatNumber(stats.digitFixes, lang)} ${msg.normalizerTokens.digits}`);
  }
  return parts.join(lang === 'fa' ? '، ' : ' · ');
}

/** Fills `{name}` placeholders. */
export function fillTemplate(template: string, values: Record<string, string>): string {
  return template.replace(/\{(\w+)\}/g, (whole, name: string) => values[name] ?? whole);
}

/** Names up to three lost facts. Each is isolated, so Latin text does not reorder a Persian sentence. */
export function missingFactsMessage(facts: readonly string[], lang: AppLanguage): string {
  const shown = facts.slice(0, 3).map((fact) => `\u2068${fact}\u2069`);
  if (facts.length > shown.length) shown.push('…');
  return fillTemplate(getMessages(lang).card.missingFacts, { facts: shown.join(lang === 'fa' ? '، ' : ', ') });
}

export function errorMessage(
  error: { code: LLMErrorCode; waitSeconds?: number; used?: number; budget?: number },
  provider: LLMProviderKind,
  lang: AppLanguage
): string {
  return fillTemplate(getMessages(lang).errors[error.code], {
    provider: providerDisplayName(provider, lang),
    seconds: formatNumber(error.waitSeconds ?? 60, lang),
    limit: formatNumber(MAX_INPUT_CHARACTERS, lang),
    used: formatCount(error.used ?? 0, lang),
    budget: formatCount(error.budget ?? 0, lang)
  });
}
