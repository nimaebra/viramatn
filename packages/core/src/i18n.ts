import { SHARED_I18N, SHARED_PROVIDERS } from './generated/shared-data.ts';
import {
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

export function getMessages(lang: AppLanguage) {
  return SHARED_I18N[lang];
}

export function getProviderInfo(kind: LLMProviderKind) {
  return SHARED_PROVIDERS.find((p) => p.id === kind) ?? SHARED_PROVIDERS[0];
}

export function providerDisplayName(kind: LLMProviderKind, lang: AppLanguage): string {
  const info = getProviderInfo(kind);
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

export function missingKeyMessage(provider: LLMProviderKind, lang: AppLanguage): string {
  const template = getMessages(lang).status.missingKeyBanner;
  return template.replace('{provider}', providerDisplayName(provider, lang));
}
