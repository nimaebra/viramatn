import { SHARED_PROVIDERS } from './generated/shared-data.ts';
import {
  recommendedTemperature,
  type LLMConfiguration,
  type LLMProviderKind,
  type RefinementRequest,
  type TokenUsage
} from './models.ts';
import { buildSystemPrompt, buildUserPrompt } from './presets.ts';

const PREAMBLE_REGEX =
  /^\s*(?:متن\s*(?:ویرایش|اصلاح|غلط\u200Cگیری)[\u200C\s]?شده|متن\s*نهایی|نسخهٔ?\s*(?:ویرایش|اصلاح)[\u200C\s]?شده|(?:edited|corrected|revised|proofread)\s+(?:text|version))\s*[:：]\s*\n/iu;

export function cleanLLMOutput(raw: string): string {
  let text = raw.trim();

  if (text.startsWith('```')) {
    const lines = text.split('\n');
    if (lines.length >= 2 && lines[0].startsWith('```') && lines[lines.length - 1].trim() === '```') {
      text = lines.slice(1, -1).join('\n').trim();
    }
  }

  if (text.length > 0 && ('<text>'.startsWith(text) || '<instruction>'.startsWith(text))) {
    return '';
  }

  if (text.startsWith('<instruction>')) {
    const closeIdx = text.indexOf('</instruction>');
    if (closeIdx !== -1) {
      text = text.slice(closeIdx + '</instruction>'.length).trim();
    } else {
      text = text.slice('<instruction>'.length).trim();
    }
  }

  if (text.startsWith('<text>')) {
    text = text.slice('<text>'.length).trim();
  }

  if (text.endsWith('</text>')) {
    text = text.slice(0, -'</text>'.length).trim();
  } else if (text.endsWith('</instruction>')) {
    text = text.slice(0, -'</instruction>'.length).trim();
  } else {
    for (let k = 6; k >= 2; k -= 1) {
      if (text.endsWith('</text>'.slice(0, k))) {
        text = text.slice(0, -k).trim();
        break;
      }
    }
  }

  const preambleMatch = text.match(PREAMBLE_REGEX);
  if (preambleMatch) {
    text = text.slice(preambleMatch[0].length).trim();
  }

  if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
    const inner = text.slice(1, -1);
    if (!inner.includes('"')) {
      text = inner;
    }
  }

  return text;
}

const MAX_COMPARABLE_LENGTH = 6000;
const WHITESPACE_OR_NEWLINE = /^\s$/u;
const PUNCT_OR_SYMBOL = /^[\p{P}\p{S}]$/u;

function proofreadSkeleton(text: string): number[] {
  const result: number[] = [];
  for (const ch of text) {
    const v = ch.codePointAt(0)!;
    if (WHITESPACE_OR_NEWLINE.test(ch)) {
      continue;
    }
    if (
      v === 0x200c ||
      v === 0x200d ||
      v === 0x0640 ||
      (v >= 0x064b && v <= 0x065f) ||
      v === 0x0670
    ) {
      continue;
    }
    if (PUNCT_OR_SYMBOL.test(ch)) {
      continue;
    }

    if (v === 0x064a || v === 0x0649) {
      result.push(0x06cc);
    } else if (v === 0x0643) {
      result.push(0x06a9);
    } else if (v >= 0x06f0 && v <= 0x06f9) {
      result.push(0x0030 + (v - 0x06f0));
    } else if (v >= 0x0660 && v <= 0x0669) {
      result.push(0x0030 + (v - 0x0660));
    } else if (v >= 0x0041 && v <= 0x005a) {
      result.push(v + 32);
    } else {
      result.push(v);
    }
  }
  return result;
}

function levenshtein(a: number[], b: number[]): number {
  if (a.length === 0) return b.length;
  if (b.length === 0) return a.length;

  const [short, long] = a.length <= b.length ? [a, b] : [b, a];
  let prev = Array.from({ length: short.length + 1 }, (_, i) => i);
  let curr = new Array<number>(short.length + 1).fill(0);

  for (let i = 1; i <= long.length; i += 1) {
    curr[0] = i;
    const longVal = long[i - 1];
    for (let j = 1; j <= short.length; j += 1) {
      const cost = longVal === short[j - 1] ? 0 : 1;
      const del = prev[j] + 1;
      const ins = curr[j - 1] + 1;
      const sub = prev[j - 1] + cost;
      curr[j] = Math.min(del, ins, sub);
    }
    const tmp = prev;
    prev = curr;
    curr = tmp;
  }

  return prev[short.length];
}

export function isAcceptableProofread(original: string, revised: string): boolean {
  const a = proofreadSkeleton(original);
  const b = proofreadSkeleton(revised);
  const maxLen = Math.max(a.length, b.length);
  if (maxLen === 0 || maxLen > MAX_COMPARABLE_LENGTH) {
    return true;
  }
  const allowed = Math.max(4, Math.ceil(maxLen * 0.25));
  return levenshtein(a, b) <= allowed;
}

