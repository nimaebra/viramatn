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
  // URLs
  'https?://[^\\s\\)\\]\\}<>"\'«»؛،]+',
  'www\\.[^\\s\\)\\]\\}<>"\'«»؛،]+',
  // Emails
  '[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}',
  // Unix/macOS file paths with at least two path components or ~/ prefix
  '(?<![A-Za-z0-9_])~(?:/[A-Za-z0-9._\\-+~]+)+',
  '(?<![A-Za-z0-9_:/])(?:/[A-Za-z0-9._\\-+]+){2,}/?',
  // Semantic / dotted version numbers like v2.4.1 or 14.0.1-beta
  '(?<![\\p{L}\\d.])v?\\d+(?:\\.\\d+){1,3}(?:-[A-Za-z0-9.\\-]+)?(?![\\p{L}\\d.])',
  // ISO dates YYYY-MM-DD
  '(?<!\\d)\\d{4}-\\d{2}-\\d{2}(?!\\d)',
  // Hex colors or literals like #1A2B3C or 0xFF00
  '(?<![A-Za-z0-9_])0x[0-9A-Fa-f]+\\b',
  '(?<![A-Za-z0-9_])#[0-9A-Fa-f]{3,8}\\b',
  // Alphanumeric technical tokens combining Latin letters and ASCII digits (GPT-4o, UTF-8, iOS18, 4K)
  '(?<![\\p{L}\\d])(?:[A-Za-z]+[-_.]?\\d+[A-Za-z0-9.\\-_]*|\\d+[A-Za-z]+[A-Za-z0-9.\\-_]*)(?![\\p{L}\\d])'
];

const PROTECTED_REGEX = new RegExp(PROTECTED_PATTERNS.join('|'), 'gu');

