import {
  cleanLLMOutput,
  containsPersian,
  diffText,
  isAcceptableProofread,
  missingFacts,
  normalizePersian,
  type DiffSegment,
  type PronounLevel,
  type QuickModifier,
  type RefinementRequest,
  type TaarofLevel,
  type ToneMode
} from '../../../packages/core/src/index.ts';
import type { RefineHandlers } from '../shared/client.ts';
import type { PublicSettings, RefineFailure, RefineOptions } from '../shared/messages.ts';

export type ViewMode = 'diff' | 'clean' | 'compare';

export type StartRefinement = (
  request: RefinementRequest,
  options: RefineOptions,
  handlers: RefineHandlers
) => () => void;

const DEBOUNCE_MS = 350;
const PREVIEW_INTERVAL_MS = 100;

/** Edits that touch: a deletion followed by its replacement is one change, not two. */
export function countChanges(segments: readonly DiffSegment[]): number {
  return segments.filter(
    (s, i) => s.operation !== 'equal' && (i === 0 || segments[i - 1].operation === 'equal')
  ).length;
}

/**
 * One text being checked. Text that is still arriving lives in `preview` and can only be looked at;
 * `result` is always complete (offline fixes or a finished answer) and is all that can be applied.
 */
export class EditingSession {
  readonly original: string;
  readonly offline: string;
  settings: PublicSettings;
  tone: ToneMode;
  pronoun: PronounLevel;
  taarof: TaarofLevel;
  modifiers: QuickModifier[] = [];
  instruction: string | null = null;
  view: ViewMode = 'diff';

  result: string;
  preview: string | null = null;
  isWorking = false;
  usedAI = false;
  rejectedRewrite = false;
  /** Numbers, links and names the AI left out. Not checked after a custom instruction. */
  missingFacts: string[] = [];
  error: RefineFailure | null = null;
  segments: DiffSegment[] = [];
  changeCount = 0;

  private readonly start: StartRefinement;
  private readonly onChange: () => void;
  private cancelRequest: (() => void) | null = null;
  private timer: ReturnType<typeof setTimeout> | null = null;
  private instructionSource = '';
  private wasFresh = false;

  constructor(
    text: string,
    settings: PublicSettings,
    start: StartRefinement,
    onChange: () => void
  ) {
    this.original = text;
    this.settings = settings;
    this.start = start;
    this.onChange = onChange;
    this.tone = settings.tone;
    this.pronoun = settings.pronoun;
    this.taarof = settings.taarof;
    this.offline = normalizePersian(text, settings.normalizerOptions).normalizedText;
    this.result = this.offline;
    this.updateDiff();
  }

  get canUseAI(): boolean {
    return this.settings.isProviderReady && !this.settings.normalizeOnlyMode;
  }

  get hasChanges(): boolean {
    return this.result !== this.original;
  }

  get canApply(): boolean {
    return !this.isWorking && this.result.trim() !== '';
  }

  /** Runs the AI. `fresh` asks for a new answer instead of a saved one. */
  run(fresh = false, overBudget = false): void {
    const afterCutOff = this.error?.code === 'incomplete';
    this.wasFresh = fresh;
    this.halt();
    this.error = null;
    this.rejectedRewrite = false;
    this.missingFacts = [];
    if (!this.canUseAI) {
      if (!this.settings.normalizeOnlyMode) this.error = { code: 'missingKey' };
      this.onChange();
      return;
    }

    const source = this.instruction ? this.instructionSource : this.offline;
    const request: RefinementRequest = {
      text: source,
      tone: this.tone,
      pronoun: this.pronoun,
      taarof: this.taarof,
      modifiers: [...this.modifiers],
      customInstruction: this.instruction
    };
    this.isWorking = true;
    let received = '';
    let lastPreview = 0;

    this.cancelRequest = this.start(request, { fresh, overBudget, afterCutOff }, {
      onDelta: (delta) => {
        received += delta;
        const now = Date.now();
        if (now - lastPreview < PREVIEW_INTERVAL_MS) return;
        lastPreview = now;
        this.preview = cleanLLMOutput(received);
        this.onChange();
      },
      onDone: (text) => {
        this.cancelRequest = null;
        this.halt();
        this.finish(text, source, request);
        this.onChange();
      },
      onError: (error) => {
        this.cancelRequest = null;
        this.halt();
        this.error = error.code === 'cancelled' ? null : error;
        this.onChange();
      }
    });
    this.onChange();
  }

