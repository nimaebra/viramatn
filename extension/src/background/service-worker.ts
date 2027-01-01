import {
  fetchOllamaModels,
  LLMRequestError,
  testConnection,
  type ExtensionSettings
} from '../../../packages/core/src/index.ts';
import {
  REFINE_PORT,
  type AppRequest,
  type PageRequest,
  type PublicSettings,
  type RefineFailure,
  type RefinePortEvent,
  type RefinePortRequest,
  type TabMessage
} from '../shared/messages.ts';
import {
  addRecentPrompt,
  isProviderReady,
  loadSettings,
  onSettingsChanged,
  providerConfig,
  updateSettings
} from '../shared/storage.ts';
import { BudgetReachedError, RateLimitGuardError, Refiner, type RefinerMemory } from './refiner.ts';
import { loadUsageMeter } from './usage.ts';

const MENU_ID = 'viramatn-refine-selection';
const MEMORY_KEY = 'viramatn_refiner';

// Web pages' content scripts must not be able to read the API keys.
void chrome.storage.local.setAccessLevel({ accessLevel: 'TRUSTED_CONTEXTS' });

// Session storage lives in memory only: answers survive a worker restart but never reach the disk.
const refiner = Promise.all([chrome.storage.session.get(MEMORY_KEY), loadUsageMeter()]).then(
  ([stored, usage]) =>
    new Refiner(
      (stored[MEMORY_KEY] as Partial<RefinerMemory> | undefined) ?? {},
      (memory) => {
        void chrome.storage.session.set({ [MEMORY_KEY]: memory }).catch(() => {});
      },
      usage
    )
);

function publicSettings(settings: ExtensionSettings): PublicSettings {
  const { apiKeysByProvider: _keys, customBaseUrls: _urls, modelsByProvider: _models, ...rest } = settings;
  return {
    ...rest,
    model: providerConfig(settings).config.model,
    isProviderReady: isProviderReady(settings)
  };
}

function describeError(err: unknown): RefineFailure {
  if (err instanceof RateLimitGuardError) return { code: err.code, waitSeconds: err.waitSeconds };
  if (err instanceof BudgetReachedError) return { code: err.code, used: err.used, budget: err.budget };
  if (err instanceof LLMRequestError) return { code: err.code, detail: err.message };
  return { code: 'server', detail: err instanceof Error ? err.message : String(err) };
}

// MARK: Tabs

async function injectContent(tabId: number): Promise<void> {
  try {
    await chrome.scripting.executeScript({
      target: { tabId, allFrames: true },
      files: ['content.js']
    });
  } catch {
    // Pages such as chrome:// and the Web Store do not allow scripts.
  }
}

async function webTabs(): Promise<number[]> {
  const tabs = await chrome.tabs.query({ url: ['http://*/*', 'https://*/*'] });
  return tabs.flatMap((tab) => (tab.id === undefined || tab.discarded ? [] : [tab.id]));
}

/** The frame the user touched last. `document.hasFocus()` cannot tell, because the popup takes focus. */
async function lastUsedFrame(tabId: number): Promise<number | null> {
  try {
    const frames = await chrome.scripting.executeScript({
      target: { tabId, allFrames: true },
      func: () => (window as unknown as { __viramatnLastUsed?: number }).__viramatnLastUsed ?? -1
    });
    const loaded = frames.filter((frame) => typeof frame.result === 'number' && frame.result >= 0);
    if (loaded.length === 0) return null;
    return loaded.reduce((a, b) => ((b.result as number) > (a.result as number) ? b : a)).frameId;
  } catch {
    return null;
  }
}

async function openCard(
  tabId: number | undefined,
  selectionText = '',
  frameId?: number
): Promise<boolean> {
  if (tabId === undefined) return false;
  const message: TabMessage = { type: 'OPEN_CARD', selectionText };
  const send = async () => {
    const target = frameId ?? (await lastUsedFrame(tabId));
    if (target === null) throw new Error('No content script');
    const reply = await chrome.tabs.sendMessage(tabId, message, { frameId: target });
    return Boolean((reply as { ok?: boolean } | undefined)?.ok);
  };
  try {
    return await send();
  } catch {
    await injectContent(tabId);
    return send().catch(() => false);
  }
}

async function openOnActiveTab(): Promise<boolean> {
  const [tab] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
  return openCard(tab?.id);
}

chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({
      id: MENU_ID,
      title: 'بررسی متن با ویرامتن (ViraMatn)',
      contexts: ['selection', 'editable']
    });
  });
  void webTabs().then((ids) => Promise.all(ids.map(injectContent)));
});

chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === MENU_ID) void openCard(tab?.id, info.selectionText, info.frameId);
});

chrome.commands.onCommand.addListener((command) => {
  if (command === 'open-viramatn') void openOnActiveTab();
});

onSettingsChanged(() => {
  void Promise.all([loadSettings(), webTabs()]).then(([settings, tabs]) => {
    const message: TabMessage = { type: 'SETTINGS_CHANGED', settings: publicSettings(settings) };
    for (const id of tabs) void chrome.tabs.sendMessage(id, message).catch(() => {});
  });
});

// MARK: Requests

chrome.runtime.onConnect.addListener((port) => {
  if (port.name !== REFINE_PORT) return;
  const controller = new AbortController();
  port.onDisconnect.addListener(() => controller.abort());
  const post = (event: RefinePortEvent) => {
    if (!controller.signal.aborted) port.postMessage(event);
  };

  port.onMessage.addListener(async (message: RefinePortRequest) => {
    if (message.type !== 'start') return;
    try {
      const [service, settings] = await Promise.all([refiner, loadSettings()]);
      const { text, cached } = await service.refine({
        request: message.request,
        ...providerConfig(settings),
        options: message.options,
        dailyTokenBudget: settings.dailyTokenBudget,
        signal: controller.signal,
        onDelta: (delta) => post({ type: 'delta', delta })
      });
      post({ type: 'done', text, cached });
    } catch (err) {
      post({ type: 'error', error: describeError(err) });
    }
  });
});

async function handleRequest(message: AppRequest): Promise<unknown> {
  switch (message.type) {
    case 'GET_SETTINGS':
      return publicSettings(await loadSettings());
    case 'SET_OFFLINE_ONLY':
      return updateSettings({ normalizeOnlyMode: Boolean(message.value) }).then(() => true);
    case 'ADD_RECENT_PROMPT':
      return addRecentPrompt(String(message.prompt)).then(() => true);
    case 'OPEN_OPTIONS':
      return chrome.runtime.openOptionsPage().then(() => true);
  }
}

async function handlePageRequest(message: PageRequest): Promise<unknown> {
  switch (message.type) {
    case 'OPEN_ON_ACTIVE_TAB':
      return openOnActiveTab();
    case 'TEST_CONNECTION': {
      const { config, apiKey } = providerConfig(await loadSettings());
      return testConnection(config, apiKey).then(() => null, describeError);
    }
    case 'FETCH_OLLAMA_MODELS': {
      const { config } = providerConfig(await loadSettings(), 'ollama');
      return fetchOllamaModels(config.baseURL).then(
        (models) => ({ models }),
        (err) => ({ error: describeError(err) })
      );
    }
  }
}

chrome.runtime.onMessage.addListener((message: AppRequest | PageRequest, sender, sendResponse) => {
  const isOwnPage = sender.url?.startsWith(chrome.runtime.getURL('')) ?? false;
  const reply = async () =>
    (await handleRequest(message as AppRequest)) ??
    (isOwnPage ? await handlePageRequest(message as PageRequest) : undefined);
  reply().then(sendResponse, () => sendResponse(undefined));
  return true;
});
