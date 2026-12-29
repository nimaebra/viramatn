import type { ThemeMode } from '../../../packages/core/src/index.ts';
import { OVERLAY_SHADOW_CSS } from '../generated/overlay-css.ts';

export const HOST_ID = 'viramatn-extension-host';

let host: HTMLElement | null = null;
let root: ShadowRoot | null = null;

/** The one element ViraMatn adds to a page. Everything it draws lives in this shadow root. */
export function shadowRoot(): ShadowRoot {
  if (!host || !root) {
    host = document.createElement('div');
    host.id = HOST_ID;
    host.style.cssText =
      'all:initial;position:fixed;top:0;left:0;width:0;height:0;z-index:2147483647;overflow:visible;';
    root = host.attachShadow({ mode: 'open' });
    const style = document.createElement('style');
    style.textContent = OVERLAY_SHADOW_CSS;
    root.append(style);
    // What the user does on the card is not the page's business.
    for (const type of ['keyup', 'keypress', 'input', 'beforeinput', 'copy', 'cut', 'paste', 'pointerdown', 'mousedown', 'mouseup', 'click', 'focusin', 'focusout']) {
      host.addEventListener(type, (event) => event.stopPropagation());
    }
  }
  if (!host.isConnected) {
    document.getElementById(HOST_ID)?.remove();
    document.documentElement.append(host);
  }
  return root;
}

export function applyTheme(theme: ThemeMode): void {
  shadowRoot();
  if (theme === 'system') host?.removeAttribute('data-theme');
  else host?.setAttribute('data-theme', theme);
}

export function isInsideHost(event: Event): boolean {
  return host !== null && event.composedPath().includes(host);
}
