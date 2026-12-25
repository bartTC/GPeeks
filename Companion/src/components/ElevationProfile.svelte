<!--
@component
The dashboard and overview share one profile with a line for each track
segment. Omit it when the file has no usable elevations.
-->
<script lang="ts">
  import type { Ride } from '../lib/types.ts';
  import SurfaceStrip from './SurfaceStrip.svelte';
  let { ride, covered }: { ride: Ride; covered?: number } = $props();

  // Sample by distance, keeping the drawing bounded even for large GPX files.
  const paths = $derived.by(() => {
    const range = (ride.maxElevation ?? 0) - (ride.minElevation ?? 0);
    const strokes = [],
      areas = [];
    const samples: { x: number; y: number; first: boolean }[] = [];
    if (ride.hasElevation && ride.totalDistance > 0) {
      for (const segment of ride.segments) {
        let first, last;
        const path = [];
        for (const point of segment) {
          if (point.elevation === null) continue;
          const x = Math.round((point.distance / ride.totalDistance) * 640) / 2;
          if (x === last) continue;
          const y = range
            ? 64 - (58 * (point.elevation - ride.minElevation!)) / range
            : 35;
          samples.push({ x, y, first: first === undefined });
          first ??= x;
          last = x;
          path.push(x + ' ' + y.toFixed(1));
        }
        if (path.length < 2) continue;
        const stroke = 'M' + path.join('L');
        strokes.push(stroke);
        areas.push(stroke + 'V70H' + first + 'Z');
      }
    }
    return { samples, area: areas.join(''), line: strokes.join('') };
  });

  // Follow the sampled line even on sparse tracks. Never bridge two segments.
  const cursor = $derived.by(() => {
    if (covered == null || !paths.line) return null;
    const x = (320 * covered) / ride.totalDistance;
    const i = paths.samples.findIndex((sample) => sample.x >= x);
    const b = paths.samples[i];
    if (!b || b.first) return { x, y: b?.x === x ? b.y : null };
    const a = paths.samples[i - 1];
    return { x, y: a.y + ((b.y - a.y) * (x - a.x)) / (b.x - a.x) };
  });
</script>

{#if paths.line}
  <svg
    id={covered == null ? 'profile' : 'overview-profile'}
    viewBox="0 0 320 70"
    preserveAspectRatio="none"
    aria-label="Elevation profile"
    role="img"
  >
    {#if cursor}
      <path d={paths.area} fill="var(--wash)" />
      <path
        d={paths.line}
        stroke="var(--muted)"
        stroke-opacity=".72"
        stroke-width="1.4"
        fill="none"
        stroke-linejoin="round"
      />
      <svg width={cursor.x} height="70" overflow="hidden">
        <path d={paths.area} fill="var(--blue)" fill-opacity=".17" />
        <path
          d={paths.line}
          stroke="var(--blue)"
          stroke-width="1.7"
          fill="none"
          stroke-linejoin="round"
        />
      </svg>
      <path
        d={'M' + cursor.x + ' 0V70'}
        stroke="var(--blue)"
        stroke-width="1.3"
      />
      {#if cursor.y != null}
        <circle
          cx={cursor.x}
          cy={cursor.y}
          r="5"
          stroke="var(--paper)"
          stroke-width="2"
          fill="var(--blue)"
        />
      {/if}
    {:else}
      <defs>
        <linearGradient id="elevation-fill" x1="0" x2="0" y1="0" y2="1">
          <stop stop-color="#148bff" stop-opacity=".29" />
          <stop offset="1" stop-color="#148bff" stop-opacity=".02" />
        </linearGradient>
      </defs>
      <path d={paths.area} fill="url(#elevation-fill)" />
      <path
        d={paths.line}
        stroke="var(--blue)"
        stroke-width="1.7"
        fill="none"
        stroke-linejoin="round"
        stroke-linecap="round"
      />
    {/if}
  </svg>
  {#if covered != null && ride.surface?.length}
    <SurfaceStrip
      surface={ride.surface}
      distance={ride.totalDistance}
      {covered}
    />
  {/if}
{/if}

<style>
  #overview-profile {
    width: 100%;
    aspect-ratio: 320 / 70;
    overflow: visible;
    margin-top: 12px;
  }
  #profile {
    width: 100%;
    height: clamp(52px, 8.7svh, 85px);
    margin-top: 16px;
    overflow: visible;
  }
  @container phone (max-height: 780px) {
    #profile {
      height: 44px;
      margin-top: 13px;
    }
  }
  @container phone (max-height: 675px) {
    #profile {
      height: 39px;
      margin-top: 10px;
    }
  }
  @container phone (max-height: 595px) {
    #profile {
      display: none;
    }
  }
</style>
