export interface AnchorRect {
  top: number;
  left: number;
  right: number;
  bottom: number;
  width: number;
  height: number;
}

export interface CapturedTarget {
  text: string;
  editable: boolean;
  isSelection: boolean;
  anchorRect: AnchorRect;
  kind: 'input' | 'contenteditable' | 'selection';
  element: HTMLElement | null;
  inputStart?: number;
  inputEnd?: number;
  savedRange?: Range;
}

const SUPPORTED_INPUT_TYPES = new Set(['text', 'search', 'email', 'url', 'tel', '']);

export function getDeepActiveElement(root: Document | ShadowRoot = document): Element | null {
  let active = root.activeElement;
  while (active && active instanceof HTMLElement && active.shadowRoot?.activeElement) {
    active = active.shadowRoot.activeElement;
  }
  return active;
}

export function isSupportedTextInput(el: Element | null): el is HTMLInputElement | HTMLTextAreaElement {
  if (!el) return false;
  if (el instanceof HTMLTextAreaElement) {
    return !el.readOnly && !el.disabled;
  }
  if (el instanceof HTMLInputElement) {
    const t = (el.type || '').toLowerCase();
    if (t === 'password') return false;
    return SUPPORTED_INPUT_TYPES.has(t) && !el.readOnly && !el.disabled;
  }
  return false;
}

function isEditableElementAttr(el: HTMLElement): boolean {
  if (el.isContentEditable) return true;
  const ce = el.getAttribute('contenteditable');
  if (ce !== null) {
    const lower = ce.toLowerCase();
    if (lower === '' || lower === 'true' || lower === 'plaintext-only') {
      return true;
    }
  }
  return el.getAttribute('role')?.toLowerCase() === 'textbox';
}

export function findEditableHost(node: Node | null): HTMLElement | null {
  let curr: Node | null = node;
  while (curr) {
    if (curr instanceof HTMLElement) {
      if (curr.id === 'viramatn-extension-host') return null;
      if (isSupportedTextInput(curr)) return curr;
      if (isEditableElementAttr(curr)) {
        // Walk up to the outermost contenteditable/textbox root
        let root: HTMLElement = curr;
        while (root.parentElement && isEditableElementAttr(root.parentElement)) {
          root = root.parentElement;
        }
        return root;
      }
    }
    curr = curr.parentNode;
  }
  return null;
}

function rectToAnchor(rect: DOMRect): AnchorRect {
  return {
    top: rect.top,
    left: rect.left,
    right: rect.right,
    bottom: rect.bottom,
    width: rect.width,
    height: rect.height
  };
}

function isVisibleTypingRect(rect: AnchorRect): boolean {
  if (rect.width < 24 || rect.height < 14) return false;
  if (rect.right <= 0 || rect.bottom <= 0) return false;
  if (rect.left >= window.innerWidth || rect.top >= window.innerHeight) return false;
  return true;
}

function fallbackAnchorRect(): AnchorRect {
  const cx = Math.round(window.innerWidth / 2);
  const cy = Math.round(window.innerHeight / 3);
  return { top: cy, left: cx, right: cx, bottom: cy, width: 0, height: 0 };
}

export function captureCurrentContext(fallbackSelectionText = ''): CapturedTarget | null {
  const active = getDeepActiveElement();

  // 1. Focused <textarea> or <input>
  if (isSupportedTextInput(active)) {
    const start = active.selectionStart ?? 0;
    const end = active.selectionEnd ?? 0;
    const hasSelection = end > start;
    const text = hasSelection ? active.value.slice(start, end) : active.value;
    if (!text.trim()) return null;

    return {
      text,
      editable: true,
      isSelection: hasSelection,
      anchorRect: rectToAnchor(active.getBoundingClientRect()),
      kind: 'input',
      element: active,
      inputStart: hasSelection ? start : 0,
      inputEnd: hasSelection ? end : active.value.length
    };
  }

  // 2. Non-empty DOM selection (contenteditable or read-only page text)
  const selection = window.getSelection();
  if (selection && selection.rangeCount > 0) {
    const selectedText = selection.toString();
    if (selectedText.trim().length > 0) {
      const range = selection.getRangeAt(0).cloneRange();
      const editableHost = findEditableHost(range.commonAncestorContainer);
      const rect = range.getBoundingClientRect();
      const validRect =
        rect.width > 0 || rect.height > 0
          ? rectToAnchor(rect)
          : editableHost
            ? rectToAnchor(editableHost.getBoundingClientRect())
            : fallbackAnchorRect();

      if (editableHost && isSupportedTextInput(editableHost)) {
        const start = editableHost.selectionStart ?? 0;
        const end = editableHost.selectionEnd ?? editableHost.value.length;
        return {
          text: selectedText,
          editable: true,
          isSelection: true,
          anchorRect: validRect,
          kind: 'input',
          element: editableHost,
          inputStart: start,
          inputEnd: end
        };
      }

      if (editableHost) {
        return {
          text: selectedText,
          editable: true,
          isSelection: true,
          anchorRect: validRect,
          kind: 'contenteditable',
          element: editableHost,
          savedRange: range
        };
      }

      return {
        text: selectedText,
        editable: false,
        isSelection: true,
        anchorRect: validRect,
        kind: 'selection',
        element: null,
        savedRange: range
      };
    }
  }

  // 3. Focused contenteditable / role="textbox" without selection (whole editor text)
  const editableHost = findEditableHost(active);
  if (editableHost) {
    const wholeText = editableHost.innerText || editableHost.textContent || '';
    if (!wholeText.trim()) return null;

    const fullRange = document.createRange();
    fullRange.selectNodeContents(editableHost);
    return {
      text: wholeText,
      editable: true,
      isSelection: false,
      anchorRect: rectToAnchor(editableHost.getBoundingClientRect()),
      kind: 'contenteditable',
      element: editableHost,
      savedRange: fullRange
    };
  }

  if (fallbackSelectionText.trim()) {
    return {
      text: fallbackSelectionText,
      editable: false,
      isSelection: true,
      anchorRect: fallbackAnchorRect(),
      kind: 'selection',
      element: null
    };
  }

  return null;
}

