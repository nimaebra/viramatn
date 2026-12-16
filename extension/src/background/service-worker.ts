import {
  fetchOllamaModels,
  getProviderInfo,
  streamRefinement,
  testConnection,
  type LLMConfiguration,
  type LLMProviderKind,
  type RefinementRequest
} from '../../../packages/core/src/index.ts';
import { loadSettings } from '../shared/storage.ts';

const MENU_ID = 'viramatn-refine-selection';

function registerContextMenu(): void {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({
      id: MENU_ID,
      title: 'ویرایش با ویرامتن (ViraMatn)',
      contexts: ['selection', 'editable']
    });
  });
}

async function injectContentIntoTab(tabId: number): Promise<void> {
  try {
    await chrome.scripting.executeScript({
      target: { tabId, allFrames: true },
      files: ['content.js']
    });
  } catch {
    // Ignore restricted pages (chrome://, Chrome Web Store, etc.)
  }
}

async function injectIntoExistingTabs(): Promise<void> {
  try {
    const tabs = await chrome.tabs.query({ url: ['http://*/*', 'https://*/*'] });
    await Promise.all(
      tabs
        .filter((t): t is chrome.tabs.Tab & { id: number } => t.id !== undefined)
        .map((t) => injectContentIntoTab(t.id))
    );
  } catch {
    // Ignore query errors
  }
}

chrome.runtime.onInstalled.addListener(() => {
  registerContextMenu();
  void injectIntoExistingTabs();
});

chrome.runtime.onStartup.addListener(() => {
  registerContextMenu();
});

async function triggerTabOverlay(tabId: number | undefined, selectionText?: string): Promise<boolean> {
  if (tabId === undefined) return false;
  try {
    const res = (await chrome.tabs.sendMessage(tabId, {
      type: 'VIRAMATN_OPEN_OVERLAY',
      selectionText: selectionText ?? ''
    })) as { ok?: boolean } | undefined;
    return Boolean(res?.ok);
  } catch {
    await injectContentIntoTab(tabId);
    try {
      const retry = (await chrome.tabs.sendMessage(tabId, {
        type: 'VIRAMATN_OPEN_OVERLAY',
        selectionText: selectionText ?? ''
      })) as { ok?: boolean } | undefined;
      return Boolean(retry?.ok);
    } catch {
      return false;
    }
  }
}

chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === MENU_ID) {
    void triggerTabOverlay(tab?.id, info.selectionText);
  }
});

chrome.commands.onCommand.addListener(async (command) => {
  if (command !== 'open-viramatn') return;
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  await triggerTabOverlay(tab?.id);
});

async function resolveLLMConfig(overrideProvider?: LLMProviderKind): Promise<{
  config: LLMConfiguration;
  apiKey: string;
}> {
  const settings = await loadSettings();
  const provider = overrideProvider ?? settings.provider;
  const info = getProviderInfo(provider);
  const baseURL = settings.customBaseUrls[provider] || info.defaultBaseURL;
  const model = settings.modelsByProvider[provider] || info.defaultModel;
  const apiKey = settings.apiKeysByProvider[provider] || '';
  return {
    config: { provider, baseURL, model },
    apiKey
  };
}

chrome.runtime.onConnect.addListener((port) => {
  if (port.name !== 'viramatn-stream') return;

  let controller: AbortController | null = null;
  let disconnected = false;

  port.onDisconnect.addListener(() => {
    disconnected = true;
    controller?.abort();
  });

  port.onMessage.addListener(async (msg: {
    type: string;
    requestId?: string;
    request?: RefinementRequest;
    provider?: LLMProviderKind;
  }) => {
    if (msg.type === 'cancel') {
      controller?.abort();
      return;
    }

    if (msg.type !== 'start' || !msg.request) {
      return;
    }

    controller?.abort();
    controller = new AbortController();
    const currentController = controller;
    const requestId = msg.requestId ?? '';

    try {
      const { config, apiKey } = await resolveLLMConfig(msg.provider);
      const cleaned = await streamRefinement({
        request: msg.request,
        config,
        apiKey,
        signal: currentController.signal,
        onDelta: (delta) => {
          if (!disconnected && !currentController.signal.aborted) {
            port.postMessage({ type: 'delta', requestId, delta });
          }
        },
        onUsage: (usage) => {
          if (!disconnected && !currentController.signal.aborted) {
            port.postMessage({ type: 'usage', requestId, usage });
          }
        }
      });

      if (!disconnected && !currentController.signal.aborted) {
        port.postMessage({ type: 'done', requestId, text: cleaned });
      }
    } catch (err) {
      if (!disconnected) {
        const message = err instanceof Error ? err.message : 'Unknown error';
        port.postMessage({ type: 'error', requestId, error: message });
      }
    }
  });
});

chrome.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
  if (msg?.type === 'OPEN_OPTIONS') {
    void chrome.runtime.openOptionsPage();
    sendResponse({ ok: true });
    return false;
  }

  if (msg?.type === 'VIRAMATN_TRIGGER_ACTIVE_TAB') {
    const explicitTabId = typeof msg.tabId === 'number' ? msg.tabId : undefined;
    const run = async () => {
      let tabId = explicitTabId;
      if (tabId === undefined) {
        const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
        tabId = tab?.id;
      }
      const ok = await triggerTabOverlay(tabId);
      sendResponse({ ok });
    };
    void run();
    return true;
  }

  if (msg?.type === 'TEST_CONNECTION') {
    const config = msg.config as LLMConfiguration;
    const apiKey = msg.apiKey as string | undefined;
    testConnection(config, apiKey)
      .then((reply) => sendResponse({ ok: true, reply }))
      .catch((err) =>
        sendResponse({ ok: false, error: err instanceof Error ? err.message : String(err) })
      );
    return true;
  }

  if (msg?.type === 'FETCH_OLLAMA_MODELS') {
    const baseURL = String(msg.baseURL ?? '');
    fetchOllamaModels(baseURL)
      .then((models) => sendResponse({ ok: true, models }))
      .catch((err) =>
        sendResponse({ ok: false, error: err instanceof Error ? err.message : String(err) })
      );
    return true;
  }

  return false;
});
