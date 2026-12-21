<script lang="ts">
  import type { RideSession } from './forecast.js';
  import { positionEvents, currentPosition } from './location.js';
  import { settings } from './settings.svelte.ts';
  import { duration } from './map.js';
  import { choices, nextAlarm, previewCutoffs, shortcutURL, upcomingPoints } from './alarm.js';
  import NumberWheel from './NumberWheel.svelte';

  type Context = {
    session: RideSession;
    key: string;
    presets: number[];
    points: ReturnType<typeof upcomingPoints>;
    forecast: () => ReturnType<RideSession['forecast']>;
    time: (seconds: number) => string;
  };
  const demo = __DEMO__;
  const requests = new WeakMap<RideSession, { key: string; sent: number; target: Date }>();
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

  export function open(
    session: RideSession,
    stop: { id: string; stop?: number } | null,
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
    if (!context || !target || currentPosition?.state.status === 'finished') return null;
    const result = context.forecast();
    return {
      result,
      ...previewCutoffs(context.points, result, delay, context.time, withAlarm, expanded)
    };
  });
  $effect(() => {
    if (!preview && expanded) details.close();
  });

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
    <output id="alarm-interval" aria-live="polite">
      {target
        ? (target.getDate() !== now.getDate() ? 'Tomorrow · in ' : 'In ') + interval
        : 'This time is unavailable. Choose another time.'}
    </output>
    <div id="alarm-options">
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
      class={{ tight: preview?.summary.tight, late: preview?.summary.late }}
    >
      <span>{preview?.summary.heading}</span><strong>{preview?.summary.margin}</strong>
    </button>
    <a
      class="primary"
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
      <p id="cutoff-context">
        {!preview?.result ? 'No arrival estimate' : withAlarm ? 'Leaving in ' + interval : 'Current forecast'}
      </p>
    </div>
    <button class="round" aria-label="Close waypoints" onclick={() => details.close()}>✕</button>
  </header>
  <div id="cutoff-mode" role="group" aria-label="Departure time" hidden={!preview?.result}>
    <button type="button" aria-pressed={!withAlarm} onclick={() => (withAlarm = false)}>Current ETA</button>
    <button type="button" aria-pressed={withAlarm} onclick={() => (withAlarm = true)}>With alarm</button>
  </div>
  <ol id="cutoff-list" class="sheet">
    {#each preview?.items ?? [] as item}
      <li class={{ critical: item.critical }}>
        {#if item.critical}<small>Tightest cut-off</small>{/if}
        <b>{item.name}</b>
        {#if item.info}<span>{item.info}</span>{/if}
        {#if item.cutoff}<span>{item.cutoff}</span>{/if}
        {#if item.margin}<strong class={item.urgency}>{item.margin}</strong>{/if}
      </li>
    {/each}
  </ol>
</dialog>
