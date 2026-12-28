<!--
@component
The sheet that confirms a reset of the ride. Settings and the finish in the
timeline share it. `open` takes what to do once the ride is back at its start;
nothing happens when the rider cancels or the reset fails.
-->
<script lang="ts">
  import { ride, resetRide } from '../state/ride.svelte.ts';
  import { bottomSheet } from './bottomSheet.ts';

  const demo = __DEMO__;
  const sport = $derived(ride.currentRide?.settings?.sport);
  const activity = $derived(
    ride.currentSession?.activity.toLowerCase() ?? 'ride'
  );
  let confirmation: HTMLDialogElement;
  let resetting = $state(false);
  let error = $state('');
  let finished: () => void;

  /** Asks before the reset; `onreset` runs after the sheet has closed. */
  export function open(onreset: () => void) {
    finished = onreset;
    error = '';
    confirmation.showModal();
    confirmation.focus({ preventScroll: true });
  }

  async function confirmReset() {
    if (resetting) return;
    resetting = true;
    try {
      error = await resetRide();
      if (!error) {
        confirmation.close();
        finished();
      }
    } finally {
      resetting = false;
    }
  }
</script>

<dialog
  id="ride-reset"
  class="map-sheet"
  bind:this={confirmation}
  aria-labelledby="reset-heading"
  aria-describedby="reset-explanation"
  {@attach resetting ? undefined : bottomSheet}
  oncancel={(event) => {
    if (resetting) event.preventDefault();
  }}
>
  <header>
    <h2 id="reset-heading">Reset {activity}?</h2>
    <button class="round" aria-label="Cancel" disabled={resetting} data-dismiss
      >✕</button
    >
  </header>
  <div class="sheet">
    <p id="reset-explanation">
      Clear your progress and return to the start. Your GPX, edits, planned
      breaks and average {sport === 'running' ? 'pace' : 'speed'} stay the same.
    </p>
    {#if !demo}
      <p
        >Enable live location in the timeline when you’re ready to
        {activity}.</p
      >
    {/if}
    {#if error}<p role="alert">{error}</p>{/if}
    <button
      class="capsule"
      type="button"
      disabled={resetting}
      onclick={confirmReset}
    >
      {resetting ? 'Resetting…' : 'Reset ' + activity}
    </button>
  </div>
</dialog>

<style>
  [role='alert'] {
    color: var(--destructive);
  }
  .sheet {
    padding-top: 16px;
  }
  .capsule {
    display: block;
    margin: 20px auto 0;
    padding-inline: 24px;
    min-height: 48px;
    background: var(--destructive);
    color: var(--paper);
  }
</style>
