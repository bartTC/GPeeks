<!--
@component
A local time in Clock. A waypoint can supply the initial time, but the
alarm never edits a break or forecasts a departure.
-->
<script lang="ts">
  import type { RideSession } from '../lib/forecast.ts';
  import { alarmClock } from '#ride-runtime';
  import { settings } from '../state/settings.svelte.ts';
  import { shortDuration } from '../lib/time.ts';
  import { shortcutURL } from '../lib/alarm.ts';
  import { bottomSheet } from './bottomSheet.ts';
  import NumberWheel from './NumberWheel.svelte';

  /** The ride, optional waypoint time and caller to notify about the alarm request. */
  type Context = {
    session: RideSession;
    initial?: Date;
    notify: (stamp: string) => void;
  };
  const demo = __DEMO__;
  const requests = new WeakMap<RideSession, { sent: number; target: Date }>();
  let sheet: HTMLDialogElement;
  let content: HTMLDivElement;
  let context = $state.raw<Context>();
  let hour = $state(0);
  let minute = $state(0);
  let now = $state(new Date());

  let { onrequest }: { onrequest: (stamp: string) => void } = $props();

  function selectTime(time: Date) {
    ({ hour, minute } = alarmClock.parts(time));
  }

  function selectPreset(minutes: number) {
    now = alarmClock.now();
    selectTime(new Date(now.getTime() + minutes * 60000));
  }

  /** Only the menu recalls a recent request made from that menu. */
  export function open(
    session: RideSession,
    initial?: Date,
    notify = onrequest
  ) {
    context = { session, initial, notify };
    notify('');
    const last = requests.get(session);
    now = alarmClock.now();
    const sent = now.getTime();
    if (initial) selectTime(initial);
    else if (
      last &&
      sent >= last.sent &&
      sent - last.sent < 120000 &&
      last.target > now
    )
      selectTime(last.target);
    else selectPreset(settings.alarmMinutes);
    sheet.showModal();
    sheet.focus({ preventScroll: true });
    content.scrollTop = 0;
  }

  $effect(() => {
    if (!context) return;
    function tick() {
      if (!document.hidden) now = alarmClock.now();
    }
    const unsubscribe = alarmClock.onTick(tick);
    document.addEventListener('visibilitychange', tick);
    return () => {
      unsubscribe();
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

  // The next occurrence can change while the sheet is open.
  function missedDeparture(date: Date) {
    const initial = context?.initial;
    if (!initial) return false;
    const planned = alarmClock.parts(initial);
    return (
      planned.hour === hour &&
      planned.minute === minute &&
      date.getTime() !== initial.getTime()
    );
  }
  const missed = $derived(target && missedDeparture(target));
  const delay = $derived(
    target ? (target.getTime() - now.getTime()) / 1000 : 0
  );
  const interval = $derived(shortDuration(Math.ceil(delay / 60) * 60));

  function send(event: MouseEvent) {
    const requested = alarmClock.now();
    const target = alarmClock.next(requested, hour, minute);
    if (!target || demo || !context || missedDeparture(target)) {
      now = requested;
      return event.preventDefault();
    }
    if (!context.initial)
      requests.set(context.session, { sent: requested.getTime(), target });
    sheet.close();
    context.notify(stamp);
  }
</script>

<dialog
  id="alarm-sheet"
  class="map-sheet detail-sheet time-sheet"
  {@attach bottomSheet}
  aria-labelledby="alarm-heading"
  bind:this={sheet}
  onclose={() => (context = undefined)}
>
  <header>
    <h2 id="alarm-heading">Alarm</h2>
    <div class="countdown">
      <output id="alarm-interval" aria-live="polite">
        {#if target}
          <svg width="17" height="17" viewBox="0 0 24 24" aria-hidden="true">
            <circle cx="12" cy="12" r="9" />
            <path d="M12 7v5l3.5 2" />
          </svg>
          {interval}
        {/if}
      </output>
      {#if tomorrow}<div class="tomorrow">Tomorrow</div>{/if}
    </div>
    <button class="round" aria-label="Close alarm" data-dismiss>
      <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
        <path d="M6 6l12 12M6 18 18 6" />
      </svg>
    </button>
  </header>
  <div class="sheet" bind:this={content}>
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
    {#if !target}
      <p class="date-warning" role="alert"
        >This time is unavailable. Choose another time.</p
      >
    {:else if missed}
      <p class="date-warning" role="alert"
        >Planned departure has passed. Choose another time.</p
      >
    {/if}
    <div id="alarm-options" class="presets">
      {#each [10, 20, 30] as minutes}
        <button
          aria-pressed={!!target && Math.ceil(delay / 60) === minutes}
          onclick={() => selectPreset(minutes)}
          >{minutes} min</button
        >
      {/each}
    </div>
  </div>
  <div class="action">
    <a
      class="capsule"
      id="set-alarm"
      href={target && !missed && !demo ? shortcutURL(stamp) : undefined}
      aria-disabled={!target || missed || demo || undefined}
      onclick={send}
      >{demo ? 'Preview only' : 'Set alarm'}</a
    >
  </div>
</dialog>

<style>
  .countdown {
    margin-left: auto;
    color: var(--muted);
    display: grid;
    justify-items: end;
    gap: 2px;
  }
  #alarm-interval {
    display: flex;
    align-items: center;
    gap: 6px;
    color: var(--muted);
    font-size: var(--text-sm);
    line-height: 1.15;
    font-weight: 550;
    font-variant-numeric: tabular-nums;
  }
  .tomorrow,
  .date-warning {
    text-align: center;
  }
  #alarm-sheet .tomorrow {
    font-size: var(--text-xs);
  }
  #alarm-sheet .date-warning {
    margin-top: 6px;
    color: var(--orange);
  }
  #set-alarm {
    text-decoration: none;
  }
  #set-alarm:focus-visible {
    outline: 3px solid var(--blue);
    outline-offset: 3px;
  }
  #set-alarm[aria-disabled] {
    opacity: 0.5;
  }
</style>
