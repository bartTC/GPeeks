<!--
@component
The planned break of a waypoint on the timeline, with its departure time. A
tap opens the alarm sheet for the break.
-->
<script lang="ts">
  import { timeline, type WaypointRow } from '../state/timeline.svelte.ts';
  let { row }: { row: WaypointRow } = $props();
</script>

<div class={['break-row axis-row', { elapsed: row.index < timeline.index }]}>
  <div
    class="flex flex-wrap items-center justify-between gap-[3px] rounded-[11px] px-[11px] text-[14px] font-[630] text-accent"
  >
    <button
      type="button"
      aria-haspopup="dialog"
      onclick={row.alarm}
      aria-label={'Set alarm for ' + row.name + ' · ' + row.stop}
    >
      <span>Break · {row.stop}</span>
    </button>
    <small>{row.departure}</small>
  </div>
</div>

<style>
  .break-row {
    padding: 4px 8px 4px calc(var(--text-start) - 11px);
  }
  .break-row div {
    --stripe: color-mix(in srgb, currentColor 7%, transparent);
    background:
      repeating-linear-gradient(130deg, transparent 0 6px, var(--stripe) 6px 8px),
      color-mix(in srgb, currentColor 7%, var(--paper));
  }
  .break-row.elapsed div {
    color: var(--muted);
  }
  .break-row span:before {
    content: 'Ⅱ';
    font-weight: 800;
    margin-right: 7px;
  }
  :global(#leg-focus) > .break-row:first-child {
    padding: 0;
  }
  :global(#leg-focus) > .break-row:first-child div {
    padding-left: var(--text-start);
    border-radius: 0 24px 0 0;
    min-height: 44px;
  }
  :global(#leg-focus) > .break-row:first-child:before {
    background: var(--line);
  }
  @media (max-width: 370px) {
    .break-row div {
      font-size: 13px;
      padding-inline: 7px;
    }
  }
  :global(#passed) > .break-row:first-child {
    padding-top: 28px;
  }
  .break-row button {
    color: inherit;
    font-weight: 650;
    touch-action: pan-y pinch-zoom;
  }
</style>
