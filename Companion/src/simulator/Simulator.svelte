<!--
@component
The simulator's controls in the timeline: a button to drag anywhere that
opens a panel to play the ride at a chosen rate, seek or jump to the next
waypoint, set the start time, and pick the GPS signal and accuracy. It shows
the simulated clock: the start time and the moving time to the place of the
slider. Each change sends a simulated fix through `demoRide`.
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import type { RideSession } from '../lib/forecast.ts';
  import type { TrackPoint } from '../lib/types.ts';
  import type { demoRide } from './demo.ts';
  import { lowerBound } from '../lib/track.ts';
  import { km, speedText } from '../lib/numbers.ts';
  import { offsetMinutes } from '../lib/time.ts';

  /**
   * The simulated position and heading at a distance along the track, or a
   * kilometre to the right of it when `off` track. Interpolate only inside a
   * segment. Two ends of a gap share the same distance.
   */
  function coordinates(points: TrackPoint[], distance: number, off: boolean) {
    const end = lowerBound(points, distance);
    const a = points[Math.max(0, end - 1)],
      b = points[end];
    const fraction = (distance - a.distance) / (b.distance - a.distance || 1);
    const dLon = ((b.lon - a.lon + 540) % 360) - 180;
    const latitude = a.lat + (b.lat - a.lat) * fraction;
    const longitude = a.lon + dLon * fraction;
    const scale = Math.max(0.001, Math.cos((latitude * Math.PI) / 180));
    const angle = Math.atan2(dLon * scale, b.lat - a.lat);
    // Move a kilometre to the right of the direction of travel.
    const shift = off ? 1000 / 111195 : 0;
    return {
      latitude: Math.max(-90, Math.min(90, latitude - shift * Math.sin(angle))),
      longitude:
        ((longitude + (shift * Math.cos(angle)) / scale + 540) % 360) - 180,
      heading: ((angle * 180) / Math.PI + 360) % 360
    };
  }

  /**
   * Makes the toggle draggable, also with the arrow keys, and keeps the panel
   * beside it and inside the dialog. A drag does not count as a tap.
   */
  function floatingControls(
    layer: HTMLElement,
    toggle: HTMLButtonElement,
    panel: HTMLElement
  ) {
    let drag: { x: number; y: number; left: number; top: number } | null,
      moved = false;
    const clamp = (value: number, limit: number) =>
      Math.max(0, Math.min(limit, value));
    const place = (node: HTMLElement, x: number, y: number) => {
      node.style.left = clamp(x, layer.clientWidth - node.offsetWidth) + 'px';
      node.style.top = clamp(y, layer.clientHeight - node.offsetHeight) + 'px';
    };
    function layout() {
      if (!layer.clientWidth) return;
      if (toggle.style.left) place(toggle, toggle.offsetLeft, toggle.offsetTop);
      if (panel.hidden) return;
      const y =
        toggle.offsetTop < layer.clientHeight / 2
          ? toggle.offsetTop + toggle.offsetHeight + 8
          : toggle.offsetTop - panel.offsetHeight - 8;
      place(
        panel,
        toggle.offsetLeft + toggle.offsetWidth - panel.offsetWidth,
        y
      );
    }
    function show(open: boolean) {
      panel.hidden = !open;
      toggle.setAttribute('aria-expanded', String(open));
      layout();
    }
    toggle.addEventListener('pointerdown', (event) => {
      if (!event.isPrimary || event.button !== 0) return;
      moved = false;
      drag = {
        x: event.clientX,
        y: event.clientY,
        left: toggle.offsetLeft,
        top: toggle.offsetTop
      };
      toggle.setPointerCapture(event.pointerId);
    });
    toggle.addEventListener('pointermove', (event) => {
      if (!drag || !event.isPrimary) return;
      const dx = event.clientX - drag.x,
        dy = event.clientY - drag.y;
      if (!moved && Math.hypot(dx, dy) < 6) return;
      moved = true;
      place(toggle, drag.left + dx, drag.top + dy);
      layout();
    });
    toggle.addEventListener('keydown', (event) => {
      const directions: Record<string, number[]> = {
        ArrowLeft: [-1, 0],
        ArrowRight: [1, 0],
        ArrowUp: [0, -1],
        ArrowDown: [0, 1]
      };
      const direction = directions[event.key];
      if (!direction) return;
      event.preventDefault();
      place(
        toggle,
        toggle.offsetLeft + direction[0] * 24,
        toggle.offsetTop + direction[1] * 24
      );
      layout();
    });
    toggle.addEventListener('lostpointercapture', () => {
      drag = null;
    });
    toggle.addEventListener('click', (event) => {
      if (!moved || !event.detail) show(!!panel.hidden);
    });
    layer.querySelector('#sim-close')!.addEventListener('click', () => {
      show(false);
      toggle.focus();
    });
    const resize = new ResizeObserver(layout);
    resize.observe(layer);
    resize.observe(panel);
    return { show, destroy: () => resize.disconnect() };
  }

  let { source }: { source: typeof demoRide } = $props();
  let session: RideSession, restart: () => void;
  let distance = $state(0),
    pace = $state(25),
    total = $state(0);
  let signal = $state('track'),
    accuracy = $state('6'),
    rate = $state('60');
  let timer = $state<number | null>(null);
  let clockText = $state(''),
    startText = $state(''),
    startDay = 0,
    startTime = 0;
  type SpeedChange = RideSession['speedChanges'][number];
  /**
   * The stretches of moving time from the start: each from a distance on, at
   * the speed set there or by the estimate (null), with the moving time up
   * to it. A speed set on the way starts one, so it changes no time before.
   */
  let stretches: { from: number; moving: number; speed: number | null }[] = [];
  let lastChange: SpeedChange | undefined;
  /** The breaks taken with the break button: where, and how long in seconds. */
  let breaks: { distance: number; seconds: number }[] = [];
  let breakLength = $state('1800');
  let layer: HTMLDivElement, panel: HTMLElement, toggle: HTMLButtonElement;
  const finished = $derived(distance >= total);

  function updatePace() {
    pace = session.forecast({ distance, now: source.now() })?.speed ?? 25;
  }
  /**
   * Minutes of a Unix time in the offset of the planned start, as the
   * timeline shows its times, or in the device's zone without a start.
   */
  function minutes(seconds: number) {
    return Math.round(seconds / 60) + offsetAt(seconds);
  }
  /** The offset of the planned start in minutes, or of the device's zone at a time without one. */
  function offsetAt(seconds: number) {
    const start = session.ride.settings?.start;
    return start
      ? offsetMinutes(start)
      : -new Date(seconds * 1000).getTimezoneOffset();
  }
  /** A time as "HH:MM" in that offset. */
  function hhmm(seconds: number) {
    return new Date(minutes(seconds) * 60000).toISOString().slice(11, 16);
  }
  /** The simulated time of day, with the days since the day of the start, as "10:45 +1". */
  function updateClock() {
    const m = minutes(source.now());
    const days = Math.floor(m / 1440) - startDay;
    clockText =
      hhmm(source.now()) + (days ? (days > 0 ? ' +' : ' ') + days : '');
    startText = hhmm(startTime);
  }
  function pause() {
    if (timer !== null) clearInterval(timer);
    timer = null;
  }
  /** Sends a fix, or a lost signal, for the current distance. */
  function emit() {
    updatePace();
    updateClock();
    if (signal === 'lost') source.fail();
    else
      source.fix({
        ...coordinates(session.ride.points, distance, signal === 'off'),
        accuracy: Number(accuracy),
        speed: pace / 3.6
      });
    if (finished) pause();
  }
  /**
   * Moves to a distance and leaves the clock as it is; going back starts the
   * position tracking afresh, so passed waypoints can be revisited.
   */
  function seek(value: number) {
    const backwards = value < distance;
    distance = Math.min(value, total);
    if (backwards) restart();
    emit();
  }
  /** Returns to the start of the loaded ride, at its planned start. */
  function reset() {
    pause();
    const ride = session.ride;
    source.resetClock(ride.settings?.start);
    startTime = source.now();
    startDay = Math.floor(minutes(startTime) / 1440);
    session.speedChanges.length = 0;
    stretches = [{ from: 0, moving: 0, speed: null }];
    lastChange = undefined;
    breaks = [];
    distance = 0;
    total = ride.totalDistance;
    signal = 'track';
    accuracy = '6';
    rate = '60';
    restart();
    emit();
  }
  /** Takes over a newly opened ride; `restartPosition` starts the position tracking afresh. */
  export function load(rideSession: RideSession, restartPosition: () => void) {
    session = rideSession;
    restart = restartPosition;
    reset();
  }
  /**
   * Plays or pauses: the clock moves at the chosen rate, and the rider to
   * where the moving time from the start has taken it by then.
   */
  function play() {
    if (timer !== null) return pause();
    let last = performance.now();
    timer = window.setInterval(() => {
      const now = performance.now();
      const elapsed = Math.min((now - last) / 1000, 1) * Number(rate);
      last = now;
      const time = Math.min(source.now() + elapsed, timeAt(total));
      source.setTime(time);
      seek(placeAt(time));
    }, 120);
  }
  /** Starts a stretch where the rider set a new speed, at the current place. */
  function followSpeed() {
    const change = session.speedChanges.at(-1);
    if (change === lastChange) return;
    lastChange = change;
    if (!change) return;
    const moving = movingAt(distance);
    stretches = stretches.filter((stretch) => stretch.from < distance);
    stretches.push({ from: distance, moving, speed: change.speed });
  }
  /**
   * The moving time from the start to a distance, in seconds: in each
   * stretch at its speed, else by the cycling estimate, else at 25 km/h.
   * Planned stops add nothing: they are a note of the plan, not a halt.
   */
  function movingAt(metres: number) {
    const stretch = stretches.findLast((s) => s.from <= metres) ?? stretches[0];
    const estimate = (at: number) =>
      session.estimate?.movingAt(at) ?? (at * 3.6) / 25;
    return (
      stretch.moving +
      (stretch.speed
        ? ((metres - stretch.from) * 3.6) / stretch.speed
        : estimate(metres) - estimate(stretch.from))
    );
  }
  /**
   * The simulated time at a distance: the start time, the moving time to it
   * and the breaks taken up to it, so going back before a break undoes it.
   */
  function timeAt(metres: number) {
    followSpeed();
    let paused = 0;
    for (const b of breaks) if (b.distance <= metres) paused += b.seconds;
    return startTime + movingAt(metres) + paused;
  }
  /** Takes a break here: the clock moves on by its length, the rider stays. */
  function takeBreak() {
    breaks.push({ distance, seconds: Number(breakLength) });
    source.setTime(timeAt(distance));
    emit();
  }
  /** The distance the moving time from the start reaches at a time, the inverse of timeAt. */
  function placeAt(time: number) {
    let lo = 0,
      hi = total;
    for (let i = 0; i < 48; i++) {
      const mid = (lo + hi) / 2;
      if (timeAt(mid) < time) lo = mid;
      else hi = mid;
    }
    return time >= timeAt(total) ? total : lo;
  }
  /**
   * Jumps to a distance, with the clock at the time of that place, so the
   * same place always has the same time however the slider is dragged.
   * Without the time the sun would stay where it was on the timeline,
   * moving with the rider.
   */
  function jump(value: number) {
    pause();
    const to = Math.max(0, Math.min(value, total));
    source.setTime(timeAt(to));
    seek(to);
  }
  /** Sets the start time on the day of the start, from "HH:MM", and the clock to the time of this place. */
  function setStart(text: string) {
    const match = /^(\d\d):(\d\d)/.exec(text);
    if (!match) return;
    const midnight = (startDay * 1440 - offsetAt(startTime)) * 60;
    startTime = midnight + (Number(match[1]) * 60 + Number(match[2])) * 60;
    source.setTime(timeAt(distance));
    emit();
  }
  function next() {
    jump(
      session.ride.legs.find((leg) => leg.to > distance + 0.01)?.to ?? total
    );
  }
  onMount(() => {
    const view = layer.closest('dialog')!;
    const controls = floatingControls(layer, toggle, panel);
    const events = new AbortController();
    const options = { signal: events.signal };
    view.addEventListener(
      'close',
      () => {
        pause();
        controls.show(false);
      },
      options
    );
    view.addEventListener(
      'cancel',
      (e) => {
        if (!panel.hidden) {
          e.preventDefault();
          controls.show(false);
        }
      },
      options
    );
    document
      .querySelector('#speed-sheet')!
      .addEventListener('close', updatePace, options);
    return () => {
      events.abort();
      pause();
      controls.destroy();
    };
  });
