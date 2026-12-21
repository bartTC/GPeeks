<script lang="ts">
  import Waypoint from './Waypoint.svelte';
  import { timeline as trip } from './timeline.svelte.ts';
  import { ride } from './ride.svelte.ts';
  import { km, integer } from './numbers.js';
  import SpeedPicker from './SpeedPicker.svelte';
  import Alarm from './Alarm.svelte';
  import { openTimeline } from './timeline.js';
  import { gpsUI } from './settings.svelte.ts';
  import { retryLocation } from './location.js';

  const target = $derived(trip.rows[trip.index]);
  const previous = $derived(trip.rows[trip.index - 1]);
  let { openLimits }: { openLimits: () => void } = $props();
  let view: HTMLDialogElement;
  let notes: HTMLDialogElement;
  let controls: ReturnType<typeof openTimeline> | undefined;
  let speedPicker: SpeedPicker;
  let alarm: Alarm;
  let request = $state('');
  let timeout: number;
  function showRequest(stamp: string) {
    clearTimeout(timeout);
    request = stamp;
    if (stamp) timeout = window.setTimeout(() => (request = ''), 4000);
  }
  export function open() {
    if (ride.currentSession) controls = openTimeline(view, ride.currentSession, speedPicker, alarm.open);
  }
  function close() {
    controls?.close();
    controls = undefined;
    showRequest('');
  }
</script>

