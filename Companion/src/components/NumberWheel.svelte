<!--
@component
A wheel for picking a number, as on an iPhone, bound to `value`. It turns
by dragging, scrolling, arrow keys or typing digits, and a tap above or below
picks that row. A `clock` wheel wraps around from `max` to 0; any other stops
at its ends. `step` picks only multiples, such as halves of a km/h.
-->
<script lang="ts">
  import { onMount } from 'svelte';

  let {
    id,
    label,
    max,
    step = 1,
    clock = false,
    value = $bindable(0)
  }: {
    id: string;
    label: string;
    max: number;
    step?: number;
    clock?: boolean;
    value: number;
  } = $props();

  let el: HTMLDivElement;
  let drag: { id: number; y: number; value: number; moved?: boolean } | null =
    null;
  let typed = '',
    lastKey = 0,
    scroll = 0,
    lastWheel = 0;
  let offset = $state(0);
  const rowHeight = 44;
  const wrap = (n: number) => ((n % (max + 1)) + max + 1) % (max + 1);

  const rows = $derived(
    [-2, -1, 0, 1, 2].map((i) => {
      const n = value + i * step;
      const angle = (i - offset / step) * 0.4;
      const text = clock
        ? String(wrap(n)).padStart(2, '0')
        : n < 0 || n > max
          ? ''
          : n;
      return { chosen: i === 0, angle, text };
    })
  );

  /**
   * Moves the wheel to a position, keeping the fraction of a row as offset
   * while dragging. Clock wheels wrap, speed wheels stop at their limits.
   */
  function select(n: number) {
    const position = clock ? n : Math.max(0, Math.min(max, n));
    const rounded = Math.round(position / step) * step;
    value = clock ? wrap(rounded) : rounded;
    offset = position - rounded;
  }

  function release() {
    drag = null;
    offset = 0;
  }

  /** Arrow keys, Home and End step; digits typed within 0.8 s of each other make one number. */
  function keydown(e: KeyboardEvent) {
    const keys: Record<string, number> = {
      ArrowUp: value + step,
      ArrowDown: value - step,
      Home: 0,
      End: max
    };
    if (Object.hasOwn(keys, e.key)) {
      e.preventDefault();
      typed = '';
      select(keys[e.key]);
    } else if (/^[0-9]$/.test(e.key) && !e.metaKey && !e.ctrlKey && !e.altKey) {
      e.preventDefault();
      typed =
        e.timeStamp - lastKey < 800 && typed.length < String(max).length
          ? typed + e.key
          : e.key;
      lastKey = e.timeStamp;
      if (Number(typed) <= max && Number(typed) % step === 0)
        select(Number(typed));
    }
  }
  /**
   * Scrolling turns one row per row height scrolled, starting afresh after a
   * pause or a change of direction.
   */
  function wheel(e: WheelEvent) {
    e.preventDefault();
    if (
      e.timeStamp - lastWheel > 160 ||
      Math.sign(scroll) !== Math.sign(e.deltaY)
    )
      scroll = 0;
    lastWheel = e.timeStamp;
    scroll += e.deltaMode ? Math.sign(e.deltaY) * rowHeight : e.deltaY;
    if (Math.abs(scroll) >= rowHeight) {
      select(value + Math.sign(scroll) * step);
      scroll = 0;
    }
  }
  function pointerdown(e: PointerEvent) {
    if (e.button !== 0 || drag) return;
    el.setPointerCapture(e.pointerId);
    drag = { id: e.pointerId, y: e.clientY, value };
  }
  function pointermove(e: PointerEvent) {
    if (drag?.id !== e.pointerId) return;
    const dy = drag.y - e.clientY;
    if (Math.abs(dy) > 5) drag.moved = true;
    if (drag.moved) select(drag.value + (dy / rowHeight) * step);
  }
  function pointerup(e: PointerEvent) {
    if (drag?.id !== e.pointerId || drag.moved) return;
    const rect = el.getBoundingClientRect();
    const row = Math.round(
      (e.clientY - rect.top - rect.height / 2) / rowHeight
    );
    select(value + row * step);
  }

  onMount(() => {
    el.addEventListener('wheel', wheel, { passive: false });
    return () => el.removeEventListener('wheel', wheel);
  });
</script>

<div
  bind:this={el}
  {id}
  class="wheel"
  role="spinbutton"
  tabindex="0"
  aria-label={label}
  aria-valuemin="0"
  aria-valuemax={max}
  aria-valuenow={value}
  onkeydown={keydown}
  onpointerdown={pointerdown}
  onpointermove={pointermove}
  onpointerup={pointerup}
  onlostpointercapture={release}
  onpointercancel={release}
  onblur={() => {
    typed = '';
    scroll = 0;
  }}
>
  {#each rows as { chosen, angle, text }}
    <span
      class={{ chosen }}
      style:transform={
        'translateY(' +
        (Math.sin(angle) * rowHeight) / 0.4 +
        'px) rotateX(' +
        -angle +
        'rad)'
      }
    >
      {text}
    </span>
  {/each}
</div>

<style>
  .wheel {
    width: 50%;
    height: 176px;
    position: relative;
    overflow: hidden;
    touch-action: none;
    user-select: none;
    -webkit-user-select: none;
    cursor: ns-resize;
    mask-image: linear-gradient(transparent, black 36% 64%, transparent);
  }
  .wheel:focus-visible {
    outline: 2px solid var(--blue);
    outline-offset: -3px;
  }
  .wheel span {
    position: absolute;
    inset-inline: 12px;
    top: calc(50% - 22px);
    line-height: 44px;
    color: var(--muted);
    pointer-events: none;
  }
  .wheel .chosen {
    color: var(--ink);
  }
  @media (max-height: 580px) {
    .wheel {
      height: 144px;
    }
  }
</style>
