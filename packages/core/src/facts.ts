/** Words that may stand in for a number, such as «سه» or «سوم» for 3. */
const NUMBER_WORDS: Readonly<Record<number, readonly string[]>> = {
  0: ['صفر', 'zero'], 1: ['یک', 'یه', 'یکی', 'اول', 'یکم', 'one', 'first'],
  2: ['دو', 'دوم', 'two', 'second'], 3: ['سه', 'سوم', 'three', 'third'],
  4: ['چهار', 'چهارم', 'four'], 5: ['پنج', 'پنجم', 'five'], 6: ['شش', 'ششم', 'شیش', 'six'],
  7: ['هفت', 'هفتم', 'seven'], 8: ['هشت', 'هشتم', 'eight'], 9: ['نه', 'نهم', 'nine'],
  10: ['ده', 'دهم', 'ten'], 11: ['یازده', 'یازدهم', 'eleven'], 12: ['دوازده', 'دوازدهم', 'twelve'],
  13: ['سیزده', 'سیزدهم'], 14: ['چهارده', 'چهاردهم'], 15: ['پانزده', 'پانزدهم', 'پونزده'],
  16: ['شانزده', 'شانزدهم', 'شونزده'], 17: ['هفده', 'هفدهم'], 18: ['هجده', 'هجدهم'],
  19: ['نوزده', 'نوزدهم'], 20: ['بیست', 'بیستم', 'twenty'], 30: ['سی', 'thirty'],
  40: ['چهل', 'forty'], 50: ['پنجاه', 'fifty'], 60: ['شصت', 'sixty'], 70: ['هفتاد', 'seventy'],
  80: ['هشتاد', 'eighty'], 90: ['نود', 'ninety'], 100: ['صد', 'hundred'], 1000: ['هزار', 'thousand']
};
const UNITS: ReadonlyArray<readonly [number, string]> = [
  [1_000, 'هزار'],
  [1_000_000, 'میلیون'],
  [1_000_000_000, 'میلیارد']
];

const LINK = /(?:https?:\/\/|www\.)[^\s<>"«»،؛؟]+/g;
const EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g;
const LATIN_WORD = /[A-Za-z][A-Za-z0-9]*(?:[-._][A-Za-z0-9]+)*[+#]*/g;
const NUMBER = /[0-9]{1,3}(?:[,٬][0-9]{3})+(?![0-9])|[0-9]+/g;

/** Writes Persian and Arabic digits as ASCII. The length stays the same. */
function foldDigits(text: string): string {
  return text.replace(/[۰-۹٠-٩]/g, (digit) => String(digit.charCodeAt(0) & 0xf));
}

const canonical = (number: string) => number.replace(/[,٬]/g, '').replace(/^0+(?=.)/, '');
const compact = (text: string) => text.toLowerCase().replace(/[^a-z0-9+#]/g, '');
const bareLink = (link: string) =>
  link.toLowerCase().replace(/^https?:\/\//, '').replace(/^www\./, '').replace(/\/+$/, '');

/** A capital letter, digit or symbol sets a name such as SwiftUI or C# apart from an ordinary word. */
const isName = (word: string) => word.length >= 2 && word.toLowerCase() !== 'ok' && /[A-Z0-9+#]/.test(word);

function isMostlyPersian(text: string): boolean {
  const persian = text.match(/(?=\p{Alphabetic})[\u0600-\u06ff]/gu)?.length ?? 0;
  const latin = text.match(/[A-Za-z]/g)?.length ?? 0;
  return persian > 0 && persian * 2 >= latin;
}

/**
 * The facts of `original` that `revised` no longer has: numbers, links, email addresses and names
 * in Latin script. It runs on the device and uses no tokens. Keep it in step with `FactGuard.swift`.
 */
export function missingFacts(original: string, revised: string): string[] {
  let rest = foldDigits(original);
  const target = foldDigits(revised);
  const targetLower = target.toLowerCase();
  const missing = new Set<string>();

  // Each kind is removed once checked, so a digit inside a link is not checked again.
  const take = (pattern: RegExp, isKept: (text: string, end: number) => boolean) => {
    for (const match of [...rest.matchAll(pattern)]) {
      const text = pattern === LINK ? match[0].replace(/[.,;:!?)\]}']+$/, '') : match[0];
      const end = match.index + text.length;
      if (!isKept(text, end)) missing.add(original.slice(match.index, end));
      rest = rest.slice(0, match.index) + ' '.repeat(text.length) + rest.slice(end);
    }
  };

  take(LINK, (text) => targetLower.includes(bareLink(text)));
  take(EMAIL, (text) => targetLower.includes(text.toLowerCase()));

  // In a text that is not Persian, ordinary Latin words are expected to change.
  const checksNames = isMostlyPersian(original);
  const targetNames = new Set((target.match(LATIN_WORD) ?? []).map(compact));
  const targetCompact = compact(target);
  take(LATIN_WORD, (text) => {
    if (!checksNames || !isName(text)) return true;
    const name = compact(text);
    return targetNames.has(name) || (name.length >= 4 && targetCompact.includes(name));
  });

  const numbers = new Set((target.match(NUMBER) ?? []).map(canonical));
  const words = new Set(targetLower.split(/[^\p{L}\p{M}]+/u));
  const appears = (value: string) =>
    numbers.has(value) || (NUMBER_WORDS[Number(value)] ?? []).some((word) => words.has(word));
  take(NUMBER, (text, end) => {
    const value = canonical(text);
    if (appears(value)) return true;
    const amount = Number(value);
    const following = rest.slice(end).trimStart();
    return UNITS.some(
      ([unit, word]) =>
        (following.startsWith(word) && numbers.has(String(amount * unit))) ||
        (amount > 0 && amount % unit === 0 && words.has(word) && appears(String(amount / unit)))
    );
  });
  return [...missing];
}
