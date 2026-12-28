<!--
@component
Edit one sheet in place. The draft stays independent of clock ticks and GPS updates.
-->
<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import { clock } from '#ride-runtime';
  import { currentPosition } from '../state/location.svelte.ts';
  import { applyEdits, ride } from '../state/ride.svelte.ts';
  import type { Waypoint } from '../lib/types.ts';
  import { routeFinish } from '../lib/route-rows.ts';
  import { waypointKinds } from '../lib/waypoints.ts';
  import { shortDuration, timelineClock } from '../lib/time.ts';
  import { wallTime, type WaypointEdit } from '../lib/edits.ts';
  import EditTime from './EditTime.svelte';

  let {
    point,
    arrival,
    close
  }: { point?: Waypoint; arrival?: number | null; close: () => void } =
    $props();
  const session = untrack(() => ride.currentSession!);
  const route = session.ride;
  const start = untrack(() => point?.id === 'start');
  const finish = untrack(() => point?.id === 'finish');
  const waypoint = untrack(() =>
    finish ? routeFinish(route).destination : start ? null : point
  );
  const id = typeof waypoint?.id === 'number' ? waypoint.id : null;
  const edits = untrack(() => ride.edits);
  const previous = id != null ? edits.waypoints?.[id] : undefined;
  const heading = untrack(() => !point)
    ? 'Edit ' + session.activity.toLowerCase() + ' notes'
    : start
      ? 'Edit start'
      : finish
        ? 'Edit finish'
        : 'Edit waypoint';
  const plan = route.settings;
  const original = untrack(() => (start ? plan?.start : point?.cutoff));
  const reference = plan?.start || original;
  const invalid = untrack(() =>
    start ? plan?.unreadableStart : point?.unreadableCutoff
  );
  const suggested = untrack(
    () => arrival ?? (plan?.start ? Date.parse(plan.start) / 1000 : clock.now())
  );
  let name = $state(waypoint?.name ?? '');
  let kind = $state(waypoint?.kind ?? 'other');
  let note = $state(waypoint ? (waypoint.note ?? '') : route.notes);
  let stamp = $state<string | null | undefined>(original);
  let saving = $state(false);
  let error = $state('');
  let form: HTMLFormElement;
  const changed = untrack(() =>
    !point
      ? edits.notes !== undefined
      : start
        ? edits.start !== undefined
        : previous != null || (finish && edits.cutoff !== undefined)
  );
  const preview = $derived.by(() => {
    if (start) {
      if (!stamp || !session.plan) return '';
      const end = Date.parse(stamp) / 1000 + session.plan.finish.elapsed;
      return 'Planned arrival · ' + wallTime(end, stamp).replace('T', ' ');
    }
    if (!stamp || arrival == null) return '';
    const base =
      plan?.start && currentPosition?.state.distance == null
        ? Date.parse(plan.start) / 1000
        : clock.now();
    const time = timelineClock(
      plan?.start || stamp,
      base
    )(arrival).replace(' ', '');
    const delta = Math.round((Date.parse(stamp) / 1000 - arrival) / 60) * 60;
    const margin =
      delta === 0
        ? 'exactly at cut-off'
        : shortDuration(Math.abs(delta)) +
          (delta > 0 ? ' before cut-off' : ' after cut-off');
    return `Arrival ~${time}, ${margin}.`;
  });

  onMount(() => {
    const dialog = form.closest('dialog')!;
    dialog.scrollTop = 0;
    dialog.focus({ preventScroll: true });
    function cancel(event: Event) {
      event.preventDefault();
      if (!saving) close();
    }
    dialog.addEventListener('cancel', cancel);
    return () => dialog.removeEventListener('cancel', cancel);
  });

  async function submit(reset = false) {
    if (saving) return;
    const next = { ...edits };
    if (!point) {
      if (reset) delete next.notes;
      else {
        const notes = note.trim() ? note : '';
        if (notes === route.notes) return close();
        next.notes = notes;
      }
    }
    if (start || finish) {
      const key = start ? 'start' : 'cutoff';
      if (reset) delete next[key];
      else if (stamp !== original) next[key] = stamp;
    }
    if (waypoint && id != null) {
      const fields: WaypointEdit = {};
      if (!reset) {
        if (!name.trim()) {
          error = 'Enter a waypoint name.';
          return;
        }
        if (name.trim() !== waypoint.name) fields.name = name.trim();
        if (kind !== waypoint.kind) fields.kind = kind;
        if (note !== (waypoint.note ?? ''))
          fields.note = note.trim() ? note : null;
        // Clearing the finish also clears its imported fallback until Reset point.
        if (stamp !== original && (!finish || stamp === null))
          fields.cutoff = stamp;
      }
      if (reset || Object.keys(fields).length) {
        next.waypoints = { ...edits.waypoints };
        if (reset) delete next.waypoints[id];
        else next.waypoints[id] = { ...previous, ...fields };
      }
    }
    if (
      point &&
      !reset &&
      stamp === original &&
      next.waypoints === edits.waypoints
    )
      return close();
    saving = true;
    error = await applyEdits(session, next);
    saving = false;
    if (!error) close();
    else form.closest('dialog')?.scrollTo(0, 0);
  }