</script>

<svelte:document
  onvisibilitychange={() => {
    if (document.hidden) pause();
  }}
/>
<div id="sim-layer" bind:this={layer}>
  <button
    id="sim-toggle"
    bind:this={toggle}
    class={{ playing: timer !== null }}
    type="button"
    aria-label="Simulator"
    aria-controls="sim-panel"
    aria-expanded="false"
  >
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.8"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
    >
      <path d="M4 6h7m5 0h4M4 12h2m5 0h9M4 18h9m5 0h2" />
      <circle cx="13.5" cy="6" r="2.5" />
      <circle cx="8.5" cy="12" r="2.5" />
      <circle cx="15.5" cy="18" r="2.5" />
    </svg>
  </button>
  <section id="sim-panel" bind:this={panel} hidden aria-label="Ride simulator">
    <div class="sim-bar">
      <strong>Simulator</strong>
      <button id="sim-reset" onclick={reset} type="button">Reset</button>
      <button id="sim-close" type="button" aria-label="Close simulator"
        >✕</button
      >
    </div>
    <div class="sim-row">
      <button id="sim-play" onclick={play} disabled={finished} type="button">{
        timer === null ? 'Play' : 'Pause'
      }</button>
      <select id="sim-rate" bind:value={rate} aria-label="Playback speed">
        <option value="1">1×</option
        ><option value="10">10×</option>
        <option value="60">60×</option
        ><option value="300">300×</option>
      </select>
      <button
        id="sim-next"
        onclick={next}
        disabled={finished}
        type="button"
        aria-label="Next waypoint"
        >Next ▸</button
      >
    </div>
    <div class="sim-metrics">
      <span id="sim-km">{km(distance)} / {km(total)} km</span
      ><span id="sim-clock" aria-label="Simulated time">{clockText}</span
      ><span id="sim-speed">{speedText(pace)} km/h</span>
    </div>
    <!-- Made anew for each length of route: a range whose value was never
    written takes the middle of its new maximum, and 0 km is never written
    when the slider was at 0 km already. -->
    {#key total}
      <input
        id="sim-distance"
        max={total}
        aria-valuetext={km(distance) + ' km'}
        bind:value={() => distance, (n: number) => jump(n)}
        aria-label="Simulated distance"
        type="range"
        min="0"
        step="any"
      />
    {/key}
    <div class="sim-row">
      <label for="sim-start">Start</label>
      <input
        id="sim-start"
        type="time"
        value={startText}
        onchange={(e) => setStart(e.currentTarget.value)}
      />
    </div>
    <div class="sim-row">
      <select id="sim-break" bind:value={breakLength} aria-label="Break length">
        <option value="900">15 min</option>
        <option value="1800">30 min</option>
        <option value="3600">1 h</option>
        <option value="7200">2 h</option>
        <option value="28800">8 h</option>
      </select>
      <button id="sim-take-break" onclick={takeBreak} type="button"
        >Take break</button
      >
    </div>
    <div class="sim-row">
      <select
        id="sim-signal"
        value={signal}
        onchange={(e) => {
          signal = e.currentTarget.value;
          emit();
        }}
        aria-label="GPS scenario"
      >
        <option value="track">On track</option>
        <option value="off">Off track</option>
        <option value="lost">No GPS</option>
      </select>
      <select
        id="sim-accuracy"
        value={accuracy}
        disabled={signal === 'lost'}
        onchange={(e) => {
          accuracy = e.currentTarget.value;
          emit();
        }}
        aria-label="Simulated accuracy"
      >
        <option value="6">±6 m</option
        ><option value="25">±25 m</option>
        <option value="50">±50 m</option
        ><option value="75">±75 m</option>
        <option value="120">±120 m</option>
      </select>
    </div>
  </section>
</div>

<style>
  /* This layer lives inside the timeline so native sheets stay above it. */
  #sim-layer {
    --sim: light-dark(#6741c8, #bba8ff);
    position: absolute;
    z-index: 8;
    pointer-events: none;
    inset: calc(8px + env(safe-area-inset-top)) 8px
      calc(8px + env(safe-area-inset-bottom));
  }
  #sim-toggle,
  #sim-panel {
    position: absolute;
    pointer-events: auto;
    box-shadow:
      0 5px 22px #09052433,
      0 1px 5px #0905241f;
  }
  #sim-toggle {
    right: 6px;
    top: 68px;
    width: 46px;
    height: 46px;
    border-radius: 50%;
    color: white;
    background: #6946d3;
    display: grid;
    place-items: center;
    cursor: grab;
    touch-action: none;
    user-select: none;
    -webkit-user-select: none;
  }
  #sim-toggle svg {
    width: 26px;
    height: 26px;
  }
  #sim-toggle.playing::after {
    content: '';
    position: absolute;
    top: 0;
    right: 0;
    width: 13px;
    height: 13px;
    background: #26cf86;
    border: 2px solid var(--paper);
    border-radius: 50%;
  }
  #sim-panel {
    width: min(100%, 340px);
    max-height: 100%;
    overflow: auto;
    overscroll-behavior: contain;
    border-radius: 22px;
    background: var(--paper);
    color: var(--ink);
    border: 1px solid var(--line);
    padding: 4px 16px 16px;
    font-size: 1.0625rem;
  }
  #sim-panel :is(button, select) {
    color: var(--sim);
    min-height: 44px;
    font: inherit;
    font-weight: 580;
  }
  #sim-panel select,
  #sim-panel input[type='time'] {
    height: 44px;
  }
  #sim-panel input[type='time'] {
    color: var(--sim);
    font: inherit;
    font-weight: 580;
  }
  #sim-panel .sim-row > label {
    flex: 0 0 auto;
    background: none;
    padding-inline: 0 4px;
  }
  #sim-panel .sim-row + .sim-row {
    margin-top: 8px;
  }
  #sim-panel :is(button, select):disabled {
    opacity: 0.5;
  }
  #sim-panel .sim-bar,
  #sim-panel .sim-metrics,
  #sim-panel .sim-row {
    display: flex;
    align-items: center;
    gap: 8px;
    justify-content: space-between;
  }
  #sim-panel .sim-bar {
    margin: 0 -8px 8px 0;
  }
  #sim-panel strong {
    margin-right: auto;
    font-size: 1.125rem;
  }
  #sim-panel .sim-row > * {
    flex: 1;
    background: var(--wash);
    border: none;
    border-radius: 12px;
    padding-inline: 5px;
    text-align: center;
    min-width: 0;
  }
  #sim-panel #sim-play {
    background: #6946d3;
    color: white;
  }
  #sim-panel .sim-metrics {
    margin-top: 16px;
    flex-wrap: wrap;
  }
  #sim-speed {
    color: var(--muted);
  }
  #sim-distance {
    display: block;
    width: 100%;
    height: 44px;
    accent-color: var(--sim);
    margin: 0 0 6px;
  }
</style>
