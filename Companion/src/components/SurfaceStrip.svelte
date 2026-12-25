<!--
@component
Saved surface under the overview profile, on the same distance axis.
Leave gaps in the data and the travelled part of the route blank.
-->
<script lang="ts">
  import { surfaceBands, surfaceAhead, type Surface } from '../lib/surface.ts';
  import { settings } from '../state/settings.svelte.ts';

  let {
    surface,
    distance,
    covered
  }: {
    surface: Surface[];
    distance: number;
    covered: number;
  } = $props();

  const bands = $derived(surfaceBands(surface, distance));
  // Draw one path per kind. Only the clipping edge moves with each fix.
  const paths = $derived(
    [...bands].map(([kind, ranges]) => ({
      kind,
      path: ranges
        .map(
          ({ from, to }) =>
            `M${(320 * from) / distance} 4H${(320 * to) / distance}`
        )
        .join('')
    }))
  );
  const ahead = $derived(surfaceAhead(bands, covered, distance));
  const legend = $derived(ahead.filter((item) => item.showInLegend));
  function name(kind: Surface) {
    return kind[0].toUpperCase() + kind.slice(1);
  }
  const description = $derived(
    ahead
      .map(
        ({ kind, metres }, i) =>
          (i ? kind : name(kind)) + ' ' + settings.units.distanceText(metres)
      )
      .join(', ')
  );
</script>

{#snippet mark(kind: Surface, path: string)}
  <path
    data-surface={kind}
    d={path}
    stroke-width="8"
    stroke={kind === 'asphalt' ? 'currentColor' : 'url(#surface-' + kind + ')'}
  />
{/snippet}

{#if ahead.some((item) => item.kind !== 'unknown')}
  <svg
    class="surface"
    viewBox="0 0 320 8"
    preserveAspectRatio="none"
    role="img"
    aria-label={'Route surface ahead. ' + description}
    style:--covered={(100 * covered) / distance + '%'}
  >
    <defs>
      <pattern
        id="surface-compacted"
        width="4"
        height="4"
        patternUnits="userSpaceOnUse"
      >
        <path d="M0 2H4" stroke="currentColor" />
      </pattern>
      <pattern
        id="surface-gravel"
        width="4"
        height="4"
        patternUnits="userSpaceOnUse"
      >
        <circle cx="2" cy="2" r="1.25" fill="currentColor" />
      </pattern>
      <pattern
        id="surface-cobbles"
        width="8"
        height="8"
        patternUnits="userSpaceOnUse"
      >
        <path d="M0 2H7M0 6H3M4 6H8" stroke="currentColor" stroke-width="3" />
      </pattern>
      <pattern
        id="surface-dirt"
        width="5"
        height="5"
        patternUnits="userSpaceOnUse"
      >
        <path
          d="M-1 1L1 -1M0 5L5 0M4 6L6 4"
          stroke="currentColor"
          stroke-width="2"
        />
      </pattern>
    </defs>
    {#each paths as { kind, path } (kind)}
      {#if kind !== 'unknown'}{@render mark(kind, path)}{/if}
    {/each}
  </svg>
  {#if legend.length}
    <div class="surface-legend" aria-hidden="true">
      {#each legend as { kind } (kind)}
        <span
          ><svg width="10" height="8">{@render mark(kind, 'M0 4H10')}</svg
          >{name(kind)}</span
        >
      {/each}
    </div>
  {/if}
{/if}

<style>
  .surface {
    width: 100%;
    height: 8px;
    margin-top: 4px;
    color: var(--muted);
    clip-path: inset(0 0 0 var(--covered));
  }
  .surface-legend {
    text-align: right;
    text-wrap: balance;
    margin: 6px 0 -5px;
    font-size: var(--text-xs);
    color: var(--muted);
    line-height: 1.35;
  }
  span {
    display: inline-flex;
    align-items: center;
    gap: 3px;
  }
  span + span {
    margin-left: 8px;
  }
  [data-surface='asphalt'] {
    opacity: 0.35;
  }
</style>
