import type { Rect } from '../../../packages/core/src/index.ts';
import { HOST_ID } from './host.ts';
import { selectionRectInField } from './field-rect.ts';

type TextField = HTMLInputElement | HTMLTextAreaElement;

/** Text the user is working on, where it is, and how to put a new version back. */
export interface CapturedTarget {
  text: string;
  isSelection: boolean;
  isEditable: boolean;
  /** Where the text is now, or null once it is gone from the page. */
  rect(): Rect | null;
  /** Returns false when the page changed or refused the text. */
  replace(newText: string): boolean;
  /** Gives focus and the selection back to the page. */
  restoreFocus(): void;
}

const TEXT_INPUT_TYPES = new Set(['text', 'search', 'email', 'url', 'tel', '']);
const MIN_FIELD_WIDTH = 24;
const MIN_FIELD_HEIGHT = 14;

function deepActiveElement(): Element | null {
  let active = document.activeElement;
  while (active?.shadowRoot?.activeElement) active = active.shadowRoot.activeElement;
  return active;
}

function isTextField(node: Element | null): node is TextField {
  if (!(node instanceof HTMLTextAreaElement || node instanceof HTMLInputElement)) return false;
  if (node instanceof HTMLInputElement && !TEXT_INPUT_TYPES.has(node.type.toLowerCase())) return false;
  return !node.readOnly && !node.disabled;
}

/** The outermost editable element around a node. */
function editableRoot(node: Node | null): HTMLElement | null {
  const element = node instanceof Element ? node : node?.parentElement;
  let root: HTMLElement | null = null;
  for (let current: Element | null = element ?? null; current; current = current.parentElement) {
    if (current instanceof HTMLElement && current.isContentEditable) root = current;
    else if (root) break;
  }
  return root;
}

const isEmpty = (rect: Rect) => rect.right - rect.left <= 0 && rect.bottom - rect.top <= 0;

function insertText(text: string): boolean {
  // Deprecated, but the only way that keeps the page's undo history and notifies its editor.
  try {
    return document.execCommand('insertText', false, text);
  } catch {
    return false;
  }
}

function fromField(field: TextField): CapturedTarget | null {
  // Email inputs do not report a selection.
  const start = field.selectionStart ?? 0;
  const end = field.selectionEnd ?? 0;
  const isSelection = end > start;
  const from = isSelection ? start : 0;
  const to = isSelection ? end : field.value.length;
  const text = field.value.slice(from, to);
  if (!text.trim()) return null;

  const select = () => {
    field.focus({ preventScroll: true });
    if (field.selectionStart === null) field.select();
    else field.setSelectionRange(from, to);
  };
  return {
    text,
    isSelection,
    isEditable: true,
    rect: () => {
      if (!field.isConnected) return null;
      return isSelection ? selectionRectInField(field, from, to) : field.getBoundingClientRect();
    },
    replace: (newText) => {
      if (!field.isConnected || field.value.slice(from, to) !== text) return false;
      const expected = field.value.slice(0, from) + newText + field.value.slice(to);
      if (field.maxLength >= 0 && expected.length > field.maxLength) return false;
      select();
      if (insertText(newText)) return true;
      field.setRangeText(newText, from, to, 'end');
      field.dispatchEvent(
        new InputEvent('input', { bubbles: true, inputType: 'insertReplacementText', data: newText })
      );
      field.dispatchEvent(new Event('change', { bubbles: true }));
      return true;
    },
    restoreFocus: () => {
      if (!field.isConnected) return;
      field.focus({ preventScroll: true });
      if (isSelection && field.value.slice(from, to) === text) field.setSelectionRange(from, to);
    }
  };
}

function fromRange(
  range: Range,
  text: string,
  editor: HTMLElement | null,
  isSelection: boolean
): CapturedTarget {
  const before = range.toString();
  const isCurrent = () => range.startContainer.isConnected && range.toString() === before;
  const select = () => {
    editor?.focus({ preventScroll: true });
    const selection = document.getSelection();
    selection?.removeAllRanges();
    selection?.addRange(range);
  };
  return {
    text,
    isSelection,
    isEditable: editor !== null,
    rect: () => {
      if (!range.startContainer.isConnected) return null;
      const own = isSelection ? range.getBoundingClientRect() : editor?.getBoundingClientRect();
      if (own && !isEmpty(own)) return own;
      return editor?.getBoundingClientRect() ?? null;
    },
    replace: (newText) => {
      if (!editor?.isConnected || !isCurrent()) return false;
      select();
      return insertText(newText);
    },
    restoreFocus: () => {
      if (isCurrent()) select();
    }
  };
}

/** The selected text, or all text of the focused field. */
export function captureTarget(): CapturedTarget | null {
  const active = deepActiveElement();
  if (active?.closest(`#${HOST_ID}`)) return null;
  if (isTextField(active)) return fromField(active);
  // Passwords and read-only fields must not fall through to an older page selection.
  if (active instanceof HTMLInputElement) return null;

  const selection = document.getSelection();
  if (selection && selection.rangeCount > 0 && selection.toString().trim()) {
    const range = selection.getRangeAt(0).cloneRange();
    return fromRange(range, selection.toString(), editableRoot(range.commonAncestorContainer), true);
  }

  const editor = editableRoot(active);
  const text = editor?.innerText ?? '';
  if (!editor || !text.trim()) return null;
  const range = document.createRange();
  range.selectNodeContents(editor);
  return fromRange(range, text, editor, false);
}

/** For text the page does not let us find again, such as a selection inside a PDF viewer. */
export function looseTarget(text: string): CapturedTarget | null {
  if (!text.trim()) return null;
  const x = window.innerWidth / 2;
  const y = window.innerHeight / 3;
  return {
    text,
    isSelection: true,
    isEditable: false,
    rect: () => ({ left: x, right: x, top: y, bottom: y }),
    replace: () => false,
    restoreFocus: () => {}
  };
}

/** Whether the text is on screen and big enough to put a button beside it. */
export function isWorthMarking(target: CapturedTarget): boolean {
  const rect = target.rect();
  if (!rect || rect.right <= 0 || rect.bottom <= 0) return false;
  if (rect.left >= window.innerWidth || rect.top >= window.innerHeight) return false;
  return (
    target.isSelection ||
    (rect.right - rect.left >= MIN_FIELD_WIDTH && rect.bottom - rect.top >= MIN_FIELD_HEIGHT)
  );
}
