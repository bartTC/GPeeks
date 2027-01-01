<!--
@component
One waypoint row of the timeline: its pin, label, name, note, arrival, cut-off
and margin, with its planned break on the right.
-->
<script lang="ts">
  import Break from './Break.svelte';
  import { waypointPath } from '../lib/map-symbols.ts';
  import { notePreview } from '../lib/notes.ts';
  import { timeline, type WaypointRow } from '../state/timeline.svelte.ts';

  let { row }: { row: WaypointRow } = $props();
  const target = $derived(row.index === timeline.index);
  const previous = $derived(row.index === timeline.index - 1);
  const upcoming = $derived(row.index > timeline.index);
  const passed = $derived(row.index < timeline.index);
  let clipped = $state(false);
  const preview = $derived(row.note && notePreview(row.note));

  /** Wrapping depends on the available width, not the length of the note. */
  function watchNote(text: HTMLElement) {
    const resize = new ResizeObserver(() => {
      // Safari 27.2 reports the clamped height as scrollHeight, so the full
      // height is read with the clamp lifted. Both are set back before the
      // observer checks sizes again, which keeps it from firing on itself.
      const shown = text.clientHeight;
      text.style.setProperty('-webkit-line-clamp', 'none');
      text.style.setProperty('line-clamp', 'none');
      clipped = text.scrollHeight > shown;
      text.style.removeProperty('-webkit-line-clamp');
      text.style.removeProperty('line-clamp');
    });
    resize.observe(text);
    return () => resize.disconnect();
  }
  const times = $derived(
    [
      { label: row.arrivalLabel, value: row.arrival, kind: 'timing' },
      { label: 'Cut-off', value: row.deadline, kind: 'deadline' },
      { label: 'Margin', value: row.buffer, kind: 'margin' }
    ].filter((field) => field.value)
  );
  const inlineTimes = $derived(
    !row.note && (passed || (target && times.length === 1))
  );
</script>

