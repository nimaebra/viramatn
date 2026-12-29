import {
  DEFAULT_NORMALIZER_OPTIONS,
  type DigitConversionMode,
  type NormalizerOptions,
  type NormalizerResult,
  type NormalizerStats
} from './models.ts';

export type TextSegment =
  | { kind: 'protected'; text: string }
  | { kind: 'prose'; text: string };

const PROTECTED_PATTERNS: readonly string[] = [
  // Fenced code blocks
  '```[\\s\\S]*?```',
  // Inline code
  '`[^`\\n]+`',
  // URLs (do not swallow trailing sentence punctuation)
  'https?://[^\\s\\)\\]\\}<>"\'«»؛،]*[^\\s\\)\\]\\}<>"\'«»؛،.,:;!?]',
  'www\\.[^\\s\\)\\]\\}<>"\'«»؛،]*[^\\s\\)\\]\\}<>"\'«»؛،.,:;!?]',
  // Emails
  '[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}',
  // Unix/macOS file paths with at least two path components or ~/ prefix (avoid trailing dot)
  '(?<![A-Za-z0-9_])~(?:/[A-Za-z0-9._\\-+~]+)+(?<![.])',
  '(?<![A-Za-z0-9_:/])(?:/[A-Za-z0-9._\\-+]+){2,}/?(?<![.])',
  // Host:port (localhost:3000, 127.0.0.1:11434, example.com:8080/path)
  '(?<![\\p{L}0-9._\\-])(?:localhost|(?:[0-9]{1,3}\\.){3}[0-9]{1,3}|[A-Za-z][A-Za-z0-9.\\-]*\\.[A-Za-z]{2,}):[0-9]{2,5}(?:/[^\\s\\)\\]\\}<>"\'«»؛،]*[^\\s\\)\\]\\}<>"\'«»؛،.,:;!?])?(?![\\p{L}0-9])',
  // Model:tag tokens with ASCII digits (qwen2.5:7b, llama3.3:70b)
  '(?<![\\p{L}0-9._\\-])[A-Za-z][A-Za-z0-9.\\-_]*:[0-9]+[A-Za-z0-9.\\-_]*(?![\\p{L}0-9])',
  // Semantic / dotted version numbers like v2.4.1 or 14.0.1-beta (ASCII digits only)
  '(?<![\\p{L}0-9.])v?[0-9]+(?:\\.[0-9]+){1,3}(?:-[A-Za-z0-9.\\-]+)?(?![\\p{L}0-9.])',
  // ISO dates YYYY-MM-DD (ASCII digits only)
  '(?<![0-9])[0-9]{4}-[0-9]{2}-[0-9]{2}(?![0-9])',
  // Hex colors or literals like #1A2B3C or 0xFF00
  '(?<![A-Za-z0-9_])0x[0-9A-Fa-f]+\\b',
  '(?<![A-Za-z0-9_])#[0-9A-Fa-f]{3,8}\\b',
  // Alphanumeric technical tokens combining Latin letters and ASCII digits (GPT-4o, UTF-8, iOS18, 4K)
  '(?<![\\p{L}0-9])(?:[A-Za-z]+[-_.]?[0-9]+(?:[A-Za-z0-9.\\-_]*[A-Za-z0-9])?|[0-9]+[A-Za-z]+(?:[A-Za-z0-9.\\-_]*[A-Za-z0-9])?)(?![\\p{L}0-9])'
];

const PROTECTED_REGEX = new RegExp(PROTECTED_PATTERNS.join('|'), 'gu');

const PLACEHOLDER_START_CODE = 0xe000;
const PLACEHOLDER_END_CODE = 0xe001;
const PLACEHOLDER_NIBBLE_BASE = 0xe010;
const PLACEHOLDER_START = '\uE000';
const PLACEHOLDER_END = '\uE001';

function encodePlaceholder(index: number): string {
  const hex = index.toString(16);
  let out = PLACEHOLDER_START;
  for (let i = 0; i < hex.length; i += 1) {
    const code = hex.charCodeAt(i);
    const nibble = code >= 0x30 && code <= 0x39 ? code - 0x30 : 10 + (code - 0x61);
    out += String.fromCharCode(PLACEHOLDER_NIBBLE_BASE + nibble);
  }
  out += PLACEHOLDER_END;
  return out;
}

function decodePlaceholderAtStart(
  chars: string[],
  startAt: number
): { index: number; endIndex: number } | null {
  if (startAt >= chars.length || chars[startAt].codePointAt(0) !== PLACEHOLDER_START_CODE) {
    return null;
  }
  let value = 0;
  let i = startAt + 1;
  while (i < chars.length) {
    const cp = chars[i].codePointAt(0)!;
    if (cp === PLACEHOLDER_END_CODE) {
      return i > startAt + 1 ? { index: value, endIndex: i } : null;
    }
    if (cp < 0xe010 || cp > 0xe01f) {
      return null;
    }
    value = (value << 4) | (cp - PLACEHOLDER_NIBBLE_BASE);
    i += 1;
  }
  return null;
}

function decodePlaceholderAtEnd(chars: string[], endingAt: number): number | null {
  if (endingAt < 0 || endingAt >= chars.length || chars[endingAt].codePointAt(0) !== PLACEHOLDER_END_CODE) {
    return null;
  }
  let i = endingAt - 1;
  while (i >= 0) {
    const cp = chars[i].codePointAt(0)!;
    if (cp === PLACEHOLDER_START_CODE) {
      return decodePlaceholderAtStart(chars, i)?.index ?? null;
    }
    if (cp < 0xe010 || cp > 0xe01f) {
      return null;
    }
    i -= 1;
  }
  return null;
}

function restorePlaceholders(text: string, protectedSpans: readonly string[]): string {
  if (protectedSpans.length === 0 || !text.includes(PLACEHOLDER_START)) {
    return text;
  }
  const chars = Array.from(text);
  const out: string[] = [];
  let i = 0;
  while (i < chars.length) {
    if (chars[i] === PLACEHOLDER_START) {
      const decoded = decodePlaceholderAtStart(chars, i);
      if (decoded !== null && decoded.index < protectedSpans.length) {
        out.push(protectedSpans[decoded.index]);
        i = decoded.endIndex + 1;
        continue;
      }
    }
    out.push(chars[i]);
    i += 1;
  }
  return out.join('');
}

