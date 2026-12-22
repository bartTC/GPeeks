<!--
@component
The elevation profile on the dashboard, one line for each track segment. It
is left out when the file has no usable elevations.
-->
<script lang="ts">
  import type { Ride } from '../lib/types.ts';
  let { ride }: { ride: Ride } = $props();

  // Sample by distance, keeping the drawing bounded even for large GPX files.
  const paths = $derived.by(() => {
    const range = (ride.maxElevation ?? 0) - (ride.minElevation ?? 0);
    const strokes = [],
      areas = [];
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
    return { area: areas.join(''), line: strokes.join('') };
  });
</script>

{#if paths.line}
  <svg
    id="profile"
    viewBox="0 0 320 70"
    preserveAspectRatio="none"
    aria-label="Elevation profile"
    role="img"
  >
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
  </svg>
{/if}

<style>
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
