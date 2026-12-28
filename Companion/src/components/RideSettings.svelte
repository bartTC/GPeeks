<!--
@component
Read-only settings behind the forecast, with the current average and the
defaults applied to missing GPX values.
-->
<script lang="ts">
  import { routeFinish } from '../lib/route-rows.ts';
  import { defaults } from '../lib/cycling.ts';
  import { footDefaults, onFoot } from '../lib/foot.ts';
  import type { RideSession } from '../lib/forecast.ts';
  import { timelineClock } from '../lib/time.ts';
  import { settings } from '../state/settings.svelte.ts';

  let { session }: { session: RideSession } = $props();
  const units = $derived(settings.units);
  const plan = $derived(session.ride.settings);
  const finish = $derived(routeFinish(session.ride).finish);
  const sport = $derived(plan?.sport);
  const measure = $derived(sport === 'running' ? 'pace' : 'speed');
  function clock(stamp?: string | null, unreadable?: string | null) {
    if (!stamp) return unreadable ? 'Invalid' : 'None';
    const start = plan?.start;
    const time = timelineClock(start, Date.parse(start ?? stamp) / 1000);
    return time(Date.parse(stamp) / 1000);
  }
</script>

{#snippet field(label: string, value: string)}
  <div><dt>{label}</dt><dd>{value}</dd></div>
{/snippet}

<details>
  <summary
    >{session.activity} settings
    <svg
      width="16"
      height="16"
      viewBox="0 0 16 16"
      stroke="currentColor"
      stroke-width="1.8"
      fill="none"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
    >
      <path d="M3 6l5 5 5-5" />
    </svg>
  </summary>
  <dl>
    {@render field(
      'Average ' + measure,
      session.speed ? units.speedText(session.speed, sport) : '–'
    )}
    {#if plan}
      {#if onFoot(sport)}
        {const base = $derived(footDefaults(sport))}
        {@render field(
          'Flat ' + measure,
          units.speedText(plan.flatSpeed ?? base.flatSpeed, sport)
        )}
        {@render field(
          'Maximum ascent',
          units.short(plan.climbRate ?? base.climbRate) + '/h'
        )}
      {:else}
        {#if plan.bike}{@render field(
            'Bike',
            plan.bike[0].toUpperCase() + plan.bike.slice(1)
          )}{/if}
        {#if plan.mass}{@render field('Total weight', plan.mass + ' kg')}{/if}
        {#if plan.power}{@render field('Power', plan.power + ' W')}{/if}
        {@render field(
          'Downhill limit',
          units.speedText(plan.maxSpeed ?? defaults.maxSpeed)
        )}
      {/if}
      {@render field(
        'Fatigue',
        (plan.fatigue ?? defaults.fatigue) + '% per hour'
      )}
      {@render field(
        'Speed correction',
        units.speedText(plan.offset ?? defaults.offset)
      )}
      {@render field(
        'Stopped time per hour',
        (plan.pauseMinutes ?? defaults.pauseMinutes) + ' min/h'
      )}
      {@render field('Planned start', clock(plan.start, plan.unreadableStart))}
      {@render field(
        'Finish cut-off',
        clock(finish.cutoff, finish.unreadableCutoff)
      )}
    {/if}
  </dl>
</details>

<style>
  details {
    border-top: 1px solid var(--line);
    font-size: var(--text-sm);
  }
  summary,
  dl div {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
  }
  summary {
    cursor: pointer;
    color: var(--muted);
    font-weight: 600;
    min-height: 48px;
    list-style: none;
  }
  summary::-webkit-details-marker {
    display: none;
  }
  details[open] svg {
    transform: rotate(180deg);
  }
  dl {
    margin: 0 0 12px;
  }
  dl div {
    padding-block: 7px;
  }
  dt {
    color: var(--muted);
  }
  dd {
    margin: 0;
    font-weight: 600;
    text-align: right;
  }
</style>
