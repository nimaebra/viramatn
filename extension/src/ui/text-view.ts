import { isolateEmbeddedLTR, SHARED_MOTION, type DiffSegment } from '../../../packages/core/src/index.ts';
import { el } from './dom.ts';

/** Draws the changes. They fade in one after another in reading order, all within a fixed time. */
export function renderDiff(container: HTMLElement, segments: readonly DiffSegment[]): void {
  const changes = segments.filter(({ operation }) => operation !== 'equal').length;
  const step = (SHARED_MOTION.revealTotalMs - SHARED_MOTION.revealFadeMs) / Math.max(1, changes - 1);
  let index = 0;
  let touchesChange = false;
  container.replaceChildren(
    ...segments.flatMap(({ operation, text }): (Node | string)[] => {
      const shown = isolateEmbeddedLTR(text);
      if (operation === 'equal') {
        touchesChange = false;
        return [shown];
      }
      // The space after a word is not part of the change, so the marking stops at the word.
      const word = shown.trimEnd();
      if (!word) return [operation === 'delete' ? el('del', '', shown) : shown];
      const node = el(operation === 'delete' ? 'del' : 'ins', 'change', word);
      if (touchesChange && !/^\s/.test(word)) node.classList.add('is-touching');
      touchesChange = word === shown;
      node.style.animationDelay = `${Math.round(step * index++)}ms`;
      return [node, shown.slice(word.length)];
    })
  );
}

/** Shows an answer as it arrives. New words fade in; words already on screen are left alone. */
export class StreamedText {
  private readonly container: HTMLElement;
  private readonly words: HTMLElement[] = [];

  constructor(container: HTMLElement) {
    this.container = container;
  }

  show(text: string): void {
    const words = text.match(/\s*\S+\s*/g) ?? [];
    for (const [i, word] of words.entries()) {
      const existing = this.words[i];
      if (!existing) {
        const node = el('span', 'word', word);
        this.words.push(node);
        this.container.append(node);
      } else if (existing.textContent !== word) {
        existing.textContent = word;
      }
    }
    for (const extra of this.words.splice(words.length)) extra.remove();
  }
}
