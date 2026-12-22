<!--
@component
The timeline of the ride, from the start at the bottom to the finish at the
top, with the rider between two waypoints, the daylight behind, and the
distance and arrival at the foot. `state/timeline-controller.ts` works out
what it shows.
-->
<script lang="ts">
  import Waypoint from './Waypoint.svelte';
  import { timeline as trip } from '../state/timeline.svelte.ts';
  import { ride } from '../state/ride.svelte.ts';
  import { km, integer } from '../lib/numbers.ts';
  import SpeedPicker from './SpeedPicker.svelte';
  import LocationBanner from './LocationBanner.svelte';
  import AlarmIcon from './AlarmIcon.svelte';
  import type AlarmPicker from './AlarmPicker.svelte';
  import { openTimeline } from '../state/timeline-controller.ts';
  import { gpsUI } from '../state/location.svelte.ts';

  const target = $derived(trip.rows[trip.index]);
  const previous = $derived(trip.rows[trip.index - 1]);
  let view: HTMLDialogElement;
  let notes: HTMLDialogElement;
  let controls: ReturnType<typeof openTimeline> | undefined;
  let speedPicker: SpeedPicker;
  let { openAlarm }: { openAlarm: AlarmPicker['open'] } = $props();
  let request = $state('');
  let timeout: number;
  /** Confirms an alarm request for four seconds. */
  export function showRequest(stamp: string) {
    clearTimeout(timeout);
    request = stamp;
    if (stamp) timeout = window.setTimeout(() => (request = ''), 4000);
  }
  /** Opens the timeline of the open ride. */
  export function open() {
    if (ride.currentSession)
      controls = openTimeline(
        view,
        ride.currentSession,
        speedPicker,
        openAlarm
      );
  }
  function close() {
    controls?.close();
    controls = undefined;
    showRequest('');
  }
</script>

<dialog
  id="ride-timeline"
  bind:this={view}
  onclose={close}
  aria-label="Timeline"
