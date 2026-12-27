<!--
@component
The timeline of the ride, from the start at the bottom to the finish at the
top, with the rider between two waypoints and daylight behind the route.
`state/timeline-controller.ts` works out what it shows.
-->
<script lang="ts">
  import Waypoint from './Waypoint.svelte';
  import {
    timeline as trip,
    type WaypointRow
  } from '../state/timeline.svelte.ts';
  import { ride, takeSpeedPrompt } from '../state/ride.svelte.ts';
  import { settings } from '../state/settings.svelte.ts';
  import PositionMenu from './PositionMenu.svelte';
  import RideOverview from './RideOverview.svelte';
  import SpeedPicker from './SpeedPicker.svelte';
  import LocationBanner from './LocationBanner.svelte';
  import TimelineActions from './TimelineActions.svelte';
  import type AlarmPicker from './AlarmPicker.svelte';
  import type RideReset from './RideReset.svelte';
  import { demoRide } from '#ride-runtime';
  import { openTimeline } from '../state/timeline-controller.ts';

  const measure = $derived(
    ride.currentRide?.settings?.sport === 'running' ? 'pace' : 'speed'
  );
  const target = $derived(trip.rows[trip.index]);
  const previous = $derived(trip.rows[trip.index - 1]);
  let view: HTMLDialogElement;
  let controls: ReturnType<typeof openTimeline> | undefined;
  let showOverview = $state(false);
  // Keep the waypoint the rider tapped, even if a fix advances the leg.
  let choice = $state.raw<{
    trigger: HTMLButtonElement;
    waypoint: WaypointRow;
  }>();
  function openPosition(trigger: HTMLButtonElement) {
    const waypoint = controls?.coveredWaypoint();
    if (waypoint) choice = { trigger, waypoint };
    else showOverview = true;
  }
  let speedPicker: SpeedPicker;
  let {
    openAlarm,
    openReset,
    openMap
  }: {
    openAlarm: AlarmPicker['open'];
    openReset: RideReset['open'];
    openMap: () => HTMLDialogElement;
  } = $props();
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
    if (!ride.currentSession) return;
    controls = openTimeline(view, ride.currentSession, speedPicker, openAlarm);
    if (!trip.done && takeSpeedPrompt()) controls.speed('prompt');
  }
  /** Follows the new session after a reset, with the dialog still open. */
  function restart() {
    controls?.close();
    open();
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
  <div class="timeline-header">
    <LocationBanner />
    <TimelineActions
      onalarm={() => controls?.alarm()}
      onmap={() => controls?.map(openMap)}
      onback={() => view.close()}
    />
  </div>
  <div
    id="timeline-track"
    role="region"
    aria-label="Waypoints from finish to start"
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
    {#if trip.daylight?.topColour}
      <div class="finish-edge" aria-hidden="true">
        <div
          class="finish-light"
          style:background-color={trip.daylight.topColour}
        ></div>
      </div>
    {/if}
    <div id="upcoming">
      {#each trip.rows.slice(trip.index + 1).reverse() as row (row.index)}
        <Waypoint {row} />
      {/each}
    </div>
    <div id="leg-focus" class={{ off: trip.off, 'at-start': trip.atStart }}>
      {#if target}<Waypoint row={target} />{/if}
      <div id="here" class="axis-row">
        <button
          id="rider"
          type="button"
          aria-haspopup="dialog"
          aria-label={(ride.currentSession?.activity ?? 'Ride') + ' overview'}
          aria-describedby="rider-hint"
          onclick={(event) => openPosition(event.currentTarget)}
          style:--glow={trip.glow}
          hidden={trip.hiddenPin}
        >
          <svg
            width="23"
            height="23"
            viewBox="0 0 24 24"
            fill="currentColor"
            aria-hidden="true"
          >
            <path d="M2 11 22 2 13 22l-2-9z" />
          </svg>
        </button>
        <span id="rider-hint" hidden
          >When the arrow covers a waypoint, choose between its details and the
          overview.</span
        >
        <div class="here-text">
          <div class="eyebrow">{trip.label}</div>
          <div class="remaining">
            {trip.remaining}{#if trip.off}<span>{' direct'}</span>{/if}
          </div>
          {#if trip.visit}<div class="visit">{trip.visit}</div>{/if}
          {#if trip.done && !demoRide?.replay}
            <button
              type="button"
              class="estimate"
              aria-haspopup="dialog"
              onclick={() => openReset(restart)}
            >
              <span class="inline-action"
                >Reset {ride.currentSession?.activity.toLowerCase()}</span
              >
            </button>
          {/if}
          <button
            id="pace"
            type="button"
            class="estimate"
            onclick={() => controls?.speed()}
            aria-label={
              trip.speed
                ? [
                    trip.estimate
                      ? 'About ' + trip.estimate
                      : 'Average ' + measure,
                    'Ø ' + trip.speed,
                    trip.estimate && trip.gain && trip.gain + ' gain'
                  ]
                    .filter(Boolean)
                    .join(' ') +
                  '. Set average ' +
                  measure
                : undefined
            }
            aria-haspopup="dialog"
            disabled={trip.done || !ride.currentRide?.totalDistance}
            hidden={trip.done}
          >
            {#if trip.estimate}
              <span class="duration">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <circle cx="12" cy="12" r="9" />
                  <path d="M12 6.8V12l3.5 2" />
                </svg>
                {trip.estimate}
              </span>
            {:else if trip.speed}
              <span class="pace-label">Average {measure}</span>
            {/if}
            {#if trip.speed}
              <span class="speed inline-action">Ø {trip.speed}</span>
            {:else}
              <span class="inline-action"
                >Set average {measure} for an estimate</span
              >
            {/if}
            {#if trip.estimate && trip.gain}
              <span class="gain">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <path d="M2 19 10 5l5 8 3-5 5 11H2Zm5-8 3 2 3-2" />
                </svg>
                {trip.gain}
              </span>
            {/if}
          </button>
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
            {settings.units.leg(row.metres, row.index === trip.index)}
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
</dialog>

<SpeedPicker bind:this={speedPicker} />
{#if choice && ride.currentSession}
  <PositionMenu
    trigger={choice.trigger}
    waypoint={choice.waypoint}
    activity={ride.currentSession.activity}
    onoverview={() => (showOverview = true)}
    onclose={() => (choice = undefined)}
  />
{/if}
{#if showOverview && ride.currentSession}
  <RideOverview
    session={ride.currentSession}
    onclose={() => (showOverview = false)}
  />
{/if}

<style>
  /* Safari draws the scrolling document behind its bars. A fixed dialog
     with an inner scroller stops at the edges of the visible viewport. */
  :global(html:has(#ride-timeline[open])) {
    overflow-anchor: none;
    scrollbar-width: none;
  }
  #ride-timeline {
    --tint: light-dark(#edf6ff, #132a41);
    --night: light-dark(#ebe9f5, #241d30);
    --axis: 43px;
    --text-start: 77px;
    --gutter: 27px;
    --timeline-top: env(safe-area-inset-top);
    --timeline-bottom: env(safe-area-inset-bottom);
    --finish-inset: calc(var(--timeline-top) + 14px);
    padding-inline: env(safe-area-inset-left) env(safe-area-inset-right);
    letter-spacing: -0.02em;
    width: 100%;
    max-width: none;
    position: absolute;
    inset: 0 0 auto;
    margin: 0;
    min-height: 100dvh;
    max-height: none;
    overflow: visible;
    box-shadow: none;
    border-radius: 0;
  }
  #ride-timeline[open] {
    display: flex;
    flex-direction: column;
  }
  .timeline-header {
    position: sticky;
    top: 0;
    z-index: 3;
    display: flex;
    flex-direction: column;
  }
  /* A visible location banner already clears the top safe area. */
  #ride-timeline:has(:global(#gps-notice:not([hidden]))) {
    --timeline-top: 0px;
  }
  .timeline-header:has(:global(#gps-notice:not([hidden]))) {
    padding-top: env(safe-area-inset-top);
    background: var(--paper);
  }
  #timeline-track {
    position: relative;
    isolation: isolate;
    display: flex;
    flex: 1 0 auto;
    flex-direction: column;
    overflow: clip;
    scroll-padding-top: calc(var(--timeline-top) + var(--action-size) + 16px);
    scroll-padding-bottom: calc(var(--timeline-bottom) + 10px);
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
  /* Safari samples a solid sticky header for the status bar. Confine it
     to the finish padding so it scrolls away with the first row. */
  .finish-edge {
    position: absolute;
    inset: 0 0 auto;
    pointer-events: none;
    z-index: -1;
  }
  .finish-light {
    position: sticky;
    top: 0;
    height: 14px;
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
    font-size: var(--text-xs);
  }
  #timeline-track :global(:is(small, .eyebrow, .estimate):empty) {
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
  #rider {
    touch-action: pan-y pinch-zoom;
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
    font-size: var(--text-xs);
  }
  .visit {
    font-size: var(--text-sm);
  }
  #timeline-track .warning {
    font-size: var(--text-base);
    color: var(--orange);
    font-weight: 580;
  }
  .remaining {
    color: var(--blue);
    font-size: var(--text-3xl);
    line-height: 1.26;
    font-weight: 720;
    letter-spacing: -0.05em;
  }
  .remaining span {
    font-size: var(--text-lg);
    letter-spacing: -0.02em;
  }
  .estimate {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 7px 9px;
    margin-top: 5px;
    max-width: 100%;
    text-align: left;
    line-height: 1.25;
    font-size: var(--text-sm);
    font-weight: 610;
    color: var(--blue);
  }
  /* Keep the 44px tap target and leave its spare space below the values. */
  .remaining + .estimate {
    align-content: flex-start;
  }
  .estimate span:not(.inline-action) {
    display: inline-flex;
    align-items: center;
    gap: 3px;
  }
  .estimate :is(.duration, .speed, .gain) {
    white-space: nowrap;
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
  .pace-label {
    color: var(--muted);
    font-weight: 500;
  }
  .gain {
    color: color-mix(in srgb, var(--blue) 45%, var(--ink));
  }
  /* The three values and the capsule need 409px with the icon. */
  @media (max-width: 410px) {
    .estimate {
      column-gap: 6px;
    }
    .estimate .speed {
      padding-inline: 9px;
    }
    .estimate svg {
      width: 14px;
      height: 14px;
    }
    .duration svg {
      display: none;
    }
  }
  @media (max-width: 370px) {
    .estimate .gain {
      flex-basis: 100%;
    }
  }
  #timeline-track .warning {
    margin-top: 6px;
  }
  #find-me,
  #alarm-request {
    position: fixed;
    bottom: calc(12px + var(--timeline-bottom));
  }
  #find-me {
    left: 50%;
    transform: translateX(-50%);
    z-index: 3;
    background: #066be0;
    color: #fff;
    padding-inline: 20px;
    font-size: var(--text-base);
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
  #leg-focus.off #rider {
    translate: 7px 0;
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
    font-size: var(--text-xs);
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
  @media (max-width: 370px) {
    #ride-timeline {
      --text-start: 70px;
      --gutter: 23px;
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
  #alarm-request {
    z-index: 4;
    align-self: center;
    padding: 0.625rem 1rem;
    border-radius: 22px;
    background-color: var(--ink);
    color: var(--paper);
    font-size: var(--text-base);
    pointer-events: none;
  }
</style>