export function splitIntoSegments(text: string): TextSegment[] {
  PROTECTED_REGEX.lastIndex = 0;
  const segments: TextSegment[] = [];
  let cursor = 0;
  let match: RegExpExecArray | null;

  while ((match = PROTECTED_REGEX.exec(text)) !== null) {
    const start = match.index;
    const matched = match[0];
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

function isAnyDigitCode(v: number): boolean {
  return (
    (v >= 0x0030 && v <= 0x0039) ||
    (v >= 0x0660 && v <= 0x0669) ||
    (v >= 0x06f0 && v <= 0x06f9)
  );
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
  'ساعة': 'ساعت'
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

  for (let i = 0; i < inputScalars.length; i += 1) {
    const scalar = inputScalars[i];
    const v = scalar.codePointAt(0)!;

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
  '\\u0621-\\u0628\\u062A-\\u063A\\u0641-\\u0642\\u0644-\\u0648\\u064E-\\u065F\\u067E\\u0686\\u0698\\u06A9\\u06AF\\u06CC\\u0647';
const PERSIAN_WORD_PATTERN = `[${PERSIAN_LETTERS_CLASS}]{2,}(?:\\u200C[${PERSIAN_LETTERS_CLASS}]+)*`;

const ZWNJ_DUPLICATE_REGEX = /\u200C{2,}/gu;
const ZWNJ_SPACE_AROUND_REGEX = new RegExp(
  `(?<=[${PERSIAN_LETTERS_CLASS}])[ \\t]*\\u200C[ \\t]*(?=[${PERSIAN_LETTERS_CLASS}])`,
  'gu'
);
const ZWNJ_BAD_BOUNDARY_REGEX = new RegExp(
  '(?:^|(?<=[\\s\\n.,،؛؟!«»()\\[\\]{}:;"\'A-Za-z0-9]))\\u200C|\\u200C(?:$|(?=[\\s\\n.,،؛؟!«»()\\[\\]{}:;"\'A-Za-z0-9]))',
  'gmu'
);

const MI_PREFIX_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}\\u200C])(ن?می)[ \\t]+([${PERSIAN_LETTERS_CLASS}]{2,})`,
  'gu'
);

const MI_NEXT_WORD_STOPLIST = new Set([
  'و', 'یا', 'که', 'را', 'از', 'به', 'با', 'در', 'بر', 'تا', 'اگر', 'اما', 'ولی',
  'چون', 'برای', 'است', 'هست', 'نیست', 'بود', 'شد', 'ناب', 'این', 'آن', 'هم', 'نه',
  'من', 'تو', 'او', 'ما', 'شما', 'ایشان', 'همه', 'هیچ', 'خود', 'چه', 'کی', 'کجا',
  'خوردن', 'نوش', 'فروش', 'گسار', 'خانه', 'کده'
]);

const COMPOUND_PAIRS: ReadonlyArray<readonly [string, string]> = [
  ['برنامه[ \\t]+نویسی', 'برنامه‌نویسی'],
  ['برنامه[ \\t]+نویسان', 'برنامه‌نویسان'],
  ['برنامه[ \\t]+نویس', 'برنامه‌نویس'],
  ['برنامه[ \\t]+ریزی', 'برنامه‌ریزی'],
  ['نیم[ \\t]+فاصله', 'نیم‌فاصله'],
  ['نرم[ \\t]+افزارهای', 'نرم‌افزارهای'],
  ['نرم[ \\t]+افزارها', 'نرم‌افزارها'],
  ['نرم[ \\t]+افزار', 'نرم‌افزار'],
  ['سخت[ \\t]+افزار', 'سخت‌افزار'],
  ['وب[ \\t]+سایت', 'وب‌سایت'],
  ['وب[ \\t]+لاگ', 'وب‌لاگ'],
  ['هم[ \\t]+زمان', 'هم‌زمان'],
  ['هم[ \\t]+چنین', 'هم‌چنین'],
  ['هم[ \\t]+اکنون', 'هم‌اکنون'],
  ['بین[ \\t]+المللی', 'بین‌المللی'],
  ['فوق[ \\t]+العاده', 'فوق‌العاده'],
  ['توسعه[ \\t]+دهندگان', 'توسعه‌دهندگان'],
  ['توسعه[ \\t]+دهنده', 'توسعه‌دهنده'],
  ['پیام[ \\t]+رسان', 'پیام‌رسان'],
  ['ویرایش[ \\t]+گر', 'ویرایش‌گر'],
  ['جستجو[ \\t]+گر', 'جستجو‌گر'],
  ['کتاب[ \\t]+خانه', 'کتاب‌خانه'],
  ['پایان[ \\t]+نامه', 'پایان‌نامه'],
  ['خوش[ \\t]+آمدید', 'خوش‌آمدید'],
  ['به[ \\t]+روزرسانی', 'به‌روزرسانی'],
  ['به[ \\t]+روز', 'به‌روز'],
  ['به[ \\t]+ویژه', 'به‌ویژه'],
  ['به[ \\t]+طور', 'به‌طور'],
  ['به[ \\t]+عنوان', 'به‌عنوان'],
  ['هیچ[ \\t]+کس', 'هیچ‌کس'],
  ['هیچ[ \\t]+یک', 'هیچ‌یک'],
  ['هیچ[ \\t]+کدام', 'هیچ‌کدام'],
  ['هیچ[ \\t]+وقت', 'هیچ‌وقت'],
  ['همه[ \\t]+چیز', 'همه‌چیز'],
  ['همه[ \\t]+جا', 'همه‌جا']
];

const COMPOUND_REPLACEMENTS: ReadonlyArray<readonly [RegExp, string]> = COMPOUND_PAIRS.map(
  ([pattern, replacement]) => [
    new RegExp(
      `(?<![${PERSIAN_LETTERS_CLASS}\\u200C])(${pattern})(?![${PERSIAN_LETTERS_CLASS}\\u200C])`,
      'gu'
    ),
    replacement
  ]
);

const GENERAL_SUFFIXES = [
  'هایمان', 'هایتان', 'هایشان', 'هایی', 'هایم', 'هایت', 'هایش', 'های', 'هاست', 'ها',
  'ترین', 'ترند', 'تریم', 'ترید', 'تری', 'ترش', 'تر',
  'مان', 'تان', 'شان',
  'گر', 'گان',
  'ایم', 'اید', 'اند', 'ام', 'اش'
];

const GENERAL_SUFFIX_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}\\u200C}])(${PERSIAN_WORD_PATTERN})[ \\t]+(${GENERAL_SUFFIXES.join('|')})(?![${PERSIAN_LETTERS_CLASS}\\u200C])`,
  'gu'
);

