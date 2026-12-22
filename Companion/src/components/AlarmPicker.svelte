<!--
@component
The alarm sheet: pick a time, see what a break that long does to the
cut-offs, and hand the time to the GPeeks Alarm shortcut. For a stop with a
planned break the presets are around that break, otherwise around the
default duration. Reopening from the header within two minutes recalls the
last request. The waypoint button always starts with its departure instead.
The simulator sends nothing.
-->
<script lang="ts">
  import type { PointID } from '../lib/types.ts';
  import type { RideSession } from '../lib/forecast.ts';
  import { alarmClock } from '#ride-runtime';
  import { positionEvents, currentPosition } from '../state/location.svelte.ts';
  import { settings } from '../state/settings.svelte.ts';
  import { duration } from '../lib/time.ts';
  import {
    choices,
    previewCutoffs,
    shortcutURL,
    upcomingPoints
  } from '../lib/alarm.ts';
  import NumberWheel from './NumberWheel.svelte';

  type BreakAlarm = {
    departure: number | null;
    onrequest: (stamp: string) => void;
  };
  type Context = {
    session: RideSession;
    key: PointID | 'global';
    presets: number[];
    points: ReturnType<typeof upcomingPoints>;
    forecast: () => ReturnType<RideSession['forecast']>;
    time: (seconds: number) => string;
    waypoint?: BreakAlarm;
  };
  const demo = __DEMO__;
  const requests = new WeakMap<
    RideSession,
    { key: PointID | 'global'; sent: number; target: Date }
  >();
  let sheet: HTMLDialogElement;
  let details: HTMLDialogElement;
  let context = $state.raw<Context>();
  let hour = $state(0);
  let minute = $state(0);
  let now = $state(new Date());
  let withAlarm = $state(true);
  let expanded = $state(false);
  let { onrequest }: { onrequest: (stamp: string) => void } = $props();

  function selectTime(time: Date) {
    ({ hour, minute } = alarmClock.parts(time));
  }

  function selectPreset(minutes: number) {
    now = alarmClock.now();
    selectTime(new Date(now.getTime() + minutes * 60000));
  }

  /** Opens the sheet for a stop with a planned break, else for the whole ride. */
  export function open(
    session: RideSession,
    stop: { id: PointID; stop?: number | null } | null,
    forecast: Context['forecast'],
    time: Context['time'],
    waypoint?: BreakAlarm
  ) {
    const key = stop?.stop ? stop.id : 'global';
    const planned = Math.round((stop?.stop ?? 0) / 60);
    const presets = choices(
      planned > 0 && planned < 1440 ? planned : settings.alarmMinutes
    );
    context = {
      session,
      key,
      presets,
      points: upcomingPoints(session.ride),
      forecast,
      time,
      waypoint
    };
    expanded = false;
    withAlarm = true;
    (waypoint?.onrequest ?? onrequest)('');
    const last = requests.get(session);
    now = alarmClock.now();
    const sent = now.getTime();
    const repeat =
      last &&
      last.key === key &&
      sent - last.sent < 120000 &&
      last.target.getTime() > sent;
    if (waypoint?.departure != null)
      selectTime(new Date(Math.round(waypoint.departure / 60) * 60000));
    else if (!waypoint && repeat) selectTime(last.target);
    else selectPreset(presets[1]);
    sheet.showModal();
    sheet.scrollTop = 0;
  }

  $effect(() => {
    if (!context) return;
    function tick() {
      if (!document.hidden) now = alarmClock.now();
    }
    const unsubscribe = alarmClock.onTick(tick);
    positionEvents.addEventListener('change', tick);
    document.addEventListener('visibilitychange', tick);
    return () => {
      unsubscribe();
      positionEvents.removeEventListener('change', tick);
      document.removeEventListener('visibilitychange', tick);
    };
  });

  const stamp = $derived(
    [hour, minute].map((n) => String(n).padStart(2, '0')).join(':')
  );
  const target = $derived(alarmClock.next(now, hour, minute));
  const tomorrow = $derived(
    target && alarmClock.parts(target).day !== alarmClock.parts(now).day
  );
  // The shortcut takes a time of day only. Flag a different date before
  // sending a request for a stop in the past or more than a day ahead.
  const otherDay = $derived.by(() => {
    const departure = context?.waypoint?.departure;
    if (demo || departure == null || !target) return false;
    const planned = new Date(Math.round(departure / 60) * 60000);
    return (
      planned.getHours() === hour &&
      planned.getMinutes() === minute &&
      planned.getTime() !== target.getTime()
    );
  });
  const delay = $derived(
    target ? (target.getTime() - now.getTime()) / 1000 : 0
  );
  const interval = $derived(duration(Math.ceil(delay / 60) * 60));
  const preview = $derived.by(() => {
    if (
      !context ||
      !target ||
      !currentPosition ||
      // Until arrival, the time until departure includes the ride there.
      // Counting it as a wait at the current position would double it.
      (context.waypoint && currentPosition.state.at?.id !== context.key) ||
      currentPosition.state.status === 'finished'
    )
      return null;
    const result = context.forecast();
    return {
      result,
      ...previewCutoffs(
        context.points,
        result,
        delay,
        context.time,
        withAlarm,
        expanded,
        currentPosition.state
      )
    };
  });
  $effect(() => {
    if (!preview && expanded) details.close();
  });

  /** Whether an alarm this many minutes away would miss the tightest cut-off. */
  function risky(minutes: number) {
    const result = preview?.result;
    const proposed =
      minutes * 60 - now.getSeconds() - now.getMilliseconds() / 1000;
    return (
      !!result?.critical && result.critical.margin + result.wait <= proposed
    );
  }

  const options = $derived(
    (context?.presets ?? []).map((minutes) => {
      const disabled = !minutes || minutes >= 1440;
      return {
        minutes,
        disabled,
        risk: !disabled && risky(minutes),
        label: disabled ? '—' : minutes + ' min'
      };
    })
  );

  /** Records the request and closes the sheet; the link itself opens Shortcuts. */
  function send(event: MouseEvent) {
    const requested = alarmClock.now();
    const sent = requested.getTime();
    const target = alarmClock.next(requested, hour, minute);
    if (!target || demo || !context) return event.preventDefault();
    requests.set(context.session, { key: context.key, sent, target });
    sheet.close();
    (context.waypoint?.onrequest ?? onrequest)(stamp);
  }

  function showCutoffs() {
    expanded = true;
    details.showModal();
    details.scrollTop = 0;
  }
