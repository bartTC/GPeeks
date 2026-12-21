<script lang="ts">
  type Profile = {
    minElevation: number;
    maxElevation: number;
    hasElevation: boolean;
    totalDistance: number;
    segments: { distance: number; elevation: number | null }[][];
  };
  let { ride }: { ride: Profile } = $props();

  // Sample by distance, keeping the drawing bounded even for large GPX files.
  const paths = $derived.by(() => {
    const range = ride.maxElevation - ride.minElevation;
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
          const y = range ? 64 - (58 * (point.elevation - ride.minElevation)) / range : 35;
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
  <svg id="profile" viewBox="0 0 320 70" preserveAspectRatio="none" aria-label="Elevation profile" role="img">
    <defs
      ><linearGradient id="elevation-fill" x1="0" x2="0" y1="0" y2="1">
        <stop stop-color="#148bff" stop-opacity=".29" /><stop
          offset="1"
          stop-color="#148bff"
          stop-opacity=".02"
        />
      </linearGradient></defs
    >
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