/** Words after which "3.14" is a label (version 3.14, section 3.14) and not a decimal number. */
const VERSION_WORDS = new Set([
  'نسخه', 'نسخۀ', 'نگارش', 'ورژن', 'بخش', 'فصل', 'شکل', 'جدول', 'بند', 'ماده', 'ساعت', 'پیوست', 'تمرین', 'مثال', 'درس', 'شماره', 'شمارۀ'
]);
const DECIMAL_NUMBER_REGEX = /^[0-9]{1,3}\.[0-9]{1,6}$/u;
const WORD_BEFORE_NUMBER_REGEX = /([\p{L}\u0654]+)(?:[ \t\u200C]?ی)?[ \t(]*(?:[0-9۰-۹]{1,3},)*$/u;
/** "version 3.14 and 3.15": the second number belongs to the same word. */
const NUMBER_LIST_REGEX = /[0-9۰-۹]+\.[0-9۰-۹]+[ \t]*(?:و|یا|تا|،|,|-)[ \t]*$/u;

function isVersionContext(text: string, location: number): boolean {
  let before = text.slice(Math.max(0, location - 80), location);
  let list = NUMBER_LIST_REGEX.exec(before);
  while (list) {
    before = before.slice(0, list.index);
    list = NUMBER_LIST_REGEX.exec(before);
  }
  const match = WORD_BEFORE_NUMBER_REGEX.exec(before);
  if (!match) {
    // A protected token such as GPT-4 directly before the number.
    return before.trimEnd().endsWith(PLACEHOLDER_END);
  }
  const word = match[1].replaceAll('\u0654', '');
  return VERSION_WORDS.has(word) || /[A-Za-z]/.test(word);
}

export function splitIntoSegments(text: string): TextSegment[] {
  PROTECTED_REGEX.lastIndex = 0;
  const segments: TextSegment[] = [];
  let cursor = 0;
  let match: RegExpExecArray | null;

  while ((match = PROTECTED_REGEX.exec(text)) !== null) {
    const start = match.index;
    const matched = match[0];
    if (DECIMAL_NUMBER_REGEX.test(matched) && !isVersionContext(text, start)) {
      continue;
    }
    if (start > cursor) {
      segments.push({ kind: 'prose', text: text.slice(cursor, start) });
    }
    if (start >= cursor) {
      segments.push({ kind: 'protected', text: matched });
      cursor = start + matched.length;
    }
    if (matched.length === 0) {
      PROTECTED_REGEX.lastIndex += 1;
    }
  }

  if (segments.length === 0) {
    return [{ kind: 'prose', text }];
  }
  if (cursor < text.length) {
    segments.push({ kind: 'prose', text: text.slice(cursor) });
  }
  return segments;
}

function isPersianLetterCode(v: number): boolean {
  return (v >= 0x0621 && v <= 0x065f) || (v >= 0x0671 && v <= 0x06d3) || v === 0x06d5;
}

function isLatinLetterCode(v: number): boolean {
  return (v >= 0x0041 && v <= 0x005a) || (v >= 0x0061 && v <= 0x007a);
}

function isUppercaseLatinCode(v: number): boolean {
  return v >= 0x0041 && v <= 0x005a;
}

function isLowercaseLatinCode(v: number): boolean {
  return v >= 0x0061 && v <= 0x007a;
}

function isAsciiDigitCode(v: number): boolean {
  return v >= 0x0030 && v <= 0x0039;
}

function isAnyDigitCode(v: number): boolean {
  return (
    (v >= 0x0030 && v <= 0x0039) ||
    (v >= 0x0660 && v <= 0x0669) ||
    (v >= 0x06f0 && v <= 0x06f9)
  );
}

function isExoticHorizontalSpaceCode(v: number): boolean {
  return v === 0x00a0 || (v >= 0x2000 && v <= 0x200a) || v === 0x202f || v === 0x205f;
}

export function containsPersian(text: string): boolean {
  for (const ch of text) {
    const cp = ch.codePointAt(0);
    if (cp !== undefined && isPersianLetterCode(cp)) {
      return true;
    }
  }
  return false;
}

const SAFE_TEH_MARBUTA_MAP: Readonly<Record<string, string>> = {
  'مدرسة': 'مدرسه',
  'جامعة': 'جامعه',
  'مقالة': 'مقاله',
  'رسالة': 'رساله',
  'مؤسسة': 'مؤسسه',
  'صفحة': 'صفحه',
  'نسخة': 'نسخه',
  'شبكة': 'شبکه',
  'نتیجة': 'نتیجه',
  'وظیفة': 'وظیفه',
  'تجربة': 'تجربه',
  'فلسفة': 'فلسفه',
  'منطقة': 'منطقه',
  'قائمة': 'قائمه',
  'دائرة': 'دائره',
  'ساعة': 'ساعت',
  'حقیقة': 'حقیقت',
  'طبیعة': 'طبیعت',
  'شرکة': 'شرکت',
  'دولة': 'دولت',
  'قیمة': 'قیمت',
  'حکومة': 'حکومت',
  'مملکة': 'مملکت',
  'ریاسة': 'ریاست',
  'وزارة': 'وزارت',
  'ادارة': 'اداره',
  'إدارة': 'اداره',
  'عبارة': 'عبارت',
  'اشارة': 'اشاره',
  'إشارة': 'اشاره'
};

function escapeRegExp(str: string): string {
  return str.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

const TEH_MARBUTA_REGEX = new RegExp(
  `(?<![\\p{L}])(${Object.keys(SAFE_TEH_MARBUTA_MAP).map(escapeRegExp).join('|')})(?![\\p{L}])`,
  'gu'
);

const TATWEEL_REGEX = /\u0640+/gu;

function normalizeCharacters(
  text: string,
  digitConversion: DigitConversionMode
): { text: string; fixes: number } {
  let fixes = 0;
  const inputScalars = Array.from(text);
  const out: string[] = [];

  for (let i = 0; i < inputScalars.length; ) {
    const scalar = inputScalars[i];
    const v = scalar.codePointAt(0)!;

    if (
      v === 0x0627 &&
      i + 1 < inputScalars.length &&
      inputScalars[i + 1].codePointAt(0) === 0x0653
    ) {
      out.push('\u0622');
      fixes += 1;
      i += 2;
      continue;
    }

    if (isExoticHorizontalSpaceCode(v)) {
      out.push(' ');
      fixes += 1;
      i += 1;
      continue;
    }

    if (v === 0x0643 || v === 0x06aa || v === 0x06ab) {
      out.push('\u06A9');
      fixes += 1;
    } else if (v === 0x064a || v === 0x0649 || v === 0x06d2) {
      out.push('\u06CC');
      fixes += 1;
    } else if (v === 0x06c1) {
      out.push('\u0647');
      fixes += 1;
    } else if (v === 0x06c0) {
      out.push('\u0647\u200C\u06CC');
      fixes += 1;
    } else if (v === 0x200b || v === 0xfeff || v === 0x00ad) {
      fixes += 1;
    } else if (v === 0x200d) {
      const prevIsPersian = i > 0 && isPersianLetterCode(inputScalars[i - 1].codePointAt(0)!);
      const nextIsPersian =
        i + 1 < inputScalars.length && isPersianLetterCode(inputScalars[i + 1].codePointAt(0)!);
      if (prevIsPersian || nextIsPersian) {
        fixes += 1;
      } else {
        out.push(scalar);
      }
    } else if (v >= 0x0660 && v <= 0x0669 && digitConversion !== 'toLatin') {
      const offset = v - 0x0660;
      out.push(String.fromCodePoint(0x06f0 + offset));
      fixes += 1;
    } else {
      out.push(scalar);
    }

    i += 1;
  }

  let result = out.join('');

  if (result.includes('\u0640')) {
    result = result.replace(TATWEEL_REGEX, () => {
      fixes += 1;
      return '';
    });
  }

  if (result.includes('\u0629')) {
    result = result.replace(TEH_MARBUTA_REGEX, (full) => {
      const replacement = SAFE_TEH_MARBUTA_MAP[full];
      if (replacement !== undefined) {
        fixes += 1;
        return replacement;
      }
      return full;
    });
  }

  return { text: result, fixes };
}

const PERSIAN_LETTERS_CLASS =
  '\\u0621-\\u0628\\u062A-\\u063A\\u0641-\\u0642\\u0644-\\u0648\\u064B-\\u065F\\u0670\\u067E\\u0686\\u0698\\u06A9\\u06AF\\u06CC';
const PERSIAN_WORD_PATTERN = `[${PERSIAN_LETTERS_CLASS}]{2,}(?:\\u200C[${PERSIAN_LETTERS_CLASS}]+)*`;

const ZWNJ_DUPLICATE_REGEX = /\u200C{2,}/gu;
const ZWNJ_BAD_BOUNDARY_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}A-Za-z\\uE001])\\u200C|\\u200C(?![${PERSIAN_LETTERS_CLASS}])`,
  'gu'
);

const MI_PREFIX_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}\\u200C])(ن?می)[ \\t]+([${PERSIAN_LETTERS_CLASS}]{2,})`,
  'gu'
);

