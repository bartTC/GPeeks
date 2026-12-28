<!--
@component
Explain where edits live once per import, from the pencil or Add notes.
-->
<script lang="ts">
  import { tick } from 'svelte';
  import {
    acceptEditNotice,
    needsEditNotice,
    localEditsAvailable
  } from '../state/ride.svelte.ts';
  import { dismissOutside } from './dismissOutside.ts';

  let { open }: { open: () => void } = $props();
  let notice = $state<HTMLDialogElement>();
  let showing = $state(false);

  export async function begin() {
    if (!needsEditNotice()) return open();
    showing = true;
    await tick();
    notice?.showModal();
    notice?.focus({ preventScroll: true });
  }
</script>

{#if showing}
  <dialog
    id="edit-notice"
    bind:this={notice}
    aria-labelledby="edit-title"
    aria-describedby="edit-description"
    {@attach dismissOutside}
    onclose={() => (showing = false)}
  >
    <h2 id="edit-title">{
      localEditsAvailable()
        ? 'Changes stay on this device'
        : 'Changes are temporary'
    }</h2>
    <p id="edit-description">
      {#if localEditsAvailable()}
        Companion keeps edits until you open another GPX file or import this one
        again.
      {:else}
        Edits last until you reload this page or open another GPX file.
      {/if}
      Your original file stays unchanged. You can’t export these edits.
    </p>
    <div>
      <button type="button" onclick={() => notice?.close()}>Cancel</button>
      <button
        type="button"
        class="capsule"
        onclick={() => {
          notice?.close();
          acceptEditNotice();
          open();
        }}
        >Continue</button
      >
    </div>
  </dialog>
{/if}

<style>
  #edit-notice {
    padding: 1.375rem;
    cursor: auto;
    text-align: left;
    user-select: text;
    line-height: 1.4;
    font-size: var(--text-base);
  }
  p {
    color: var(--muted);
    margin: 12px 0 20px;
  }
  div {
    display: flex;
    justify-content: flex-end;
    gap: 12px;
    flex-wrap: wrap;
  }
  button:not(.round) {
    padding-inline: 16px;
  }
  button:not(.round, .capsule) {
    border-radius: 999px;
    background: var(--wash);
    color: var(--blue);
  }
</style>
