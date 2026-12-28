<!--
@component
Waypoint details from the map, list or timeline. A second modal keeps outside
taps and Escape local to the open menu, including when the timeline is modal.
-->
<script lang="ts">
  import { onMount, untrack, tick } from 'svelte';
  import { openMenu } from './openMenu.ts';
  import { bottomSheet } from './bottomSheet.ts';
  import { dismissOutside } from './dismissOutside.ts';
  import BreakPicker from './BreakPicker.svelte';
  import EditNotice from './EditNotice.svelte';
  import EditButton from './EditButton.svelte';
  import PropertyEditor from './PropertyEditor.svelte';
  import { routeFinish } from '../lib/route-rows.ts';
  import Note from './Note.svelte';
  import { alarmClock } from '#ride-runtime';
  import AlarmIcon from './AlarmIcon.svelte';
  import type AlarmPicker from './AlarmPicker.svelte';
  import { selected, pointDetails } from '../state/map.svelte.ts';
  import {
    editBreak,
    positionEvents,
    showAppleMaps
  } from '../state/location.svelte.ts';
  import { shortDuration } from '../lib/time.ts';
  import type { RideSession, Timing } from '../lib/forecast.ts';
  import type { Waypoint } from '../lib/types.ts';

  let {
    session,
    point,
    timelineTime,
    openAlarm
  }: {
    session: RideSession;
    point: Waypoint;
    timelineTime?: Timing;
    openAlarm: AlarmPicker['open'];
  } = $props();
  let data = $state.raw(
    untrack(() => pointDetails(session, point, timelineTime))
  );
  const interval = $derived(data.interval);
  let detail: HTMLDialogElement;
  let notice: EditNotice;
  let editProperties = $state(false);
  async function closeEditor() {
    if (point.id === 'finish')
      Object.assign(point, routeFinish(session.ride).finish);
    data = pointDetails(session, point);
    editProperties = false;
    await tick();
    detail.scrollTop = 0;
    detail
      .querySelector<HTMLButtonElement>('.edit-properties')
      ?.focus({ preventScroll: true });
  }

  let maps: HTMLDialogElement;
  let editingBreak = $state(false);
  let now = $state(alarmClock.now());
  // Clock takes only HH:mm. Never offer an alarm on a different day.
  const alarmTime = $derived.by(() => {
    if (!data.stop || data.departure == null) return null;
    const planned = new Date(Math.round(data.departure / 60) * 60000);
    const { hour, minute } = alarmClock.parts(planned);
    const next = alarmClock.next(now, hour, minute);
    return next?.getTime() === planned.getTime() ? planned : null;
  });
  let removed = $state(0);
  let timer: number | undefined;
  let request = $state('');
  let requestTimer: number | undefined;

  onMount(() => {
    detail.showModal();
    detail.focus({ preventScroll: true });
    function refresh() {
      now = alarmClock.now();
      data = pointDetails(session, point);
      if (!data.editable) {
        editingBreak = false;
        removed = 0;
      }
    }
    const cancel = alarmClock.onTick(refresh);
    document.addEventListener('visibilitychange', refresh);
    positionEvents.addEventListener('change', refresh);
    return () => {
      cancel();
      document.removeEventListener('visibilitychange', refresh);
      clearTimeout(timer);
      clearTimeout(requestTimer);
      positionEvents.removeEventListener('change', refresh);
    };
  });

  function openBreakAlarm() {
    now = alarmClock.now();
    if (!alarmTime) return;
    openAlarm(session, alarmTime, (stamp) => {
      clearTimeout(requestTimer);
      request = stamp;
      if (stamp) requestTimer = window.setTimeout(() => (request = ''), 4000);
    });
  }

  function apply(seconds: number) {
    const prior = data.stop;
    if (!editBreak(point, seconds)) return;
    clearTimeout(timer);
    removed = seconds ? 0 : prior;
    if (removed) timer = window.setTimeout(() => (removed = 0), 6500);
  }
</script>

<dialog
  id="map-detail"
  bind:this={detail}
  {@attach bottomSheet}
  onclose={() => (selected.current = null)}
  class="map-sheet detail-sheet"
  aria-labelledby={editProperties ? 'editor-title' : 'point-title'}