const MI_NEXT_WORD_STOPLIST = new Set([
  'و', 'یا', 'که', 'را', 'از', 'به', 'با', 'در', 'بر', 'تا', 'اگر', 'اما', 'ولی',
  'چون', 'برای', 'است', 'هست', 'نیست', 'ناب', 'کهن', 'سرخ', 'این', 'آن', 'هم', 'نه',
  'من', 'تو', 'او', 'ما', 'شما', 'ایشان', 'همه', 'هیچ', 'خود', 'چه', 'کی', 'کجا',
  'خوردن', 'نوش', 'فروش', 'گسار', 'گساری', 'خانه', 'کده', 'خواره', 'پرست',
  'میلادی', 'فا', 'بمل', 'دیز', 'ماژور', 'مینور'
]);

const NEMI_NEXT_WORD_STOPLIST = new Set([
  'و', 'یا', 'که', 'را', 'از', 'به', 'با', 'در', 'بر', 'تا', 'اگر', 'اما', 'ولی',
  'چون', 'برای', 'است', 'هست', 'نیست', 'این', 'آن', 'هم', 'نه', 'چه', 'کی', 'کجا'
]);

const MI_PREV_WORD_STOPLIST = new Set([
  'ماه', 'اول', 'دوم', 'سوم', 'پایان', 'اواسط', 'اواخر', 'ابتدای',
  'نت', 'گام', 'کلید', 'آکورد', 'ر',
  'جام', 'پیاله', 'ساغر', 'پیمانه', 'باده', 'شراب'
]);

const BE_ROOZ_DATE_LOOKAHEAD = `(?![ \\t]+(?:شنبه|یکشنبه|یک‌شنبه|دوشنبه|سه‌شنبه|چهارشنبه|پنجشنبه|پنج‌شنبه|جمعه|اول|دوم|سوم|بعد|قبل|دیگر|آینده|گذشته|تولد|عید|پایانی|قیامت|جاری|موعد)(?![${PERSIAN_LETTERS_CLASS}\\u200C]))`;

