<!--
@component
A waypoint's planned break. Tap the striped area to open the waypoint details.
-->
<script lang="ts">
  import { timeline, type WaypointRow } from '../state/timeline.svelte.ts';
  let { row }: { row: WaypointRow } = $props();
  const passed = $derived(row.index < timeline.index);
</script>

<button
  class={['break-plan', { passed }]}
  type="button"
  aria-haspopup="dialog"
  aria-label={'Planned break for ' + row.name + ' · ' + row.stop}
  onclick={row.inspect}
>
  <span class="planned">
    <svg
      width="14"
      height="14"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="2.2"
      stroke-linecap="round"
      aria-hidden="true"
    >
      <circle cx="12" cy="12" r="9" />
      <path d="M12 7v5l3 2" />
    </svg>
    Planned
  </span>
  <span class="duration">{row.stop} break</span>
  {#if row.departure}<span class="departure">{row.departure}</span>{/if}
</button>

<style>
  .break-plan {
    --stripe: color-mix(in srgb, var(--blue) 9%, transparent);
    background:
      var(--hatching), color-mix(in srgb, var(--blue) 5%, var(--tint));
    color: color-mix(in srgb, var(--blue) 45%, var(--ink));
    display: grid;
    justify-items: end;
    gap: 2px;
    align-self: start;
    margin-right: -9px;
    padding: 9px 14px;
    border-radius: 12px;
    font-size: 13px;
    white-space: nowrap;
    touch-action: pan-y pinch-zoom;
  }
  :global(.previous) .break-plan {
    border-radius: 12px 0 0 12px;
  }
  :global(.target) .break-plan {
    margin-top: calc(-1 * var(--row-padding));
    padding-top: var(--row-padding);
    padding-bottom: 12px;
    border-radius: 0 24px 0 15px;
    font-size: 14px;
  }
  .planned {
    display: flex;
    align-items: center;
    gap: 5px;
    font-size: 11px;
    font-weight: 680;
    line-height: 17px;
    text-transform: uppercase;
    letter-spacing: 0.055em;
  }
  .duration {
    font-size: 15px;
    font-weight: 620;
    letter-spacing: -0.025em;
  }
  :global(.target) .duration {
    font-size: 18px;
    line-height: 1.45;
  }
  :global(.target) .departure {
    margin-top: 4px;
  }
  .passed {
    --stripe: color-mix(in srgb, var(--muted) 9%, transparent);
    background:
      var(--hatching), color-mix(in srgb, var(--muted) 4%, transparent);
    color: var(--muted);
    padding-block: 5px;
  }
  @media (max-width: 390px) {
    .break-plan {
      padding-inline: 9px;
    }
    :global(.target) .duration {
      font-size: 16px;
    }
    .departure {
      font-size: 13px;
    }
  }
  @media (max-width: 350px) {
    .break-plan {
      padding-inline: 7px;
    }
    .duration,
    :global(.target) .duration {
      font-size: 14px;
    }
    .departure {
      font-size: 12px;
    }
  }
</style>