{#snippet waypointTimes()}
  {#if passed}
    {#if row.endpoint === 'start' && row.arrival}
      <small class="timing">{row.arrival}</small>
    {/if}
    {#if row.deadline}<small class="deadline">Cut-off {row.deadline}</small>
    {:else if row.invalidCutoff}<small class="deadline"
        >Invalid cut-off</small
      >{/if}
  {:else if times.length}
    <dl
      class={['times', { single: times.length === 1, two: times.length === 2 }]}
    >
      {#each times as field}
        <div>
          <dt>{field.label}</dt>
          <dd class={[field.kind, field.kind === 'margin' && row.urgency]}>
            {#each field.value.split(/(?= [+-]\d+$)/) as part, index}
              {#if index}<sup>{part}</sup>{:else}{part}{/if}
            {/each}
          </dd>
        </div>
      {/each}
    </dl>
  {/if}
{/snippet}

<div
  class={[
    'waypoint axis-row',
    row.endpoint,
    {
      endpoint: row.endpoint,
      target,
      upcoming,
      previous
    }
  ]}
  style:--glow={target ? timeline.glow : previous ? timeline.passedGlow : 0}
>
  <button
    class="waypoint-pin"
    type="button"
    aria-haspopup="dialog"
    aria-label={row.name}
    onclick={row.inspect}
  >
    <span>
      {#if row.reached}✓{:else if row.endpoint}{row.endpoint === 'start'
          ? '●'
          : '⚑'}{:else}
        <svg
          viewBox="0 0 24 24"
          width="20"
          height="20"
          fill="currentColor"
          fill-rule="evenodd"
          aria-hidden="true"
        >
          <path d={waypointPath(row.kind)} />
        </svg>
      {/if}
    </span>
  </button>
  <div class={{ split: !!row.stop }}>
    <div>
      <div class="eyebrow">{row.label}</div>
      {#if (target || previous) && !timeline.hiddenPin}
        <button
          type="button"
          class="reached-name"
          aria-label={'Details for ' + row.name}
          aria-haspopup="dialog"
          onclick={row.inspect}
          ><strong>{row.name}</strong></button
        >
      {:else}
        <strong>{row.name}</strong>
      {/if}
      {#if inlineTimes}{@render waypointTimes()}{/if}
    </div>
    {#if row.stop}<Break {row} {passed} compact={upcoming} />{/if}
  </div>
  {#if preview}
    <div class="note-preview">
      <div class="note" {@attach watchNote}>{preview.text}</div>
      {#if clipped || preview.interactive}
        <button
          type="button"
          class="read-note"
          aria-label={'Read note for ' + row.name}
          aria-haspopup="dialog"
          onclick={row.inspect}
        >
          <svg
            width="18"
            height="18"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            stroke-width="2.4"
            stroke-linecap="round"
            stroke-linejoin="round"
            aria-hidden="true"
          >
            <path d="m9 6 6 6-6 6" />
          </svg>
        </button>
      {/if}
    </div>
  {/if}
  {#if !inlineTimes}{@render waypointTimes()}{/if}
  {#if !passed && row.invalidCutoff}<small class="invalid"
      >Invalid cut-off</small
    >{/if}
</div>

<style>
  .waypoint {
    min-height: 79px;
    --row-padding: 15px;
    padding: var(--row-padding) 9px 14px var(--text-start);
  }
  .split {
    display: grid;
    grid-template-columns: minmax(0, 1fr) max-content;
    gap: 8px;
  }
  .waypoint.start {
    min-height: 66px;
  }
  /* Keep the start pin as a layout anchor while the rider marks the start. */
  :global(#leg-focus.at-start) .start .waypoint-pin {
    visibility: hidden;
  }
  .waypoint.finish {
    padding-top: calc(15px + var(--finish-inset));
  }
  /* The first title can share the top edge with the floating actions. */
  .waypoint.finish > div:first-of-type:not(.split) strong {
    display: block;
    padding-right: calc(2 * var(--action-size) + 14px - var(--gutter));
  }
  .waypoint.finish:has(.split) {
    --finish-inset: calc(var(--timeline-top) + var(--action-size) + 8px);
  }
  .waypoint.finish .waypoint-pin {
    top: calc(4px + var(--finish-inset));
  }
  .waypoint.finish:before {
    top: calc(26px + var(--finish-inset));
  }
  .waypoint.start:before {
    bottom: calc(100% - 26px);
  }
  :global(#leg-focus) .target:not(.finish):before {
    background: linear-gradient(var(--line) 26px, var(--rail) 26px);
  }
  :global(#leg-focus) .previous:not(.start):before {
    background: linear-gradient(var(--rail) 26px, var(--line) 26px);
  }
  .waypoint-pin {
    position: absolute;
    left: calc(var(--axis) - 22px);
    top: 4px;
    width: 44px;
    height: 44px;
    display: grid;
    place-items: center;
    z-index: 1;
    border-radius: 50%;
    touch-action: pan-y pinch-zoom;
  }
  .waypoint-pin span {
    display: grid;
    place-items: center;
    color: var(--paper);
    background: var(--muted);
    width: 29px;
    height: 29px;
    border-radius: 50%;
    font-size: var(--text-base);
    font-weight: 600;
  }
  .waypoint-pin svg {
    width: 1em;
    height: 1em;
  }
  /* Blue, turning gold by --glow (0 to 1) as the waypoint comes near. */
  :global(#leg-focus) .waypoint-pin span {
    --pin-top: color-mix(
      in srgb,
      var(--blue),
      light-dark(#f1b33c, #ffe39a) calc(var(--glow, 0) * 100%)
    );
    --pin-bottom: color-mix(
      in srgb,
      var(--blue),
      light-dark(#bd7105, #ffba37) calc(var(--glow, 0) * 100%)
    );
    background: linear-gradient(155deg, var(--pin-top), var(--pin-bottom));
    box-shadow:
      0 0 0 calc(var(--glow, 0) * 4px) light-dark(#fff2cb, #524327),
      0 0 calc(var(--glow, 0) * 18px) calc(var(--glow, 0) * 6px) #f9af3077;
    transition:
      --pin-top var(--pin-fade, 0.6s) ease,
      --pin-bottom var(--pin-fade, 0.6s) ease,
      box-shadow var(--pin-fade, 0.6s) ease;
  }
  .target .waypoint-pin span {
    width: 37px;
    height: 37px;
    font-size: var(--text-xl);
  }
  /* The arrow can cover either pin on the active leg. */
  .reached-name {
    display: inline-block;
    max-width: 100%;
    overflow-wrap: anywhere;
    text-align: left;
    min-height: 0;
    padding-block: 9px;
    margin-block: -9px;
    touch-action: pan-y pinch-zoom;
  }
  .waypoint strong {
    font-weight: 650;
  }
  .eyebrow {
    font-weight: 680;
    color: var(--blue);
    text-transform: uppercase;
    letter-spacing: 0.055em;
    font-size: var(--text-xs);
  }
  .target strong {
    display: block;
    font-size: var(--text-xl);
    line-height: 1.25;
    letter-spacing: -0.035em;
  }
  .times {
    container-type: inline-size;
    display: flex;
    flex-wrap: wrap;
    gap: 6px 13px;
    margin: 12px 0 0;
    overflow-x: clip;
  }
  /* A separator in the gap falls outside the table at the start of a line. */
  .times > div + div {
    position: relative;
  }
  .times > div + div::before {
    content: '';
    position: absolute;
    inset: 0 auto 0 -7px;
    border-left: 1px solid color-mix(in srgb, var(--blue) 22%, var(--tint));
  }
  .times > div:nth-child(3) {
    flex-grow: 1;
    display: flex;
    flex-wrap: wrap;
    align-items: baseline;
    row-gap: 3px;
  }
  /* Let the value determine whether the column fits. Beside the clocks
     the label takes its own line. After wrapping, the column fills the
     table, so reserve just "Margin" and a small gap. Allow a pixel for
     rounding when comparing the column with the table. */
  .times > div:nth-child(3) dt {
    width: 0;
    white-space: nowrap;
    flex-basis: 100%;
    flex-basis: max(3.75em, 100% * sign(100cqi - 100% - 1px));
  }
  .times > div:nth-child(3) dd {
    margin-top: 0;
  }
  dt {
    font-size: var(--text-xs);
    font-weight: 520;
    line-height: 1.3;
    color: var(--muted);
  }
  dd {
    margin: 3px 0 0;
    font-size: var(--text-lg);
    font-weight: 650;
    line-height: 1.4375rem;
    letter-spacing: -0.025em;
    text-wrap: balance;
  }
  .times.single {
    margin-top: 7px;
    display: block;
  }
  .single > div {
    display: flex;
    align-items: baseline;
    flex-wrap: wrap;
    gap: 3px 6px;
  }
  .single dd {
    margin: 0;
  }
  :global(#timeline-track) .invalid {
    margin-top: 9px;
    color: var(--orange);
    font-weight: 570;
  }
  .invalid::before {
    content: '⚠︎ ';
  }
  dd.deadline {
    font-size: var(--text-base);
    font-weight: 590;
  }
  .margin {
    font-size: var(--text-sm);
    font-weight: 660;
    color: var(--green);
  }
  .tight {
    color: var(--orange);
  }
  .late {
    color: var(--destructive);
  }
  sup {
    font-size: var(--text-xs);
    line-height: 0;
  }
  .note-preview {
    position: relative;
    margin-top: 7px;
  }
  .note-preview + .times,
  .note-preview + .deadline {
    margin-top: 12px;
  }
  .note {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    padding-right: 26px;
    font-size: var(--text-base);
    font-weight: 410;
    line-height: 1.32;
    letter-spacing: -0.018em;
    color: var(--muted);
    white-space: pre-line;
  }
  .target .note {
    font-size: var(--text-xl);
    color: light-dark(#144b83, #b5d7f8);
  }
  .read-note {
    position: absolute;
    inset: 50% 0 auto;
    transform: translateY(-50%);
    height: 100%;
    min-height: 44px;
    display: flex;
    align-items: center;
    justify-content: flex-end;
    color: var(--blue);
    touch-action: pan-y pinch-zoom;
  }
  .upcoming strong {
    line-height: 1.375;
    font-weight: 670;
  }
  .upcoming .times {
    margin-top: 9px;
  }
  .upcoming .times.single {
    margin-top: 6px;
  }
  .upcoming .times > div + div::before {
    border-color: color-mix(in srgb, var(--muted) 32%, transparent);
  }
  .upcoming dd {
    white-space: nowrap;
  }
  .upcoming .split {
    align-items: center;
    padding-bottom: 7px;
  }
  /* Keep the clocks side by side and give the margin a full line. */
  @media (max-width: 370px) {
    .times:not(.single, .two) {
      display: grid;
      grid-template-columns: 1fr 1fr;
      row-gap: 7px;
    }
    .times > div:nth-child(3) {
      grid-column: 1 / -1;
    }
  }
  @media (max-height: 740px) {
    .waypoint {
      --row-padding: 10px;
      padding-block: var(--row-padding);
    }
    .waypoint.finish {
      padding-top: calc(10px + var(--finish-inset));
    }
  }
  /* Count the next row's padding towards the visible gap. */
  :global(#upcoming) .waypoint,
  :global(#passed) .waypoint:not(.start) {
    --waypoint-gap: 32px;
    min-height: 69px;
    padding-bottom: calc(var(--waypoint-gap) - var(--row-padding));
  }
  :global(#upcoming) .waypoint:last-child {
    padding-bottom: var(--waypoint-gap);
  }
  :global(#leg-focus) .previous {
    min-height: 64px;
    padding-bottom: 8px;
  }
  /* Without a start time the text alone is shorter than the rider pin. */
  :global(#leg-focus) .previous.start {
    min-height: calc(64px + var(--timeline-bottom));
  }
  :global(#passed) > .waypoint:first-child {
    padding-top: 50px;
  }
  :global(#passed) > .waypoint:first-child .waypoint-pin {
    top: 40px;
  }
  :global(#passed) > .waypoint.start:first-child:before {
    bottom: calc(100% - 62px);
  }
  :global(#ride-timeline) .waypoint.start {
    padding-bottom: calc(8px + var(--timeline-bottom));
  }
  :global(#leg-focus.off) .waypoint-pin span {
    background: var(--muted);
  }
  @media (prefers-reduced-motion: reduce) {
    :global(#leg-focus) .waypoint-pin span {
      transition: none;
    }
  }
</style>