export function detectActiveTypingContext(): CapturedTarget | null {
  const active = getDeepActiveElement();
  if (active instanceof HTMLElement && active.closest('#viramatn-extension-host')) {
    return null;
  }

  if (isSupportedTextInput(active)) {
    const start = active.selectionStart ?? 0;
    const end = active.selectionEnd ?? 0;
    const hasSelection = end > start;
    const text = hasSelection ? active.value.slice(start, end) : active.value;
    if (!text.trim()) return null;
    const anchorRect = rectToAnchor(active.getBoundingClientRect());
    if (!isVisibleTypingRect(anchorRect)) return null;
    return {
      text,
      editable: true,
      isSelection: hasSelection,
      anchorRect,
      kind: 'input',
      element: active,
      inputStart: hasSelection ? start : 0,
      inputEnd: hasSelection ? end : active.value.length
    };
  }

  const selection = window.getSelection();
  if (selection && selection.rangeCount > 0) {
    const selectedText = selection.toString();
    if (selectedText.trim()) {
      const range = selection.getRangeAt(0).cloneRange();
      const editableHost = findEditableHost(range.commonAncestorContainer);
      const rect = rectToAnchor(range.getBoundingClientRect());
      if (rect.width > 0 || rect.height > 0) {
        return {
          text: selectedText,
          editable: Boolean(editableHost),
          isSelection: true,
          anchorRect: rect,
          kind: editableHost ? 'contenteditable' : 'selection',
          element: editableHost,
          savedRange: range
        };
      }
    }
  }

  const editableHost = findEditableHost(active);
  if (editableHost) {
    const text = editableHost.innerText || editableHost.textContent || '';
    if (!text.trim()) return null;
    const anchorRect = rectToAnchor(editableHost.getBoundingClientRect());
    if (!isVisibleTypingRect(anchorRect)) return null;
    const fullRange = document.createRange();
    fullRange.selectNodeContents(editableHost);
    return {
      text,
      editable: true,
      isSelection: false,
      anchorRect,
      kind: 'contenteditable',
      element: editableHost,
      savedRange: fullRange
    };
  }

  return null;
}

export function replaceCapturedText(target: CapturedTarget, newText: string): boolean {
  if (!target.editable || !target.element) {
    return false;
  }

  if (target.kind === 'input' && isSupportedTextInput(target.element)) {
    const el = target.element;
    const start = target.inputStart ?? 0;
    const end = target.inputEnd ?? el.value.length;
    el.focus({ preventScroll: true });
    if (typeof el.setRangeText === 'function') {
      el.setRangeText(newText, start, end, 'end');
    } else {
      el.value = el.value.slice(0, start) + newText + el.value.slice(end);
    }
    el.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertReplacementText', data: newText }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
    return true;
  }

  if (target.kind === 'contenteditable') {
    const el = target.element;
    el.focus({ preventScroll: true });
    const selection = window.getSelection();
    if (selection) {
      selection.removeAllRanges();
      if (target.savedRange) {
        selection.addRange(target.savedRange);
      } else {
        const range = document.createRange();
        range.selectNodeContents(el);
        selection.addRange(range);
      }
    }

    // execCommand preserves browser undo stack & works with React/Lexical/ProseMirror
    let inserted = false;
    try {
      inserted = document.execCommand('insertText', false, newText);
    } catch {
      inserted = false;
    }

    if (!inserted && selection && selection.rangeCount > 0) {
      const range = selection.getRangeAt(0);
      range.deleteContents();
      const textNode = document.createTextNode(newText);
      range.insertNode(textNode);
      range.setStartAfter(textNode);
      range.collapse(true);
      selection.removeAllRanges();
      selection.addRange(range);
      el.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: newText }));
    }
    return true;
  }

  return false;
}