</script>

<dialog
  id="alarm-sheet"
  aria-labelledby="alarm-heading"
  bind:this={sheet}
  onclose={() => (context = undefined)}
>
  <header>
    <h2 id="alarm-heading">Alarm</h2>
    <button class="round" aria-label="Close alarm" onclick={() => sheet.close()}
      >✕</button
    >
  </header>
  <div class="sheet">
    <div class="speed-picker">
      <NumberWheel
        id="alarm-hour"
        label="Hour"
        max={23}
        clock
        bind:value={hour}
      />
      <span aria-hidden="true">:</span>
      <NumberWheel
        id="alarm-minute"
        label="Minute"
        max={59}
        clock
        bind:value={minute}
      />
    </div>
    <output id="alarm-interval" aria-live="polite">
      {target
        ? (tomorrow ? 'Tomorrow · in ' : 'In ') + interval
        : 'This time is unavailable. Choose another time.'}
    </output>
    {#if otherDay}
      <p class="date-warning"
        >This alarm will ring on a different day from the planned departure.</p
      >
    {/if}
    <div id="alarm-options">
      {#each options as { minutes, disabled, risk, label }}
        <button
          {disabled}
          class={{ risky: risk }}
          aria-pressed={!!target && Math.ceil(delay / 60) === minutes}
          aria-label={label + (risk ? ', at risk of missing a cut-off' : '')}
          onclick={() => selectPreset(minutes)}
          >{label}</button
        >
      {/each}
    </div>
    <button
      id="alarm-summary"
      aria-haspopup="dialog"
      onclick={showCutoffs}
      hidden={!preview}
      class={{ tight: preview?.summary.tight, late: preview?.summary.late }}
    >
      <span>{preview?.summary.heading}</span
      ><strong>{preview?.summary.margin}</strong>
    </button>
    <a
      class="primary"
      id="set-alarm"
      href={target && !demo ? shortcutURL(stamp) : undefined}
      aria-disabled={!target || demo || undefined}
      onclick={send}
      >{demo ? 'Preview only' : 'Set alarm'}</a
    >
  </div>
</dialog>
<dialog
  id="cutoffs"
  class="map-sheet"
  aria-labelledby="cutoff-heading"
  bind:this={details}
  onclose={() => (expanded = false)}
>
  <header>
    <div>
      <h2 id="cutoff-heading">Upcoming waypoints</h2>
      <p id="cutoff-context">
        {!preview?.result
          ? 'No arrival estimate'
          : withAlarm
            ? 'Leaving in ' + interval
            : 'Current forecast'}
      </p>
    </div>
    <button
      class="round"
      aria-label="Close waypoints"
      onclick={() => details.close()}
      >✕</button
    >
  </header>
  <div
    id="cutoff-mode"
    role="group"
    aria-label="Departure time"
    hidden={!preview?.result}
  >
    <button
      type="button"
      aria-pressed={!withAlarm}
      onclick={() => (withAlarm = false)}
      >Current ETA</button
    >
    <button
      type="button"
      aria-pressed={withAlarm}
      onclick={() => (withAlarm = true)}
      >With alarm</button
    >
  </div>
  <ol id="cutoff-list" class="sheet">
    {#each preview?.items ?? [] as item}
      <li class={{ critical: item.critical }}>
        {#if item.critical}<small>Tightest cut-off</small>{/if}
        <b>{item.name}</b>
        {#if item.info}<span>{item.info}</span>{/if}
        {#if item.cutoff}<span>{item.cutoff}</span>{/if}
        {#if item.margin}<strong class={item.urgency}>{
            item.margin
          }</strong>{/if}
      </li>
    {/each}
  </ol>
</dialog>

<style>
  #alarm-sheet .speed-picker > span {
    position: absolute;
    pointer-events: none;
  }
  #alarm-interval {
    display: block;
    color: var(--muted);
    font-variant-numeric: tabular-nums;
    text-align: center;
  }
  #alarm-sheet .date-warning {
    margin-top: 6px;
    color: var(--orange);
    text-align: center;
  }
  #alarm-options {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    gap: 0.375rem;
    margin-block: 0.875rem;
  }
  #alarm-options button {
    min-width: 0;
    border-radius: 12px;
    font-size: 1rem;
    color: var(--blue);
    background: var(--wash);
    font-weight: 630;
    line-height: 1.2;
  }
  #alarm-options [aria-pressed='true'] {
    box-shadow: inset 0 0 0 2px currentColor;
  }
  #alarm-options .risky {
    background: color-mix(in srgb, var(--orange) 12%, var(--paper));
    color: var(--orange);
  }
  #alarm-summary {
    display: grid;
    grid-template-columns: 1fr auto;
    width: 100%;
    text-align: left;
    border-top: 1px solid var(--line);
    padding-top: 10px;
    align-items: center;
    gap: 3px 8px;
  }
  #alarm-summary::after {
    content: '›';
    color: var(--muted);
    grid-area: 1 / 2 / 3;
    font-size: 24px;
  }
  #alarm-summary span {
    overflow: hidden;
    white-space: nowrap;
    text-overflow: ellipsis;
    font-weight: 510;
  }
  #alarm-summary strong,
  #cutoff-list strong {
    color: var(--green);
    width: fit-content;
  }
  #alarm-summary.tight strong,
  #cutoff-list .tight {
    color: var(--orange);
  }
  #alarm-summary.late strong,
  #cutoff-list .late {
    color: #381b00;
    background: #ffaf68;
    padding: 1px 9px;
    border-radius: 18px;
  }
  #set-alarm {
    display: grid;
    place-items: center;
    width: 100%;
    text-align: center;
    text-decoration-line: none;
  }
  #set-alarm[aria-disabled] {
    opacity: 0.5;
  }
  #cutoff-context {
    margin-top: 0.25rem;
    color: var(--muted);
    font-size: 1rem;
  }
  #cutoff-mode {
    display: flex;
    margin: 0.875rem 1.25rem 0.25rem;
    padding: 0.25rem;
    border-radius: 14px;
    background-color: var(--wash);
  }
  #cutoff-mode button {
    flex: 1;
    border-radius: 11px;
    font-size: 1rem;
  }
  #cutoff-list {
    margin: 0;
    list-style-type: none;
    font-variant-numeric: tabular-nums;
  }
  #cutoff-list li {
    display: grid;
    gap: 3px;
    padding-block: 0.875rem;
  }
  #cutoff-list li + li {
    border-top: 1px solid var(--line);
  }
  #cutoff-list span {
    color: var(--muted);
  }
  #cutoff-list small {
    font-size: 1rem;
    color: var(--blue);
    font-weight: 640;
  }
  #cutoff-list .critical {
    border-left: 3px solid var(--blue);
    padding-left: 12px;
  }
  #cutoff-mode [aria-pressed='true'] {
    background: var(--paper);
    color: var(--blue);
    box-shadow: 0 1px 5px #0001;
  }
</style>
