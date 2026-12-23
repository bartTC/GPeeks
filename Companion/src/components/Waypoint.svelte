<!--
@component
One waypoint row of the timeline: its pin, label, name, note, arrival, cut-off
and margin, with its planned break on the right.
-->
<script lang="ts">
  import Break from './Break.svelte';
  import { waypointPath } from '../lib/map-symbols.ts';
  import { timeline, type WaypointRow } from '../state/timeline.svelte.ts';

  let { row }: { row: WaypointRow } = $props();
  const target = $derived(row.index === timeline.index);
  const previous = $derived(row.index === timeline.index - 1);
  const late = $derived(row.urgency === 'late');
  let clipped = $state(false);

  /** Wrapping depends on the available width, not the length of the note. */
  function watchNote(text: HTMLElement) {
    const resize = new ResizeObserver(() => {
      clipped = text.scrollHeight > text.clientHeight;
    });
    resize.observe(text);
    return () => resize.disconnect();
  }
  const times = $derived(
    [
      { label: row.arrivalLabel, value: row.arrival, kind: 'timing' },
      { label: 'Cut-off', value: row.deadline, kind: 'deadline' },
      { label: late ? 'Late' : 'Margin', value: row.buffer, kind: 'margin' }
    ].filter((field) => field.value)
  );
  const inlineTimes = $derived(!row.note && (!target || times.length === 1));
  const arrivalText = $derived(
    row.arrivalLabel === 'From start'
      ? row.arrival + ' from start'
      : [row.arrivalLabel, row.arrival].filter(Boolean).join(' ')
  );
</script>

{#snippet waypointTimes()}
  {#if !target}
    <small class="timing">{
      [row.ago, arrivalText].filter(Boolean).join(' · ')
    }</small>
    {#if row.deadline}<small class="deadline">Cut-off {row.deadline}</small>
    {:else if row.invalidCutoff}<small class="deadline"
        >Invalid cut-off</small
      >{/if}
    {#if row.buffer}<small class={['margin', row.urgency]}
        >{row.buffer} {late ? 'late' : 'margin'}</small
      >{/if}
  {:else if times.length}
    <dl
      class={['times', { single: times.length === 1, two: times.length === 2 }]}
    >
      {#each times as field}
        <div>
          <dt>{field.label}</dt>
          <dd class={[field.kind, field.kind === 'margin' && row.urgency]}>{
            field.value
          }</dd>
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
      {#if target && row.reached && !row.endpoint}
        <button
          type="button"
          class="reached-name"
          aria-haspopup="dialog"
          onclick={row.inspect}
          ><strong>{row.name}</strong></button
        >
      {:else}
        <strong>{row.name}</strong>
      {/if}
      {#if inlineTimes}{@render waypointTimes()}{/if}
    </div>
    {#if row.stop}<Break {row} />{/if}
  </div>
  {#if row.note}
    <div class="note-preview">
      <div class="note" {@attach watchNote}>{row.note}</div>
      {#if clipped}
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
  {#if target && row.invalidCutoff}<small class="invalid"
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
    font-size: 18px;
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
    font-size: 22px;
  }
  /* The rider covers the pin on arrival. Keep the name available for edits. */
  .reached-name {
    display: block;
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
    font-size: 12px;
  }
  .target strong {
    display: block;
    font-size: var(--waypoint-title-size);
    line-height: 1.25;
    letter-spacing: -0.035em;
  }
  .times {
    display: grid;
    grid-template-columns: 1fr 1.1fr 1.1fr;
    margin: 12px 0 0;
  }
  .times.two {
    grid-template-columns: 1fr 1fr;
  }
  .times > div + div {
    border-left: 1px solid color-mix(in srgb, var(--blue) 22%, var(--tint));
    padding-left: clamp(5px, 2.8vw, 15px);
  }
  dt {
    font-size: 13px;
    font-weight: 500;
    line-height: 1.2;
    color: var(--muted);
  }
  dd {
    margin: 3px 0 0;
    font-size: 15px;
    font-weight: 630;
    line-height: 1.35;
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
  .single dt {
    font-size: 14px;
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
  small.margin {
    font-weight: 580;
  }
  :global(#timeline-track) .margin {
    color: var(--green);
  }
  :global(#timeline-track) .tight {
    color: var(--orange);
  }
  :global(#timeline-track) .late {
    width: fit-content;
    margin-top: 3px;
    padding: 1px 7px;
    border-radius: 14px;
    background: light-dark(#ffae54, #ffaf68);
    color: #381b00;
  }
  :global(#timeline-track) .times .late {
    padding: 0 5px;
    margin-left: -3px;
  }
  .note-preview {
    position: relative;
    margin-top: 7px;
  }
  .note-preview + .times,
  .note-preview + .timing {
    margin-top: 12px;
  }
  .note {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    padding-right: 26px;
    font-size: 17px;
    font-weight: 410;
    line-height: 1.32;
    letter-spacing: -0.018em;
    color: var(--muted);
    white-space: pre-line;
  }
  .target .note {
    font-size: var(--waypoint-title-size);
    color: light-dark(#144b83, #b5d7f8);
  }
  .read-note {
    position: absolute;
    inset: 50% 0 auto;
    transform: translateY(-50%);
    height: 100%;
    display: flex;
    align-items: center;
    justify-content: flex-end;
    color: var(--blue);
    touch-action: pan-y pinch-zoom;
  }
  @media (max-width: 405px) {
    dt {
      font-size: 12px;
    }
    dd {
      font-size: 14px;
    }
    .times > div + div {
      padding-left: 7px;
    }
  }
  @media (max-width: 360px) {
    .times {
      grid-template-columns: 1fr 1fr 1.2fr;
    }
    .times > div + div {
      padding-left: 5px;
    }
    dd {
      font-size: 13px;
    }
    :global(#timeline-track) .times .late {
      padding-inline: 3px;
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
  /* The next title starts 2px below the top of its line box. Count that
     inset and the next row's padding towards the visible gap. */
  :global(#upcoming) .waypoint,
  :global(#passed) .waypoint:not(.start) {
    --waypoint-gap: 32px;
    min-height: 69px;
    padding-bottom: calc(var(--waypoint-gap) - var(--row-padding) - 2px);
  }
  :global(#upcoming) .waypoint:last-child {
    padding-bottom: var(--waypoint-gap);
  }
  :global(#leg-focus) .previous {
    min-height: 64px;
    padding-bottom: 8px;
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
  :global(#leg-focus.off) .waypoint-pin span {
    background: var(--muted);
  }
  @media (prefers-reduced-motion: reduce) {
    :global(#leg-focus) .waypoint-pin span {
      transition: none;
    }
  }
</style>
