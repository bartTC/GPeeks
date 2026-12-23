import { dismissOutside } from './dismissOutside.ts';

// Distances in CSS pixels, release speeds in px/ms. Higher damping reduces bounce.
const profiles = {
  light: {
    fraction: 0.21,
    min: 48,
    max: 105,
    flick: 0.58,
    spring: 19,
    damping: 0.66
  },
  balanced: {
    fraction: 0.29,
    min: 64,
    max: 138,
    flick: 0.85,
    spring: 23,
    damping: 0.73
  },
  firm: {
    fraction: 0.39,
    min: 92,
    max: 180,
    flick: 1.15,
    spring: 28,
    damping: 0.85
  }
};
const feel = profiles.balanced;
const sheetDuration = 120; // ms to travel one sheet height on open or close.
const closeExponent = 3; // Cubic ease-in increases acceleration toward the edge.
const minimumFlick = 23; // Ignore fast, tiny movements during a tap.
const reverseSpeed = 0.36;
const sampleWindow = 95; // ms
const overshoot = 9;

type Drag = {
  id: number;
  x: number;
  y: number;
  origin: number;
  moved: boolean;
  samples: { y: number; time: number }[];
};

/** Attach to the dialog so only its own header can dismiss it. */
export function bottomSheet(dialog: HTMLDialogElement) {
  dialog.style.setProperty('--sheet-duration', sheetDuration + 'ms');
  const header = dialog.querySelector('header')!;
  const outside = dismissOutside(dialog, dismiss);
  const controller = new AbortController();
  const options = { signal: controller.signal };
  let drag: Drag | undefined;
  let frame = 0;
  let offset = 0;
  let height = 0;
  let closing = false;

  function move(y: number) {
    offset = y;
    dialog.style.transform = `translateY(${y}px)`;
    dialog.style.setProperty(
      '--sheet-shade',
      String(1 - Math.max(0, y) / height)
    );
  }

  function reset() {
    cancelAnimationFrame(frame);
    drag = undefined;
    closing = false;
    offset = 0;
    dialog.style.removeProperty('transform');
    dialog.style.removeProperty('--sheet-shade');
  }

  function settle(close: boolean, speed = 0) {
    function finish() {
      reset();
      if (close) dialog.close();
    }
    if (
      (!close && offset === 0) ||
      matchMedia('(prefers-reduced-motion: reduce)').matches
    )
      return finish();

    const start = performance.now();
    if (close) {
      closing = true;
      // Carry the flick through the bottom edge and accelerate all the way.
      const from = offset;
      const velocity = Math.max(0, Math.min(1.9, speed));
      function exit(now: number) {
        if (!dialog.open) return reset();
        const ms = Math.max(0, now - start);
        const y =
          from + velocity * ms + height * (ms / sheetDuration) ** closeExponent;
        if (y >= height) return finish();
        move(y);
        frame = requestAnimationFrame(exit);
      }
      frame = requestAnimationFrame(exit);
      return;
    }

    // Integrate the return spring in small steps even on a slow display.
    const { spring, damping } = feel;
    let v = Math.max(-1800, Math.min(1900, speed * 1000));
    let last = start;
    function step(now: number) {
      if (!dialog.open) return reset();
      let dt = Math.min(42, now - last) / 1000;
      last = now;
      let y = offset;
      while (dt > 0) {
        const h = Math.min(0.004, dt);
        v -= (spring * spring * y + 2 * damping * spring * v) * h;
        y += v * h;
        dt -= h;
      }
      if (Math.abs(y) < 0.4 && Math.abs(v) < 9) return finish();
      move(Math.max(-overshoot, y));
      frame = requestAnimationFrame(step);
    }
    frame = requestAnimationFrame(step);
  }

  function interruptMotion() {
    cancelAnimationFrame(frame);
    height = dialog.offsetHeight;
    for (const animation of dialog.getAnimations()) {
      if (
        animation instanceof CSSAnimation &&
        animation.animationName === 'slide-up'
      ) {
        const transform = getComputedStyle(dialog).transform;
        offset =
          transform === 'none' ? 0 : new DOMMatrixReadOnly(transform).m42;
        animation.finish();
        move(offset);
      }
    }
  }

  function dismiss() {
    if (closing || !dialog.open) return;
    drag = undefined;
    interruptMotion();
    settle(true);
  }

  function start(e: PointerEvent) {
    if (!e.isPrimary || e.button !== 0 || drag || closing) return;
    if (
      (e.target as Element).closest(
        'button, a, input, select, textarea, label, [role="button"]'
      )
    )
      return;
    header.setPointerCapture(e.pointerId);
    interruptMotion();
    drag = {
      id: e.pointerId,
      x: e.clientX,
      y: e.clientY,
      origin: offset,
      moved: false,
      samples: [{ y: e.clientY, time: e.timeStamp }]
    };
  }

  function cancel(e: PointerEvent) {
    if (drag?.id !== e.pointerId) return;
    drag = undefined;
    settle(false);
  }

  function track(e: PointerEvent) {
    if (drag?.id !== e.pointerId) return;
    const dy = e.clientY - drag.y;
    if (!drag.moved) {
      if (Math.max(Math.abs(dy), Math.abs(e.clientX - drag.x)) < 4) return;
      if (Math.abs(e.clientX - drag.x) > Math.abs(dy) * 1.35) return cancel(e);
      drag.moved = true;
    }
    const distance = drag.origin + dy;
    move(distance >= 0 ? distance : -overshoot * (1 - Math.exp(distance / 55)));
    const samples = drag.samples;
    samples.push({ y: e.clientY, time: e.timeStamp });
    while (samples[0].time < e.timeStamp - sampleWindow) samples.shift();
  }

  function release(e: PointerEvent) {
    if (drag?.id !== e.pointerId) return;
    track(e);
    if (!drag) return;
    const first = drag.samples[0];
    const speed =
      (e.clientY - first.y) / Math.max(16, e.timeStamp - first.time);
    const limit = Math.max(
      feel.min,
      Math.min(feel.max, height * feel.fraction)
    );
    const flick = offset >= minimumFlick && speed > feel.flick;
    const close =
      drag.moved && speed >= -reverseSpeed && (offset >= limit || flick);
    drag = undefined;
    settle(close, speed);
  }

  header
    .querySelector('[data-dismiss]')!
    .addEventListener('click', dismiss, options);
  header.addEventListener('pointerdown', start, options);
  header.addEventListener('pointermove', track, options);
  header.addEventListener('pointerup', release, options);
  header.addEventListener('pointercancel', cancel, options);
  header.addEventListener('lostpointercapture', cancel, options);
  dialog.addEventListener('close', reset, options);
  return () => {
    controller.abort();
    outside();
    reset();
  };
}