const COMPOUND_PAIRS: ReadonlyArray<readonly [string, string, string]> = [
  ['برنامه[ \\t]+نویسی', '', 'برنامه‌نویسی'],
  ['برنامه[ \\t]+نویسان', '', 'برنامه‌نویسان'],
  ['برنامه[ \\t]+نویس‌های', '', 'برنامه‌نویس‌های'],
  ['برنامه[ \\t]+نویس‌ها', '', 'برنامه‌نویس‌ها'],
  ['برنامه[ \\t]+نویس', '', 'برنامه‌نویس'],
  ['برنامه[ \\t]+ریزی', '', 'برنامه‌ریزی'],
  ['نیم[ \\t]+فاصله', '', 'نیم‌فاصله'],
  ['نرم[ \\t]+افزارهای', '', 'نرم‌افزارهای'],
  ['نرم[ \\t]+افزارها', '', 'نرم‌افزارها'],
  ['نرم[ \\t]+افزار', '', 'نرم‌افزار'],
  ['سخت[ \\t]+افزارهای', '', 'سخت‌افزارهای'],
  ['سخت[ \\t]+افزارها', '', 'سخت‌افزارها'],
  ['سخت[ \\t]+افزار', '', 'سخت‌افزار'],
  ['وب[ \\t]+سایتهای', '', 'وب‌سایتهای'],
  ['وب[ \\t]+سایتها', '', 'وب‌سایتها'],
  ['وب[ \\t]+سایت', '', 'وب‌سایت'],
  ['وب[ \\t]+لاگ', '', 'وب‌لاگ'],
  ['هم[ \\t]+زمان', '', 'هم‌زمان'],
  ['هم[ \\t]+چنین', '', 'هم‌چنین'],
  ['هم[ \\t]+اکنون', '', 'هم‌اکنون'],
  ['بین[ \\t]+المللی', '', 'بین‌المللی'],
  ['بین[ \\t]+الملل', '', 'بین‌الملل'],
  ['فوق[ \\t]+العاده', '', 'فوق‌العاده'],
  ['توسعه[ \\t]+دهندگان', '', 'توسعه‌دهندگان'],
  ['توسعه[ \\t]+دهنده‌های', '', 'توسعه‌دهنده‌های'],
  ['توسعه[ \\t]+دهنده‌ها', '', 'توسعه‌دهنده‌ها'],
  ['توسعه[ \\t]+دهنده', '', 'توسعه‌دهنده'],
  ['پیام[ \\t]+رسانهای', '', 'پیام‌رسانهای'],
  ['پیام[ \\t]+رسانها', '', 'پیام‌رسانها'],
  ['پیام[ \\t]+رسان', '', 'پیام‌رسان'],
  ['ویرایش[ \\t]+گر', '', 'ویرایش‌گر'],
  ['جستجو[ \\t]+گر', '', 'جستجو‌گر'],
  ['کتاب[ \\t]+خانه‌های', '', 'کتاب‌خانه‌های'],
  ['کتاب[ \\t]+خانه‌ها', '', 'کتاب‌خانه‌ها'],
  ['کتاب[ \\t]+خانه', '', 'کتاب‌خانه'],
  ['پایان[ \\t]+نامه‌های', '', 'پایان‌نامه‌های'],
  ['پایان[ \\t]+نامه‌ها', '', 'پایان‌نامه‌ها'],
  ['پایان[ \\t]+نامه', '', 'پایان‌نامه'],
  ['خوش[ \\t]+آمدید', '', 'خوش‌آمدید'],
  ['به[ \\t]+روز[ \\t]+رسانی‌های', '', 'به‌روزرسانی‌های'],
  ['به[ \\t]+روز[ \\t]+رسانی‌ها', '', 'به‌روزرسانی‌ها'],
  ['به[ \\t]+روز[ \\t]+رسانی', '', 'به‌روزرسانی'],
  ['به[ \\t]+روزرسانی‌های', '', 'به‌روزرسانی‌های'],
  ['به[ \\t]+روزرسانی‌ها', '', 'به‌روزرسانی‌ها'],
  ['به[ \\t]+روزرسانی', '', 'به‌روزرسانی'],
  ['به[ \\t]+روز', BE_ROOZ_DATE_LOOKAHEAD, 'به‌روز'],
  ['به[ \\t]+ویژه', '', 'به‌ویژه'],
  ['به[ \\t]+طور', '', 'به‌طور'],
  ['به[ \\t]+عنوان', '', 'به‌عنوان'],
  ['به[ \\t]+زودی', '', 'به‌زودی'],
  ['به[ \\t]+تازگی', '', 'به‌تازگی'],
  ['به[ \\t]+خصوص', '', 'به‌خصوص'],
  ['به[ \\t]+موقع', '', 'به‌موقع'],
  ['به[ \\t]+جای', '', 'به‌جای'],
  ['به[ \\t]+علاوه', '', 'به‌علاوه'],
  ['به[ \\t]+درستی', '', 'به‌درستی'],
  ['به[ \\t]+راحتی', '', 'به‌راحتی'],
  ['به[ \\t]+سادگی', '', 'به‌سادگی'],
  ['به[ \\t]+شدت', '', 'به‌شدت'],
  ['به[ \\t]+سرعت', '', 'به‌سرعت'],
  ['به[ \\t]+خوبی', '', 'به‌خوبی'],
  ['هیچ[ \\t]+کس', '', 'هیچ‌کس'],
  ['هیچ[ \\t]+یک', '', 'هیچ‌یک'],
  ['هیچ[ \\t]+کدام', '', 'هیچ‌کدام'],
  ['هیچ[ \\t]+وقت', '', 'هیچ‌وقت'],
  ['همه[ \\t]+چیز', '', 'همه‌چیز'],
  ['همه[ \\t]+جا', '', 'همه‌جا'],
  ['بی[ \\t]+شک', '', 'بی‌شک'],
  ['بی[ \\t]+نظیر', '', 'بی‌نظیر'],
  ['بی[ \\t]+نهایت', '', 'بی‌نهایت'],
  ['بی[ \\t]+تردید', '', 'بی‌تردید'],
  ['بی[ \\t]+تفاوت', '', 'بی‌تفاوت'],
  ['بی[ \\t]+دلیل', '', 'بی‌دلیل'],
  ['بی[ \\t]+فایده', '', 'بی‌فایده'],
  ['بی[ \\t]+وقفه', '', 'بی‌وقفه'],
  ['بی[ \\t]+سابقه', '', 'بی‌سابقه'],
  ['بی[ \\t]+نقص', '', 'بی‌نقص'],
  ['بی[ \\t]+پاسخ', '', 'بی‌پاسخ'],
  ['بی[ \\t]+نیاز', '', 'بی‌نیاز'],
  ['هم[ \\t]+کلاسی', '', 'هم‌کلاسی'],
  ['هم[ \\t]+اتاقی', '', 'هم‌اتاقی'],
  ['هم[ \\t]+تیمی', '', 'هم‌تیمی'],
  ['بی[ \\t]+ادب', '', 'بی‌ادب'],
  ['بی[ \\t]+ادبی', '', 'بی‌ادبی'],
  ['بی[ \\t]+احترامی', '', 'بی‌احترامی'],
  ['بی[ \\t]+توجه', '', 'بی‌توجه'],
  ['بی[ \\t]+توجهی', '', 'بی‌توجهی'],
  ['بی[ \\t]+دقت', '', 'بی‌دقت'],
  ['بی[ \\t]+دقتی', '', 'بی‌دقتی'],
  ['بی[ \\t]+عدالتی', '', 'بی‌عدالتی'],
  ['بی[ \\t]+مسئولیت', '', 'بی‌مسئولیت'],
  ['بی[ \\t]+مسئولیتی', '', 'بی‌مسئولیتی'],
  ['بی[ \\t]+ربط', '', 'بی‌ربط'],
  ['بی[ \\t]+معنی', '', 'بی‌معنی'],
  ['بی[ \\t]+معنا', '', 'بی‌معنا'],
  ['بی[ \\t]+خبر', '', 'بی‌خبر'],
  ['بی[ \\t]+خبری', '', 'بی‌خبری'],
  ['بی[ \\t]+حوصله', '', 'بی‌حوصله'],
  ['بی[ \\t]+حوصلگی', '', 'بی‌حوصلگی'],
  ['بی[ \\t]+گناه', '', 'بی‌گناه'],
  ['بی[ \\t]+گناهی', '', 'بی‌گناهی'],
  ['بی[ \\t]+قرار', '', 'بی‌قرار'],
  ['بی[ \\t]+قراری', '', 'بی‌قراری'],
  ['بی[ \\t]+رحم', '', 'بی‌رحم'],
  ['بی[ \\t]+رحمی', '', 'بی‌رحمی'],
  ['بی[ \\t]+رحمانه', '', 'بی‌رحمانه'],
  ['بی[ \\t]+انصاف', '', 'بی‌انصاف'],
  ['بی[ \\t]+انصافی', '', 'بی‌انصافی'],
  ['بی[ \\t]+اعتماد', '', 'بی‌اعتماد'],
  ['بی[ \\t]+اعتمادی', '', 'بی‌اعتمادی'],
  ['بی[ \\t]+اهمیت', '', 'بی‌اهمیت'],
  ['بی[ \\t]+ارزش', '', 'بی‌ارزش'],
  ['بی[ \\t]+صدا', '', 'بی‌صدا'],
  ['بی[ \\t]+طرف', '', 'بی‌طرف'],
  ['بی[ \\t]+طرفانه', '', 'بی‌طرفانه'],
  ['بی[ \\t]+ثبات', '', 'بی‌ثبات'],
  ['بی[ \\t]+ثباتی', '', 'بی‌ثباتی'],
  ['بی[ \\t]+پایان', '', 'بی‌پایان'],
  ['پیش[ \\t]+فرض', '', 'پیش‌فرض'],
  ['پیش[ \\t]+نمایش', '', 'پیش‌نمایش'],
  ['پیش[ \\t]+نیاز', '', 'پیش‌نیاز'],
  ['پیش[ \\t]+نویس', '', 'پیش‌نویس'],
  ['پیش[ \\t]+بینی', '', 'پیش‌بینی'],
  ['پس[ \\t]+زمینه', '', 'پس‌زمینه'],
  ['پس[ \\t]+انداز', '', 'پس‌انداز'],
  ['ثبت[ \\t]+نام', '', 'ثبت‌نام'],
  ['تصمیم[ \\t]+گیری', '', 'تصمیم‌گیری'],
  ['نتیجه[ \\t]+گیری', '', 'نتیجه‌گیری'],
  ['اندازه[ \\t]+گیری', '', 'اندازه‌گیری'],
  ['پشتیبان[ \\t]+گیری', '', 'پشتیبان‌گیری'],
  ['بهینه[ \\t]+سازی', '', 'بهینه‌سازی'],
  ['شخصی[ \\t]+سازی', '', 'شخصی‌سازی'],
  ['پیاده[ \\t]+سازی', '', 'پیاده‌سازی'],
  ['بومی[ \\t]+سازی', '', 'بومی‌سازی'],
  ['راه[ \\t]+اندازی', '', 'راه‌اندازی'],
  ['پاسخ[ \\t]+گویی', '', 'پاسخ‌گویی'],
  ['پاسخ[ \\t]+گو', '', 'پاسخ‌گو'],
  ['جمع[ \\t]+بندی', '', 'جمع‌بندی'],
  ['دسته[ \\t]+بندی', '', 'دسته‌بندی'],
  ['زمان[ \\t]+بندی', '', 'زمان‌بندی'],
  ['بسته[ \\t]+بندی', '', 'بسته‌بندی'],
  ['رتبه[ \\t]+بندی', '', 'رتبه‌بندی'],
  ['اولویت[ \\t]+بندی', '', 'اولویت‌بندی'],
  ['صفحه[ \\t]+بندی', '', 'صفحه‌بندی'],
  ['صفحه[ \\t]+کلید', '', 'صفحه‌کلید'],
  ['سرمایه[ \\t]+گذاری', '', 'سرمایه‌گذاری'],
  ['سرمایه[ \\t]+گذار', '', 'سرمایه‌گذار'],
  ['بهره[ \\t]+برداری', '', 'بهره‌برداری'],
  ['بهره[ \\t]+وری', '', 'بهره‌وری'],
  ['دانش[ \\t]+آموزان', '', 'دانش‌آموزان'],
  ['دانش[ \\t]+آموز', '', 'دانش‌آموز'],
  ['این[ \\t]+گونه', '', 'این‌گونه'],
  ['آن[ \\t]+گونه', '', 'آن‌گونه'],
  ['این[ \\t]+طور', '', 'این‌طور'],
  ['آن[ \\t]+طور', '', 'آن‌طور']
];

const COMPOUND_REPLACEMENTS: ReadonlyArray<readonly [RegExp, string]> = COMPOUND_PAIRS.map(
  ([pattern, lookahead, replacement]) => [
    new RegExp(
      `(?<![${PERSIAN_LETTERS_CLASS}\\u200C])(${pattern})(?![${PERSIAN_LETTERS_CLASS}\\u200C])${lookahead}`,
      'gu'
    ),
    replacement
  ]
);

