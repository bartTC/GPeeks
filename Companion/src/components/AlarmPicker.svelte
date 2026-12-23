<!--
@component
The alarm sheet compares the current forecast and leaving at the selected
time. The preview never changes the ride. A waypoint opens at its departure.
The header recalls the last request for two minutes. The simulator sends nothing.
-->
<script lang="ts">
  import type { PointID, Waypoint } from '../lib/types.ts';
  import type { RideSession } from '../lib/forecast.ts';
  import { alarmClock } from '#ride-runtime';
  import { positionEvents, currentPosition } from '../state/location.svelte.ts';
  import { settings } from '../state/settings.svelte.ts';
  import { duration, timelineClock } from '../lib/time.ts';
  import { previewCutoffs, shortcutURL, upcomingPoints } from '../lib/alarm.ts';
  import { dismissOutside } from './dismissOutside.ts';
  import NumberWheel from './NumberWheel.svelte';

  type AlarmStop = Pick<Waypoint, 'id' | 'stop'>;
  type BreakAlarm = {
    departure: number | null;
    onrequest: (stamp: string) => void;
  };
  type Context = {
    session: RideSession;
    key: PointID | 'global';
    points: ReturnType<typeof upcomingPoints>;
    stop: AlarmStop | null;
    waypoint?: BreakAlarm;
  };

  const demo = __DEMO__;
  const requests = new WeakMap<
    RideSession,
    { key: PointID | 'global'; sent: number; target: Date }
  >();
  let sheet: HTMLDialogElement;
  let content: HTMLDivElement;
  let context = $state.raw<Context>();
  let hour = $state(0);
  let minute = $state(0);
  let now = $state(new Date());
  let expanded = $state<PointID[]>([]);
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
    stop: AlarmStop | null,
    waypoint?: BreakAlarm
  ) {
    const key = stop?.stop ? stop.id : 'global';
    const planned = Math.round((stop?.stop ?? 0) / 60);
    context = {
      session,
      key,
      points: upcomingPoints(session.ride),
      stop,
      waypoint
    };
    expanded = [];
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
    else
      selectPreset(
        planned > 0 && planned < 1440 ? planned : settings.alarmMinutes
      );
    sheet.showModal();
    content.scrollTop = 0;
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
  const interval = $derived(
    duration(Math.ceil(delay / 60) * 60).replace(/ 0 min$/, '')
  );
  const preview = $derived.by(() => {
    if (
      !context ||
      !target ||
      !currentPosition ||
      currentPosition.state.status === 'finished'
    )
      return null;
    const result = currentPosition.forecastOrPlan();
    const start = context.session.ride.settings?.start;
    const state = currentPosition.state;
    const base =
      start && state.distance == null
        ? Date.parse(start) / 1000
        : now.getTime() / 1000;
    const future =
      context.waypoint && state.at?.id !== context.key ? context.stop : null;
    return previewCutoffs(
      context.points,
      result,
      {
        delay,
        now: now.getTime() / 1000,
        future
      },
      timelineClock(start, base),
      state
    );
  });

  const presets = $derived(
    [10, 20, 30].map((minutes) => ({
      minutes,
      risk:
        preview?.risky(
          minutes * 60 - now.getSeconds() - now.getMilliseconds() / 1000
        ) ?? false
    }))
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
</script>

{#snippet stampText(text: string)}
  {#each text.split(/ (?=[+-]\d+$)/) as part, index}
    {#if index}<sup>{part}</sup>{:else}{part}{/if}
  {/each}
{/snippet}

<dialog
  id="alarm-sheet"
  class="map-sheet detail-sheet slide-up"
  {@attach dismissOutside}
  aria-labelledby="alarm-heading"
  bind:this={sheet}
  onclose={() => (context = undefined)}
>
  <header>
    <h2 id="alarm-heading">Alarm</h2>
    <output id="alarm-interval" aria-live="polite">
      {#if target}
        <svg width="17" height="17" viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="12" cy="12" r="9" />
          <path d="M12 7v5l3.5 2" />
        </svg>
        {interval}
      {/if}
    </output>
    <button
      class="round"
      aria-label="Close alarm"
      onclick={() => sheet.close()}
    >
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
    {:else if tomorrow}
      <p class="tomorrow">Tomorrow</p>
    {/if}
    {#if otherDay}
      <p class="date-warning"
        >This alarm will ring on a different day from the planned departure.</p
      >
    {:else if preview?.pastDeparture}
      <p class="date-warning"
        >Planned departure has passed. The preview keeps the original plan.</p
      >
    {:else if preview?.beforeArrival}
      <p class="date-warning"
        >Alarm before arrival. The planned break stays in the forecast.</p
      >
    {/if}
    <div id="alarm-options">
      {#each presets as { minutes, risk }}
        <button
          class={{ risky: risk }}
          aria-pressed={!!target && Math.ceil(delay / 60) === minutes}
          aria-label={
            minutes + ' min' + (risk ? ', at risk of missing a cut-off' : '')
          }
          onclick={() => selectPreset(minutes)}
          >{minutes} min</button
        >
      {/each}
    </div>
    {#if preview?.groups.length}
      <ol
        id="cutoff-list"
        aria-label="Current ETA compared with leaving at the alarm"
      >
        {#each preview.groups as group, index (group.items[0].id)}
          {const next = $derived(preview.groups[index + 1])}
          <li
            id={group.extra ? 'alarm-stops-' + index : undefined}
            class={{ extra: group.extra }}
            inert={group.extra && !expanded.includes(group.items[0].id)}
          >
            <div class="clip">
              <div class="stops">
                {#each group.items as item (item.id)}
                  <div class="stop">
                    <div class="arrival">
                      <b class="name" title={item.name}>{item.name}</b>
                      {#if item.current}
                        <span class="pair">
                          <span class="current">{@render
                            stampText(item.current)
                          }</span>
                          <svg
                            width="18"
                            height="18"
                            viewBox="0 0 24 24"
                            aria-hidden="true"
                          >
                            <path d="M3 12h17m-6-6 6 6-6 6" />
                          </svg>
                          <b class="proposed">{@render
                            stampText(item.proposed)
                          }</b>
                        </span>
                      {/if}
                    </div>
                    {#if item.cutoff}
                      <div class="deadline">
                        <span>Cut-off {@render stampText(item.cutoff)}</span>
                        {#if item.margin}<strong class={item.urgency}>{
                            item.margin
                          }</strong>{/if}
                      </div>
                    {/if}
                  </div>
                {/each}
              </div>
            </div>
            {#if next?.extra && !expanded.includes(next.items[0].id)}
              <button
                class="alarm-more"
                aria-controls={'alarm-stops-' + (index + 1)}
                onclick={() => expanded.push(next.items[0].id)}
              >
                {next.items.length +
                  (next.items.length === 1 ? ' more stop' : ' more stops')}
                <svg
                  width="16"
                  height="16"
                  viewBox="0 0 24 24"
                  aria-hidden="true"
                >
                  <path d="m6 9 6 6 6-6" />
                </svg>
              </button>
            {/if}
          </li>
        {/each}
      </ol>
    {/if}
  </div>
  <div class="action">
    <a
      class="capsule"
      id="set-alarm"
      href={target && !demo ? shortcutURL(stamp) : undefined}
      aria-disabled={!target || demo || undefined}
      onclick={send}
      >{demo ? 'Preview only' : 'Set alarm'}</a
    >
  </div>
</dialog>

<style>
  #alarm-sheet[open] {
    display: flex;
    flex-direction: column;
    max-height: calc(100dvh - max(44px, env(safe-area-inset-top)));
    overflow: hidden;
  }
  header,
  .action {
    flex: none;
  }
  .sheet {
    overflow-y: auto;
    overscroll-behavior: contain;
    padding-bottom: 0;
  }
  .action {
    padding: 1.25rem 1rem max(1.8125rem, env(safe-area-inset-bottom));
  }
  #alarm-sheet .speed-picker > span {
    position: absolute;
    pointer-events: none;
  }
  #alarm-sheet .speed-picker {
    margin-top: 0.75rem;
  }
  #alarm-sheet svg {
    fill: none;
    stroke: currentColor;
    stroke-width: 1.9;
    stroke-linecap: round;
    stroke-linejoin: round;
  }
  #alarm-interval {
    display: flex;
    align-items: center;
    gap: 6px;
    margin-left: auto;
    color: var(--muted);
    font-size: 0.875rem;
    line-height: 1.15;
    font-weight: 550;
    font-variant-numeric: tabular-nums;
  }
  .tomorrow,
  .date-warning {
    text-align: center;
  }
  #alarm-sheet .tomorrow {
    font-size: 0.9375rem;
  }
  #alarm-sheet .date-warning {
    margin-top: 6px;
    color: var(--orange);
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
  #cutoff-list {
    margin: 0;
    padding: 0;
    list-style: none;
    font-size: 1rem;
    line-height: 1.28;
    font-variant-numeric: tabular-nums;
  }
  li {
    position: relative;
  }
  .stop {
    padding: 9px 0 8px 22px;
    position: relative;
  }
  .stop::after {
    content: '';
    position: absolute;
    top: 13px;
    left: 0;
    width: 8px;
    height: 8px;
    border-radius: 50%;
    border: 2px solid var(--blue);
    background: var(--paper);
  }
  li:first-child .stop::after {
    background: var(--blue);
  }
  li::before {
    content: '';
    position: absolute;
    left: 5px;
    top: 19px;
    height: 100%;
    border-left: 2px solid var(--line);
  }
  li:last-child::before {
    display: none;
  }
  /* A stage before both selected deadlines unfolds below the last pin. */
  li:has(+ .extra:last-child)::before {
    height: calc(100% - 19px);
  }
  .extra:last-child .stop::before {
    content: '';
    position: absolute;
    left: 5px;
    top: 0;
    bottom: 0;
    border-left: 2px solid var(--line);
  }
  .extra:last-child .stop:last-child::before {
    bottom: calc(100% - 19px);
  }
  li:has(+ .extra[inert])::before {
    border: 0;
    width: 2px;
    background: radial-gradient(circle, var(--muted) 1px, transparent 1.4px)
      center top / 2px 6px repeat-y;
  }
  .arrival,
  .deadline {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .pair {
    display: flex;
    align-items: center;
    gap: 6px;
    flex: none;
    white-space: nowrap;
    color: var(--muted);
    font-weight: 500;
  }
  b {
    font-weight: 655;
    letter-spacing: -0.024em;
  }
  .proposed {
    color: var(--ink);
  }
  li:first-child .arrival {
    font-size: 1.1875rem;
  }
  li:first-child .proposed {
    color: var(--blue);
  }
  sup {
    font-size: 0.62em;
    line-height: 0;
    margin-left: 1px;
  }
  .deadline {
    margin-top: 3px;
    color: var(--muted);
    font-weight: 500;
    font-size: 0.8125rem;
  }
  .deadline strong {
    color: var(--green);
    font-weight: 640;
    font-size: 0.875rem;
  }
  .deadline .tight {
    color: var(--orange);
  }
  .deadline .late {
    color: #381b00;
    background: #ffaf68;
    border-radius: 18px;
    padding: 1px 6px;
    font-size: 0.8125rem;
  }
  .alarm-more {
    display: flex;
    width: 100%;
    align-items: center;
    padding-left: 22px;
    gap: 7px;
    color: var(--blue);
    font-size: 0.9375rem;
    margin: 2px auto 0;
  }
  /* Release the space occupied by the button as the extra stops unfold. */
  @media (prefers-reduced-motion: no-preference) {
    li:has(+ .extra:not([inert])) {
      animation: release-space 620ms cubic-bezier(0.35, 0, 0.2, 1);
    }
    @keyframes release-space {
      from {
        padding-bottom: calc(2.75rem + 2px);
      }
    }
  }
  .extra {
    display: grid;
    grid-template-rows: 0fr;
    transition: grid-template-rows 620ms cubic-bezier(0.35, 0, 0.2, 1);
  }
  .extra .clip {
    min-height: 0;
    overflow: hidden;
  }
  .extra .stops {
    opacity: 0;
    transform: translateY(10px);
    transition:
      opacity 340ms ease,
      transform 530ms ease;
  }
  .extra:not([inert]) {
    grid-template-rows: 1fr;
  }
  .extra:not([inert]) .stops {
    opacity: 1;
    transform: none;
    transition-delay: 85ms;
  }
  @media (prefers-reduced-motion: reduce) {
    .extra,
    .extra .stops {
      transition: none;
    }
  }
  @media (max-width: 368px) {
    #cutoff-list {
      font-size: 0.9375rem;
    }
    .pair {
      gap: 4px;
    }
    li:first-child .arrival {
      font-size: 1.0625rem;
    }
    .deadline {
      font-size: 0.75rem;
    }
  }
  @media (max-height: 740px) {
    header {
      padding-block: 10px 9px;
    }
    #alarm-sheet .speed-picker {
      margin-top: 4px;
    }
    #alarm-options {
      margin-block: 6px;
    }
    .stop {
      padding-bottom: 3px;
    }
    .action {
      padding-block: 12px max(16px, env(safe-area-inset-bottom));
    }
  }
  @media (max-height: 640px) {
    /* Trim the faded rows before the first three stops need to scroll. */
    #alarm-sheet :global(.wheel) {
      max-height: 112px;
    }
  }
  #set-alarm {
    display: grid;
    place-items: center;
    width: fit-content;
    max-width: 100%;
    min-height: 3rem;
    margin-inline: auto;
    padding-inline: 1.5rem;
    font-size: 1.125rem;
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
