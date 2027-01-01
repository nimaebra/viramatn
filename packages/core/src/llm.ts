import {
  getProviderMeta,
  recommendedTemperature,
  type LLMConfiguration,
  type LLMProviderKind,
  type RefinementRequest,
  type TokenUsage
} from './models.ts';
import { estimateTokens } from './guardrails.ts';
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

export type LLMErrorCode =
  | 'missingKey'
  | 'invalidBaseURL'
  | 'insecureBaseURL'
  | 'unauthorized'
  | 'rateLimited'
  | 'modelNotFound'
  | 'ollamaNotRunning'
  | 'network'
  | 'server'
  | 'empty'
  | 'incomplete'
  | 'runaway'
  | 'cancelled'
  | 'inputTooLong'
  | 'rateLimitGuard'
  | 'budgetReached';

/** An AI request failure. `code` lets the UI show a localized message; `message` is the English detail. */
export class LLMRequestError extends Error {
  readonly code: LLMErrorCode;

  constructor(code: LLMErrorCode, message: string) {
    super(message);
    this.name = 'LLMRequestError';
    this.code = code;
  }
}

const incomplete = () =>
  new LLMRequestError('incomplete', 'The answer was cut off before it finished.');

/**
 * True when a key sent to this address could be read on the network:
 * plain http to anything but this computer.
 */