const HEH_EY_SUFFIX_REGEX = new RegExp(
  `(?<![${PERSIAN_LETTERS_CLASS}\\u200C}])(${PERSIAN_WORD_PATTERN}ه)[ \\t]+(ای)(?![${PERSIAN_LETTERS_CLASS}\\u200C])`,
  'gu'
);

const SUFFIX_LEFT_WORD_STOPLIST = new Set([
  'و', 'یا', 'که', 'را', 'از', 'به', 'با', 'در', 'بر', 'تا', 'اگر', 'اما', 'ولی',
  'چون', 'برای', 'است', 'هست', 'نیست', 'شد', 'بود', 'این', 'آن', 'نه', 'چه', 'کی'
]);

const SPECIAL_ENCLITIC_SUFFIXES = new Set(['ام', 'اش', 'ایم', 'اید', 'اند']);
const ALLOWED_NON_HEH_STEMS = new Set([
  'گفت', 'رفت', 'آمد', 'دید', 'خواند', 'نوشت', 'کرد', 'شد', 'بود', 'است',
  'کتاب', 'کار', 'دست', 'دل', 'سر', 'چشم'
]);
const BLOCKED_PRONOUN_STEMS = new Set([
  'من', 'تو', 'او', 'ما', 'شما', 'همه', 'هیچ', 'خود'
]);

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

  result = result.replace(ZWNJ_SPACE_AROUND_REGEX, (match) => {
    if (match === '\u200C') {
      return match;
    }
    fixes += 1;
    return '\u200C';
  });

  const cleanup3 = replaceWithTemplateCount(ZWNJ_BAD_BOUNDARY_REGEX, result, '');
  result = cleanup3.text;
  fixes += cleanup3.count;

  for (const [regex, replacement] of COMPOUND_REPLACEMENTS) {
    result = result.replace(regex, (match) => {
      if (replacement !== match) {
        fixes += 1;
      }
      return replacement;
    });
  }

  result = result.replace(MI_PREFIX_REGEX, (match, prefix: string, stem: string) => {
    if (MI_NEXT_WORD_STOPLIST.has(stem)) {
      return match;
    }
    const replacement = `${prefix}\u200C${stem}`;
    if (replacement !== match) {
      fixes += 1;
    }
    return replacement;
  });

  for (let pass = 0; pass < 2; pass += 1) {
    let passCount = 0;
    result = result.replace(GENERAL_SUFFIX_REGEX, (match, stem: string, suffix: string) => {
      if (SUFFIX_LEFT_WORD_STOPLIST.has(stem)) {
        return match;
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
    });
    fixes += passCount;
    if (passCount === 0) {
      break;
    }
  }

  result = result.replace(HEH_EY_SUFFIX_REGEX, (match, stem: string, suffix: string) => {
    const replacement = `${stem}\u200C${suffix}`;
    if (replacement !== match) {
      fixes += 1;
    }
    return replacement;
  });

  const cleanupFinal = replaceWithTemplateCount(ZWNJ_BAD_BOUNDARY_REGEX, result, '');
  result = cleanupFinal.text;
  fixes += cleanupFinal.count;

  return { text: result, fixes };
}

const PERSIAN_QUOTED_REGEX = /"([^"\n]+)"/gu;
const MULTI_HORIZONTAL_SPACE_REGEX = /(?<=\S)[ \t]{2,}/gu;
const SPACE_BEFORE_PUNCTUATION_REGEX = /[ \t]+([،؛؟.!:»\)\]])/gu;
const SPACE_INSIDE_GUILLEMETS_OPEN_REGEX = /«[ \t]+/gu;
const SPACE_INSIDE_GUILLEMETS_CLOSE_REGEX = /[ \t]+»/gu;
const SPACE_INSIDE_PARENS_OPEN_REGEX = /\([ \t]+/gu;
const SPACE_INSIDE_PARENS_CLOSE_REGEX = /[ \t]+\)/gu;

const PUNCT_SET = new Set(['،', '؛', '؟', '.', '!', ':']);
const WHITESPACE_CHAR_REGEX = /^\s$/u;

