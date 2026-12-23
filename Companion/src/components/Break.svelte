<!--
@component
A waypoint's planned break. Tap the striped area to open the waypoint details.
-->
<script lang="ts">
  import type { WaypointRow } from '../state/timeline.svelte.ts';
  let {
    row,
    passed,
    compact
  }: { row: WaypointRow; passed: boolean; compact: boolean } = $props();
</script>

<button
  class={['break-plan', { passed, compact }]}
  type="button"
  aria-haspopup="dialog"
  aria-label={'Planned break for ' + row.name + ' · ' + row.stop}
  onclick={row.inspect}
>
  {#if !compact}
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
  {/if}
  <span class="duration">{row.stop} break</span>
  {#if row.departure}<span class="departure">{row.departure}</span>{/if}
</button>

<style>
  .break-plan {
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
    padding-bottom: 9px;
    gap: 0;
    border-radius: 0 24px 0 15px;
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
    font-size: 16px;
    line-height: 22px;
  }
  .compact {
    position: relative;
    min-height: 0;
    align-self: center;
    margin-block: -7px;
  }
  /* Extend the 36px stripe's tap area to 44px without moving the title. */
  .compact::after {
    content: '';
    position: absolute;
    inset: -4px 0;
  }
  .compact .duration {
    font-size: 0.875rem;
    line-height: 1.125rem;
    letter-spacing: -0.014em;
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
  }
  @media (max-width: 350px) {
    .break-plan {
      padding-inline: 7px;
    }
    .duration,
    :global(.target) .duration {
      font-size: 14px;
    }
    .compact .duration {
      font-size: 0.8125rem;
    }
    .departure {
      font-size: 12px;
    }
  }
</style>
