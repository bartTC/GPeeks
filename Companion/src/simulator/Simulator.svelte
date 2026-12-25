<!--
@component
The simulator's controls in the timeline: a button to drag anywhere that
opens a panel to play the ride at a chosen rate, seek or jump to the next
waypoint, set the start time, and pick the GPS signal and accuracy. It shows
the simulated clock. Setting Current Time changes the time at the current position.
Each change sends a simulated fix through `demoRide`.
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import SpeedPicker from '../components/SpeedPicker.svelte';
  import { defaultSpeed } from '../lib/foot.ts';
  import type { RideSession } from '../lib/forecast.ts';
  import type { TrackPoint } from '../lib/types.ts';
  import type { demoRide } from './demo.ts';
  import { lowerBound } from '../lib/track.ts';
  import type { DisplayUnits } from '../lib/numbers.ts';

  /**
   * The simulated position and heading at a distance along the track, or a
   * kilometre to the right of it when `off` track. Interpolate only inside a
   * segment. Two ends of a gap share the same distance.
   */
  function coordinates(points: TrackPoint[], distance: number, off: boolean) {
    // At the start the first edge supplies the heading. Using the first point
    // twice would make every ride start due north, even on an out-and-back.
    const end = Math.max(1, lowerBound(points, distance));
    const a = points[end - 1],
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
   * Makes the pill draggable by any part of it, also with the arrow keys on
   * its settings button, and keeps the panel beside it and inside the
   * dialog. The pill never takes the pointer, so a tap reaches its buttons,
   * and a drag does not count as a tap.
   */
  function floatingControls(
    layer: HTMLElement,
    dock: HTMLElement,
    toggle: HTMLButtonElement,
    panel: HTMLElement
  ) {
    const findMe = layer
      .closest('dialog')!
      .querySelector<HTMLElement>('#find-me')!;
    let drag: {
        id: number;
        x: number;
        y: number;
        left: number;
        top: number;
      } | null,
      moved = false;
    const clamp = (value: number, limit: number) =>
      Math.max(0, Math.min(limit, value));
    const place = (node: HTMLElement, x: number, y: number) => {
      node.style.left = clamp(x, layer.clientWidth - node.offsetWidth) + 'px';
      node.style.top = clamp(y, layer.clientHeight - node.offsetHeight) + 'px';
      node.style.right = 'auto';
    };
    function layout() {
      if (!layer.clientWidth) return;
      if (dock.style.left) place(dock, dock.offsetLeft, dock.offsetTop);
      // Leave room for the 44 px return button below the dock when possible.
      const aboveDock = layer.clientHeight - dock.offsetTop + 8;
      findMe.style.bottom =
        aboveDock - dock.offsetHeight < 12 + 44 + 10
          ? `calc(var(--timeline-bottom) + ${aboveDock + 10}px)`
          : '';
      if (panel.hidden) return;
      const y =
        dock.offsetTop < layer.clientHeight / 2
          ? dock.offsetTop + dock.offsetHeight + 8
          : dock.offsetTop - panel.offsetHeight - 8;
      place(panel, dock.offsetLeft + dock.offsetWidth - panel.offsetWidth, y);
    }
    function show(open: boolean) {
      panel.hidden = !open;
      toggle.setAttribute('aria-expanded', String(open));
      layout();
    }
    // While a drag lasts, its moves are followed on the whole document: a
    // quick one leaves the pill before it counts as a drag.
    const doc = dock.ownerDocument;
    function move(event: PointerEvent) {
      if (!drag || event.pointerId !== drag.id) return;
      const dx = event.clientX - drag.x,
        dy = event.clientY - drag.y;
      if (!moved && Math.hypot(dx, dy) < 6) return;
      moved = true;
      place(dock, drag.left + dx, drag.top + dy);
      layout();
    }
    function end() {
      drag = null;
      doc.removeEventListener('pointermove', move);
      doc.removeEventListener('pointerup', end);
      doc.removeEventListener('pointercancel', end);
    }
    dock.addEventListener('pointerdown', (event) => {
      if (!event.isPrimary || event.button !== 0) return;
      moved = false;
      drag = {
        id: event.pointerId,
        x: event.clientX,
        y: event.clientY,
        left: dock.offsetLeft,
        top: dock.offsetTop
      };
      doc.addEventListener('pointermove', move);
      doc.addEventListener('pointerup', end);
      doc.addEventListener('pointercancel', end);
    });
    // A click that ends a drag reaches no button.
    dock.addEventListener(
      'click',
      (event) => {
        if (moved && event.detail) event.stopPropagation();
        moved = false;
      },
      true
    );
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
        dock,
        dock.offsetLeft + direction[0] * 24,
        dock.offsetTop + direction[1] * 24
      );
      layout();
    });
    toggle.addEventListener('click', () => show(!!panel.hidden));
    layer.querySelector('#sim-close')!.addEventListener('click', () => {
      show(false);
      toggle.focus();
    });
    const resize = new ResizeObserver(layout);
    resize.observe(layer);
    resize.observe(panel);
    return {
      show,
      destroy() {
        end();
        resize.disconnect();
        findMe.style.bottom = '';
      }
    };
  }

  let {
    source,
    getUnits
  }: { source: typeof demoRide; getUnits: () => DisplayUnits } = $props();
  const units = $derived(getUnits());
  let session: RideSession, restart: () => void;
  let sport = $state<string>();
  let distance = $state(0),
    total = $state(0);
  let speedPicker = $state<SpeedPicker>();
  let appSpeed = $state<number | null>(null);
  let independent = $state(false);
  const linkedSpeed = $derived(appSpeed ?? defaultSpeed(sport));
  let signal = $state('track'),
    accuracy = $state('6'),
    rate = $state('60');
  let timer = $state<number | null>(null);
  let localDateTime = $state(''),
    dayText = $state(''),
    startText = $state(''),
    startDay = 0,
    startTime = 0;
  const nowText = $derived(localDateTime.slice(11, 16));
  const clockText = $derived(nowText + dayText);
  let timeError = $state('');
  // A manual time at a particular point in the simulated ride.
  let manual: { elapsed: number; time: number } | undefined;
  // Keep the average and accumulated moving time at each change, so seeking
  // back through an earlier stretch reproduces its clock and GPS speed.
  type Stretch = { from: number; moving: number; speed: number };
  let stretches = $state.raw<Stretch[]>([]);
  const pace = $derived(stretchAt(distance)?.speed ?? linkedSpeed);
  /** The breaks taken with the break button: where, and how long in seconds. */
  let breaks: { distance: number; seconds: number }[] = [];
  let breakLength = $state('1800');
  let layer: HTMLDivElement,
    dock: HTMLElement,
    panel: HTMLElement,
    toggle: HTMLButtonElement;
  const finished = $derived(distance >= total);

  /** Apply future corrections from Companion only while linked. */
  function updatePace() {
    if (appSpeed === session.speed) return;
    appSpeed = session.speed;
    if (!independent) changeSpeed(linkedSpeed);
  }

  /** Change only the simulated ride, starting at its current position. */
  function editSpeed() {
    pause();
    speedPicker?.open(pace, {
      sport,
      heading: sport === 'running' ? 'Simulated pace' : 'Simulated speed',
      apply(speed) {
        independent = true;
        changeSpeed(speed);
        emit();
      }
    });
  }

  function syncSpeed() {
    independent = false;
    changeSpeed(linkedSpeed);
    emit();
  }

  /**
   * Minutes of a Unix time in the offset of the planned start, as the
   * timeline shows its times, or in the device's zone without a start.
   */
  function minutes(seconds: number) {
    return Math.round(seconds / 60) + source.offsetAt(seconds);
  }
  /** A time as "HH:MM" in that offset. */
  function hhmm(seconds: number) {
    return new Date(minutes(seconds) * 60000).toISOString().slice(11, 16);
  }
  /** The simulated time of day, with the days since the day of the start, as "10:45 +1". */
  function updateClock() {
    timeError = '';
    const m = minutes(source.now());
    const days = Math.floor(m / 1440) - startDay;
    localDateTime = new Date(m * 60000).toISOString();
    dayText = days ? (days > 0 ? ' +' : ' ') + days : '';
    startText = hhmm(startTime);
  }
  /** Only automatic playback lets the timeline finish a glide before redrawing. */
  export function isPlaying(): boolean {
    return timer !== null;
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
  function reset(clearSpeed = true) {
    pause();
    const ride = session.ride;
    source.resetClock(ride.settings?.start);
    startTime = source.now();
    manual = undefined;
    startDay = Math.floor(minutes(startTime) / 1440);
    if (clearSpeed) session.speedChanges.length = 0;
    session.trail.length = 0;
    sport = ride.settings?.sport;
    appSpeed = session.speed;
    independent = false;
    stretches = [{ from: 0, moving: 0, speed: linkedSpeed }];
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
    reset(false);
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
  function stretchAt(metres: number) {
    return stretches.findLast((s) => s.from <= metres) ?? stretches[0];
  }

  /** Preserve all elapsed time and replace any future changes after a rewind. */
  function changeSpeed(speed: number) {
    const moving = movingAt(distance);
    stretches = [
      ...stretches.filter((stretch) => stretch.from < distance),
      { from: distance, moving, speed }
    ];
  }

  /** Keep the terrain profile when scaling a stretch to the simulator average. */
  function movingAt(metres: number) {
    const { from, moving, speed } = stretchAt(metres);
    const profile = session.estimate;
    if (profile)
      return (
        moving + profile.movingAt(metres, speed) - profile.movingAt(from, speed)
      );
    return moving + ((metres - from) * 3.6) / speed;
  }
  /** Moving time and the breaks taken up to this distance. */
  function elapsedAt(metres: number) {
    updatePace();
    let paused = 0;
    for (const b of breaks) if (b.distance <= metres) paused += b.seconds;
    return movingAt(metres) + paused;
  }
  /**
   * After setting Current Time, continue at the selected pace from that time.
   * For a seek back, fit the earlier part of the ride between Start and
   * Current Time so the time still increases with distance for placeAt().
   */
  function timeAt(metres: number) {
    const elapsed = elapsedAt(metres);
    if (!manual) return startTime + elapsed;
    if (elapsed < manual.elapsed)
      return startTime + (manual.time - startTime) * (elapsed / manual.elapsed);
    return manual.time + (elapsed - manual.elapsed);
  }
  /** Takes a break here: the clock moves on by its length, the rider stays. */
  function takeBreak() {
    // A new break after rewinding must still add its exact duration.
    if (manual && elapsedAt(distance) < manual.elapsed)
      manual = { elapsed: elapsedAt(distance), time: source.now() };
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
  /** Editing either clock changes only the time on its existing calendar day. */
  function readTime(input: HTMLInputElement, previous: number) {
    timeError = '';
    if (!input.value) {
      input.value = hhmm(previous);
      timeError = 'Enter a time.';
      return previous;
    }
    const day = Math.floor(minutes(previous) / 1440);
    return (
      (day * 1440 - source.offsetAt(previous)) * 60 + input.valueAsNumber / 1000
    );
  }
  function applyTime(time: number) {
    const backwards = time < source.now();
    source.setTime(time);
    // The tracker rejects earlier fixes and stops accepting fixes at the finish.
    if (backwards || finished) restart();
    emit();
  }
  function setManualTime(time: number) {
    manual = { elapsed: elapsedAt(distance), time };
    applyTime(time);
  }
  function setNow(input: HTMLInputElement) {
    pause();
    const previous = source.now();
    const time = readTime(input, previous);
    if (time === previous) return;
    if (time < startTime) {
      input.value = nowText;
      timeError = 'Current Time cannot be earlier than Start.';
      return;
    }
    setManualTime(time);
  }
  function setStart(input: HTMLInputElement) {
    pause();
    const nextStart = readTime(input, startTime);
    const shift = nextStart - startTime;
    if (!shift) return;
    if (manual && nextStart > source.now()) {
      input.value = startText;
      timeError = 'Start cannot be later than Current Time.';
      return;
    }
    startTime = nextStart;
    if (manual) return setManualTime(source.now());
    // Before Current Time is set, moving Start shifts the entire ride.
    for (const point of session.trail) point.time += shift;
    applyTime(timeAt(distance));
  }
  function next() {
    jump(
      session.ride.legs.find((leg) => leg.to > distance + 0.01)?.to ?? total
    );
  }

  // Only the website's same-origin frame has a separate playback panel.
  const embedded = window.frameElement?.hasAttribute('data-ride-demo');
  const rates = ['1', '10', '60', '300', '500', '1000'];
  function report() {
    if (!embedded) return;
    window.parent.postMessage(
      {
        type: 'ride-state',
        time: nowText,
        date: localDateTime.slice(0, 10),
        playing: isPlaying(),
        progress: total ? distance / total : 0,
        position:
          units.distance(distance) +
          ' / ' +
          units.distance(total) +
          ' ' +
          units.distanceUnit,
        rate,
        canMove: !!appSpeed
      },
      location.origin
    );
  }
  $effect(report);

  /** Use the same clock, route legs and playback timer as the floating controls. */
  function playback(event: MessageEvent) {
    if (
      !embedded ||
      event.origin !== location.origin ||
      event.source !== window.parent ||
      event.data?.type !== 'ride-control'
    )
      return;
    const { action, value } = event.data;
    if (action === 'sync') return report();
    if (action === 'reset') {
      // Return to the dashboard without reloading the visitor's GPX file.
      for (const dialog of document.querySelectorAll<HTMLDialogElement>(
        'dialog[open]:not(#portrait)'
      ))
        dialog.close();
      return reset();
    }
    if (action === 'rate') {
      if (rates.includes(value)) rate = value;
      return;
    }
    if (!appSpeed) return;
    if (action === 'play' && !finished) play();
    else if (action === 'seek' && Number.isFinite(value)) jump(value * total);
    else if (action === 'break' && !finished) takeBreak();
    else return;
    // Open the timeline from the dashboard, leaving any open sheet in place.
    if (!document.querySelector('dialog[open]'))
      document.querySelector<HTMLButtonElement>('#timeline')?.click();
  }
  onMount(() => {
    const view = layer.closest('dialog')!;
    const controls = floatingControls(layer, dock, toggle, panel);
    const events = new AbortController();
    const options = { signal: events.signal };
    if (embedded) window.addEventListener('message', playback, options);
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
<div id="sim-layer" hidden={embedded} bind:this={layer}>
  <div id="sim-dock" bind:this={dock} role="toolbar" aria-label="Simulator">
    <button
      id="sim-play"
      onclick={play}
      disabled={finished}
      type="button"
      aria-label={timer === null ? 'Play' : 'Pause'}
    >
      <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
        {#if timer === null}
          <path
            d="M8 5.5v13a1 1 0 0 0 1.5.86l10.5-6.5a1 1 0 0 0 0-1.72L9.5 4.64A1 1 0 0 0 8 5.5Z"
          />
        {:else}
          <rect x="6.5" y="5" width="4" height="14" rx="1.2" />
          <rect x="13.5" y="5" width="4" height="14" rx="1.2" />
        {/if}
      </svg>
    </button>
    <span id="sim-clock" aria-label="Simulated time">{clockText}</span>
    <button
      id="sim-toggle"
      bind:this={toggle}
      type="button"
      aria-label="Simulator settings"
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
  </div>
  <section id="sim-panel" bind:this={panel} hidden aria-label="Ride simulator">
    <div class="sim-bar">
      <strong>Simulator</strong>
      <button id="sim-reset" onclick={() => reset()} type="button"
        >Reset</button
      >
      <button id="sim-close" type="button" aria-label="Close simulator"
        >✕</button
      >
    </div>
    <div class="sim-metrics">
      <span id="sim-km"
        >{units.distance(distance)} / {units.distance(total)}
        {units.distanceUnit}</span
      >
      <button
        id="sim-speed"
        type="button"
        aria-haspopup="dialog"
        aria-label={
          (sport === 'running' ? 'Simulated pace' : 'Simulated speed') +
          ', ' +
          units.speedText(pace, sport)
        }
        onclick={editSpeed}
      >
        {units.speedText(pace, sport)}
        <svg
          width="16"
          height="16"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="2"
          stroke-linejoin="round"
          aria-hidden="true"
        >
          <path d="M4 16 16 4l4 4L8 20l-5 1zM13 7l4 4" />
        </svg>
      </button>
    </div>
    <div class="sim-link">
      <span
        >App
        <b id="sim-app-speed">{
          appSpeed == null ? 'Not set' : units.speedText(appSpeed, sport)
        }</b></span
      >
      {#if independent || pace !== linkedSpeed}
        <button type="button" onclick={syncSpeed}>{
          appSpeed == null ? 'Use default' : 'Sync with App'
        }</button>
      {:else}
        <span>{appSpeed == null ? 'Default' : 'Synced'}</span>
      {/if}
    </div>
    <!-- Made anew for each length of route: a range whose value was never
    written takes the middle of its new maximum, and 0 km is never written
    when the slider was at 0 km already. -->
    {#key total}
      <input
        id="sim-distance"
        disabled={!total}
        max={total}
        aria-valuetext={units.distance(distance) + ' ' + units.distanceUnit}
        bind:value={() => distance, (n: number) => jump(n)}
        aria-label="Simulated distance"
        type="range"
        min="0"
        step="any"
      />
    {/key}
    <div class="sim-grid">
      <span>Ride</span>
      <div>
        <button
          id="sim-next"
          onclick={next}
          disabled={finished}
          type="button"
          aria-label="Next waypoint"
          >Next ▸</button
        >
        <select id="sim-rate" bind:value={rate} aria-label="Playback speed">
          {#each rates as speed}
            <option value={speed}>{speed}×</option>
          {/each}
        </select>
      </div>
      <div class="sim-times">
        <label for="sim-start">Start</label>
        <label for="sim-now">Current Time</label>
        <input
          id="sim-start"
          type="time"
          value={startText}
          onfocus={pause}
          onchange={(e) => setStart(e.currentTarget)}
        />
        <input
          id="sim-now"
          type="time"
          value={nowText}
          onfocus={pause}
          onchange={(e) => setNow(e.currentTarget)}
        />
        {#if timeError}
          <div id="sim-time-error" role="alert">{timeError}</div>
        {/if}
      </div>
      <label for="sim-break">Break</label>
      <div>
        <select id="sim-break" bind:value={breakLength}>
          <option value="900">15 min</option>
          <option value="1800">30 min</option>
          <option value="3600">1 h</option>
          <option value="7200">2 h</option>
          <option value="28800">8 h</option>
        </select>
        <button id="sim-take-break" onclick={takeBreak} type="button"
          >Take</button
        >
      </div>
      <label for="sim-signal">GPS</label>
      <div>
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
          {#each [6, 25, 50, 75, 120] as metres}
            <option value={String(metres)}>±{units.short(metres)}</option>
          {/each}
        </select>
      </div>
    </div>
  </section>
</div>
{#if !embedded}
  <SpeedPicker bind:this={speedPicker} prefix="sim-speed" />
{/if}

<style>
  /* This layer lives inside the timeline so native sheets stay above it. */
  #sim-layer {
    --sim: light-dark(#6741c8, #bba8ff);
    position: fixed;
    z-index: 8;
    pointer-events: none;
    inset: calc(8px + env(safe-area-inset-top)) 8px
      calc(8px + env(safe-area-inset-bottom));
  }
  #sim-dock,
  #sim-panel {
    position: absolute;
    pointer-events: auto;
    box-shadow:
      0 5px 22px #09052433,
      0 1px 5px #0905241f;
  }
  /* The pill: play or pause, the simulated time, and the settings. */
  #sim-dock {
    /* The layer already leaves 8px of the daylight gutter free. */
    right: calc(var(--gutter) - 8px);
    bottom: 0;
    display: flex;
    align-items: center;
    height: 46px;
    padding: 0 3px;
    border-radius: 23px;
    color: white;
    background: #6946d3;
    cursor: grab;
    touch-action: none;
    user-select: none;
    -webkit-user-select: none;
  }
  /* The dock can share the Start row. Keep the previous waypoint's break
     clear of it when following the rider. */
  :global(
    #ride-timeline:has(#sim-layer:not([hidden]))
      #timeline-track:has(.previous:not(.start))
  ) {
    scroll-padding-bottom: calc(var(--timeline-bottom) + 64px);
  }
  #sim-dock button {
    width: 40px;
    height: 40px;
    border-radius: 50%;
    color: inherit;
    display: grid;
    place-items: center;
  }
  #sim-dock button:disabled {
    opacity: 0.5;
  }
  #sim-dock svg {
    width: 24px;
    height: 24px;
  }
  #sim-clock {
    min-width: 3.2em;
    padding: 0 4px;
    text-align: center;
    font-size: var(--text-base);
    font-weight: 650;
    font-variant-numeric: tabular-nums;
    white-space: nowrap;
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
    font-size: var(--text-base);
  }
  #sim-panel :is(button, select, input[type='time']) {
    color: var(--sim);
    min-height: 44px;
    font: inherit;
    font-weight: 580;
  }
  #sim-panel :is(button, select):disabled {
    opacity: 0.5;
  }
  #sim-panel .sim-bar,
  #sim-panel .sim-metrics {
    display: flex;
    align-items: center;
    gap: 8px;
    justify-content: space-between;
  }
  #sim-panel .sim-bar {
    margin: 0 -8px 4px 0;
  }
  #sim-panel strong {
    margin-right: auto;
  }
  #sim-speed {
    display: flex;
    align-items: center;
    gap: 6px;
    background: var(--wash);
    padding-inline: 10px;
    border-radius: 12px;
  }
  .sim-link {
    display: flex;
    flex-wrap: wrap;
    justify-content: space-between;
    align-items: center;
    min-height: 44px;
    gap: 0 6px;
    color: var(--muted);
    font-size: var(--text-sm);
  }
  .sim-link b {
    color: var(--ink);
    margin-left: 4px;
    font-weight: 580;
  }
  #sim-distance {
    display: block;
    width: 100%;
    height: 44px;
    accent-color: var(--sim);
    margin: 0 0 6px;
  }
  /* A label on the left of each row, its controls sharing the rest. */
  #sim-panel .sim-grid {
    display: grid;
    grid-template-columns: auto 1fr;
    align-items: center;
    gap: 8px 12px;
  }
  #sim-panel .sim-grid > span,
  #sim-panel .sim-grid label {
    color: var(--muted);
    font-size: var(--text-sm);
  }
  #sim-panel .sim-grid > div {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 8px;
  }
  #sim-panel .sim-grid > div > :is(input, button, select) {
    width: 100%;
    height: 44px;
    min-width: 0;
    background: var(--wash);
    border: none;
    border-radius: 12px;
    padding-inline: 5px;
    text-align: center;
  }
  #sim-panel .sim-grid > .sim-times {
    grid-column: 2;
    row-gap: 4px;
  }
  .sim-times label {
    padding-inline-start: 10px;
    align-self: end;
  }
  #sim-time-error {
    grid-column: 1 / -1;
    color: var(--orange);
    font-size: var(--text-sm);
  }
</style>