export function isRunawayStream(accumulatedText: string, inputCharCount: number): boolean {
  const maxCharacters = Math.max(inputCharCount * 5, 6000);
  if (accumulatedText.length > maxCharacters) {
    return true;
  }
  const repeatWindowSize = 24;
  const repeatThreshold = 6;
  const neededLength = repeatWindowSize * repeatThreshold;
  if (accumulatedText.length < neededLength) {
    return false;
  }
  const suffix = accumulatedText.slice(-neededLength);
  const unit = suffix.slice(-repeatWindowSize);
  if (unit.trim().length === 0) {
    return false;
  }
  return suffix === unit.repeat(repeatThreshold);
}

export function getProviderMeta(provider: LLMProviderKind) {
  return SHARED_PROVIDERS.find((p) => p.id === provider) ?? SHARED_PROVIDERS[0];
}

function chatCompletionsURL(baseURL: string): string | null {
  const trimmed = baseURL.trim().replace(/\/+$/, '');
  if (!trimmed) return null;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
      return null;
    }
    if (!parsed.pathname.endsWith('/chat/completions')) {
      parsed.pathname = `${parsed.pathname.replace(/\/+$/, '')}/chat/completions`;
    }
    return parsed.toString();
  } catch {
    return null;
  }
}

function ollamaTagsURL(baseURL: string): string | null {
  const fallback = getProviderMeta('ollama').defaultBaseURL;
  const trimmed = baseURL.trim().replace(/\/+$/, '') || fallback;
  try {
    const parsed = new URL(trimmed);
    if (parsed.pathname.endsWith('/v1')) {
      parsed.pathname = parsed.pathname.slice(0, -3);
    }
    parsed.pathname = `${parsed.pathname.replace(/\/+$/, '')}/api/tags`;
    return parsed.toString();
  } catch {
    return null;
  }
}

function extractAPIErrorMessage(body: string): string {
  try {
    const parsed = JSON.parse(body) as { error?: { message?: string } };
    if (parsed?.error?.message) {
      return parsed.error.message;
    }
  } catch {
    // ignore JSON error
  }
  return body.slice(0, 240).trim();
}

function mapHTTPError(status: number, body: string, model: string): Error {
  const msg = extractAPIErrorMessage(body);
  if (status === 401 || status === 403) {
    return new Error('API key is invalid or unauthorized (401/403).');
  }
  if (status === 404) {
    if (msg.toLowerCase().includes('model') || model.length > 0) {
      return new Error(`Model '${model}' was not found or is unavailable.`);
    }
    return new Error(msg || `HTTP ${status}`);
  }
  if (status === 429) {
    return new Error('Rate limit reached (HTTP 429). Please wait a moment and try again.');
  }
  return new Error(msg ? `Server error (${status}): ${msg}` : `Server error (${status})`);
}

function buildHeaders(
  provider: LLMProviderKind,
  apiKey: string | undefined,
  stream: boolean
): Record<string, string> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json'
  };
  if (stream) {
    headers['Accept'] = 'text/event-stream';
  }
  const trimmedKey = apiKey?.trim();
  if (trimmedKey) {
    headers['Authorization'] = `Bearer ${trimmedKey}`;
  }
  if (provider === 'openRouter') {
    headers['HTTP-Referer'] = 'https://github.com/nimaebra/viramatn';
    headers['X-Title'] = 'ViraMatn';
  }
  return headers;
}

export interface StreamRefinementParams {
  request: RefinementRequest;
  config: LLMConfiguration;
  apiKey?: string;
  signal?: AbortSignal;
  onDelta: (delta: string) => void;
  onUsage?: (usage: TokenUsage) => void;
}

