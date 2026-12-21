<script lang="ts">
  import { waypointPath } from './map-symbols.js';
  import { timeline, type WaypointRow } from './timeline.svelte.ts';

  let { row }: { row: WaypointRow } = $props();
  const target = $derived(row.index === timeline.index);
  const previous = $derived(row.index === timeline.index - 1);
</script>

{#if row.stop && !(target && timeline.resting)}
  <div class={['break-row', { elapsed: row.index < timeline.index }]}>
    <div>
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
{/if}
<div class={['waypoint', row.endpoint, { endpoint: row.endpoint, target, previous }]}>
  <button class="waypoint-pin" type="button" aria-haspopup="dialog" aria-label={row.name} onclick={row.inspect}>
    <span>
      {#if row.reached}✓{:else if row.endpoint}{row.endpoint === 'start' ? '●' : '⚑'}{:else}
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
  <div class="eyebrow">{row.label}</div>
  <strong>{row.name}</strong>
  <small class="timing">{row.arrival}</small>
  <small class="deadline">{row.deadline}</small>
  <small class={['margin', row.urgency]}>{row.buffer}</small>
  <div class="note">{row.note}</div>
</div>