const GENERAL_SUFFIXES = [
  'هایمان', 'هایتان', 'هایشان', 'هاییم', 'هایید', 'هایند',
  'هاشون', 'هاتون', 'هامو', 'هاتو', 'هاشو',
  'هایی', 'هایم', 'هایت', 'هایش', 'های', 'هاست', 'هام', 'هاش', 'ها',
  'ترین', 'ترند', 'تریم', 'ترید', 'تری', 'ترش', 'تر',
  'مان', 'تان', 'شان',
  'گر', 'گان',
  'ایم', 'اید', 'اند', 'ام', 'اش'
];

const HA_SUFFIXES = new Set(GENERAL_SUFFIXES.filter((s) => s.startsWith('ها')));

const GENERAL_SUFFIX_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}\\u200C])(${PERSIAN_WORD_PATTERN})[ \\t]+(${GENERAL_SUFFIXES.join('|')})(?![${PERSIAN_LETTERS_CLASS}\\u200C])`,
  'gu'
);

const HEH_EY_SUFFIX_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}\\u200C])([${PERSIAN_LETTERS_CLASS}]+(?:\\u200C[${PERSIAN_LETTERS_CLASS}]+)*ه)[ \\t]+(ای)(?![${PERSIAN_LETTERS_CLASS}\\u200C])`,
  'gu'
);

