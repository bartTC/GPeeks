<!--
@component
The timeline scrolls behind the two actions. Only the notes sheet shows the
filename. The menu closes before the next dialog takes focus.
-->
<script lang="ts">
  import EditNotice from './EditNotice.svelte';
  import EditButton from './EditButton.svelte';
  import PropertyEditor from './PropertyEditor.svelte';
  import { tick } from 'svelte';
  import { ride } from '../state/ride.svelte.ts';
  import { bottomSheet } from './bottomSheet.ts';
  import { dismissOutside } from './dismissOutside.ts';
  import { openMenu } from './openMenu.ts';
  import AlarmIcon from './AlarmIcon.svelte';
  import Note from './Note.svelte';

  let {
    onalarm,
    onmap,
    onback
  }: { onalarm: () => void; onmap: () => void; onback: () => void } = $props();
  const notesTitle = $derived(
    (ride.currentSession?.activity ?? 'Ride') + ' notes'
  );
  const hasNotes = $derived(!!ride.notes.trim());
  let notice: EditNotice;
  let notes = $state<HTMLDialogElement>();
  let menu: HTMLDialogElement;
  let editing = $state(false);
  let showing = $state(false);
  async function showNotes(edit = false) {
    editing = edit;
    if (notes?.open) return;
    showing = true;
    await tick();
    notes?.showModal();
    notes?.focus({ preventScroll: true });
  }
  async function closeEditor() {
    if (!hasNotes) return notes?.close();
    editing = false;
    await tick();
    if (notes) {
      notes.scrollTop = 0;
      notes
        .querySelector<HTMLButtonElement>('.edit-properties')
        ?.focus({ preventScroll: true });
    }
  }
</script>

{#snippet noteIcon()}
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
{/snippet}

<nav class="capsule floating-actions" aria-label="Timeline actions">
  {#if hasNotes}
    <button
      type="button"
      aria-label={notesTitle}
      title={notesTitle}
      aria-haspopup="dialog"
      onclick={() => showNotes()}
    >
      {@render noteIcon()}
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
  {:else}
    <button
      type="button"
      aria-haspopup="dialog"
      onclick={() => {
        menu.close();
        void notice.begin();
      }}
    >
      {@render noteIcon()}
      Add {notesTitle.toLowerCase()}
    </button>
  {/if}
  <button
    type="button"
    aria-haspopup="dialog"
    onclick={() => {
      menu.close();
      onmap();
    }}
  >
    <svg
      width="22"
      height="22"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="2"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
    >
      <path d="M3 5l6-2 6 2 6-2v16l-6 2-6-2-6 2zM9 3v16m6-14v16" />
    </svg>
    Map
  </button>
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

<EditNotice bind:this={notice} open={() => showNotes(true)} />
{#if hasNotes || showing}
  <dialog
    id="ride-notes"
    bind:this={notes}
    {@attach bottomSheet}
    class="map-sheet"
    aria-labelledby={editing ? 'editor-title' : 'notes-heading'}
    onclose={() => {
      showing = false;
      editing = false;
    }}
  >
    <header hidden={editing}>
      <h2 id="notes-heading">{notesTitle}</h2>
      <EditButton
        label={'Edit ' + notesTitle.toLowerCase()}
        open={() => notice.begin()}
      />
      <button class="round" aria-label="Close notes" data-dismiss>✕</button>
    </header>
    {#if editing}
      <PropertyEditor close={closeEditor} />
    {:else}
      <div class="sheet">
        <strong>{ride.currentRide?.filename}</strong>
        <div class="ride-note"><Note text={ride.notes} /></div>
      </div>
    {/if}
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
  #notes-heading {
    margin-right: auto;
  }
  #ride-notes .sheet {
    padding-top: 18px;
    overflow-wrap: anywhere;
  }
  .ride-note {
    margin-top: 12px;
    color: var(--ink);
    font-size: var(--text-lg);
    line-height: 1.48;
  }
</style>
