import type { Rect } from '../../../packages/core/src/index.ts';
import { shadowRoot } from './host.ts';

const COPIED_STYLES = [
  'direction', 'unicode-bidi', 'text-align', 'text-indent', 'text-transform',
  'font-family', 'font-size', 'font-style', 'font-weight', 'font-variant', 'font-stretch',
  'font-feature-settings', 'letter-spacing', 'word-spacing', 'line-height', 'tab-size',
  'padding-top', 'padding-right', 'padding-bottom', 'padding-left',
  'border-top-width', 'border-right-width', 'border-bottom-width', 'border-left-width'
];
const MAX_MEASURED_LENGTH = 20_000;

/**
 * Browsers do not say where text sits inside an input. A hidden copy with the same styles does.
 * The copy lives in our own shadow root, so the page never sees it.
 */
export function selectionRectInField(
  field: HTMLInputElement | HTMLTextAreaElement,
  start: number,
  end: number
): Rect {
  const box = field.getBoundingClientRect();
  if (field.value.length > MAX_MEASURED_LENGTH) return box;

  const isMultiline = field instanceof HTMLTextAreaElement;
  const computed = getComputedStyle(field);
  const copy = document.createElement('div');
  for (const name of COPIED_STYLES) copy.style.setProperty(name, computed.getPropertyValue(name));
  Object.assign(copy.style, {
    position: 'fixed',
    top: '0',
    left: '0',
    visibility: 'hidden',
    pointerEvents: 'none',
    boxSizing: 'border-box',
    borderStyle: 'solid',
    // The scroll bar takes room away from the text.
    width: `${field.clientWidth + parseFloat(computed.borderLeftWidth) + parseFloat(computed.borderRightWidth)}px`,
    whiteSpace: isMultiline ? 'pre-wrap' : 'pre',
    overflowWrap: isMultiline ? 'break-word' : 'normal'
  });
  const marked = document.createElement('span');
  marked.textContent = field.value.slice(start, end);
  copy.append(field.value.slice(0, start), marked, `${field.value.slice(end)}\u200B`);
  shadowRoot().append(copy);
  const inner = marked.getBoundingClientRect();
  copy.remove();

  const x = box.left - field.scrollLeft;
  const y = box.top - field.scrollTop;
  const clampX = (value: number) => Math.min(box.right, Math.max(box.left, value));
  const clampY = (value: number) => Math.min(box.bottom, Math.max(box.top, value));
  return {
    left: clampX(x + inner.left),
    right: clampX(x + inner.right),
    // Single-line inputs centre their text vertically, so the box edges are the better guess.
    top: isMultiline ? clampY(y + inner.top) : box.top,
    bottom: isMultiline ? clampY(y + inner.bottom) : box.bottom
  };
}