export function exposesKey(baseURL: string): boolean {
  let url: URL;
  try {
    url = new URL(baseURL.trim());
  } catch {
    return false;
  }
  if (url.protocol !== 'http:') return false;
  const host = url.hostname;
  return !(host === 'localhost' || host.endsWith('.localhost') || host === '127.0.0.1' || host === '[::1]');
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

function mapHTTPError(status: number, msg: string, model: string): LLMRequestError {
  if (status === 401 || status === 403) {
    return new LLMRequestError('unauthorized', 'API key is invalid or unauthorized (401/403).');
  }
  if (status === 404) {
    if (msg.toLowerCase().includes('model') || model.length > 0) {
      return new LLMRequestError('modelNotFound', `Model '${model}' was not found or is unavailable.`);
    }
    return new LLMRequestError('server', msg || `HTTP ${status}`);
  }
  if (status === 429) {
    return new LLMRequestError(
      'rateLimited',
      'Rate limit reached (HTTP 429). Please wait a moment and try again.'
    );
  }
  return new LLMRequestError('server', msg ? `Server error (${status}): ${msg}` : `Server error (${status})`);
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

/** Changes made to a request after a provider rejected one of its optional parameters. */
export type RequestAdaptation =
  | 'completionTokensKey'
  | 'dropTemperature'
  | 'dropStreamOptions'
  | 'dropReasoning';

const REASONING_KEYS = ['reasoning_effort', 'include_reasoning', 'thinking'] as const;

/** Extra output tokens for hidden reasoning, which counts against the provider's limit. */
const REASONING_HEADROOM_TOKENS = 1024;

export function buildChatBody(options: {
  config: LLMConfiguration;
  systemPrompt: string;
  userPrompt: string;
  temperature: number;
  stream: boolean;
  adaptations: ReadonlySet<RequestAdaptation>;
}): Record<string, unknown> {
  const { config, adaptations } = options;
  const meta = getProviderMeta(config.provider);
  const model = config.model || meta.defaultModel;
  const params = Object.hasOwn(meta.modelParams, model) ? meta.modelParams[model] : {};

  const body: Record<string, unknown> = {
    model,
    messages: [
      { role: 'system', content: options.systemPrompt },
      { role: 'user', content: options.userPrompt }
    ],
    stream: options.stream
  };
  if (!adaptations.has('dropTemperature')) {
    body.temperature = options.temperature;
  }
  if (!adaptations.has('dropReasoning')) {
    if (params.reasoningEffort) body.reasoning_effort = params.reasoningEffort;
    if (params.includeReasoning !== undefined) body.include_reasoning = params.includeReasoning;
    if (params.thinking) body.thinking = { type: params.thinking };
  }
  if (config.maxOutputTokens != null) {
    const reasons = body.reasoning_effort !== 'none' && params.thinking !== 'disabled';
    const key = adaptations.has('completionTokensKey') ? 'max_completion_tokens' : 'max_tokens';
    body[key] = config.maxOutputTokens + (reasons ? REASONING_HEADROOM_TOKENS : 0);
  }
  if (
    options.stream &&
    !adaptations.has('dropStreamOptions') &&
    config.provider !== 'ollama' &&
    config.provider !== 'custom'
  ) {
    body.stream_options = { include_usage: true };
  }
  return body;
}

/** Picks the parameter to change after an HTTP 400/422, or null when nothing optional is left. */
export function nextAdaptation(
  body: Record<string, unknown>,
  errorMessage: string
): RequestAdaptation | null {
  const msg = errorMessage.toLowerCase();
  if ('max_tokens' in body && msg.includes('max_tokens')) return 'completionTokensKey';
  if ('temperature' in body && msg.includes('temperature')) return 'dropTemperature';
  if ('stream_options' in body && msg.includes('stream_options')) return 'dropStreamOptions';
  if (REASONING_KEYS.some((key) => key in body)) return 'dropReasoning';
  return null;
}

/** Remembers what each endpoint rejected, so only the first request pays for the retry. */
const learnedAdaptations = new Map<string, Set<RequestAdaptation>>();

async function postChat(options: {
  config: LLMConfiguration;
  apiKey: string | undefined;
  systemPrompt: string;
  userPrompt: string;
  temperature: number;
  stream: boolean;
  signal?: AbortSignal;
}): Promise<Response> {
  const { config, signal } = options;
  const meta = getProviderMeta(config.provider);
  const apiKey = options.apiKey?.trim() ?? '';
  if (meta.requiresAPIKey && apiKey.length === 0) {
    throw new LLMRequestError('missingKey', `API key for ${meta.displayNameEn} is not configured.`);
  }
  const endpoint = chatCompletionsURL(config.baseURL || meta.defaultBaseURL);
  if (!endpoint) {
    throw new LLMRequestError('invalidBaseURL', 'The configured Base URL is invalid.');
  }

  if (apiKey && exposesKey(endpoint)) {
    throw new LLMRequestError('insecureBaseURL', 'The key was not sent because the address is not encrypted.');
  }

  const memoryKey = `${endpoint}|${config.model}`;
  const adaptations = new Set(learnedAdaptations.get(memoryKey));

  while (true) {
    const body = buildChatBody({ ...options, adaptations });
    let response: Response;
    try {
      response = await fetch(endpoint, {
        method: 'POST',
        headers: buildHeaders(config.provider, apiKey, options.stream),
        body: JSON.stringify(body),
        signal
      });
    } catch (err) {
      if (signal?.aborted) {
        throw new LLMRequestError('cancelled', 'Request cancelled.');
      }
      if (config.provider === 'ollama') {
        throw new LLMRequestError('ollamaNotRunning', 'Local Ollama is not running or unreachable.');
      }
      throw new LLMRequestError('network', err instanceof Error ? err.message : 'Network error');
    }

    if (response.ok) {
      if (adaptations.size > 0) learnedAdaptations.set(memoryKey, adaptations);
      return response;
    }

    const message = extractAPIErrorMessage(await response.text().catch(() => ''));
    const adaptation =
      response.status === 400 || response.status === 422 ? nextAdaptation(body, message) : null;
    if (!adaptation) {
      throw mapHTTPError(response.status, message, config.model);
    }
    adaptations.add(adaptation);
  }
}

interface ChatChunk {
  choices?: Array<{
    delta?: { content?: string | null };
    message?: { content?: string | null };
    finish_reason?: string | null;
  }>;
  usage?: { prompt_tokens?: number; completion_tokens?: number; total_tokens?: number } | null;
  error?: { message?: string } | string;
}

/** Reads a chat completion stream line by line and decides whether the answer is complete. */
export class ChatStreamReader {
  text = '';
  usage: TokenUsage | null = null;
  isDone = false;
  private finishReason: string | null = null;
  private sawFullMessage = false;

  /** Returns the text this line added, if any. Throws when the provider reports an error. */
  push(rawLine: string): string {
    const line = rawLine.trim();
    const payload = line.startsWith('data:') ? line.slice(5).trim() : line;
    if (!payload || this.isDone) return '';
    if (payload === '[DONE]') {
      this.isDone = true;
      return '';
    }

    let chunk: ChatChunk;
    try {
      chunk = JSON.parse(payload) as ChatChunk;
    } catch {
      return '';
    }
    if (chunk === null || typeof chunk !== 'object') return '';

    if (chunk.error) {
      const detail = typeof chunk.error === 'string' ? chunk.error : chunk.error.message;
      throw new LLMRequestError('server', detail || 'The provider reported an error.');
    }
    if (chunk.usage) {
      const promptTokens = Math.max(0, chunk.usage.prompt_tokens ?? 0);
      const completionTokens = Math.max(0, chunk.usage.completion_tokens ?? 0);
      this.usage = {
        promptTokens,
        completionTokens,
        totalTokens: Math.max(0, chunk.usage.total_tokens ?? promptTokens + completionTokens),
        isEstimated: false
      };
    }

    const choice = chunk.choices?.[0];
    if (choice?.finish_reason) this.finishReason = choice.finish_reason;
    if (choice?.message?.content) this.sawFullMessage = true;
    const content = choice?.delta?.content ?? choice?.message?.content ?? '';
    this.text += content;
    return content;
  }

  /** Throws unless the provider said the answer ended normally. */
  assertComplete(): void {
    if (this.finishReason && this.finishReason !== 'stop') throw incomplete();
    if (!this.text) {
      throw new LLMRequestError('empty', 'The model returned an empty response.');
    }
    if (!this.finishReason && !this.isDone && !this.sawFullMessage) throw incomplete();
  }
}

export interface StreamRefinementParams {
  request: RefinementRequest;
  config: LLMConfiguration;
  apiKey?: string;
  signal?: AbortSignal;
  onDelta: (delta: string) => void;
  onUsage?: (usage: TokenUsage) => void;
}

/** Resolves with the finished answer only; partial, cut-off or failed answers always reject. */
export async function streamRefinement(params: StreamRefinementParams): Promise<string> {
  const { request, config, apiKey, signal, onDelta, onUsage } = params;
  const systemPrompt = buildSystemPrompt(request);
  const userPrompt = buildUserPrompt(request);
  const response = await postChat({
    config,
    apiKey,
    systemPrompt,
    userPrompt,
    temperature: recommendedTemperature(request),
    stream: true,
    signal
  });

  if (!response.body) {
    throw new LLMRequestError('empty', 'The model returned an empty response.');
  }

  const reader = response.body.getReader();
  const decoder = new TextDecoder('utf-8');
  const stream = new ChatStreamReader();
  let buffer = '';

  const consume = (line: string) => {
    const delta = stream.push(line);
    if (!delta) return;
    if (isRunawayStream(stream.text, request.text.length)) {
      throw new LLMRequestError(
        'runaway',
        'Model output appeared stuck in a loop and was stopped safely.'
      );
    }
    onDelta(delta);
  };

  try {
    while (!stream.isDone) {
      const { done, value } = await reader.read();
      if (signal?.aborted) {
        throw new LLMRequestError('cancelled', 'Request cancelled.');
      }
      if (done) {
        consume(buffer + decoder.decode());
        break;
      }
      buffer += decoder.decode(value, { stream: true });
      const lines = buffer.split(/\r?\n/);
      buffer = lines.pop() ?? '';
      lines.forEach(consume);
    }
    stream.assertComplete();
  } catch (err) {
    if (signal?.aborted) {
      throw new LLMRequestError('cancelled', 'Request cancelled.');
    }
    if (err instanceof LLMRequestError) throw err;
    throw new LLMRequestError('network', err instanceof Error ? err.message : 'Network error');
  } finally {
    void reader.cancel().catch(() => {});
    // The provider bills for stopped and failed answers too, so usage is always reported.
    onUsage?.(
      stream.usage ?? {
        promptTokens: estimateTokens(systemPrompt + userPrompt),
        completionTokens: estimateTokens(stream.text),
        totalTokens: estimateTokens(systemPrompt + userPrompt) + estimateTokens(stream.text),
        isEstimated: true
      }
    );
  }

  return cleanLLMOutput(stream.text);
}

export async function testConnection(
  config: LLMConfiguration,
  apiKey?: string
): Promise<string> {
  if (config.provider === 'ollama') {
    const models = await fetchOllamaModels(
      config.baseURL || getProviderMeta('ollama').defaultBaseURL
    );
    if (models.length === 0) {
      return 'Ollama is running (no models installed yet)';
    }
    return `Ollama connected (${models.length} models)`;
  }

  const response = await postChat({
    config: { ...config, maxOutputTokens: 16 },
    apiKey,
    systemPrompt: 'Reply with OK.',
    userPrompt: 'OK',
    temperature: 0,
    stream: false
  });
  const data = (await response.json().catch(() => null)) as ChatChunk | null;
  return data?.choices?.[0]?.message?.content?.trim() || 'OK';
}

export async function fetchOllamaModels(baseURL: string): Promise<string[]> {
  const tagsURL = ollamaTagsURL(baseURL);
  if (!tagsURL) {
    throw new LLMRequestError('invalidBaseURL', 'The configured Base URL is invalid.');
  }

  let response: Response;
  try {
    response = await fetch(tagsURL, { method: 'GET' });
  } catch {
    throw new LLMRequestError('ollamaNotRunning', 'Local Ollama is not running or unreachable.');
  }

  if (!response.ok) {
    const body = await response.text().catch(() => '');
    throw mapHTTPError(response.status, extractAPIErrorMessage(body), '');
  }

  const data = (await response.json()) as { models?: Array<{ name: string }> };
  return (data.models ?? []).map((m) => m.name);
}
