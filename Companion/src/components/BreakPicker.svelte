<!--
@component
Try a total break length against the saved plan. Only Apply, Update and
Remove write to the ride. Dismissing the sheet discards the selection.
-->
<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import { clock } from '#ride-runtime';
  import { currentPosition, positionEvents } from '../state/location.svelte.ts';
  import { breakRows, upcomingPoints } from '../lib/breaks.ts';
  import { duration, timelineClock } from '../lib/time.ts';
  import type { PointID, Waypoint } from '../lib/types.ts';
  import NumberWheel from './NumberWheel.svelte';
  import { dismissOutside } from './dismissOutside.ts';

  let {
    point,
    onapply,
    onclose
  }: {
    point: Waypoint;
    onapply: (seconds: number) => void;
    onclose: () => void;
  } = $props();

  let sheet: HTMLDialogElement;
  const saved = untrack(() => point.stop ?? 0);
  const initial = saved ? Math.max(1, Math.round(saved / 60)) : 30;
  let hour = $state(Math.floor(initial / 60));
  let minute = $state(initial % 60);
  let expanded = $state<PointID[]>([]);
  let snapshot = $state.raw({ now: clock.now() });
  const seconds = $derived((hour * 60 + minute) * 60);
  const label = $derived(
    !saved ? 'Apply break' : seconds ? 'Update break' : 'Remove break'
  );
  const short = (s: number) => duration(s).replace(/ 0 min$/, '');

  onMount(() => {
    sheet.showModal();
    sheet.focus({ preventScroll: true });
    function refresh() {
      snapshot = { now: clock.now() };
    }
    // A fix can change the forecast without advancing the simulated clock.
    const cancel = clock.onTick(refresh);
    positionEvents.addEventListener('change', refresh);
    document.addEventListener('visibilitychange', refresh);
    return () => {
      cancel();
      positionEvents.removeEventListener('change', refresh);
      document.removeEventListener('visibilitychange', refresh);
    };
  });

  const preview = $derived.by(() => {
    const { now } = snapshot;
    const gps = currentPosition;
    if (!gps || point.distance == null) return null;
    const { current, proposed, arrival, departure, reached } = gps.previewBreak(
      point,
      seconds,
      now
    );
    const ride = gps.session.ride;
    const start = ride.settings?.start;
    const base =
      start && gps.state.distance == null ? Date.parse(start) / 1000 : now;
    const time = timelineClock(start, base);
    const elapsed =
      reached && arrival != null ? Math.max(0, now - arrival) : null;
    return {
      arrival: arrival == null ? '' : time(arrival),
      departure:
        departure == null
          ? ''
          : reached && departure <= now
            ? 'Now'
            : time(departure),
      elapsed,
      groups: proposed
        ? breakRows(
            upcomingPoints(ride, point.distance),
            current,
            proposed,
            time
          )
        : []
    };
  });

  function apply(value: number) {
    sheet.close();
    onapply(value);
  }
</script>