function ensureSingleSpaceAfterPunctuation(text: string): { text: string; count: number } {
  const chars = Array.from(text);
  if (chars.length < 2) {
    return { text, count: 0 };
  }

  const out: string[] = [];
  let count = 0;

  for (let i = 0; i < chars.length; i += 1) {
    const ch = chars[i];
    out.push(ch);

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
      PUNCT_SET.has(next) ||
      next === ',' ||
      next === ';' ||
      next === '?'
    ) {
      continue;
    }

    const prevIsDigit = prev !== undefined && isAnyDigitCode(prev.codePointAt(0)!);
    const nextIsDigit = isAnyDigitCode(next.codePointAt(0)!);
    if ((ch === '.' || ch === ':' || ch === ',') && prevIsDigit && nextIsDigit) {
      continue;
    }

    const nextCp = next.codePointAt(0)!;
    const shouldSpace =
      next === '«' ||
      next === '(' ||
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
  allowPersianPunctuation: boolean
): { text: string; fixes: number } {
  let result = text;
  let fixes = 0;

  if (allowPersianPunctuation) {
    result = result.replace(PERSIAN_QUOTED_REGEX, (match, inner: string) => {
      if (!containsPersian(inner)) {
        return match;
      }
      const replacement = `«${inner}»`;
      if (replacement !== match) {
        fixes += 1;
      }
      return replacement;
    });

    const chars = Array.from(result);
    const out: string[] = [];

    for (let i = 0; i < chars.length; i += 1) {
      const ch = chars[i];
      const prevCp = i > 0 ? chars[i - 1].codePointAt(0) : undefined;
      const nextCp = i + 1 < chars.length ? chars[i + 1].codePointAt(0) : undefined;

      let prevNonSpaceIdx = i - 1;
      while (prevNonSpaceIdx >= 0 && (chars[prevNonSpaceIdx] === ' ' || chars[prevNonSpaceIdx] === '\t')) {
        prevNonSpaceIdx -= 1;
      }
      const prevNonSpaceCp = prevNonSpaceIdx >= 0 ? chars[prevNonSpaceIdx].codePointAt(0) : undefined;

      let nextNonSpaceIdx = i + 1;
      while (
        nextNonSpaceIdx < chars.length &&
        (chars[nextNonSpaceIdx] === ' ' || chars[nextNonSpaceIdx] === '\t')
      ) {
        nextNonSpaceIdx += 1;
      }
      const nextNonSpaceCp =
        nextNonSpaceIdx < chars.length ? chars[nextNonSpaceIdx].codePointAt(0) : undefined;

      if (ch === ',') {
        const betweenDigits =
          prevCp !== undefined &&
          isAnyDigitCode(prevCp) &&
          nextCp !== undefined &&
          isAnyDigitCode(nextCp);
        const betweenLatin =
          prevNonSpaceCp !== undefined &&
          isLatinLetterCode(prevNonSpaceCp) &&
          nextNonSpaceCp !== undefined &&
          isLatinLetterCode(nextNonSpaceCp);
        if (!betweenDigits && !betweenLatin) {
          out.push('،');
          fixes += 1;
        } else {
          out.push(ch);
        }
      } else if (ch === ';') {
        const betweenLatin =
          prevNonSpaceCp !== undefined &&
          isLatinLetterCode(prevNonSpaceCp) &&
          nextNonSpaceCp !== undefined &&
          isLatinLetterCode(nextNonSpaceCp);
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
    [SPACE_INSIDE_PARENS_CLOSE_REGEX, ')']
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

  const ensured = ensureSingleSpaceAfterPunctuation(result);
  result = ensured.text;
  fixes += ensured.count;

  return { text: result, fixes };
}

function convertDigits(
  text: string,
  mode: DigitConversionMode
): { text: string; fixes: number } {
  if (mode === 'none') {
    return { text, fixes: 0 };
  }

  let fixes = 0;
  const out: string[] = [];

  for (const ch of text) {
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
  const wholeTextHasPersian = containsPersian(text);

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
      const res = normalizePunctuation(
        current,
        wholeTextHasPersian || containsPersian(current)
      );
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
    originalText: text,
    normalizedText: output,
    stats
  };
}