>
  <EditNotice bind:this={notice} open={() => (editProperties = true)} />
  <header hidden={editProperties}>
    <div>
      <div id="point-kind">{data.kind}</div>
      <h2 id="point-title" class={{ 'long-name': data.name.length > 50 }}>{
        data.name
      }</h2>
    </div>
    <EditButton label={'Edit ' + data.name} open={() => notice.begin()} />
    <button
      class="round maps"
      type="button"
      aria-label="Open in Maps"
      aria-haspopup="dialog"
      onclick={(e) => openMenu(maps, e.currentTarget)}
    >
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path d="M3 5l6-2 6 2 6-2v16l-6 2-6-2-6 2zM9 3v16m6-14v16" />
      </svg>
    </button>
    <button class="round" aria-label="Close details" data-dismiss>
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path d="M6 6l12 12M6 18 18 6" />
      </svg>
    </button>
  </header>
  {#if editProperties}
    <PropertyEditor {point} arrival={data.arrival} close={closeEditor} />
  {:else}
    <div class="sheet">
      <div id="point-note" hidden={!data.note}>
        {#if data.note}<Note text={data.note} />{/if}
      </div>
      <div id="point-data">
        {#if interval}
          <dl class="interval">
            <div>
              <dt>{interval.from.key}</dt>
              <dd
                ><b>{interval.from.value}</b>
                <span class="day">{interval.from.day}</span></dd
              >
            </div>
            <div class={['gap', interval.state]}>
              <dt>{interval.label}</dt>
              <dd><b>{interval.span}</b></dd>
            </div>
            <div>
              <dt>{interval.to.key}</dt>
              <dd
                ><b>{interval.to.value}</b>
                <span class="day">{interval.to.day}</span></dd
              >
            </div>
          </dl>
        {/if}
        {#if data.fields.length}
          <dl class="fields">
            {#each data.fields as row}
              <div>
                <dt>{row.key}</dt>
                <dd>
                  {#if row.day}<span class="day">{row.day}</span>
                    <b>{row.value}</b>
                  {:else}{row.value}{/if}
                </dd>
              </div>
            {/each}
          </dl>
        {/if}
      </div>
      {#if data.editable}
        <div
          class={['break-row', { planned: !!data.stop, split: !!alarmTime }]}
        >
          <button
            class="break-field"
            type="button"
            aria-haspopup="dialog"
            onclick={() => (editingBreak = true)}
          >
            <span>
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <circle cx="12" cy="12" r="10" />
                <path d="M12 6v6l4 2" />
              </svg>
              Planned break
            </span>
            <span class="break-action capsule">
              {data.stop ? shortDuration(data.stop) : 'Add break'}
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d={data.stop ? 'm5 9 7 7 7-7' : 'M5 12h14M12 5v14'} />
              </svg>
            </span>
          </button>
          {#if alarmTime}
            <button
              class="waypoint-alarm capsule"
              type="button"
              aria-label={'Set alarm for break · ' + data.leave}
              aria-haspopup="dialog"
              onclick={openBreakAlarm}
            >
              <AlarmIcon size={22} />
            </button>
          {/if}
        </div>
        {#if data.leave}
          <div class="leave">Planned Departure: <b>{data.leave}</b></div>
        {/if}
        {#if data.stop && data.departure != null && !alarmTime}
          <div class="alarm-request">{
            Math.round(data.departure / 60) * 60000 <= now.getTime()
              ? 'Departure time has passed'
              : 'Alarm available within 24 hours of departure'
          }</div>
        {/if}
        {#if request}
          <div class="alarm-request" role="status"
            >Alarm requested · {request}</div
          >
        {/if}
        {#if removed}
          <div class="undo" role="status"
            >Break removed<button onclick={() => apply(removed)}
              >Undo</button
            ></div
          >
        {/if}
      {/if}
    </div>
  {/if}
</dialog>

<dialog
  class="menu"
  id="map-options"
  bind:this={maps}
  aria-label="Open in Maps"
  {@attach dismissOutside}
>
  {#snippet mapLink(label: string, href: string, icon: string)}
    <a
      class="map-link"
      {href}
      target="_blank"
      rel="noopener noreferrer"
      onclick={() => maps.close()}
    >
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path d={icon} />
      </svg>
      {label}<svg viewBox="0 0 24 24" aria-hidden="true">
        <path d="M7 17 18 6M7 6h11v11" />
      </svg>
    </a>
  {/snippet}
  {#if showAppleMaps}
    {@render mapLink(
      'Apple Maps',
      data.apple,
      'M3 5l6-2 6 2 6-2v16l-6 2-6-2-6 2zM9 3v16m6-14v16'
    )}
  {/if}
  {@render mapLink(
    'Google Maps',
    data.google,
    'M19 10c0 5-7 12-7 12S5 15 5 10a7 7 0 1 1 14 0ZM15 10a3 3 0 1 1-6 0 3 3 0 1 1 6 0'
  )}
</dialog>

{#if editingBreak}
  <BreakPicker {point} onapply={apply} onclose={() => (editingBreak = false)} />
{/if}

<style>
  #map-detail {
    --sky: light-dark(#eaf4ff, #152c43);
    font-size: var(--text-base);
    line-height: 1.35;
  }
  #point-kind {
    margin-bottom: 3px;
    color: var(--muted);
    font-size: var(--text-xs);
    font-weight: 550;
  }
  #point-note {
    margin: 16px 0 11px;
    color: var(--ink);
    font-size: var(--text-xl);
    line-height: 1.4;
    text-wrap: pretty;
  }
  #point-data {
    container-type: inline-size;
  }
  dl,
  dd {
    margin: 0;
  }
  dt,
  .day {
    color: var(--muted);
  }
  .fields div {
    display: flex;
    justify-content: space-between;
    align-items: baseline;
    gap: 6px;
    padding-block: 12px;
    border-bottom: 1px solid var(--line);
  }
  .fields dd {
    font-weight: 565;
    text-align: right;
  }
  .fields b {
    font-size: var(--text-lg);
    margin-left: 4px;
  }
  .fields .day {
    font-size: var(--text-sm);
  }
  .interval {
    display: grid;
    grid-template-columns: 24% minmax(0, 1fr) 24%;
    align-items: start;
    padding-block: 18px;
    border-bottom: 1px solid var(--line);
  }
  .interval > div:last-child {
    text-align: right;
  }
  .interval dt,
  .interval .day {
    font-size: var(--text-xs);
    line-height: 1.3;
  }
  .interval dt {
    font-weight: 520;
    white-space: nowrap;
    margin-bottom: 4px;
  }
  .interval b,
  .interval .day {
    display: block;
  }
  .interval > div:not(.gap) b {
    white-space: nowrap;
  }
  .interval .day {
    margin-top: 4px;
  }
  #point-data b {
    font-weight: 650;
    letter-spacing: -0.03em;
  }
  .interval dd {
    font-size: var(--text-xl);
    line-height: 1.2;
  }
  .gap {
    --tone: var(--green);
    text-align: center;
    padding-inline: 4px;
  }
  .gap.plan {
    --tone: var(--blue);
  }
  .gap.tight {
    --tone: var(--orange);
  }
  .gap.late {
    --tone: light-dark(#ffae54, #ffaf68);
  }
  .gap dd {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 5px;
    min-height: 1.2em;
    color: var(--tone);
  }
  .gap b {
    font-size: var(--text-sm);
  }
  .gap.late b {
    background: var(--tone);
    color: #381b00;
    border-radius: 14px;
    padding: 2px 7px;
  }
  .gap dd::before,
  .gap dd::after {
    content: '';
    flex: 1;
    height: 10px;
    background: repeating-linear-gradient(
        90deg,
        var(--tone) 0 2px,
        transparent 2px 6px
      )
      center / 100% 2px no-repeat;
    opacity: 0.65;
  }
  .gap dd::before {
    border-left: 2px solid;
  }
  .gap dd::after {
    border-right: 2px solid;
  }
  @container (max-width: 17rem) {
    .interval {
      grid-template-columns: 1fr 1fr;
      row-gap: 12px;
    }
    .gap {
      grid-area: 2 / 1 / 3 / -1;
    }
    .interval dt {
      white-space: normal;
    }
  }
  #point-title {
    font-weight: 670;
    line-height: 1.15;
  }
  #map-detail header:has(.long-name) {
    position: relative;
    top: auto;
  }
  svg {
    width: 21px;
    height: 21px;
    fill: none;
    stroke: currentColor;
    stroke-width: 2;
    stroke-linecap: round;
    stroke-linejoin: round;
  }
  header > div {
    min-width: 0;
    margin-right: auto;
  }
  header svg {
    width: 20px;
  }
  .maps {
    color: var(--blue);
    background: var(--sky);
  }
  .break-field,
  .break-field span,
  .undo,
  .map-link {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .break-field,
  .undo,
  .map-link {
    justify-content: space-between;
  }
  .break-row {
    display: flex;
    width: 100%;
    min-height: 54px;
    margin-top: 12px;
    padding: 5px 0;
    border-radius: 14px;
  }
  .break-field {
    flex: 1;
    min-width: 0;
    font-weight: 400;
    line-height: 1.15;
    color: var(--muted);
    text-align: left;
  }
  .break-row.planned {
    padding-inline: 12px 5px;
    color: light-dark(#005ac2, #91caff);
    --stripe: light-dark(#d8eaff, #1b3a5a);
    background:
      repeating-linear-gradient(
        -50deg,
        var(--stripe) 0 2px,
        transparent 2px 9px
      ),
      var(--sky);
  }
  .planned .break-field {
    color: inherit;
    font-weight: 550;
    align-items: stretch;
  }
  .break-field .break-action {
    justify-content: center;
    min-width: 108px;
    padding-inline: 15px;
    gap: 7px;
  }
  .split .break-action {
    border-radius: 999px 0 0 999px;
  }
  .planned .break-action {
    min-width: 0;
    padding-inline: 14px 10px;
    gap: 5px;
  }
  .waypoint-alarm {
    position: relative;
    flex: 0 0 48px;
    display: grid;
    place-items: center;
    padding-right: 3px;
    border-radius: 0 999px 999px 0;
  }
  .waypoint-alarm::before {
    content: '';
    position: absolute;
    left: 0;
    inset-block: 10px;
    width: 1px;
    background: rgb(255 255 255 / 45%);
  }
  .break-action svg {
    width: 16px;
    height: 16px;
  }
  .leave {
    padding: 10px 0 2px;
    text-align: center;
    font-size: var(--text-base);
    text-wrap: balance;
    line-height: 1.3;
    color: var(--muted);
  }
  .leave b {
    display: inline-block;
    color: var(--ink);
    font-weight: 565;
  }
  .alarm-request {
    color: var(--muted);
    margin-top: 8px;
    text-align: center;
  }
  .undo {
    background: var(--wash);
    padding-inline: 13px;
    border-radius: 12px;
    margin-top: 8px;
  }
  .undo button {
    color: var(--blue);
  }
  .map-link {
    width: 100%;
    min-height: 44px;
    padding: 0 12px;
    border-radius: 11px;
    border-top: 1px solid var(--line);
    font-size: var(--text-base);
    font-weight: 560;
    line-height: 1.15;
    gap: 11px;
  }
  .map-link {
    justify-content: flex-start;
    text-decoration: none;
    color: var(--ink);
  }
  .map-link:focus-visible {
    outline-offset: -3px;
    border-radius: 10px;
  }
  .map-link:first-child {
    border-top: 0;
  }
  .map-link svg:last-child {
    margin-left: auto;
  }
  @media (max-width: 369px) {
    .planned .break-field > span:first-child svg {
      display: none;
    }
    .planned .break-action {
      padding-inline: 10px 7px;
      gap: 4px;
    }
    .waypoint-alarm {
      flex-basis: 44px;
    }
  }
  @media (max-width: 335px) {
    .break-field {
      gap: 4px;
    }
    .break-row.planned {
      padding-inline: 7px 4px;
    }
    .break-field .break-action {
      min-width: 90px;
      padding-inline: 9px;
      gap: 4px;
    }
  }
</style>
