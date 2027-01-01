import { addUsage, usageToday, type DailyUsage, type TokenUsage } from '../../../packages/core/src/index.ts';

const USAGE_KEY = 'viramatn_usage_v1';

/** Today's token count. It survives a browser restart, so the daily budget does too. */
export class UsageMeter {
  private usage: DailyUsage;
  private readonly save: (usage: DailyUsage) => void;

  constructor(stored: DailyUsage | undefined, save: (usage: DailyUsage) => void) {
    this.usage = usageToday(stored);
    this.save = save;
  }

  get today(): DailyUsage {
    this.usage = usageToday(this.usage);
    return this.usage;
  }

  add(tokens: TokenUsage, isLocal: boolean): void {
    this.usage = addUsage(this.usage, tokens, isLocal);
    this.save(this.usage);
  }
}

export async function loadUsage(): Promise<DailyUsage> {
  const stored = await chrome.storage.local.get(USAGE_KEY);
  return usageToday(stored[USAGE_KEY] as DailyUsage | undefined);
}

export async function loadUsageMeter(): Promise<UsageMeter> {
  return new UsageMeter(await loadUsage(), (usage) => {
    void chrome.storage.local.set({ [USAGE_KEY]: usage }).catch(() => {});
  });
}

export function onUsageChanged(listener: (usage: DailyUsage) => void): void {
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area === 'local' && changes[USAGE_KEY]) {
      listener(usageToday(changes[USAGE_KEY].newValue as DailyUsage | undefined));
    }
  });
}
