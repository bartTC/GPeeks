<!--
@component
Choose between a waypoint and the overview where the timeline arrow covers
a pin. Close the menu before handing focus to either sheet.
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import { dismissOutside } from './dismissOutside.ts';
  import { openMenu } from './openMenu.ts';
  import { timeline, type WaypointRow } from '../state/timeline.svelte.ts';

  let {
    trigger,
    waypoint,
    activity,
    onoverview,
    onclose
  }: {
    trigger: HTMLButtonElement;
    waypoint: WaypointRow;
    activity: string;
    onoverview: () => void;
    onclose: () => void;
  } = $props();

  let menu: HTMLDialogElement;
  onMount(() => {
    openMenu(menu, trigger, 'below', { pointer: true });
    menu.classList.add('visible');
    menu.focus({ preventScroll: true });
    return dismissOutside(menu, () => dismiss());
  });

  async function dismiss(action?: () => void) {
    if (!menu.classList.contains('visible')) return;
    menu.classList.remove('visible');
    // Keep the dialog modal through the exit, even if a tap reverses the entry.
    await Promise.allSettled(menu.getAnimations().map((a) => a.finished));
    if (!menu?.open) return;
    menu.close();
    action?.();
  }
</script>

{#snippet option(
  title: string,
  subtitle: string,
  path: string,
  action: () => void
)}
  <button type="button" aria-haspopup="dialog" onclick={() => dismiss(action)}>
    <svg viewBox="0 0 24 24" width="24" height="24" aria-hidden="true">
      <path d={path} />
    </svg>
    <span>{title} <small>{subtitle}</small></span>
    <svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true">
      <path d="m9 6 6 6-6 6" />
    </svg>
  </button>
{/snippet}

<dialog
  class="menu"
  bind:this={menu}
  aria-label="Position options"
  oncancel={(event) => {
    event.preventDefault();
    dismiss();
  }}
  {onclose}
>
  <div>
    {@render option(
      waypoint.name,
      'Waypoint details',
      'M20 10c0 5.2-8 12-8 12S4 15.2 4 10a8 8 0 1 1 16 0ZM15 10a3 3 0 1 1-6 0 3 3 0 1 1 6 0Z',
      waypoint.inspect
    )}
    {@render option(
      activity + ' overview',
      timeline.done ? 'Arrival and settings' : 'ETA and stops',
      'M2 19h20M2 15l6-9 4 6 4-9 6 12M10 16l2-4',
      onoverview
    )}
  </div>
</dialog>

<style>
  .menu {
    width: min(294px, 100vw - 28px);
    padding: 0;
    overflow: visible;
  }
  .menu::backdrop {
    background: radial-gradient(
      circle at var(--trigger-x) var(--trigger-y),
      transparent 22px,
      #0d172854 25px
    );
  }
  @media (prefers-reduced-motion: no-preference) {
    .menu,
    .menu::backdrop {
      opacity: 0;
      transition: opacity 110ms ease-in;
    }
    .menu {
      transform-origin: var(--pointer-x) -10px;
      transform: scale(0.93);
      transition-property: opacity, transform;
    }
    .menu:global(.above) {
      transform-origin: var(--pointer-x) calc(100% + 10px);
    }
    .menu:global(.visible),
    .menu:global(.visible)::backdrop {
      opacity: 1;
      transition-duration: 160ms;
      transition-timing-function: ease-out;
    }
    .menu:global(.visible) {
      transform: none;
    }
  }
  .menu::before {
    content: '';
    position: absolute;
    left: calc(var(--pointer-x) - 8px);
    top: -7px;
    width: 16px;
    height: 16px;
    background: var(--paper);
    border-radius: 3px 0 0 0;
    outline: inherit;
    outline-offset: inherit;
    /* Meet the inside edge of the menu outline along the square's diagonal. */
    clip-path: polygon(0 0, 100% 0, 0 100%);
    transform: rotate(45deg);
  }
  .menu:global(.above)::before {
    top: auto;
    bottom: -7px;
    transform: rotate(225deg);
  }
  div {
    position: relative;
    padding: 6px;
    max-height: inherit;
    overflow: auto;
    border-radius: inherit;
  }
  button {
    display: flex;
    width: 100%;
    align-items: center;
    gap: 12px;
    padding: 12px;
    text-align: left;
    border-radius: 11px;
    font-weight: 610;
    letter-spacing: -0.025em;
    line-height: 1.2;
    overflow-wrap: anywhere;
  }
  button + button {
    position: relative;
  }
  button + button::before {
    content: '';
    position: absolute;
    inset: 0 12px auto 48px;
    height: 1px;
    background: var(--line);
  }
  button:focus-visible {
    outline-offset: -3px;
  }
  @media (hover: hover) {
    button:hover {
      background: color-mix(in srgb, var(--blue) 10%, transparent);
    }
  }
  svg {
    fill: none;
    stroke: currentColor;
    stroke-width: 1.85;
    stroke-linejoin: round;
    stroke-linecap: round;
    color: var(--blue);
  }
  small {
    display: block;
    margin-top: 3px;
    font-weight: 430;
    letter-spacing: -0.01em;
    color: var(--muted);
  }
  svg:last-child {
    margin-left: auto;
    color: var(--muted);
  }
</style>
