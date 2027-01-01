import {
  REFINE_PORT,
  type AppRequest,
  type PageRequest,
  type RefineFailure,
  type RefineOptions,
  type RefinePortEvent,
  type RefinePortRequest
} from './messages.ts';

export interface RefineHandlers {
  onDelta(delta: string): void;
  onDone(text: string, cached: boolean): void;
  onError(error: RefineFailure): void;
}

/** False once the extension was updated or removed while this page stayed open. */
export function isExtensionAlive(): boolean {
  try {
    return Boolean(chrome.runtime?.id);
  } catch {
    return false;
  }
}

export async function sendRequest<T>(request: AppRequest | PageRequest): Promise<T | undefined> {
  if (!isExtensionAlive()) return undefined;
  try {
    return (await chrome.runtime.sendMessage(request)) as T;
  } catch {
    return undefined;
  }
}

/** Starts a request and returns a function that cancels it. No handler runs after cancelling. */
export function startRefinement(
  request: RefinePortRequest['request'],
  options: RefineOptions,
  handlers: RefineHandlers
): () => void {
  let isOpen = true;
  let port: chrome.runtime.Port;
  try {
    port = chrome.runtime.connect({ name: REFINE_PORT });
  } catch {
    queueMicrotask(() => isOpen && handlers.onError({ code: 'network' }));
    return () => {
      isOpen = false;
    };
  }
  const close = () => {
    isOpen = false;
    port.disconnect();
  };

  port.onMessage.addListener((event: RefinePortEvent) => {
    if (!isOpen) return;
    if (event.type === 'delta') {
      handlers.onDelta(event.delta);
      return;
    }
    close();
    if (event.type === 'done') handlers.onDone(event.text, event.cached);
    else handlers.onError(event.error);
  });
  port.onDisconnect.addListener(() => {
    if (!isOpen) return;
    isOpen = false;
    handlers.onError({ code: 'network' });
  });
  port.postMessage({ type: 'start', request, options } satisfies RefinePortRequest);
  return () => {
    if (isOpen) close();
  };
}
