<!--
@component
The timeline scrolls behind the two actions. Only the notes sheet shows the
filename. The menu closes before the next dialog takes focus.
-->
<script lang="ts">
  import { ride } from '../state/ride.svelte.ts';
  import { dismissOutside } from './dismissOutside.ts';
  import { openMenu } from './openMenu.ts';
  import AlarmIcon from './AlarmIcon.svelte';

  let { onalarm, onback }: { onalarm: () => void; onback: () => void } =
    $props();
  const hasNotes = $derived(!!ride.currentRide?.notes.trim());
  let notes = $state<HTMLDialogElement>();
  let menu: HTMLDialogElement;
</script>

<nav class="capsule" aria-label="Timeline actions">
  {#if hasNotes}
    <button
      type="button"
      aria-label="Ride notes"
      title="Ride notes"
      aria-haspopup="dialog"
      onclick={() => {
        if (!notes) return;
        notes.showModal();
        notes.scrollTop = 0;
      }}
    >
      <svg
        width="24"
        height="24"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
        aria-hidden="true"
      >
        <rect x="4" y="3" rx="3" width="16" height="18" />
        <path d="M8 8h8M8 12h8m-8 4h4" />
      </svg>
    </button>
  {:else}
    <button
      type="button"
      aria-label="Alarm"
      title="Alarm"
      aria-haspopup="dialog"
      onclick={onalarm}
    >
      <AlarmIcon />
    </button>
  {/if}
  <button
    type="button"
    aria-label="More"
    title="More"
    aria-haspopup="dialog"
    onclick={(e) => openMenu(menu, e.currentTarget, 'below')}
  >
    <svg
      width="24"
      height="24"
      viewBox="0 0 24 24"
      fill="currentColor"
      aria-hidden="true"
    >
      <circle cx="4.5" cy="12" r="2" />
      <circle cx="12" cy="12" r="2" />
      <circle cx="19.5" cy="12" r="2" />
    </svg>
  </button>
</nav>

<dialog
  class="menu"
  bind:this={menu}
  aria-label="More"
  {@attach dismissOutside}
>
  {#if hasNotes}
    <button
      type="button"
      aria-haspopup="dialog"
      onclick={() => {
        menu.close();
        onalarm();
      }}
    >
      <AlarmIcon size={22} />
      Alarm
    </button>
  {/if}
  <button
    type="button"
    onclick={() => {
      menu.close();
      onback();
    }}
  >
    <svg
      width="22"
      height="22"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="2.5"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
    >
      <path d="m15 4-8 8 8 8" />
    </svg>
    Back to dashboard
  </button>
</dialog>

{#if hasNotes}
  <dialog
    id="ride-notes"
    bind:this={notes}
    {@attach dismissOutside}
    class="map-sheet"
    aria-labelledby="notes-heading"
  >
    <header>
      <h2 id="notes-heading">Ride notes</h2>
      <button
        class="round"
        aria-label="Close notes"
        onclick={(event) => event.currentTarget.closest('dialog')?.close()}
        >✕</button
      >
    </header>
    <div class="sheet">
      <strong>{ride.currentRide?.filename}</strong>
      <p>{ride.currentRide?.notes}</p>
    </div>
  </dialog>
{/if}

<style>
  nav.capsule {
    position: relative;
    flex: none;
    height: var(--action-size);
    margin-bottom: calc(-1 * var(--action-size));
    z-index: 3;
    align-self: flex-end;
    top: calc(var(--timeline-top) + 8px);
    margin-right: 14px;
    display: flex;
    align-items: center;
    background: light-dark(#ffffffeb, #292c32e6);
    backdrop-filter: blur(18px) saturate(155%);
    color: var(--blue);
    box-shadow:
      0 2px 6px #0001,
      0 6px 21px #0002,
      inset 0 0 0 1px light-dark(#24293625, #ffffff25);
  }
  .capsule button {
    display: grid;
    place-items: center;
    min-width: var(--action-size);
    min-height: var(--action-size);
    border-radius: 50%;
  }
  .capsule::before {
    content: '';
    position: absolute;
    left: 50%;
    height: 24px;
    width: 1px;
    background: light-dark(#24293625, #ffffff25);
  }
  .menu button {
    display: flex;
    align-items: center;
    gap: 11px;
    width: 100%;
    padding: 0 12px;
    min-height: 48px;
    text-align: left;
    border-radius: 11px;
  }
  .menu button + button {
    border-top: 1px solid var(--line);
  }
  .menu :global(svg) {
    color: var(--blue);
  }
  button:focus-visible {
    outline-offset: -3px;
  }
  @media (hover: hover) {
    button:hover {
      background: color-mix(in srgb, var(--blue) 10%, transparent);
    }
  }
  #ride-notes .sheet {
    padding-top: 18px;
    overflow-wrap: anywhere;
  }
  #ride-notes p {
    margin-top: 12px;
    color: var(--ink);
    font-size: var(--text-lg);
    line-height: 1.48;
    white-space: pre-wrap;
  }
</style>
