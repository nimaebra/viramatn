import { isolateEmbeddedLTR, type DiffSegment } from '../../../packages/core/src/index.ts';
import { el } from './dom.ts';

export function renderDiff(container: HTMLElement, segments: readonly DiffSegment[]): void {
  container.replaceChildren(
    ...segments.map(({ operation, text }) => {
      const shown = isolateEmbeddedLTR(text);
      if (operation === 'delete') return el('del', '', shown);
      if (operation === 'insert') return el('ins', '', shown);
      return document.createTextNode(shown);
    })
  );
}