</script>

<form
  class="property-editor"
  bind:this={form}
  onsubmit={(e) => {
    e.preventDefault();
    void submit();
  }}
>
  <header>
    <button type="button" disabled={saving} class="cancel" onclick={close}
      >Cancel</button
    >
    <h2 id="editor-title">{heading}</h2>
    <button class="capsule" disabled={saving} type="submit">Apply</button>
  </header>
  <div class="sheet" inert={saving}>
    {#if error}<p role="alert">{error}</p>{/if}
    {#if !point}
      <strong>{route.filename}</strong>
      <textarea
        aria-label={session.activity + ' notes'}
        rows="8"
        bind:value={note}
        placeholder="Add notes"
      ></textarea>
    {:else}
      {#if waypoint}
        <label>Name<input type="text" required bind:value={name} /></label>
        <label
          >Type<select bind:value={kind}>
            {#each waypointKinds as type}
              <option value={type}>{
                type === 'other'
                  ? 'Waypoint'
                  : type[0].toUpperCase() + type.slice(1)
              }</option>
            {/each}
          </select></label
        >
        <label
          >Note<textarea
            rows="3"
            bind:value={note}
            placeholder="Add a note"
          ></textarea>
        </label>
      {/if}
      <EditTime
        label={start ? 'Start time' : finish ? 'Finish cut-off' : 'Cut-off'}
        {original}
        {invalid}
        {reference}
        {suggested}
        bind:value={stamp}
      />
      {#if preview}<p class="preview" aria-live="polite">{preview}</p>{/if}
    {/if}
    {#if changed}
      <button
        type="button"
        class="restore"
        disabled={saving}
        onclick={() => submit(true)}
        >{point ? 'Reset point' : 'Reset notes'}</button
      >
    {/if}
  </div>
</form>

<style>
  :global(.map-sheet):has(.property-editor) {
    max-height: calc(100dvh - 44px - env(safe-area-inset-top));
  }
  header {
    gap: 6px;
    padding-right: 1.25rem;
  }
  header button,
  .restore {
    font-size: var(--text-sm);
  }
  .cancel,
  .restore {
    color: var(--blue);
  }
  .restore {
    margin-top: 12px;
  }
  .capsule {
    padding-inline: 16px;
  }
  h2 {
    font-size: var(--text-base);
    text-align: center;
  }
  .sheet {
    padding-top: 16px;
  }
  .property-editor :global(:is(input, textarea, select)) {
    box-sizing: border-box;
    min-height: 44px;
    background: var(--wash);
    color: var(--ink);
    border: 1px solid color-mix(in srgb, var(--muted) 32%, transparent);
    border-radius: 11px;
    font: inherit;
    font-size: var(--text-base);
    font-weight: 475;
  }
  input,
  textarea,
  select {
    display: block;
    width: 100%;
    margin: 5px 0 14px;
    padding: 8px 11px;
  }
  select {
    height: 46px;
  }
  textarea {
    line-height: 1.4;
    resize: vertical;
  }
  strong + textarea {
    margin-top: 12px;
    font-size: var(--text-lg);
  }
  @media (max-height: 650px) {
    textarea[rows='3'] {
      height: 4.5rem;
    }
    input,
    textarea,
    select {
      margin-bottom: 9px;
    }
    .sheet {
      padding-top: 10px;
    }
  }
  label,
  .preview {
    display: block;
    font-weight: 550;
    color: var(--muted);
    font-size: var(--text-sm);
  }
  .preview {
    margin-top: 12px;
    line-height: 1.4;
    text-wrap: balance;
  }
  .sheet [role='alert'] {
    color: var(--destructive);
    margin-bottom: 12px;
  }
</style>
