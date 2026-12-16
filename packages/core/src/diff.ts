export type DiffOperation = 'equal' | 'delete' | 'insert';

export interface DiffSegment {
  id: number;
  operation: DiffOperation;
  text: string;
}

const TOKEN_PATTERN = [
  'https?://[^\\s\\)\\]\\}<>"\'«»؛،]+',
  '[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}',
  '\\r\\n|\\n',
  '[ \\t]+',
  '[\\p{L}\\p{M}\\p{N}\\u200C]+(?:[.\\-_/][\\p{L}\\p{M}\\p{N}\\u200C]+)*',
  '.'
].join('|');

const TOKEN_REGEX = new RegExp(TOKEN_PATTERN, 'gsu');

export function tokenizeText(text: string): string[] {
  if (!text) {
    return [];
  }
  TOKEN_REGEX.lastIndex = 0;
  const tokens: string[] = [];
  let match: RegExpExecArray | null;
  while ((match = TOKEN_REGEX.exec(text)) !== null) {
    tokens.push(match[0]);
    if (match[0].length === 0) {
      TOKEN_REGEX.lastIndex += 1;
    }
  }
  return tokens;
}

function myersDiff(a: string[], b: string[]): Array<[DiffOperation, string]> {
  const n = a.length;
  const m = b.length;
  const maxD = n + m;
  const offset = maxD;

  const v = new Int32Array(2 * maxD + 1);
  const trace: Int32Array[] = [];

  outer: for (let d = 0; d <= maxD; d += 1) {
    trace.push(v.slice());
    for (let k = -d; k <= d; k += 2) {
      const idx = k + offset;
      let x: number;
      if (k === -d || (k !== d && v[idx - 1] < v[idx + 1])) {
        x = v[idx + 1];
      } else {
        x = v[idx - 1] + 1;
      }
      let y = x - k;
      while (x < n && y < m && a[x] === b[y]) {
        x += 1;
        y += 1;
      }
      v[idx] = x;
      if (x >= n && y >= m) {
        break outer;
      }
    }
  }

  let x = n;
  let y = m;
  const reversed: Array<[DiffOperation, string]> = [];

  for (let d = trace.length - 1; d >= 0; d -= 1) {
    const vPrev = trace[d];
    const k = x - y;
    let prevK: number;
    if (k === -d || (k !== d && vPrev[k + offset - 1] < vPrev[k + offset + 1])) {
      prevK = k + 1;
    } else {
      prevK = k - 1;
    }
    const prevX = vPrev[prevK + offset];
    const prevY = prevX - prevK;

    while (x > prevX && y > prevY) {
      reversed.push(['equal', a[x - 1]]);
      x -= 1;
      y -= 1;
    }

    if (d > 0) {
      if (x === prevX) {
        reversed.push(['insert', b[y - 1]]);
      } else {
        reversed.push(['delete', a[x - 1]]);
      }
      x = prevX;
      y = prevY;
    }
  }

  reversed.reverse();
  return reversed;
}

function coalesce(raw: Array<[DiffOperation, string]>): DiffSegment[] {
  const merged: Array<[DiffOperation, string]> = [];
  for (const [op, text] of raw) {
    if (!text) continue;
    const last = merged[merged.length - 1];
    if (last && last[0] === op) {
      last[1] += text;
    } else {
      merged.push([op, text]);
    }
  }

  const ordered = merged;
  let i = 0;
  while (i + 1 < ordered.length) {
    if (ordered[i][0] === 'insert' && ordered[i + 1][0] === 'delete') {
      const tmp = ordered[i];
      ordered[i] = ordered[i + 1];
      ordered[i + 1] = tmp;
      if (i > 0) i -= 1;
    } else {
      i += 1;
    }
  }

  const finalList: Array<[DiffOperation, string]> = [];
  for (const [op, text] of ordered) {
    if (!text) continue;
    const last = finalList[finalList.length - 1];
    if (last && last[0] === op) {
      last[1] += text;
    } else {
      finalList.push([op, text]);
    }
  }

  return finalList.map(([operation, text], id) => ({ id, operation, text }));
}

export function diffText(original: string, revised: string): DiffSegment[] {
  if (original === revised) {
    return original ? [{ id: 0, operation: 'equal', text: original }] : [];
  }
  if (!original) {
    return [{ id: 0, operation: 'insert', text: revised }];
  }
  if (!revised) {
    return [{ id: 0, operation: 'delete', text: original }];
  }

  const oldTokens = tokenizeText(original);
  const newTokens = tokenizeText(revised);

  let prefixCount = 0;
  const minLen = Math.min(oldTokens.length, newTokens.length);
  while (prefixCount < minLen && oldTokens[prefixCount] === newTokens[prefixCount]) {
    prefixCount += 1;
  }

  let suffixCount = 0;
  while (
    suffixCount < minLen - prefixCount &&
    oldTokens[oldTokens.length - 1 - suffixCount] ===
      newTokens[newTokens.length - 1 - suffixCount]
  ) {
    suffixCount += 1;
  }

  const midOld = oldTokens.slice(prefixCount, oldTokens.length - suffixCount);
  const midNew = newTokens.slice(prefixCount, newTokens.length - suffixCount);

  const rawOps: Array<[DiffOperation, string]> = [];
  if (prefixCount > 0) {
    rawOps.push(['equal', oldTokens.slice(0, prefixCount).join('')]);
  }

  if (midOld.length === 0 && midNew.length > 0) {
    rawOps.push(['insert', midNew.join('')]);
  } else if (midNew.length === 0 && midOld.length > 0) {
    rawOps.push(['delete', midOld.join('')]);
  } else if (midOld.length > 0 || midNew.length > 0) {
    if (midOld.length + midNew.length > 2200) {
      rawOps.push(['delete', midOld.join('')]);
      rawOps.push(['insert', midNew.join('')]);
    } else {
      rawOps.push(...myersDiff(midOld, midNew));
    }
  }

  if (suffixCount > 0) {
    rawOps.push(['equal', oldTokens.slice(oldTokens.length - suffixCount).join('')]);
  }

  return coalesce(rawOps);
}

const LTR_RUN_PATTERN = [
  'https?://[^\\s\\)\\]\\}<>"\'«»؛،]+',
  '[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}',
  '(?<![A-Za-z0-9_])~(?:/[A-Za-z0-9._\\-+~]+)+',
  '(?<![A-Za-z0-9_:/])(?:/[A-Za-z0-9._\\-+]+){2,}/?',
  '[A-Za-z0-9][A-Za-z0-9._\\-+/:]*(?:[ \\t]+[A-Za-z0-9._\\-+/:]+)*'
].join('|');

const LTR_RUN_REGEX = new RegExp(LTR_RUN_PATTERN, 'gu');
const HAS_LATIN_OR_SYMBOL_REGEX = /[A-Za-z/@.]/;

export function isolateEmbeddedLTR(text: string): string {
  if (!text) return text;
  LTR_RUN_REGEX.lastIndex = 0;
  return text.replace(LTR_RUN_REGEX, (token) => {
    if (HAS_LATIN_OR_SYMBOL_REGEX.test(token)) {
      return `\u2066${token}\u2069`;
    }
    return token;
  });
}