const HEH_EZAFE_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}\\u200C])([${PERSIAN_LETTERS_CLASS}]+(?:\\u200C[${PERSIAN_LETTERS_CLASS}]+)*ه)[ \\t]+ی(?=[ \\t]+[${PERSIAN_LETTERS_CLASS}A-Za-z0-9۰-۹\uE000«])`,
  'gu'
);

/** The final "ه" is pronounced, so "ی" joins without a half-space. */
const PRONOUNCED_HEH_STEMS = new Set(['گروه', 'کوه', 'انبوه', 'شکوه', 'اندوه', 'ستوه']);

const SUFFIX_LEFT_WORD_STOPLIST = new Set([
  'و', 'یا', 'که', 'را', 'از', 'به', 'با', 'در', 'بر', 'تا', 'اگر', 'اما', 'ولی',
  'چون', 'برای', 'است', 'هست', 'نیست', 'شد', 'بود', 'این', 'آن', 'نه', 'چه', 'کی',
  'هم', 'بسیار', 'حتی', 'فقط', 'تنها', 'بلکه', 'زیرا', 'گرچه', 'اگرچه', 'چنانچه',
  'هرچند', 'بنابراین', 'پس', 'سپس', 'نیز', 'هنوز', 'دیگر', 'شاید', 'وقتی', 'هنگامی',
  'اینکه', 'آنکه', 'می', 'نمی', 'هر', 'هیچ', 'کجا'
]);

const HEH_EY_BLOCKED_STEMS = new Set([
  ...SUFFIX_LEFT_WORD_STOPLIST,
  'همه', 'آنچه', 'هرچه', 'سه'
]);

const ALLOWED_GAR_STEMS = new Set([
  'کار', 'ویرایش', 'جستجو', 'تحلیل', 'پژوهش', 'طراحی', 'گزارش', 'مرور', 'درمان', 'روان',
  'آموزش', 'نمایش', 'آرایش', 'تصویر', 'تفسیر', 'حساب', 'صنعت', 'آهن', 'زر', 'مس',
  'تولید', 'تنظیم', 'مدد', 'امداد', 'غارت', 'توطئه', 'فتنه', 'جادو', 'سحر', 'کیمیا',
  'ریخته', 'تراش', 'شیشه', 'کوزه', 'رفو', 'خنیا', 'افسون', 'داد', 'ستم', 'بیداد',
  'خیر', 'شر', 'حیله', 'تقلب', 'تخریب', 'تصحیح', 'تأثیر'
]);

const SHAN_DIGNITY_BLOCKED_STEMS = new Set([
  'حفظ', 'رعایت', 'دارای', 'عدم', 'ارتقای', 'ارتقاء', 'باید', 'نباید', 'حرمت', 'مقام'
]);

const ARABIC_AL_FOLLOWING_WORDS = new Set([
  'القری', 'البنین', 'الفساد', 'الکتاب', 'المؤمنین'
]);

const SPECIAL_ENCLITIC_SUFFIXES = new Set(['ام', 'اش', 'ایم', 'اید', 'اند']);
const ALLOWED_NON_HEH_STEMS = new Set([
  'گفت', 'رفت', 'آمد', 'دید', 'خواند', 'نوشت', 'کرد', 'شد', 'بود', 'است',
  'کتاب', 'کار', 'دست', 'دل', 'سر', 'چشم'
]);
const BLOCKED_PRONOUN_STEMS = new Set([
  'من', 'تو', 'او', 'ما', 'شما', 'همه', 'هیچ', 'خود'
]);

function isPersianClassCode(unit: number): boolean {
  return (
    (unit >= 0x0621 && unit <= 0x0628) ||
    (unit >= 0x062a && unit <= 0x063a) ||
    (unit >= 0x0641 && unit <= 0x0642) ||
    (unit >= 0x0644 && unit <= 0x0648) ||
    (unit >= 0x064b && unit <= 0x065f) ||
    unit === 0x0670 ||
    unit === 0x067e ||
    unit === 0x0686 ||
    unit === 0x0698 ||
    unit === 0x06a9 ||
    unit === 0x06af ||
    unit === 0x06cc
  );
}

function previousPersianWord(text: string, beforeOffset: number): string | null {
  let idx = beforeOffset - 1;
  while (idx >= 0) {
    const u = text.charCodeAt(idx);
    if (u === 0x0020 || u === 0x0009) {
      idx -= 1;
    } else {
      break;
    }
  }
  if (idx < 0 || !isPersianClassCode(text.charCodeAt(idx))) {
    return null;
  }
  const end = idx + 1;
  while (idx >= 0 && isPersianClassCode(text.charCodeAt(idx))) {
    idx -= 1;
  }
  return text.slice(idx + 1, end);
}

function nextPersianWord(text: string, afterOffset: number): string | null {
  const len = text.length;
  let idx = afterOffset;
  while (idx < len) {
    const u = text.charCodeAt(idx);
    if (u === 0x0020 || u === 0x0009) {
      idx += 1;
    } else {
      break;
    }
  }
  if (idx >= len || !isPersianClassCode(text.charCodeAt(idx))) {
    return null;
  }
  const start = idx;
  while (idx < len && isPersianClassCode(text.charCodeAt(idx))) {
    idx += 1;
  }
  return text.slice(start, idx);
}

function replaceWithTemplateCount(
  regex: RegExp,
  text: string,
  replacement: string
): { text: string; count: number } {
  let count = 0;
  const updated = text.replace(regex, () => {
    count += 1;
    return replacement;
  });
  return { text: updated, count };
}

function normalizeHalfSpaces(text: string): { text: string; fixes: number } {
  let result = text;
  let fixes = 0;

  const cleanup1 = replaceWithTemplateCount(ZWNJ_DUPLICATE_REGEX, result, '\u200C');
  result = cleanup1.text;
  fixes += cleanup1.count;

  const cleanup2 = replaceWithTemplateCount(ZWNJ_BAD_BOUNDARY_REGEX, result, '');
  result = cleanup2.text;
  fixes += cleanup2.count;

  for (const [regex, replacement] of COMPOUND_REPLACEMENTS) {
    result = result.replace(regex, (match) => {
      if (replacement !== match) {
        fixes += 1;
      }
      return replacement;
    });
  }

  result = result.replace(
    MI_PREFIX_REGEX,
    (match, prefix: string, stem: string, offset: number, fullString: string) => {
      if (prefix === 'نمی') {
        if (NEMI_NEXT_WORD_STOPLIST.has(stem)) {
          return match;
        }
      } else {
        if (MI_NEXT_WORD_STOPLIST.has(stem)) {
          return match;
        }
        const prevWord = previousPersianWord(fullString, offset);
        if (prevWord !== null && MI_PREV_WORD_STOPLIST.has(prevWord)) {
          return match;
        }
      }
      const replacement = `${prefix}\u200C${stem}`;
      if (replacement !== match) {
        fixes += 1;
      }
      return replacement;
    }
  );

  for (let pass = 0; pass < 2; pass += 1) {
    let passCount = 0;
    result = result.replace(
      GENERAL_SUFFIX_REGEX,
      (match, stem: string, suffix: string, offset: number, fullString: string) => {
        if ((stem === 'این' || stem === 'آن') && HA_SUFFIXES.has(suffix)) {
          const replacement = `${stem}\u200C${suffix}`;
          if (replacement !== match) {
            passCount += 1;
          }
          return replacement;
        }
        if (stem === 'خیلی' && !HA_SUFFIXES.has(suffix)) {
          return match;
        }
        if (SUFFIX_LEFT_WORD_STOPLIST.has(stem)) {
          return match;
        }
        if (suffix === 'گر' && !ALLOWED_GAR_STEMS.has(stem)) {
          return match;
        }
        if (suffix === 'شان' && SHAN_DIGNITY_BLOCKED_STEMS.has(stem)) {
          return match;
        }
        if (suffix === 'ام') {
          const nextWord = nextPersianWord(fullString, offset + match.length);
          if (nextWord !== null && ARABIC_AL_FOLLOWING_WORDS.has(nextWord)) {
            return match;
          }
        }
        if (SPECIAL_ENCLITIC_SUFFIXES.has(suffix)) {
          if (!stem.endsWith('ه') && !ALLOWED_NON_HEH_STEMS.has(stem)) {
            if (Array.from(stem).length < 3 || BLOCKED_PRONOUN_STEMS.has(stem)) {
              return match;
            }
          }
        }
        const replacement = `${stem}\u200C${suffix}`;
        if (replacement !== match) {
          passCount += 1;
        }
        return replacement;
      }
    );
    fixes += passCount;
    if (passCount === 0) {
      break;
    }
  }

  result = result.replace(HEH_EY_SUFFIX_REGEX, (match, stem: string, suffix: string) => {
    if (HEH_EY_BLOCKED_STEMS.has(stem)) {
      return match;
    }
    const replacement = `${stem}\u200C${suffix}`;
    if (replacement !== match) {
      fixes += 1;
    }
    return replacement;
  });

  // Ezafe "ی" after a silent "ه" ("خانه ی ما" -> "خانه‌ی ما")
  result = result.replace(HEH_EZAFE_REGEX, (match, stem: string) => {
    if (stem.endsWith('اه') || PRONOUNCED_HEH_STEMS.has(stem) || SUFFIX_LEFT_WORD_STOPLIST.has(stem)) {
      return match;
    }
    fixes += 1;
    return `${stem}\u200Cی`;
  });

  const cleanupFinal = replaceWithTemplateCount(ZWNJ_BAD_BOUNDARY_REGEX, result, '');
  result = cleanupFinal.text;
  fixes += cleanupFinal.count;

  return { text: result, fixes };
}

const PERSIAN_QUOTED_REGEX = /"([^"\n]+)"/gu;
const PERSIAN_CURLY_QUOTED_REGEX = /“([^”\n]+)”/gu;
const MULTI_HORIZONTAL_SPACE_REGEX = /(?<=\S)[ \t]{2,}/gu;
const SPACE_BEFORE_PUNCTUATION_REGEX = /(?<=[^\[\s])[ \t]+([،؛؟.!:…»\)\]])/gu;
const SPACE_INSIDE_GUILLEMETS_OPEN_REGEX = /«[ \t]+/gu;
const SPACE_INSIDE_GUILLEMETS_CLOSE_REGEX = /[ \t]+»/gu;
const SPACE_INSIDE_PARENS_OPEN_REGEX = /\([ \t]+/gu;
const SPACE_INSIDE_PARENS_CLOSE_REGEX = /[ \t]+\)/gu;
const SPACE_INSIDE_BRACKETS_OPEN_REGEX = /\[[ \t]+(?=[^\]\s])/gu;
const SPACE_INSIDE_BRACKETS_CLOSE_REGEX = /(?<=[^\[\s])[ \t]+\]/gu;

const PUNCT_SET = new Set(['،', '؛', '؟', '.', '!', ':', '…']);
const WHITESPACE_CHAR_REGEX = /^\s$/u;

function protectedSpanEdgeCode(span: string, fromEnd: boolean): number | undefined {
  const scalars = Array.from(span);
  if (fromEnd) {
    for (let i = scalars.length - 1; i >= 0; i -= 1) {
      if (scalars[i] !== ' ' && scalars[i] !== '\t') {
        return scalars[i].codePointAt(0);
      }
    }
  } else {
    for (let i = 0; i < scalars.length; i += 1) {
      if (scalars[i] !== ' ' && scalars[i] !== '\t') {
        return scalars[i].codePointAt(0);
      }
    }
  }
  return undefined;
}

function effectiveScalar(
  chars: string[],
  index: number,
  protectedSpans: readonly string[],
  fromEnd: boolean
): { code: number; fromProtected: boolean } | undefined {
  if (index < 0 || index >= chars.length) {
    return undefined;
  }
  const code = chars[index].codePointAt(0);
  if (code === undefined) {
    return undefined;
  }
  if (fromEnd && code === PLACEHOLDER_END_CODE) {
    const pIdx = decodePlaceholderAtEnd(chars, index);
    if (pIdx !== null && pIdx < protectedSpans.length) {
      const edge = protectedSpanEdgeCode(protectedSpans[pIdx], true);
      if (edge !== undefined) {
        return { code: edge, fromProtected: true };
      }
    }
  } else if (!fromEnd && code === PLACEHOLDER_START_CODE) {
    const decoded = decodePlaceholderAtStart(chars, index);
    if (decoded !== null && decoded.index < protectedSpans.length) {
      const edge = protectedSpanEdgeCode(protectedSpans[decoded.index], false);
      if (edge !== undefined) {
        return { code: edge, fromProtected: true };
      }
    }
  }
  return { code, fromProtected: false };
}

function quotedNonPersianIndices(chars: string[]): Set<number> {
  const protectedIndices = new Set<number>();
  let i = 0;
  while (i < chars.length) {
    const ch = chars[i];
    if (ch === '"' || ch === '“') {
      const closing = ch === '"' ? '"' : '”';
      let j = i + 1;
      let foundClose: number | null = null;
      while (j < chars.length) {
        if (chars[j] === '\n' || chars[j] === '\r') {
          break;
        }
        if (chars[j] === closing) {
          foundClose = j;
          break;
        }
        j += 1;
      }
      if (foundClose !== null) {
        for (let k = i; k <= foundClose; k += 1) {
          protectedIndices.add(k);
        }
        i = foundClose + 1;
        continue;
      }
    }
    i += 1;
  }
  return protectedIndices;
}

const PARENTHESES_REGEX = /\(([^()\n]+)\)/gu;

/** Optional endings written in parentheses, as in "کتاب(ها)". */
const OPTIONAL_ENDINGS = new Set(['ها', 'های', 'هایی', 'ان', 'ات', 'ین', 'یان', 'گان', 'تر', 'ترین', 'ی', 'ای']);

/** "علی(دوست من)آمد" -> "علی (دوست من) آمد" */
function spaceAroundParentheses(text: string): { text: string; count: number } {
  let count = 0;
  const spaced = text.replace(PARENTHESES_REGEX, (match, inner: string, offset: number) => {
    if (Array.from(inner).length <= 1 || OPTIONAL_ENDINGS.has(inner)) {
      return match;
    }
    const end = offset + match.length;
    const before = offset > 0 && isPersianClassCode(text.charCodeAt(offset - 1)) ? ' ' : '';
    const after = end < text.length && isPersianClassCode(text.charCodeAt(end)) ? ' ' : '';
    count += before.length + after.length;
    return `${before}${match}${after}`;
  });
  return { text: spaced, count };
}

function ensureSingleSpaceAfterPunctuation(
  text: string,
  protectedSpans: readonly string[] = []
): { text: string; count: number } {
  const chars = Array.from(text);
  if (chars.length < 2) {
    return { text, count: 0 };
  }

  const out: string[] = [];
  let count = 0;

  for (let i = 0; i < chars.length; i += 1) {
    const ch = chars[i];

    if (ch === '«' && i > 0) {
      const prev = chars[i - 1];
      const prevCp = prev.codePointAt(0)!;
      const prevAllowsSpaceBeforeGuillemet =
        prev === '»' ||
        prev === ')' ||
        prev === ']' ||
        prev === '}' ||
        prevCp === PLACEHOLDER_END_CODE ||
        isPersianLetterCode(prevCp) ||
        isLatinLetterCode(prevCp) ||
        isAnyDigitCode(prevCp);
      if (prevAllowsSpaceBeforeGuillemet && out[out.length - 1] !== ' ') {
        out.push(' ');
        count += 1;
      }
    }

    out.push(ch);

    if (ch === '»' && i + 1 < chars.length) {
      const next = chars[i + 1];
      const nextCp = next.codePointAt(0)!;
      const shouldSpaceAfterGuillemet =
        next === '«' ||
        next === '(' ||
        nextCp === PLACEHOLDER_START_CODE ||
        isPersianLetterCode(nextCp) ||
        isLatinLetterCode(nextCp) ||
        isAnyDigitCode(nextCp);
      if (shouldSpaceAfterGuillemet) {
        out.push(' ');
        count += 1;
      }
      continue;
    }

    if (!PUNCT_SET.has(ch) || i + 1 >= chars.length) {
      continue;
    }
    const next = chars[i + 1];
    const prev = i > 0 ? chars[i - 1] : undefined;

    if (
      WHITESPACE_CHAR_REGEX.test(next) ||
      next === '»' ||
      next === ')' ||
      next === ']' ||
      next === '}' ||
      next === '"' ||
      next === '”' ||
      next === "'" ||
      PUNCT_SET.has(next) ||
      next === ',' ||
      next === ';' ||
      next === '?'
    ) {
      continue;
    }

    const prevEff = effectiveScalar(chars, i - 1, protectedSpans, true);
    const nextEff = effectiveScalar(chars, i + 1, protectedSpans, false);

    const prevIsDigit = prevEff !== undefined && isAnyDigitCode(prevEff.code);
    const nextIsDigit = nextEff !== undefined && isAnyDigitCode(nextEff.code);
    if ((ch === '.' || ch === ':' || ch === ',') && prevIsDigit && nextIsDigit) {
      continue;
    }

    if (ch === '.') {
      const prevIsAsciiAlnum =
        prevEff !== undefined &&
        (isLatinLetterCode(prevEff.code) || isAsciiDigitCode(prevEff.code));
      const nextIsLowerLatin = nextEff !== undefined && isLowercaseLatinCode(nextEff.code);
      const prevIsUpperLatin = prevEff !== undefined && isUppercaseLatinCode(prevEff.code);
      const nextIsUpperLatin = nextEff !== undefined && isUppercaseLatinCode(nextEff.code);
      if ((prevIsAsciiAlnum && nextIsLowerLatin) || (prevIsUpperLatin && nextIsUpperLatin)) {
        continue;
      }
    }

    if (ch === ':') {
      const prevIsAsciiAlnumOrColon =
        prev === ':' ||
        (prevEff !== undefined &&
          (isLatinLetterCode(prevEff.code) || isAsciiDigitCode(prevEff.code)));
      const nextIsAsciiAlnum =
        nextEff !== undefined &&
        (isLatinLetterCode(nextEff.code) || isAsciiDigitCode(nextEff.code));
      if (prevIsAsciiAlnumOrColon && nextIsAsciiAlnum) {
        continue;
      }
    }

    const nextCp = next.codePointAt(0)!;
    const shouldSpace =
      next === '«' ||
      next === '(' ||
      nextCp === PLACEHOLDER_START_CODE ||
      isPersianLetterCode(nextCp) ||
      isLatinLetterCode(nextCp) ||
      isAnyDigitCode(nextCp);

    if (shouldSpace) {
      out.push(' ');
      count += 1;
    }
  }

  return { text: out.join(''), count };
}

function normalizePunctuation(
  text: string,
  allowPersianPunctuation: boolean,
  protectedSpans: readonly string[] = []
): { text: string; fixes: number } {
  let result = text;
  let fixes = 0;

  if (allowPersianPunctuation) {
    for (const quoteRegex of [PERSIAN_QUOTED_REGEX, PERSIAN_CURLY_QUOTED_REGEX]) {
      result = result.replace(quoteRegex, (match, inner: string) => {
        if (!containsPersian(inner)) {
          return match;
        }
        const replacement = `«${inner}»`;
        if (replacement !== match) {
          fixes += 1;
        }
        return replacement;
      });
    }

    const chars = Array.from(result);
    const nonPersianQuoted = quotedNonPersianIndices(chars);
    const out: string[] = [];

    for (let i = 0; i < chars.length; i += 1) {
      const ch = chars[i];
      if (nonPersianQuoted.has(i)) {
        out.push(ch);
        continue;
      }

      const prevCp = i > 0 ? chars[i - 1].codePointAt(0) : undefined;
      const nextCp = i + 1 < chars.length ? chars[i + 1].codePointAt(0) : undefined;

      let prevNonSpaceIdx = i - 1;
      while (prevNonSpaceIdx >= 0 && (chars[prevNonSpaceIdx] === ' ' || chars[prevNonSpaceIdx] === '\t')) {
        prevNonSpaceIdx -= 1;
      }
      const prevNonSpace = effectiveScalar(chars, prevNonSpaceIdx, protectedSpans, true);

      let nextNonSpaceIdx = i + 1;
      while (
        nextNonSpaceIdx < chars.length &&
        (chars[nextNonSpaceIdx] === ' ' || chars[nextNonSpaceIdx] === '\t')
      ) {
        nextNonSpaceIdx += 1;
      }
      const nextNonSpace = effectiveScalar(chars, nextNonSpaceIdx, protectedSpans, false);

      const prevIsLatinish =
        prevNonSpace !== undefined &&
        (isLatinLetterCode(prevNonSpace.code) ||
          (prevNonSpace.fromProtected && isAnyDigitCode(prevNonSpace.code)));
      const nextIsLatinish =
        nextNonSpace !== undefined &&
        (isLatinLetterCode(nextNonSpace.code) ||
          (nextNonSpace.fromProtected && isAnyDigitCode(nextNonSpace.code)));
      const betweenLatin = prevIsLatinish && nextIsLatinish;

      if (ch === ',') {
        const betweenDigits =
          prevCp !== undefined &&
          isAnyDigitCode(prevCp) &&
          nextCp !== undefined &&
          isAnyDigitCode(nextCp);
        if (!betweenDigits && !betweenLatin) {
          out.push('،');
          fixes += 1;
        } else {
          out.push(ch);
        }
      } else if (ch === ';') {
        if (!betweenLatin) {
          out.push('؛');
          fixes += 1;
        } else {
          out.push(ch);
        }
      } else if (ch === '?') {
        out.push('؟');
        fixes += 1;
      } else {
        out.push(ch);
      }
    }

    result = out.join('');
  }

  const spaceRes = replaceWithTemplateCount(MULTI_HORIZONTAL_SPACE_REGEX, result, ' ');
  result = spaceRes.text;
  fixes += spaceRes.count;

  const insidePairs: ReadonlyArray<readonly [RegExp, string]> = [
    [SPACE_INSIDE_GUILLEMETS_OPEN_REGEX, '«'],
    [SPACE_INSIDE_GUILLEMETS_CLOSE_REGEX, '»'],
    [SPACE_INSIDE_PARENS_OPEN_REGEX, '('],
    [SPACE_INSIDE_PARENS_CLOSE_REGEX, ')'],
    [SPACE_INSIDE_BRACKETS_OPEN_REGEX, '['],
    [SPACE_INSIDE_BRACKETS_CLOSE_REGEX, ']']
  ];
  for (const [regex, template] of insidePairs) {
    const res = replaceWithTemplateCount(regex, result, template);
    result = res.text;
    fixes += res.count;
  }

  result = result.replace(SPACE_BEFORE_PUNCTUATION_REGEX, (_match, p1: string) => {
    fixes += 1;
    return p1;
  });

  if (allowPersianPunctuation) {
    const parens = spaceAroundParentheses(result);
    result = parens.text;
    fixes += parens.count;
  }

  const ensured = ensureSingleSpaceAfterPunctuation(result, protectedSpans);
  result = ensured.text;
  fixes += ensured.count;

  return { text: result, fixes };
}

const NUMBER_REGEX =
  /(?<![\p{L}\uE0010-9۰-۹٠-٩.,٬٫/:_])([0-9۰-۹٠-٩]{1,3}(?:,[0-9۰-۹٠-٩]{3})*)(?:\.([0-9۰-۹٠-٩]{1,6}))?(?![\p{L}\uE0000-9۰-۹٠-٩_]|[.,٬٫/:][0-9۰-۹٠-٩])/gu;
const PERSIAN_SEPARATOR_REGEX = /(?<=[0-9۰-۹٠-٩])[٬٫](?=[0-9۰-۹٠-٩])/gu;

/** 1,250.75 <-> ۱٬۲۵۰٫۷۵ (the digits themselves change in `convertDigits`). */
function convertNumberSeparators(text: string, mode: DigitConversionMode): { text: string; count: number } {
  let count = 0;
  if (mode === 'toLatin') {
    const latin = text.replace(PERSIAN_SEPARATOR_REGEX, (separator) => {
      count += 1;
      return separator === '٬' ? ',' : '.';
    });
    return { text: latin, count };
  }
  const persian = text.replace(
    NUMBER_REGEX,
    (number, _whole: string, fraction: string | undefined, offset: number) => {
      if (!/[.,]/.test(number) || (fraction !== undefined && isVersionContext(text, offset))) {
        return number;
      }
      count += 1;
      return number.replaceAll(',', '٬').replaceAll('.', '٫');
    }
  );
  return { text: persian, count };
}

function convertDigits(
  text: string,
  mode: DigitConversionMode
): { text: string; fixes: number } {
  if (mode === 'none') {
    return { text, fixes: 0 };
  }

  const separated = convertNumberSeparators(text, mode);
  let fixes = separated.count;
  const out: string[] = [];

  for (const ch of separated.text) {
    const v = ch.codePointAt(0)!;
    if (mode === 'toPersian') {
      if (v >= 0x0030 && v <= 0x0039) {
        out.push(String.fromCodePoint(0x06f0 + (v - 0x0030)));
        fixes += 1;
      } else if (v >= 0x0660 && v <= 0x0669) {
        out.push(String.fromCodePoint(0x06f0 + (v - 0x0660)));
        fixes += 1;
      } else {
        out.push(ch);
      }
    } else {
      if (v >= 0x06f0 && v <= 0x06f9) {
        out.push(String.fromCodePoint(0x0030 + (v - 0x06f0)));
        fixes += 1;
      } else if (v >= 0x0660 && v <= 0x0669) {
        out.push(String.fromCodePoint(0x0030 + (v - 0x0660)));
        fixes += 1;
      } else {
        out.push(ch);
      }
    }
  }

  return { text: out.join(''), fixes };
}

function normalizeSegmentBySegment(
  originalText: string,
  segments: readonly TextSegment[],
  proseHasPersian: boolean,
  options: NormalizerOptions
): NormalizerResult {
  let output = '';
  const stats: NormalizerStats = {
    zwnjFixes: 0,
    charFixes: 0,
    punctuationFixes: 0,
    digitFixes: 0
  };

  for (const segment of segments) {
    if (segment.kind === 'protected') {
      output += segment.text;
      continue;
    }

    let current = segment.text;

    if (options.normalizeCharacters) {
      const res = normalizeCharacters(current, options.digitConversion);
      current = res.text;
      stats.charFixes += res.fixes;
    }

    if (options.fixHalfSpace) {
      const res = normalizeHalfSpaces(current);
      current = res.text;
      stats.zwnjFixes += res.fixes;
    }

    if (options.fixPunctuation) {
      const res = normalizePunctuation(current, proseHasPersian || containsPersian(current));
      current = res.text;
      stats.punctuationFixes += res.fixes;
    }

    if (options.digitConversion !== 'none') {
      const res = convertDigits(current, options.digitConversion);
      current = res.text;
      stats.digitFixes += res.fixes;
    }

    output += current;
  }

  return {
    originalText,
    normalizedText: output,
    stats
  };
}

export function normalizePersian(
  text: string,
  options: NormalizerOptions = DEFAULT_NORMALIZER_OPTIONS
): NormalizerResult {
  if (!text) {
    return {
      originalText: text,
      normalizedText: text,
      stats: { zwnjFixes: 0, charFixes: 0, punctuationFixes: 0, digitFixes: 0 }
    };
  }

  const segments = splitIntoSegments(text);
  const proseHasPersian = segments.some((s) => s.kind === 'prose' && containsPersian(s.text));

  let hasReservedPUA = false;
  for (const ch of text) {
    const cp = ch.codePointAt(0)!;
    if (cp >= 0xe000 && cp <= 0xe01f) {
      hasReservedPUA = true;
      break;
    }
  }
  if (hasReservedPUA) {
    return normalizeSegmentBySegment(text, segments, proseHasPersian, options);
  }

  const protectedSpans: string[] = [];
  let working = '';
  for (const segment of segments) {
    if (segment.kind === 'protected') {
      const idx = protectedSpans.length;
      protectedSpans.push(segment.text);
      working += encodePlaceholder(idx);
    } else {
      working += segment.text;
    }
  }

  const stats: NormalizerStats = {
    zwnjFixes: 0,
    charFixes: 0,
    punctuationFixes: 0,
    digitFixes: 0
  };

  if (options.normalizeCharacters) {
    const res = normalizeCharacters(working, options.digitConversion);
    working = res.text;
    stats.charFixes += res.fixes;
  }

  if (options.fixHalfSpace) {
    const res = normalizeHalfSpaces(working);
    working = res.text;
    stats.zwnjFixes += res.fixes;
  }

  if (options.fixPunctuation) {
    const res = normalizePunctuation(working, proseHasPersian, protectedSpans);
    working = res.text;
    stats.punctuationFixes += res.fixes;
  }

  if (options.digitConversion !== 'none') {
    const res = convertDigits(working, options.digitConversion);
    working = res.text;
    stats.digitFixes += res.fixes;
  }

  const output = restorePlaceholders(working, protectedSpans);

  return {
    originalText: text,
    normalizedText: output,
    stats
  };
}