  /** Sends the request that the daily budget stopped. */
  continuePastBudget(): void {
    this.run(this.wasFresh, true);
  }

  stop(): void {
    this.halt();
    this.onChange();
  }

  selectTone(tone: ToneMode): void {
    this.tone = tone;
    this.modifiers = this.modifiers.filter((m) => m !== 'proofreadOnly');
    this.instruction = null;
    this.runSoon();
  }

  selectPronoun(pronoun: PronounLevel): void {
    this.pronoun = pronoun;
    this.runSoon();
  }

  selectTaarof(taarof: TaarofLevel): void {
    this.taarof = taarof;
    this.runSoon();
  }

  toggleModifier(modifier: QuickModifier): void {
    if (this.modifiers.includes(modifier)) {
      this.modifiers = this.modifiers.filter((m) => m !== modifier);
    } else if (modifier === 'proofreadOnly') {
      this.modifiers = ['proofreadOnly'];
    } else {
      this.modifiers = [...this.modifiers.filter((m) => m !== 'proofreadOnly'), modifier];
    }
    this.instruction = null;
    this.runSoon();
  }

  /** Applies an instruction to the text now on the card, so instructions can build on each other. */
  submitInstruction(instruction: string): void {
    this.instructionSource = this.result;
    this.instruction = instruction;
    this.error = null;
    this.run();
  }

  clearInstruction(): void {
    this.halt();
    this.instruction = null;
    this.usedAI = false;
    this.error = null;
    this.missingFacts = [];
    this.setResult(this.offline);
    if (this.settings.autoRunAI && this.canUseAI) this.run();
    else this.onChange();
  }

  setOfflineOnly(value: boolean): void {
    this.halt();
    this.settings = { ...this.settings, normalizeOnlyMode: value };
    this.error = null;
    this.rejectedRewrite = false;
    this.missingFacts = [];
    if (value) {
      this.instruction = null;
      this.usedAI = false;
      this.setResult(this.offline);
    } else if (this.settings.autoRunAI && this.canUseAI) {
      this.run();
      return;
    }
    this.onChange();
  }

  selectView(view: ViewMode): void {
    this.view = view;
    this.onChange();
  }

  /** The user typed in the final text. The caller owns the text field, so no redraw is needed. */
  editResult(text: string): void {
    if (this.missingFacts.length > 0) this.missingFacts = missingFacts(this.offline, text);
    this.setResult(text);
  }

  dispose(): void {
    this.halt();
  }

  private finish(text: string, source: string, request: RefinementRequest): void {
    const output = containsPersian(text)
      ? normalizePersian(text, this.settings.normalizerOptions).normalizedText
      : text;
    if (!output.trim()) {
      this.error = { code: 'empty' };
      return;
    }
    if (
      request.modifiers.includes('proofreadOnly') &&
      !request.customInstruction &&
      !isAcceptableProofread(source, output)
    ) {
      this.usedAI = false;
      this.rejectedRewrite = true;
      this.setResult(source);
      return;
    }
    this.usedAI = true;
    if (!request.customInstruction) this.missingFacts = missingFacts(source, output);
    this.setResult(output);
  }

  /** Quick clicks on several options send one request. */
  private runSoon(): void {
    this.halt();
    this.error = null;
    this.missingFacts = [];
    if (this.canUseAI) {
      this.isWorking = true;
      this.timer = setTimeout(() => this.run(), DEBOUNCE_MS);
    }
    this.onChange();
  }

  private halt(): void {
    if (this.timer !== null) clearTimeout(this.timer);
    this.timer = null;
    this.cancelRequest?.();
    this.cancelRequest = null;
    this.isWorking = false;
    this.preview = null;
  }

  private setResult(text: string): void {
    this.result = text;
    this.updateDiff();
  }

  private updateDiff(): void {
    this.segments = diffText(this.original, this.result);
    this.changeCount = countChanges(this.segments);
  }
}
