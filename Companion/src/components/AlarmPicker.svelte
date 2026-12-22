<!--
@component
The alarm sheet: pick a time, see what a break that long does to the
cut-offs, and hand the time to the GPeeks Alarm shortcut. For a stop with a
planned break the presets are around that break, otherwise around the
default duration. Opening it again within two minutes returns to the time
just sent. `onrequest` reports the time sent, for the timeline to confirm.
The simulator sends nothing.
-->
<script lang="ts">
  import type { PointID } from '../lib/types.ts';
  import type { RideSession } from '../lib/forecast.ts';
  import { positionEvents, currentPosition } from '../state/location.svelte.ts';
  import { settings } from '../state/settings.svelte.ts';
  import { duration } from '../lib/time.ts';
  import { choices, nextAlarm, previewCutoffs, shortcutURL, upcomingPoints } from '../lib/alarm.ts';
  import NumberWheel from './NumberWheel.svelte';

  type Context = {
    session: RideSession;
    key: PointID | 'global';
    presets: number[];
    points: ReturnType<typeof upcomingPoints>;
    forecast: () => ReturnType<RideSession['forecast']>;
    time: (seconds: number) => string;
  };
  const demo = __DEMO__;
  const requests = new WeakMap<RideSession, { key: PointID | 'global'; sent: number; target: Date }>();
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
    hour = time.getHours();
    minute = time.getMinutes();
    now = new Date();
  }

  /** Opens the sheet for a stop with a planned break, else for the whole ride. */
  export function open(
    session: RideSession,
    stop: { id: PointID; stop?: number | null } | null,
    forecast: Context['forecast'],
    time: Context['time']
  ) {
    const key = stop?.stop ? stop.id : 'global';
    const planned = Math.round((stop?.stop ?? 0) / 60);
    const presets = choices(planned > 0 && planned < 1440 ? planned : settings.alarmMinutes);
    context = { session, key, presets, points: upcomingPoints(session.ride), forecast, time };
    expanded = false;
    withAlarm = true;
    onrequest('');
    const last = requests.get(session);
    const sent = Date.now();
    const repeat = last && last.key === key && sent - last.sent < 120000 && last.target.getTime() > sent;
    selectTime(repeat ? last.target : new Date(sent + presets[1] * 60000));
    sheet.showModal();
    sheet.scrollTop = 0;
  }

  // The actual device clock sets the alarm, even in a simulated ride.
  $effect(() => {
    if (!context) return;
    let timer: number;
    function tick() {
      clearTimeout(timer);
      if (document.hidden) return;
      now = new Date();
      timer = window.setTimeout(tick, 60000 - (Date.now() % 60000));
    }
    tick();
    positionEvents.addEventListener('change', tick);
    document.addEventListener('visibilitychange', tick);
    return () => {
      clearTimeout(timer);
      positionEvents.removeEventListener('change', tick);
      document.removeEventListener('visibilitychange', tick);
    };
  });

  const stamp = $derived([hour, minute].map((n) => String(n).padStart(2, '0')).join(':'));
  const target = $derived(nextAlarm(now, hour, minute));
  const delay = $derived(target ? (target.getTime() - now.getTime()) / 1000 : 0);
  const interval = $derived(duration(Math.ceil(delay / 60) * 60));
  const preview = $derived.by(() => {
    if (!context || !target || !currentPosition || currentPosition.state.status === 'finished') return null;
    const result = context.forecast();
    return {
      result,
      ...previewCutoffs(context.points, result, delay, context.time, withAlarm, expanded, currentPosition.state)
    };
  });
  $effect(() => {
    if (!preview && expanded) details.close();
  });

  /** Whether an alarm this many minutes away would miss the tightest cut-off. */
  function risky(minutes: number) {
    const result = preview?.result;
    const proposed = minutes * 60 - now.getSeconds() - now.getMilliseconds() / 1000;
    return !!result?.critical && result.critical.margin + result.wait <= proposed;
  }

  const options = $derived(
    (context?.presets ?? []).map((minutes) => {
      const disabled = !minutes || minutes >= 1440;
      return { minutes, disabled, risk: !disabled && risky(minutes), label: disabled ? '—' : minutes + ' min' };
    })
  );

  /** Records the request and closes the sheet; the link itself opens Shortcuts. */
  function send(event: MouseEvent) {
    const sent = Date.now();
    const target = nextAlarm(new Date(sent), hour, minute);
    if (!target || demo || !context) return event.preventDefault();
    requests.set(context.session, { key: context.key, sent, target });
    sheet.close();
    onrequest(stamp);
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
    <button class="round" aria-label="Close alarm" onclick={() => sheet.close()}>✕</button>
  </header>
  <div class="sheet">
    <div class="speed-picker">
      <NumberWheel id="alarm-hour" label="Hour" max={23} clock bind:value={hour} />
      <span aria-hidden="true">:</span>
      <NumberWheel id="alarm-minute" label="Minute" max={59} clock bind:value={minute} />
    </div>
    <output id="alarm-interval" class="block text-center text-muted tabular-nums" aria-live="polite">
      {target
        ? (target.getDate() !== now.getDate() ? 'Tomorrow · in ' : 'In ') + interval
        : 'This time is unavailable. Choose another time.'}
    </output>
    <div id="alarm-options" class="my-3.5 grid grid-cols-3 gap-1.5">
      {#each options as { minutes, disabled, risk, label }}
        <button
          {disabled}
          class={{ risky: risk }}
          aria-pressed={!!target && Math.ceil(delay / 60) === minutes}
          aria-label={label + (risk ? ', at risk of missing a cut-off' : '')}
          onclick={() => selectTime(new Date(Date.now() + minutes * 60000))}>{label}</button
        >
      {/each}
    </div>
    <button
      id="alarm-summary"
      aria-haspopup="dialog"
      onclick={showCutoffs}
      hidden={!preview}
      class={[
        'grid w-full grid-cols-[1fr_auto] text-left',
        { tight: preview?.summary.tight, late: preview?.summary.late }
      ]}
    >
      <span>{preview?.summary.heading}</span><strong>{preview?.summary.margin}</strong>
    </button>
    <a
      class="primary grid w-full place-items-center text-center no-underline"
      id="set-alarm"
      href={target && !demo ? shortcutURL(stamp) : undefined}
      aria-disabled={!target || demo || undefined}
      onclick={send}>{demo ? 'Preview only' : 'Set alarm'}</a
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
      <p id="cutoff-context" class="mt-1 text-[1rem] text-muted">
        {!preview?.result ? 'No arrival estimate' : withAlarm ? 'Leaving in ' + interval : 'Current forecast'}
      </p>
    </div>
    <button class="round" aria-label="Close waypoints" onclick={() => details.close()}>✕</button>
  </header>
  <div
    id="cutoff-mode"
    class="mx-5 mt-3.5 mb-1 flex rounded-[14px] bg-wash p-1"
    role="group"
    aria-label="Departure time"
    hidden={!preview?.result}
  >
    <button
      class="flex-1 rounded-[11px] text-[1rem]"
      type="button"
      aria-pressed={!withAlarm}
      onclick={() => (withAlarm = false)}>Current ETA</button
    >
    <button
      class="flex-1 rounded-[11px] text-[1rem]"
      type="button"
      aria-pressed={withAlarm}
      onclick={() => (withAlarm = true)}>With alarm</button
    >
  </div>
  <ol id="cutoff-list" class="sheet m-0 list-none tabular-nums">
    {#each preview?.items ?? [] as item}
      <li class={['grid gap-[3px] py-3.5', { critical: item.critical }]}>
        {#if item.critical}<small>Tightest cut-off</small>{/if}
        <b>{item.name}</b>
        {#if item.info}<span>{item.info}</span>{/if}
        {#if item.cutoff}<span>{item.cutoff}</span>{/if}
        {#if item.margin}<strong class={item.urgency}>{item.margin}</strong>{/if}
      </li>
    {/each}
  </ol>
</dialog>

<style>
  #alarm-sheet .speed-picker > span {
    position: absolute;
    pointer-events: none;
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
  #set-alarm[aria-disabled] {
    opacity: 0.5;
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
