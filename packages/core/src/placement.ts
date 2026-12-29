export interface Rect {
  left: number;
  top: number;
  right: number;
  bottom: number;
}

export type CardSide = 'below' | 'above' | 'beside' | 'dockTop' | 'dockBottom';

export interface CardPlacement {
  side: CardSide;
  left: number;
  maxHeight: number;
}

export interface PlacementInput {
  anchor: Rect;
  viewport: { width: number; height: number };
  width: number;
  maxHeight: number;
  rtl: boolean;
}

export const CARD_MARGIN = 12;
export const CARD_GAP = 8;
/** Below this height the card is too cramped to use, so another side is tried. */
export const CARD_MIN_HEIGHT = 220;

const clamp = (value: number, min: number, max: number) => Math.max(min, Math.min(Math.max(min, max), value));

/**
 * Chooses where the card goes for as long as it is open. The side depends on the tallest the card
 * may become, not on its current height, so it never jumps while an answer is streaming in.
 * Mirrors `CardPlacement.choose` in ViraMatn/Core/PopoverPlacement.swift.
 */
export function chooseCardPlacement(input: PlacementInput): CardPlacement {
  const { anchor, viewport, width, rtl } = input;
  const right = viewport.width - CARD_MARGIN;
  const bottom = viewport.height - CARD_MARGIN;
  const box = {
    left: clamp(anchor.left, CARD_MARGIN, right),
    right: clamp(anchor.right, CARD_MARGIN, right),
    top: clamp(anchor.top, CARD_MARGIN, bottom),
    bottom: clamp(anchor.bottom, CARD_MARGIN, bottom)
  };
  const maxHeight = Math.min(input.maxHeight, bottom - CARD_MARGIN);
  const left = clamp(rtl ? box.right - width : box.left, CARD_MARGIN, right - width);

  const roomBelow = bottom - box.bottom - CARD_GAP;
  const roomAbove = box.top - CARD_GAP - CARD_MARGIN;
  if (roomBelow >= maxHeight) return { side: 'below', left, maxHeight };
  if (roomAbove >= maxHeight) return { side: 'above', left, maxHeight };
  if (Math.max(roomBelow, roomAbove) >= CARD_MIN_HEIGHT) {
    return roomBelow >= roomAbove
      ? { side: 'below', left, maxHeight: roomBelow }
      : { side: 'above', left, maxHeight: roomAbove };
  }

  const roomLeft = box.left - CARD_GAP - CARD_MARGIN;
  const roomRight = right - box.right - CARD_GAP;
  if (Math.max(roomLeft, roomRight) >= width) {
    const sideLeft = roomRight >= roomLeft ? box.right + CARD_GAP : box.left - CARD_GAP - width;
    return { side: 'beside', left: sideLeft, maxHeight };
  }
  return { side: roomAbove > roomBelow ? 'dockTop' : 'dockBottom', left, maxHeight };
}

/** Top edge for the card at its current height. */
export function cardTop(
  placement: CardPlacement,
  anchor: Rect,
  height: number,
  viewportHeight: number
): number {
  const bottomLimit = viewportHeight - CARD_MARGIN - height;
  switch (placement.side) {
    case 'below':
      return clamp(anchor.bottom + CARD_GAP, CARD_MARGIN, bottomLimit);
    case 'above':
      return clamp(anchor.top - CARD_GAP - height, CARD_MARGIN, bottomLimit);
    case 'beside':
      return clamp(anchor.top, CARD_MARGIN, bottomLimit);
    case 'dockTop':
      return CARD_MARGIN;
    case 'dockBottom':
      return clamp(bottomLimit, CARD_MARGIN, bottomLimit);
  }
}
