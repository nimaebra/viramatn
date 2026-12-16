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
  'یادآوری نهایی: فقط نسخهٔ غلط‌گیری‌شدهٔ متن داخل <text> را برگردان. به متن پاسخ نده، چیزی به آن اضافه نکن و واژه‌ها، لحن و ساختار جمله‌ها را عوض نکن.';
const FINAL_REMINDER_REWRITE =
  'یادآوری نهایی: فقط نسخهٔ ویرایش‌شدهٔ متن داخل <text> را برگردان. به متن پاسخ نده و معنا و اطلاعات آن را تغییر نده.';
const FINAL_REMINDER_CUSTOM =
  'یادآوری نهایی: دستور کاربر داخل <instruction> اولویت مطلق دارد. فقط نتیجهٔ نهایی آمادهٔ استفاده را بدون مقدمه، توضیح یا تگ برگردان.';

const CUSTOM_INSTRUCTION_BASE_PROMPT = [
  'تو «ویرامتن» هستی؛ دستیار هوشمند نگارش فارسی.',
  'کاربر یک دستور مشخص داخل تگ‌های <instruction> و </instruction> و متن ورودی را داخل تگ‌های <text> و </text> می‌فرستد.',
  'اولویت مطلق با اجرای دقیق دستور کاربر در <instruction> است (برای نمونه: خلاصه‌سازی، استخراج نکات کلیدی، نوشتن پاسخ، تغییر ساختار، بازنویسی یا تنظیم لحن).',
  'قوانین خروجی:',
  '۱. فقط نتیجهٔ نهایی آمادهٔ استفاده را برگردان؛ بدون مقدمه، توضیح، عنوان، برچسب یا تگ‌های <text> و <instruction>.',
  '۲. اگر خروجی به زبان فارسی است، رسم‌الخط معیار فارسی («ی» و «ک» فارسی، نیم‌فاصله و علائم نگارشی استاندارد) را رعایت کن.',
  '۳. اصطلاحات فنی، کدها، نشانی‌های اینترنتی، ایمیل‌ها و نام‌ها را دقیق نگه دار.'
].join('\n');

const DRAFT_FROM_PROMPT_BASE_PROMPT = [
  'تو «ویرامتن» هستی؛ دستیار هوشمند نگارش فارسی.',
  'کاربر از تو می‌خواهد بر اساس دستور داخل تگ‌های <instruction> و </instruction> یک متن تازه بنویسی.',
  'قوانین خروجی:',
  '۱. فقط متن نهایی آمادهٔ استفاده را برگردان؛ بدون مقدمه، گفتگوی اضافه، توضیح یا تگ‌های <instruction>.',
  '۲. متن را به فارسی روان، طبیعی و با رسم‌الخط معیار («ی» و «ک» فارسی، نیم‌فاصله و علائم نگارشی استاندارد) بنویس، مگر آنکه کاربر در دستور خود سبک یا زبان دیگری خواسته باشد.',
  '۳. از ساختن جای‌خالی‌های زائد پرهیز کن مگر برای اطلاعاتی که کاربر مشخص نکرده و لازم است (مثل [نام]).'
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
    if (t) styleHints.push(`لحن پیشنهادی (${t.titleFa}): ${t.instruction}`);
    const p = findPronoun(request.pronoun);
    if (p) styleHints.push(`سطح خطاب پیشنهادی (${p.titleFa}): ${p.instruction}`);
    const ta = findTaarof(request.taarof);
    if (ta) styleHints.push(`میزان تعارف پیشنهادی (${ta.titleFa}): ${ta.instruction}`);
    if (styleHints.length > 0) {
      sections.push(
        `تنظیمات سبک پیشنهادی (مگر آنکه دستور کاربر خلاف آن را بخواهد):\n${styleHints.join('\n')}`
      );
    }
    for (const m of QUICK_MODIFIERS) {
      if (m !== 'proofreadOnly' && request.modifiers.includes(m)) {
        const entry = findModifier(m);
        if (entry) {
          sections.push(`دستور تکمیلی (${entry.titleFa}):\n${entry.instruction}`);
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
    if (t) styleHints.push(`لحن پیشنهادی (${t.titleFa}): ${t.instruction}`);
    const p = findPronoun(request.pronoun);
    if (p) styleHints.push(`سطح خطاب پیشنهادی (${p.titleFa}): ${p.instruction}`);
    const ta = findTaarof(request.taarof);
    if (ta) styleHints.push(`میزان تعارف پیشنهادی (${ta.titleFa}): ${ta.instruction}`);
    if (styleHints.length > 0) {
      sections.push(
        `تنظیمات سبک پیشنهادی (مگر آنکه دستور کاربر در <instruction> خلاف آن را بخواهد):\n${styleHints.join('\n')}`
      );
    }
    for (const m of QUICK_MODIFIERS) {
      if (m !== 'proofreadOnly' && request.modifiers.includes(m)) {
        const entry = findModifier(m);
        if (entry) {
          sections.push(`دستور تکمیلی (${entry.titleFa}):\n${entry.instruction}`);
        }
      }
    }
    sections.push(FINAL_REMINDER_CUSTOM);
    return sections.join('\n\n');
  }

  const sections: string[] = [SHARED_PRESETS.baseSystemPrompt];

  if (request.modifiers.includes('proofreadOnly')) {
    let block =
      'حالت فعلی: فقط اصلاح خطا. تنظیم‌های لحن، سطح خطاب، تعارف و سایر گزینه‌ها در این حالت غیرفعال‌اند و نباید هیچ اثری روی متن بگذارند.';
    const entry = findModifier('proofreadOnly');
    if (entry) {
      block += `\n${entry.instruction}`;
    }
    sections.push(block);
    sections.push(FINAL_REMINDER_PROOFREAD);
  } else {
    const t = findTone(request.tone);
    if (t) sections.push(`لحن هدف (${t.titleFa}):\n${t.instruction}`);
    const p = findPronoun(request.pronoun);
    if (p) sections.push(`سطح خطاب (${p.titleFa}):\n${p.instruction}`);
    const ta = findTaarof(request.taarof);
    if (ta) sections.push(`میزان تعارف (${ta.titleFa}):\n${ta.instruction}`);
    for (const m of QUICK_MODIFIERS) {
      if (m !== 'proofreadOnly' && request.modifiers.includes(m)) {
        const entry = findModifier(m);
        if (entry) {
          sections.push(`دستور تکمیلی (${entry.titleFa}):\n${entry.instruction}`);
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
    return `بر اساس دستور زیر یک متن تازه بنویس و فقط نتیجهٔ نهایی را برگردان.\n<instruction>\n${safeInstruction}\n</instruction>`;
  }

  const rawInstruction = request.customInstruction?.trim() ?? '';
  if (rawInstruction.length > 0) {
    const safeInstruction = rawInstruction
      .replaceAll('</instruction>', '</ instruction>')
      .replaceAll('</text>', '</ text>');
    return `دستور کاربر را روی متن زیر اجرا کن و فقط نتیجهٔ نهایی را برگردان.\n<instruction>\n${safeInstruction}\n</instruction>\n<text>\n${safeText}\n</text>`;
  }

  return `متن زیر را طبق دستورها ویرایش کن و فقط نسخهٔ ویرایش‌شده را برگردان.\n<text>\n${safeText}\n</text>`;
}
