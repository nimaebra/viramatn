import { SHARED_MOTION } from '../../../packages/core/src/index.ts';

type SpringName = 'tactile' | 'snappy' | 'smooth' | 'exit';

export function reducesMotion(): boolean {
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}

/** Timing for the browser's animation API, from the same springs the macOS app uses. */
export function spring(name: SpringName): KeyframeAnimationOptions {
  const { durationMs, easing } = SHARED_MOTION[name];
  // Browsers without linear() get a plain curve instead of an error.
  const isSupported = CSS.supports('transition-timing-function', 'linear(0, 1)');
  return { duration: durationMs, easing: isSupported ? easing : 'cubic-bezier(0.22, 1, 0.36, 1)' };
}

const entering = new WeakMap<Element, Animation>();

/** Grows a node out of its `transformOrigin`. */
export function enter(node: HTMLElement, fromScale: number): void {
  const small = { opacity: 0, ...(reducesMotion() ? {} : { transform: `scale(${fromScale})` }) };
  entering.set(node, node.animate([small, {}], spring(reducesMotion() ? 'exit' : 'snappy')));
}

/** Sends a node back the way it came, from wherever it is now, then removes it. */
export function leave(node: HTMLElement, toScale: number): void {
  const { opacity, transform } = getComputedStyle(node);
  entering.get(node)?.cancel();
  node.style.pointerEvents = 'none';
  node.inert = true;
  const end = { opacity: 0, ...(reducesMotion() ? {} : { transform: `scale(${toScale})` }) };
  const leaving = node.animate([{ opacity, transform }, end], { ...spring('exit'), fill: 'forwards' });
  leaving.onfinish = () => node.remove();
  leaving.oncancel = () => node.remove();
}

/** Springs an element's height to its natural height whenever that changes. */
export class HeightSpring {
  private readonly node: HTMLElement;
  private running: Animation | null = null;
  private target = 0;

  constructor(node: HTMLElement) {
    this.node = node;
  }

  /** Runs `change` and moves from the height on screen before it to the natural height after it. */
  around(change: () => void): void {
    const before = this.node.offsetHeight;
    change();
    if (!this.node.isConnected || before === 0 || reducesMotion()) return;
    const running = this.running;
    // The natural height is only readable without the animation on top of it.
    const time = running?.currentTime ?? null;
    running?.cancel();
    const after = this.node.offsetHeight;
    if (running && Math.abs(after - this.target) < 1) {
      running.play();
      running.currentTime = time;
      return;
    }
    this.target = after;
    this.running = null;
    if (Math.abs(after - before) < 1) return;
    const animation = this.node.animate([{ height: `${before}px` }, { height: `${after}px` }], spring('smooth'));
    this.running = animation;
    animation.onfinish = () => {
      if (this.running === animation) this.running = null;
    };
  }
}