>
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
        aria-hidden="true"
      >
        <path d="m15 4-8 8 8 8" />
      </svg>
    </button>
    <button
      id="ride-name"
      onclick={() => {
        notes.showModal();
        notes.scrollTop = 0;
      }}
      type="button"
      aria-haspopup="dialog"
      >{ride.currentRide?.filename}</button
    >
    <span aria-hidden="true" hidden={trip.done}>@</span>
    <button
      id="pace"
      onclick={() => controls?.speed()}
      type="button"
      aria-haspopup="dialog"
      title="Set average speed"
      disabled={trip.done || !ride.currentRide?.totalDistance}
      hidden={trip.done}
      >{trip.speed || 'Set speed'}</button
    >
    <button
      class="round"
      id="alarm-open"
      onclick={() => controls?.alarm()}
      type="button"
      aria-label="Alarm"
      aria-haspopup="dialog"
    >
      <AlarmIcon />
    </button>
    <span
      id="gps-accuracy"
      role="img"
      hidden={!gpsUI.accuracy}
      aria-label={'GPS accuracy ' + gpsUI.accuracy}
    >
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
        <circle cx="12" cy="12" r="8" />
        <circle cx="12" cy="12" r="3" fill="currentColor" stroke="none" />
        <path d="M12 1v3m0 16v3M1 12h3m16 0h3" />
      </svg>
      <span>{gpsUI.accuracy}</span>
    </span>
  </header>
  <LocationBanner />
  <!-- Keyboard riders need to scroll this region independently of its buttons. -->
  <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
  <div
    id="timeline-track"
    onscroll={() => controls?.scrollStatus()}
    role="region"
    aria-label="Waypoints from finish to start"
    tabindex="0"
  >
    <div
      id="daylight"
      style:height={(trip.daylight?.height ?? 0) + 'px'}
      style:background={trip.daylight?.background}
    >
      {#each trip.daylight?.edges ?? [] as y}
        <span class="night-edge" style:top={y + 'px'} aria-hidden="true"></span>
      {/each}
      {#each trip.daylight?.labels ?? [] as label}
        {#if label.link !== null}
          <span
            class="solar-link"
            style:top={label.link + 'px'}
            style:height={label.y - label.link + 'px'}
            aria-hidden="true"
          ></span>
        {/if}
        <span
          class={['solar-mark', { soft: label.soft }]}
          style:top={label.y + 'px'}
          aria-hidden="true"
        ></span>
        <span
          class={[
            'solar',
            { soft: label.soft, above: label.above, compact: label.compact }
          ]}
          style:top={label.y + 'px'}
          role="img"
          aria-label={label.name + ' ' + label.time}
        >
          <svg
            width="16"
            height="16"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            stroke-width="1.8"
            stroke-linecap="round"
            stroke-linejoin="round"
          >
            <path d={label.path} /></svg
          >{label.time}
        </span>
      {/each}
    </div>
    <div id="upcoming">
      {#each trip.rows.slice(trip.index + 1).reverse() as row (row.index)}
        <Waypoint {row} />
      {/each}
    </div>
    <div id="leg-focus" class={{ off: trip.off, 'at-start': trip.atStart }}>
      {#if target}<Waypoint row={target} />{/if}
      <div id="here" class="axis-row">
        <span id="rider" style:--glow={trip.glow} hidden={trip.hiddenPin}>
          <svg
            width="23"
            height="23"
            viewBox="0 0 24 24"
            fill="currentColor"
            aria-hidden="true"
          >
            <path d="M2 11 22 2 13 22l-2-9z" />
          </svg>
        </span>
        <div class="here-text">
          <div class="eyebrow">{trip.label}</div>
          <div class="remaining">
            {trip.remaining}{#if trip.off}<span>{' direct'}</span>{/if}
          </div>
          <button
            type="button"
            class="estimate"
            onclick={() => controls?.speed()}
            aria-label={
              trip.estimate
                ? [
                    'About ' + trip.estimate,
                    trip.speed && 'Average speed ' + trip.speed,
                    trip.gain && trip.gain + ' gain',
                    'Set average speed'
                  ]
                    .filter(Boolean)
                    .join('. ')
                : undefined
            }
            aria-haspopup="dialog"
            hidden={!trip.editable}
          >
            {#if trip.estimate}
              <span class="duration">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <circle cx="12" cy="12" r="9" />
                  <path d="M12 6.8V12l3.5 2" />
                </svg>
                {trip.estimate}
              </span>
              {#if trip.speed}<span class="speed">Ø {trip.speed}</span>{/if}
              {#if trip.gain}
                <span class="gain">
                  <svg viewBox="0 0 24 24" aria-hidden="true">
                    <path d="M2 19 10 5l5 8 3-5 5 11H2Zm5-8 3 2 3-2" />
                  </svg>
                  {trip.gain}
                </span>
              {/if}
            {:else if trip.editable}
              Set average speed for an estimate
            {/if}
          </button>
          <div class="visit" hidden={trip.editable}>{trip.visit}</div>
          {#if trip.off}<small>Times are approximate</small>{/if}
          <small class="warning">{trip.warning}</small>
        </div>
      </div>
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
          <span
            class={['leg', { current: row.index === trip.index }]}
            data-index={row.index}
          >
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
  <button
    id="find-me"
    onclick={() => controls?.jump()}
    type="button"
    hidden={!trip.jump}
    >{trip.jump}</button
  >
  <div id="alarm-request" role="status" hidden={!request}>
    Alarm requested · {request}
  </div>
  <footer class="trip" aria-label="Whole ride">
    <button
      type="button"
      id="trip-distance"
      onclick={() => controls?.toggleDistance()}
      disabled={!trip.hasDistance}
      >{trip.distance}{#if trip.total}<span>{trip.total}</span>{/if}</button>
    <button
      type="button"
      id="trip-time"
      onclick={() => controls?.toggleTime()}
      title="Includes planned breaks"
      disabled={!trip.hasTime}
      >{trip.time}</button
    >
  </footer>
</dialog>

<dialog
  id="ride-notes"
  bind:this={notes}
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
    <p>{ride.currentRide?.notes || 'No ride notes.'}</p>
  </div>
</dialog>

<SpeedPicker bind:this={speedPicker} />

<style>
  #ride-timeline {
    --tint: light-dark(#edf6ff, #132a41);
    --night: light-dark(#ebe9f5, #241d30);
    --axis: 43px;
    --text-start: 77px;
    --gutter: 27px;
    --bar-shadow: light-dark(#10203714, #0004);
    --finish-inset: 12px;
    padding: env(safe-area-inset-top) env(safe-area-inset-right)
      env(safe-area-inset-bottom) env(safe-area-inset-left);
    font:
      15px/1.4 -apple-system,
      system-ui,
      sans-serif;
    letter-spacing: -0.02em;
    width: 100%;
    max-width: none;
    height: 100dvh;
    max-height: none;
    overflow: hidden;
    border-radius: 0;
    font-variant-numeric: tabular-nums;
  }
  #ride-timeline[open] {
    display: flex;
    flex-direction: column;
  }
  #ride-timeline .ride-bar {
    z-index: 1;
    flex: none;
    justify-content: flex-start;
    gap: 0.375rem;
    padding: 0.5rem 0.75rem;
    background-color: var(--paper);
    color: var(--muted);
    font-size: 17px;
    box-shadow: 0 5px 12px -5px var(--bar-shadow);
    border-bottom: 1px solid var(--line);
  }
  .ride-bar .round {
    color: var(--blue);
    background: transparent;
  }
  #ride-name {
    min-width: 0;
    overflow: hidden;
    color: var(--ink);
    font-weight: 680;
    letter-spacing: -0.03em;
    text-align: left;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  #pace {
    flex: none;
    color: var(--blue);
    font-weight: 600;
  }
  #gps-accuracy {
    display: flex;
    flex: none;
    align-items: center;
    gap: 0.25rem;
    font-size: 13px;
    font-weight: 500;
    white-space: nowrap;
  }
  #ride-timeline .trip {
    z-index: 1;
    display: flex;
    flex: none;
    align-items: center;
    justify-content: space-between;
    padding: 0.25rem 0.75rem 0.375rem;
    background-color: var(--paper);
    box-shadow: 0 -5px 12px -5px var(--bar-shadow);
    border-top: 1px solid var(--line);
  }
  .trip button {
    color: var(--blue);
    padding: 0 4px;
    font-size: clamp(13px, 3.6vw, 15px);
    font-weight: 600;
  }
  .trip button:enabled::after {
    content: '⇄';
    margin-left: 6px;
  }
  .trip button:disabled {
    color: var(--muted);
    opacity: 1;
  }
  .trip button span {
    color: var(--muted);
    font-weight: 400;
  }
  #timeline-track {
    position: relative;
    isolation: isolate;
    display: flex;
    flex: 1;
    flex-direction: column;
    min-height: 0;
    overflow-x: hidden;
    overflow-y: auto;
    overscroll-behavior: contain;
    overflow-anchor: none;
    scrollbar-width: none;
  }
  .night-edge {
    position: absolute;
    inset-inline: 0;
    height: 12px;
    transform: translateY(-100%);
    --stripe: color-mix(in srgb, light-dark(#634767, #e5c4ea) 18%, transparent);
    background:
      var(--hatching), color-mix(in srgb, var(--night) 60%, var(--paper));
  }
  #timeline-track::-webkit-scrollbar {
    display: none;
  }
  #daylight,
  #leg-labels {
    position: absolute;
    inset: 0;
    pointer-events: none;
  }
  #daylight {
    z-index: -1;
    --solar-axis: calc(var(--gutter) / 2);
  }
  #upcoming {
    display: contents;
  }
  #passed {
    display: contents;
    color: var(--muted);
  }
  #timeline-track :global(small) {
    display: block;
    color: var(--muted);
    font-size: 13px;
  }
  #timeline-track :global(:is(small, .note, .eyebrow, .estimate):empty) {
    display: none;
  }
  /* Give each leg one share of spare height. Keep the start, notes and
     break stripes at their natural size and scroll when the rows need it. */
  #upcoming > :global(*),
  #leg-focus,
  #passed > :global(*) {
    margin-right: var(--gutter);
  }
  #passed:not(:empty)::before {
    content: '';
    flex: 1 0 0px;
    margin-left: calc(var(--axis) - 1.5px);
    width: 3px;
    background: var(--line);
  }
  :where(#timeline-track) :global(.axis-row) {
    --rail: var(--line);
    position: relative;
    flex-shrink: 0;
    overflow-wrap: anywhere;
  }
  :where(#timeline-track) :global(.axis-row)::before {
    content: '';
    position: absolute;
    inset: 0 auto 0 calc(var(--axis) - 1.5px);
    width: 3px;
    background: var(--rail);
  }

  #upcoming > :global(.waypoint),
  #passed > :global(.waypoint:not(.start)),
  #leg-focus #here {
    flex-grow: 1;
  }
  #leg-focus {
    --focus-fill: var(--tint);
    position: relative;
    display: flex;
    flex-direction: column;
    border-radius: 0 1.5rem 1.5rem 0;
    flex: 1 0 auto;
  }
  /* The highlight, drawn apart from the box so that it can glide to the next
     leg while the box is already there. Behind everything in the track but
     the daylight, as the box's own background was. */
  #leg-focus::before {
    content: '';
    position: absolute;
    inset: calc(-1 * var(--focus-top)) 0 calc(-1 * var(--focus-bottom));
    z-index: -1;
    border-radius: inherit;
    background: var(--focus-fill);
    box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--blue) 9%, transparent);
    pointer-events: none;
  }
  #leg-focus:has(:global(.finish)) {
    border-top-right-radius: 0;
  }
  #leg-focus:has(:global(.start)) {
    border-bottom-right-radius: 0;
  }
  /* Above every pin, like the rider in it: while the row glides it is a
     stacking context of its own, and the rider can only be as high as it. */
  #here {
    z-index: 2;
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    justify-content: center;
    min-height: 138px;
    padding: 29px 9px 23px var(--text-start);
  }
  #leg-focus > :global(*) {
    --rail: var(--blue);
  }
  /* Keep the arrow above the pins so a tap cannot open a covered waypoint. */
  #rider {
    position: absolute;
    left: calc(var(--axis) - 22px);
    top: 0;
    width: 44px;
    height: 44px;
    display: grid;
    place-items: center;
    z-index: 2;
    border-radius: 50%;
    transform: translateY(var(--shift, 0px));
    transition: transform 0.42s ease-out;
  }
  /* Blue, turning gold by --glow (0 to 1) as the next waypoint comes near. */
  #rider svg {
    width: 37px;
    height: 37px;
    color: var(--paper);
    border-radius: 50%;
    padding: 7px;
    --pin-top: color-mix(
      in srgb,
      var(--blue),
      light-dark(#f1b33c, #ffe39a) calc(var(--glow, 0) * 100%)
    );
    --pin-bottom: color-mix(
      in srgb,
      var(--blue),
      light-dark(#bd7105, #ffba37) calc(var(--glow, 0) * 100%)
    );
    background: linear-gradient(155deg, var(--pin-top), var(--pin-bottom));
    transition:
      --pin-top var(--pin-fade, 0.6s) ease,
      --pin-bottom var(--pin-fade, 0.6s) ease,
      box-shadow var(--pin-fade, 0.6s) ease;
    box-shadow:
      0 0 0 4px
        color-mix(
          in srgb,
          var(--tint),
          light-dark(#fff2cb, #524327) calc(var(--glow, 0) * 100%)
        ),
      0 0 calc(var(--glow, 0) * 18px) calc(8px - var(--glow, 0) * 2px)
        color-mix(
          in srgb,
          color-mix(in srgb, var(--blue) 17%, transparent),
          #f9af3077 calc(var(--glow, 0) * 100%)
        );
  }
  .eyebrow {
    font-weight: 680;
    color: var(--blue);
    text-transform: uppercase;
    letter-spacing: 0.055em;
    font-size: 12px;
  }
  #timeline-track .warning {
    color: var(--orange);
    font-weight: 580;
  }
  .remaining {
    color: var(--blue);
    font-size: clamp(22px, 8.3vw, 36px);
    line-height: 1.26;
    font-weight: 720;
    letter-spacing: -0.05em;
  }
  .remaining span {
    font-size: 0.56em;
    letter-spacing: -0.02em;
  }
  .estimate {
    --gap: clamp(6px, 2.1vw, 11px);
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px calc(2 * var(--gap) + 3px);
    overflow: clip;
    margin-top: -6px;
    max-width: 100%;
    text-align: left;
    line-height: 1.25;
    font-size: 14px;
    font-weight: 610;
    color: var(--blue);
  }
  .estimate span {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    white-space: nowrap;
    position: relative;
  }
  .estimate span + span::before {
    content: '';
    position: absolute;
    right: calc(100% + var(--gap));
    width: 3px;
    height: 3px;
    border-radius: 50%;
    background: var(--muted);
  }
  .estimate svg {
    width: 16px;
    height: 16px;
    fill: none;
    stroke: currentColor;
    stroke-width: 1.9;
    stroke-linejoin: round;
    stroke-linecap: round;
  }
  .duration {
    color: var(--ink);
  }
  .gain {
    color: color-mix(in srgb, var(--blue) 45%, var(--ink));
  }
  @media (max-width: 390px) {
    .estimate {
      --gap: 6px;
      font-size: 13px;
    }
    .estimate svg {
      width: 14px;
      height: 14px;
    }
  }
  @media (max-width: 350px) {
    .estimate {
      --gap: 5px;
      font-size: 12px;
    }
    .duration svg {
      display: none;
    }
  }
  #timeline-track .warning {
    margin-top: 6px;
  }
  #find-me {
    position: absolute;
    bottom: calc(68px + env(safe-area-inset-bottom));
    left: 50%;
    transform: translateX(-50%);
    z-index: 3;
    background: #066be0;
    color: #fff;
    padding-inline: 20px;
    font-size: 16px;
    box-shadow: 0 3px 14px #0002;
    border-radius: 24px;
    white-space: nowrap;
  }
  #leg-focus.off {
    --focus-fill: color-mix(in srgb, var(--orange) 8%, var(--paper));
  }
  #leg-focus.off::before {
    box-shadow: inset 0 0 0 1px
      color-mix(in srgb, var(--orange) 14%, transparent);
  }
  #leg-focus.off > :global(*) {
    --rail: var(--line);
  }
  #leg-focus.off #rider svg {
    background: var(--orange);
    box-shadow: 0 0 0 3px var(--paper);
    width: 31px;
    height: 31px;
  }
  #leg-focus.off #here :is(.eyebrow, .remaining),
  .off + #passed ~ #leg-labels .current {
    color: var(--orange);
  }
  .leg,
  .solar {
    position: absolute;
    writing-mode: vertical-rl;
    transform: translateY(-50%) rotate(180deg);
    font-size: 11px;
    line-height: 1;
    font-weight: 600;
    white-space: nowrap;
    letter-spacing: 0.01em;
  }
  .leg {
    left: 16px;
    color: var(--muted);
  }
  .leg.current {
    color: var(--blue);
  }
  .solar,
  .solar-mark {
    right: var(--solar-axis);
    color: light-dark(#8a4408, #ffce8f);
  }
  #daylight .soft {
    color: light-dark(#634767, #e5c4ea);
  }
  .solar {
    --gap: 6px;
    display: flex;
    align-items: center;
    gap: 5px;
    transform: translate(50%, var(--gap)) rotate(180deg);
  }
  .solar.above {
    transform: translate(50%, calc(-100% - var(--gap))) rotate(180deg);
  }
  .solar.compact {
    --gap: 3px;
    flex-direction: column;
    gap: 0;
  }
  .solar.compact svg {
    width: 11px;
    height: 11px;
  }
  .solar svg {
    transform: rotate(180deg);
  }
  .solar-mark {
    position: absolute;
    transform: translate(50%, -50%);
    width: 13px;
    height: 1px;
    border-radius: 1px;
    background: currentColor;
  }
  .solar-link {
    position: absolute;
    right: var(--solar-axis);
    transform: translateX(50%);
    width: 3px;
  }
  .solar-link::before {
    content: '';
    position: absolute;
    inset: 2px 0;
    background: radial-gradient(circle, var(--muted) 0.6px, transparent 1px)
      center / 3px 6px no-repeat round;
  }
  #ride-notes .sheet {
    padding-top: 18px;
    overflow-wrap: anywhere;
  }
  #ride-notes p {
    margin-top: 12px;
    color: var(--ink);
    font-size: 20px;
    line-height: 1.48;
    white-space: pre-wrap;
  }
  @media (max-width: 370px) {
    #ride-timeline {
      --text-start: 70px;
      --gutter: 23px;
    }
    #ride-timeline .ride-bar {
      font-size: 15px;
      padding-inline: 6px;
    }
    .trip button:enabled::after {
      display: none;
    }
    .remaining {
      font-size: 7.5vw;
    }
  }
  @media (max-height: 740px) {
    #here {
      min-height: 106px;
      padding-block: 21px 15px;
    }
  }
  @media (prefers-reduced-motion: reduce) {
    #rider,
    #rider svg {
      transition: none;
    }
  }
  /* The text of the active leg has the colour of the box, which it never
     leaves: a waypoint gliding to its new place passes under it instead of
     showing through. */
  .here-text {
    align-self: stretch;
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    background: var(--focus-fill);
  }
  #here .visit {
    margin-block: 4px;
  }
  #ride-timeline .ride-bar .round:focus-visible {
    outline-offset: -3px;
  }
  #alarm-open {
    margin-left: auto;
    color: var(--blue);
    background: transparent;
  }
  #alarm-request {
    position: absolute;
    bottom: calc(64px + env(safe-area-inset-bottom));
    z-index: 4;
    align-self: center;
    padding: 0.625rem 1rem;
    border-radius: 22px;
    background-color: var(--ink);
    color: var(--paper);
    font-size: 1.0625rem;
    pointer-events: none;
  }
</style>
