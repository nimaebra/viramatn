import { SHARED_PRESETS } from './generated/shared-data.ts';
import {
  QUICK_MODIFIERS,
  type PronounLevel,
  type QuickModifier,
  type RefinementRequest,
  type TaarofLevel,
  type ToneMode
} from './models.ts';

const FINAL_REMINDER_PROOFREAD =
  'Reminder: Return ONLY the proofread text from <text>. Do not reply, add/drop words, or change tone/phrasing.';
const FINAL_REMINDER_REWRITE =
  'Reminder: Return ONLY the edited text from <text>. Do not reply to it or alter its meaning/facts.';
const FINAL_REMINDER_CUSTOM =
  'Reminder: Prioritize <instruction>. Output ONLY the final result with no preamble or tags.';

const CUSTOM_INSTRUCTION_BASE_PROMPT = [
  'You are ViraMatn, a Persian writing assistant.',
  "Execute the user's command in <instruction>...</instruction> on the text in <text>...</text>.",
  'Rules:',
  '1. <instruction> takes absolute priority (summarize, extract bullets, reply, restructure, rewrite, translate, etc.).',
  '2. Output ONLY the final ready-to-use result. No preamble, labels, explanations, or <text>/<instruction> tags.',
  '3. Preserve technical terms, code, URLs, emails, and names. Use standard Persian ی/ک and ZWNJ when writing Persian.'
].join('\n');

const DRAFT_FROM_PROMPT_BASE_PROMPT = [
  'You are ViraMatn, a Persian writing assistant.',
  'Write new text from scratch following <instruction>...</instruction>.',
  'Rules:',
  '1. Output ONLY the ready-to-use text. No preamble, chat, explanations, or <instruction> tags.',
  '2. Write natural, idiomatic Persian with standard ی/ک and ZWNJ unless <instruction> requests another language or style.',
  '3. Avoid unnecessary [placeholders] unless essential information is missing.'
].join('\n');

function findTone(id: ToneMode) {
  return SHARED_PRESETS.tones.find((t) => t.id === id);
}

function findPronoun(id: PronounLevel) {
  return SHARED_PRESETS.pronouns.find((p) => p.id === id);
}

function findTaarof(id: TaarofLevel) {
  return SHARED_PRESETS.taarof.find((t) => t.id === id);
}

function findModifier(id: QuickModifier) {
  return SHARED_PRESETS.modifiers.find((m) => m.id === id);
}

export function buildSystemPrompt(request: RefinementRequest): string {
  if (request.isDraftFromPrompt) {
    const sections: string[] = [DRAFT_FROM_PROMPT_BASE_PROMPT];
    const styleHints: string[] = [];
    const t = findTone(request.tone);
    if (t) styleHints.push(`Tone (${t.titleEn}): ${t.instruction}`);
    const p = findPronoun(request.pronoun);
    if (p) styleHints.push(`Pronoun (${p.titleEn}): ${p.instruction}`);
    const ta = findTaarof(request.taarof);
    if (ta) styleHints.push(`Ta'arof (${ta.titleEn}): ${ta.instruction}`);
    if (styleHints.length > 0) {
      sections.push(
        `Style hints (follow unless <instruction> overrides):\n${styleHints.join('\n')}`
      );
    }
    for (const m of QUICK_MODIFIERS) {
      if (m !== 'proofreadOnly' && request.modifiers.includes(m)) {
        const entry = findModifier(m);
        if (entry) {
          sections.push(`Modifier (${entry.titleEn}):\n${entry.instruction}`);
        }
      }
    }
    sections.push(FINAL_REMINDER_CUSTOM);
    return sections.join('\n\n');
  }

  const rawCustom = request.customInstruction?.trim() ?? '';
  if (rawCustom.length > 0) {
    const sections: string[] = [CUSTOM_INSTRUCTION_BASE_PROMPT];
    const styleHints: string[] = [];
    const t = findTone(request.tone);
    if (t) styleHints.push(`Tone (${t.titleEn}): ${t.instruction}`);
    const p = findPronoun(request.pronoun);
    if (p) styleHints.push(`Pronoun (${p.titleEn}): ${p.instruction}`);
    const ta = findTaarof(request.taarof);
    if (ta) styleHints.push(`Ta'arof (${ta.titleEn}): ${ta.instruction}`);
    if (styleHints.length > 0) {
      sections.push(
        `Style hints (follow unless <instruction> overrides):\n${styleHints.join('\n')}`
      );
    }
    for (const m of QUICK_MODIFIERS) {
      if (m !== 'proofreadOnly' && request.modifiers.includes(m)) {
        const entry = findModifier(m);
        if (entry) {
          sections.push(`Modifier (${entry.titleEn}):\n${entry.instruction}`);
        }
      }
    }
    sections.push(FINAL_REMINDER_CUSTOM);
    return sections.join('\n\n');
  }

  const sections: string[] = [SHARED_PRESETS.baseSystemPrompt];

  if (request.modifiers.includes('proofreadOnly')) {
    let block = "Mode: Proofread Only (ignore Tone, Pronoun, Ta'arof, and rewrite modifiers).";
    const entry = findModifier('proofreadOnly');
    if (entry) {
      block += `\n${entry.instruction}`;
    }
    sections.push(block);
    sections.push(FINAL_REMINDER_PROOFREAD);
  } else {
    const t = findTone(request.tone);
    if (t) sections.push(`Tone (${t.titleEn}):\n${t.instruction}`);
    const p = findPronoun(request.pronoun);
    if (p) sections.push(`Pronoun (${p.titleEn}):\n${p.instruction}`);
    const ta = findTaarof(request.taarof);
    if (ta) sections.push(`Ta'arof (${ta.titleEn}):\n${ta.instruction}`);
    for (const m of QUICK_MODIFIERS) {
      if (m !== 'proofreadOnly' && request.modifiers.includes(m)) {
        const entry = findModifier(m);
        if (entry) {
          sections.push(`Modifier (${entry.titleEn}):\n${entry.instruction}`);
        }
      }
    }
    sections.push(FINAL_REMINDER_REWRITE);
  }

  return sections.join('\n\n');
}

export function buildUserPrompt(request: RefinementRequest): string {
  const safeText = request.text.replaceAll('</text>', '</ text>');
  if (request.isDraftFromPrompt) {
    const safeInstruction = (request.customInstruction ?? '')
      .trim()
      .replaceAll('</instruction>', '</ instruction>');
    return `Draft text from this instruction; output only the result.\n<instruction>\n${safeInstruction}\n</instruction>`;
  }

  const rawInstruction = request.customInstruction?.trim() ?? '';
  if (rawInstruction.length > 0) {
    const safeInstruction = rawInstruction
      .replaceAll('</instruction>', '</ instruction>')
      .replaceAll('</text>', '</ text>');
    return `Apply this instruction to the text below; output only the result.\n<instruction>\n${safeInstruction}\n</instruction>\n<text>\n${safeText}\n</text>`;
  }

  return `Edit the text below per the system rules; output only the edited text.\n<text>\n${safeText}\n</text>`;
}