export async function streamRefinement(params: StreamRefinementParams): Promise<string> {
  const { request, config, apiKey, signal, onDelta, onUsage } = params;
  const meta = getProviderMeta(config.provider);
  const trimmedKey = apiKey?.trim() ?? '';

  if (meta.requiresAPIKey && trimmedKey.length === 0) {
    throw new Error(`API key for ${meta.displayNameEn} is not configured.`);
  }

  const endpoint = chatCompletionsURL(config.baseURL || meta.defaultBaseURL);
  if (!endpoint) {
    throw new Error('The configured Base URL is invalid.');
  }

  const systemPrompt = buildSystemPrompt(request);
  const userPrompt = buildUserPrompt(request);
  const includeUsage =
    config.provider === 'gemini' ||
    config.provider === 'groq' ||
    config.provider === 'openRouter' ||
    config.provider === 'deepSeek';

  const body: Record<string, unknown> = {
    model: config.model || meta.defaultModel,
    messages: [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userPrompt }
    ],
    temperature: recommendedTemperature(request),
    stream: true
  };
  if (config.maxOutputTokens != null) {
    body.max_tokens = config.maxOutputTokens;
  }
  if (includeUsage) {
    body.stream_options = { include_usage: true };
  }

  let response: Response;
  try {
    response = await fetch(endpoint, {
      method: 'POST',
      headers: buildHeaders(config.provider, trimmedKey, true),
      body: JSON.stringify(body),
      signal
    });
  } catch (err) {
    if (signal?.aborted) {
      throw new Error('Request cancelled.');
    }
    if (config.provider === 'ollama') {
      throw new Error('Local Ollama is not running or unreachable.');
    }
    throw new Error(err instanceof Error ? err.message : 'Network error');
  }

  if (!response.ok) {
    const errBody = await response.text().catch(() => '');
    throw mapHTTPError(response.status, errBody, config.model);
  }

  if (!response.body) {
    throw new Error('The model returned an empty response.');
  }

  const reader = response.body.getReader();
  const decoder = new TextDecoder('utf-8');
  let buffer = '';
  let accumulated = '';
  let emittedAny = false;
  let reportedUsage: TokenUsage | null = null;

  while (true) {
    if (signal?.aborted) {
      await reader.cancel().catch(() => {});
      throw new Error('Request cancelled.');
    }

    const { done, value } = await reader.read();
    if (done) {
      break;
    }

    buffer += decoder.decode(value, { stream: true });
    const lines = buffer.split(/\r?\n/);
    buffer = lines.pop() ?? '';

    for (const rawLine of lines) {
      const trimmed = rawLine.trim();
      if (!trimmed) continue;
      if (trimmed === 'data: [DONE]' || trimmed === '[DONE]') {
        buffer = '';
        break;
      }

      const payload = trimmed.startsWith('data:') ? trimmed.slice(5).trim() : trimmed;
      if (!payload || payload === '[DONE]') continue;

      let parsed: {
        choices?: Array<{ delta?: { content?: string }; message?: { content?: string } }>;
        usage?: { prompt_tokens?: number; completion_tokens?: number; total_tokens?: number };
      };
      try {
        parsed = JSON.parse(payload);
      } catch {
        continue;
      }

      if (parsed.usage) {
        const promptTokens = Math.max(0, parsed.usage.prompt_tokens ?? 0);
        const completionTokens = Math.max(0, parsed.usage.completion_tokens ?? 0);
        reportedUsage = {
          promptTokens,
          completionTokens,
          totalTokens: Math.max(0, parsed.usage.total_tokens ?? promptTokens + completionTokens),
          isEstimated: false
        };
      }

      const content =
        parsed.choices?.[0]?.delta?.content ?? parsed.choices?.[0]?.message?.content ?? '';
      if (content) {
        emittedAny = true;
        accumulated += content;
        if (isRunawayStream(accumulated, request.text.length)) {
          await reader.cancel().catch(() => {});
          throw new Error('Model output appeared stuck in a loop and was stopped safely.');
        }
        onDelta(content);
      }
    }
  }

  if (!emittedAny) {
    throw new Error('The model returned an empty response.');
  }

  if (reportedUsage && onUsage) {
    onUsage(reportedUsage);
  }

  return cleanLLMOutput(accumulated);
}

export async function testConnection(
  config: LLMConfiguration,
  apiKey?: string
): Promise<string> {
  const meta = getProviderMeta(config.provider);
  if (config.provider === 'ollama') {
    const models = await fetchOllamaModels(config.baseURL || meta.defaultBaseURL);
    if (models.length === 0) {
      return 'Ollama is running (no models installed yet)';
    }
    return `Ollama connected (${models.length} models)`;
  }

  const trimmedKey = apiKey?.trim() ?? '';
  if (meta.requiresAPIKey && trimmedKey.length === 0) {
    throw new Error(`API key for ${meta.displayNameEn} is not configured.`);
  }

  const endpoint = chatCompletionsURL(config.baseURL || meta.defaultBaseURL);
  if (!endpoint) {
    throw new Error('The configured Base URL is invalid.');
  }

  const response = await fetch(endpoint, {
    method: 'POST',
    headers: buildHeaders(config.provider, trimmedKey, false),
    body: JSON.stringify({
      model: config.model || meta.defaultModel,
      messages: [
        { role: 'system', content: 'Reply with OK.' },
        { role: 'user', content: 'OK' }
      ],
      temperature: 0,
      stream: false,
      max_tokens: 16
    })
  });

  if (!response.ok) {
    const body = await response.text().catch(() => '');
    throw mapHTTPError(response.status, body, config.model);
  }

  const data = (await response.json().catch(() => null)) as {
    choices?: Array<{ message?: { content?: string } }>;
  } | null;
  const reply = data?.choices?.[0]?.message?.content?.trim() ?? 'OK';
  return reply || 'OK';
}

export async function fetchOllamaModels(baseURL: string): Promise<string[]> {
  const tagsURL = ollamaTagsURL(baseURL);
  if (!tagsURL) {
    throw new Error('The configured Base URL is invalid.');
  }

  let response: Response;
  try {
    response = await fetch(tagsURL, { method: 'GET' });
  } catch {
    throw new Error('Local Ollama is not running or unreachable.');
  }

  if (!response.ok) {
    const body = await response.text().catch(() => '');
    throw mapHTTPError(response.status, body, '');
  }

  const data = (await response.json()) as { models?: Array<{ name: string }> };
  return (data.models ?? []).map((m) => m.name);
}