{#snippet stampText(text: string)}
  {#each text.split(/ (?=[+-]\d+$)/) as part, index}
    {#if index}<sup>{part}</sup>{:else}{part}{/if}
  {/each}
{/snippet}

<dialog
  id="break-editor"
  class="map-sheet detail-sheet slide-up time-sheet"
  {@attach dismissOutside}
  aria-labelledby="break-heading"
  bind:this={sheet}
  {onclose}
>
  <header>
    <div class="heading">
      <div class="context"
        ><span>{point.name}</span>{#if preview?.arrival}
          · Arrival {@render stampText(preview.arrival)}{/if}</div>
      <h2 id="break-heading">Planned break</h2>
    </div>
    {#if saved && seconds}
      <button
        class="round delete"
        title="Remove break"
        aria-label="Remove break"
        onclick={() => apply(0)}
      >
        <svg width="21" height="21" viewBox="0 0 24 24" aria-hidden="true">
          <path
            d="M3 6h18M6 6l1 14a1 1 0 0 0 1 1h8a1 1 0 0 0 1-1l1-14M9 6V3h6v3m-5 4v7m4-7v7"
          />
        </svg>
      </button>
    {/if}
    <button
      class="round"
      aria-label="Close break editor"
      onclick={() => sheet.close()}
    >
      <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
        <path d="M6 6l12 12M6 18 18 6" />
      </svg>
    </button>
  </header>
  <div class="sheet">
    <div class="speed-picker">
      <NumberWheel
        id="break-hour"
        label="Hours"
        max={Math.max(99, Math.floor(initial / 60))}
        bind:value={hour}
      />
      <span class="hours" aria-hidden="true">h</span>
      <span class="minutes" aria-hidden="true">min</span>
      <NumberWheel
        id="break-minute"
        label="Minutes"
        max={59}
        clock
        bind:value={minute}
      />
    </div>
    <div class="presets">
      {#each [10, 20, 30, 60] as value}
        <button
          aria-pressed={seconds === value * 60}
          onclick={() => {
            hour = Math.floor(value / 60);
            minute = value % 60;
          }}
          >{short(value * 60)}</button
        >
      {/each}
    </div>
    {#if preview?.departure}
      <div class="break-total" aria-live="polite">
        <svg width="19" height="19" viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="12" cy="12" r="9" />
          <path d="M12 7v5l3.5 2" />
        </svg>
        Planned departure <b>{@render stampText(preview.departure)}</b>
      </div>
      {#if preview.elapsed != null}
        <div class="spent"
          >{short(preview.elapsed)} elapsed ·
          {short(Math.max(0, seconds - preview.elapsed))} left</div
        >
      {/if}
    {/if}
    {#if preview?.groups.length}
      <ol
        id="cutoff-list"
        aria-label="Arrivals with current and proposed break"
      >
        {#each preview.groups as group, index (group.items[0].id)}
          {const next = $derived(preview.groups[index + 1])}
          <li
            id={group.extra ? 'break-stops-' + index : undefined}
            class={{ extra: group.extra }}
            inert={group.extra && !expanded.includes(group.items[0].id)}
          >
            <div class="clip">
              <div class="stops">
                {#each group.items as item (item.id)}
                  <div class="stop">
                    <div class="arrival">
                      <b class="name" title={item.name}>{item.name}</b>
                      {#if item.proposed}
                        <span class="pair">
                          {#if item.current}<span class="current">{@render
                              stampText(item.current)
                            }</span>
                            <svg
                              width="18"
                              height="18"
                              viewBox="0 0 24 24"
                              aria-hidden="true"
                            >
                              <path d="M3 12h17m-6-6 6 6-6 6" />
                            </svg>{/if}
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
                class="break-more"
                aria-controls={'break-stops-' + (index + 1)}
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
    <button
      class={['capsule', { remove: !seconds && saved }]}
      disabled={!saved && !seconds}
      onclick={() => apply(seconds)}
      >{label}</button
    >
  </div>
</dialog>

<style>
  .heading {
    flex: 1;
    min-width: 0;
  }
  .context {
    display: flex;
    align-items: baseline;
    gap: 4px;
    white-space: nowrap;
    font-size: var(--text-xs);
    color: var(--muted);
    font-weight: 550;
    margin-bottom: 3px;
  }
  .context span {
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .delete {
    color: var(--destructive);
  }
  .remove {
    background: #bc2738;
  }
  .capsule:disabled {
    opacity: 0.42;
  }
  .speed-picker :global(#break-hour) {
    text-align: right;
  }
  .speed-picker :global(#break-hour span) {
    right: 33px;
  }
  .speed-picker :global(#break-minute span) {
    left: 10px;
  }
  .speed-picker > span {
    font-size: var(--text-base);
    font-weight: 560;
    color: var(--muted);
    margin-top: 9px;
  }
  .hours {
    right: calc(50% + 15px);
  }
  .minutes {
    left: calc(50% + 64px);
  }
  .presets {
    grid-template-columns: repeat(4, minmax(0, 1fr));
    margin-bottom: 18px;
  }
  .presets button {
    font-size: var(--text-sm);
  }
  .break-total {
    --tint: light-dark(#edf6ff, #132a41);
    display: flex;
    align-items: center;
    gap: 7px;
    padding: 11px 13px;
    border-radius: 13px;
    font-size: var(--text-sm);
    font-weight: 570;
  }
  .break-total b {
    margin-left: auto;
    font-size: var(--text-lg);
    white-space: nowrap;
  }
  .spent {
    text-align: center;
    font-size: var(--text-sm);
    color: var(--muted);
    margin-top: 7px;
  }
  #cutoff-list {
    margin: 14px 0 0;
    padding: 0;
    list-style: none;
    font-size: var(--text-base);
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
    font-size: var(--text-lg);
  }
  li:first-child .proposed {
    color: var(--blue);
  }
  sup {
    font-size: var(--text-xs);
    line-height: 0;
    margin-left: 1px;
  }
  .deadline {
    margin-top: 3px;
    color: var(--muted);
    font-weight: 500;
    font-size: var(--text-xs);
  }
  .deadline strong {
    color: var(--green);
    font-weight: 640;
    font-size: var(--text-sm);
  }
  .deadline .tight {
    color: var(--orange);
  }
  .deadline .late {
    color: var(--destructive);
  }
  .break-more {
    display: flex;
    width: 100%;
    align-items: center;
    padding-left: 22px;
    gap: 7px;
    color: var(--blue);
    font-size: var(--text-sm);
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
    .pair {
      gap: 4px;
    }
  }

  @media (max-height: 793px) {
    #cutoff-list {
      margin-top: 9px;
    }
    .stop {
      padding-bottom: 4px;
    }
    .speed-picker :global(.wheel) {
      height: 148px;
    }
  }
  @media (max-height: 753px) {
    .speed-picker :global(.wheel) {
      height: 127px;
    }
  }
  @media (max-height: 710px) {
    .speed-picker :global(.wheel) {
      height: 110px;
    }
    .break-total {
      padding-block: 7px;
    }
  }
  @media (max-width: 355px) {
    .break-total {
      padding-inline: 9px;
      gap: 5px;
    }
    .presets {
      gap: 4px;
    }
  }
</style>
