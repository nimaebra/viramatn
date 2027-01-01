import {
  LLMRequestError,
  MAX_INPUT_CHARACTERS,
  rateLimitWaitSeconds,
  recommendedMaxOutputTokens,
  refinementCacheKey,
  ResponseCache,
  streamRefinement,
  type CacheEntry,
  type LLMConfiguration,
  type RefinementRequest
} from '../../../packages/core/src/index.ts';
import type { RefineOptions } from '../shared/messages.ts';
import type { UsageMeter } from './usage.ts';

export interface RefinerMemory {
  cache: CacheEntry[];
  requestTimes: number[];
}

export class RateLimitGuardError extends LLMRequestError {
  readonly waitSeconds: number;

  constructor(waitSeconds: number) {
    super('rateLimitGuard', `Too many requests; wait ${waitSeconds}s.`);
    this.waitSeconds = waitSeconds;
  }
}

export class BudgetReachedError extends LLMRequestError {
  readonly used: number;
  readonly budget: number;

  constructor(used: number, budget: number) {
    super('budgetReached', `Daily token budget reached (${used} of ${budget}).`);
    this.used = used;
    this.budget = budget;
  }
}

interface Flight {
  text: string;
  listeners: Set<(delta: string) => void>;
  controller: AbortController;
  result: Promise<string>;
}

export interface RefineJob {
  request: RefinementRequest;
  config: LLMConfiguration;
  apiKey: string;
  options: RefineOptions;
  /** Cloud tokens per day; 0 means no limit. */
  dailyTokenBudget: number;
  signal: AbortSignal;
  onDelta: (delta: string) => void;
}

/** Keeps paid requests to a minimum: caches answers, shares identical requests, and limits the rate and the daily total. */
export class Refiner {
  private cache: ResponseCache;
  private requestTimes: number[];
  private flights = new Map<string, Flight>();
  private readonly remember: (memory: RefinerMemory) => void;
  private readonly usage: UsageMeter;
  private readonly stream: typeof streamRefinement;

  constructor(
    memory: Partial<RefinerMemory>,
    remember: (memory: RefinerMemory) => void,
    usage: UsageMeter,
    stream: typeof streamRefinement = streamRefinement
  ) {
    this.cache = new ResponseCache(memory.cache);
    this.requestTimes = memory.requestTimes ?? [];
    this.remember = remember;
    this.usage = usage;
    this.stream = stream;
  }

  async refine(job: RefineJob): Promise<{ text: string; cached: boolean }> {
    const key = refinementCacheKey(job.request, job.config.provider, `${job.config.model}@${job.config.baseURL}`);
    if (!job.options.fresh) {
      const cached = this.cache.get(key);
      if (cached !== null) return { text: cached, cached: true };
    }

    let flight = this.flights.get(key);
    if (flight) {
      if (flight.text) job.onDelta(flight.text);
    } else {
      flight = this.start(key, job);
    }
    return { text: await this.follow(flight, job), cached: false };
  }

  private start(key: string, job: RefineJob): Flight {
    const input = `${job.request.text}\n${job.request.customInstruction ?? ''}`;
    if (input.length > MAX_INPUT_CHARACTERS) {
      throw new LLMRequestError('inputTooLong', 'The text is too long.');
    }
    const now = Date.now();
    const waitSeconds = rateLimitWaitSeconds(this.requestTimes, now);
    if (waitSeconds > 0) throw new RateLimitGuardError(waitSeconds);
    const isLocal = job.config.provider === 'ollama';
    const used = this.usage.today.tokens;
    if (!isLocal && !job.options.overBudget && job.dailyTokenBudget > 0 && used >= job.dailyTokenBudget) {
      throw new BudgetReachedError(used, job.dailyTokenBudget);
    }
    this.requestTimes = [...this.requestTimes.filter((t) => t > now - 60_000), now];
    this.save();

    const controller = new AbortController();
    const flight: Flight = {
      text: '',
      listeners: new Set(),
      controller,
      result: this.stream({
        request: job.request,
        config: {
          ...job.config,
          maxOutputTokens: recommendedMaxOutputTokens(input, {
            isOpenEnded: Boolean(job.request.customInstruction),
            afterCutOff: job.options.afterCutOff
          })
        },
        apiKey: job.apiKey,
        signal: controller.signal,
        onDelta: (delta) => {
          flight.text += delta;
          for (const listener of flight.listeners) listener(delta);
        },
        onUsage: (usage) => this.usage.add(usage, isLocal)
      })
    };
    this.flights.set(key, flight);
    flight.result
      .then((text) => {
        this.cache.set(key, text);
        this.save();
      })
      .catch(() => {})
      .finally(() => {
        if (this.flights.get(key) === flight) this.flights.delete(key);
      });
    return flight;
  }

  /** Waits for a shared request. It is stopped only when nobody is waiting for it any more. */
  private follow(flight: Flight, { signal, onDelta }: RefineJob): Promise<string> {
    return new Promise((resolve, reject) => {
      const leave = () => {
        flight.listeners.delete(onDelta);
        signal.removeEventListener('abort', cancel);
      };
      const cancel = () => {
        leave();
        if (flight.listeners.size === 0) {
          for (const [key, value] of this.flights) if (value === flight) this.flights.delete(key);
          flight.controller.abort();
        }
        reject(new LLMRequestError('cancelled', 'Request cancelled.'));
      };
      flight.listeners.add(onDelta);
      signal.addEventListener('abort', cancel);
      flight.result.then(resolve, reject).finally(leave);
      if (signal.aborted) cancel();
    });
  }

  private save(): void {
    this.remember({ cache: this.cache.entries, requestTimes: this.requestTimes });
  }
}
