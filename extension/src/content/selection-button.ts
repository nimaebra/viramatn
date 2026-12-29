import {
  formatNumber,
  getMessages,
  type AppLanguage,
  type Rect
} from '../../../packages/core/src/index.ts';
import { button, el, icon, setLabel } from '../ui/dom.ts';
import { shadowRoot } from './host.ts';

const GAP = 6;
const MARGIN = 8;
const HEIGHT = 28;

/** The small button beside Persian text. It only opens the card; it never sends anything. */
export class SelectionButton {
  private node: HTMLButtonElement | null = null;
  private readonly onOpen: () => void;

  constructor(onOpen: () => void) {
    this.onOpen = onOpen;
  }

  show(rect: Rect, isSelection: boolean, fixCount: number, lang: AppLanguage): void {
    const isNew = !this.node?.isConnected;
    const node = this.node ?? button('open-button', this.onOpen);
    this.node = node;
    // Pressing the button must not take the selection away from the page.
    if (isNew) node.addEventListener('mousedown', (event) => event.preventDefault());

    node.replaceChildren(el('span', 'mark', icon('mark', 12, 2.4)));
    if (fixCount > 0) node.append(el('span', 'count', formatNumber(fixCount, lang)));
    setLabel(node, getMessages(lang).card.open);
    if (isNew) shadowRoot().append(node);

    const width = node.offsetWidth;
    const isRTL = lang === 'fa';
    const maxLeft = window.innerWidth - MARGIN - width;
    const maxTop = window.innerHeight - MARGIN - HEIGHT;
    // Selections get the button just outside; whole fields get it in their end corner.
    const left = isSelection === isRTL ? rect.right - width : rect.left;
    let top = isSelection ? rect.bottom + GAP : rect.bottom - HEIGHT - GAP;
    if (isSelection && top > maxTop) top = rect.top - HEIGHT - GAP;
    if (!isSelection && rect.bottom - rect.top < HEIGHT + GAP * 2) top = rect.bottom + GAP;
    node.style.left = `${Math.max(MARGIN, Math.min(maxLeft, left + (isSelection ? 0 : isRTL ? GAP : -GAP)))}px`;
    node.style.top = `${Math.max(MARGIN, Math.min(maxTop, top))}px`;
  }

  hide(): void {
    this.node?.remove();
    this.node = null;
  }
}