<dialog id="ride-timeline" bind:this={view} onclose={close} aria-label="Timeline">
  <header class="ride-bar">
    <button
      class="round"
      type="button"
      aria-label="Back to dashboard"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}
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
        aria-hidden="true"><path d="m15 4-8 8 8 8" /></svg
      >
    </button>
    <button
      id="ride-name"
      onclick={() => {
        notes.showModal();
        notes.scrollTop = 0;
      }}
      type="button"
      aria-haspopup="dialog">{ride.currentRide?.filename}</button
    >
    <span aria-hidden="true" hidden={trip.done}>@</span>
    <button
      id="pace"
      onclick={() => controls?.speed()}
      type="button"
      aria-haspopup="dialog"
      title="Set average speed"
      disabled={trip.done || !ride.currentRide?.totalDistance}
      hidden={trip.done}>{trip.speed || 'Set speed'}</button
    >
    <button
      class="round"
      id="alarm-open"
      onclick={() => controls?.alarm()}
      type="button"
      aria-label="Alarm"
      aria-haspopup="dialog"
    >
      <svg
        width="24"
        height="24"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
        stroke-linejoin="round"
        aria-hidden="true"
      >
        <circle cx="12" cy="13" r="8" /><path d="M12 9v4l3 2M2 6l4-4m12 0 4 4M6 19l-2 2m14-2 2 2" />
      </svg>
    </button>
    <span id="gps-accuracy" role="img" hidden={!gpsUI.accuracy} aria-label={'GPS accuracy ' + gpsUI.accuracy}>
      <svg
        aria-hidden="true"
        width="16"
        height="16"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
      >
        <circle cx="12" cy="12" r="8" /><circle cx="12" cy="12" r="3" fill="currentColor" stroke="none" />
        <path d="M12 1v3m0 16v3M1 12h3m16 0h3" />
      </svg>
      <span>{gpsUI.accuracy}</span>
    </span>
  </header>
  <div id="gps-notice" hidden={!gpsUI.notice} data-state={gpsUI.notice?.state}>
    <svg
      aria-hidden="true"
      width="22"
      height="22"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="2"
      stroke-linecap="round"
    >
      <path d="M10.3 4a2 2 0 0 1 3.4 0l8 14a2 2 0 0 1-1.7 3H4a2 2 0 0 1-1.7-3Z" />
      <path d="M12 9v4.5M12 17v.1" />
    </svg>
    <div role="status" aria-atomic="true">
      <strong>{gpsUI.notice?.title}</strong><span>{gpsUI.notice?.hint}</span>
    </div>
    <button type="button" hidden={!gpsUI.notice?.label} onclick={retryLocation}>{gpsUI.notice?.label}</button>
  </div>
  <!-- Keyboard riders need to scroll this region independently of its buttons. -->
  <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
  <div
    id="timeline-track"
    onscroll={() => controls?.scrollStatus()}
    role="region"
    aria-label="Waypoints from finish to start"
    tabindex="0"
  >
    <div id="daylight"></div>
    <div id="upcoming">
      {#each trip.rows.slice(trip.index + 1).reverse() as row (row.index)}
        <Waypoint {row} />
      {/each}
    </div>
    <div id="leg-focus" class={{ resting: trip.resting, off: trip.off, 'at-start': trip.atStart }}>
      {#if target && !trip.resting}<Waypoint row={target} />{/if}
      <div id="here">
        <button
          id="rider"
          onclick={openLimits}
          hidden={trip.hiddenPin}
          type="button"
          aria-label="Distance settings"
          aria-haspopup="dialog"
        >
          <svg width="23" height="23" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"
            ><path d="M2 11 22 2 13 22l-2-9z" /></svg
          >
        </button>
        <div class="eyebrow">{trip.label}</div>
        <div class="remaining">
          {trip.remaining}{#if trip.off}<span>{' direct'}</span>{/if}
        </div>
        <button
          type="button"
          class="estimate"
          onclick={() => controls?.speed()}
          aria-haspopup="dialog"
          hidden={!trip.editable}
        >
          {trip.estimate}{#if trip.speed}{' at '}<b>Ø {trip.speed}</b>{/if}
        </button>
        <div class="visit" hidden={trip.editable}>{trip.visit}</div>
        <small class="gain">{trip.gain}</small>
        <small class="warning">{trip.warning}</small>
        <button
          id="break-alarm"
          onclick={() => controls?.alarm()}
          type="button"
          aria-haspopup="dialog"
          hidden={!trip.resting}>Set alarm</button
        >
      </div>
      {#if target && trip.resting}<Waypoint row={target} />{/if}
      {#if previous}<Waypoint row={previous} />{/if}
    </div>
    <div id="passed">
      {#each trip.rows.slice(0, trip.index - 1).reverse() as row (row.index)}
        <Waypoint {row} />
      {/each}
    </div>
    <div id="leg-labels" aria-hidden="true">
      {#each trip.rows as row (row.index)}
        {#if row.metres > 0}
          <span class={['leg', { current: row.index === trip.index }]} data-index={row.index}>
            {row.index === trip.index
              ? km(row.metres) + ' km'
              : row.metres > 10000
                ? integer(row.metres / 1000)
                : km(row.metres)}
          </span>
        {/if}
      {/each}
    </div>
  </div>
  <button id="find-me" onclick={() => controls?.jump()} type="button" hidden={!trip.jump}>{trip.jump}</button>
  <div id="alarm-request" role="status" hidden={!request}>Alarm requested · {request}</div>
  <footer class="trip" aria-label="Whole ride">
    <button
      type="button"
      id="trip-distance"
      onclick={() => controls?.toggleDistance()}
      disabled={!trip.hasDistance}
      >{trip.distance}{#if trip.total}<span>{trip.total}</span>{/if}</button
    >
    <button
      type="button"
      id="trip-time"
      onclick={() => controls?.toggleTime()}
      title="Includes planned breaks"
      disabled={!trip.hasTime}>{trip.time}</button
    >
  </footer>
</dialog>

<dialog id="ride-notes" bind:this={notes} class="map-sheet" aria-labelledby="notes-heading">
  <header>
    <h2 id="notes-heading">Ride notes</h2>
    <button
      class="round"
      aria-label="Close notes"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}>✕</button
    >
  </header>
  <div class="sheet">
    <strong>{ride.currentRide?.filename}</strong>
    <p>{ride.currentRide?.notes || 'No ride notes.'}</p>
  </div>
</dialog>

<SpeedPicker bind:this={speedPicker} />
<Alarm bind:this={alarm} onrequest={showRequest} />
