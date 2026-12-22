/**
 * Day, twilight and night along the timeline.
 *
 * The timeline's vertical axis is time. These functions find where on it the
 * sun crosses the civil thresholds, sunrise and sunset at −0.833° and dawn
 * and nightfall at −6°, and turn that into a background and labels. The
 * solar elevation and the thresholds are the same as in Sun.swift and
 * DaylightPlan.swift.
 */
import type { TrackPoint, Coordinates } from './types.ts';

/**
 * A point of the timeline where time and place are known (a fix, an arrival
 * or a departure) at its height `y` in pixels.
 */
export interface Sample {
  distance: number;
  time: number;
  y: number;
}
/** The sun's elevation above the horizon in degrees, at a Unix time and place. */
function elevation(seconds: number, { lat, lon }: Coordinates) {
  const rad = Math.PI / 180;
  const { sin, cos, asin, atan2 } = Math;
  const days = seconds / 86400 - 10957.5;
  const anomaly = (357.529 + 0.98560028 * days) * rad;
  const longitude =
    (280.459 +
      0.98564736 * days +
      1.915 * sin(anomaly) +
      0.02 * sin(2 * anomaly)) *
    rad;
  const tilt = (23.439 - 0.00000036 * days) * rad;
  const ascension = atan2(cos(tilt) * sin(longitude), cos(longitude));
  const declination = asin(sin(tilt) * sin(longitude));
  const angle =
    ((18.697374558 + 24.06570982441908 * days) * 15 + lon) * rad - ascension;
  return (
    asin(
      sin(lat * rad) * sin(declination) +
        cos(lat * rad) * cos(declination) * cos(angle)
    ) / rad
  );
}

/** The position at a distance along the track, interpolated, also across the antimeridian. */
function at(points: TrackPoint[], distance: number) {
  let lo = 0,
    hi = points.length - 1;
  while (hi > lo + 1) {
    const mid = (lo + hi) >> 1;
    if (points[mid].distance < distance) lo = mid;
    else hi = mid;
  }
  const a = points[lo],
    b = points[hi];
  const fraction = (distance - a.distance) / (b.distance - a.distance || 1);
  return {
    lat: a.lat + (b.lat - a.lat) * fraction,
    lon: a.lon + (((b.lon - a.lon + 540) % 360) - 180) * fraction
  };
}

const paths = {
  Sunset:
    'M2 17h20M4 20h16M6 17a6 6 0 0 1 12 0M12 2v6m-3-3 3 3 3-3M3 9l2 2m16-2-2 2',
  Nightfall: 'M20.5 15A9 9 0 0 1 9 3.5 9 9 0 1 0 20.5 15ZM17 3v6m-3-3h6',
  Dawn: 'M2 18h20M5 21h14M7 18a5 5 0 0 1 10 0M12 4v5M3 9l3 3m15-3-3 3',
  Sunrise:
    'M2 17h20M4 20h16M6 17a6 6 0 0 1 12 0M12 8V2M9 5l3-3 3 3M3 9l2 2m16-2-2 2'
};

/**
 * The sun's elevation at the first and last sample, and every crossing of a
 * threshold between them.
 *
 * Time and place are interpolated between the samples, with a stationary
 * interval at each stop, and the sun is checked every five minutes. Each
 * crossing gets its clock and its `y`; the time axis runs upwards from
 * start to finish. The events come sorted from top to bottom.
 */
export function sunlight(points: TrackPoint[], samples: Sample[]) {
  const events: {
    name: keyof typeof paths;
    time: number;
    y: number;
    soft: boolean;
  }[] = [];
  let previous: { time: number; height: number; y: number } | undefined;
  let start: number | undefined;
  function sample(time: number, distance: number, y: number) {
    const height = elevation(time, at(points, distance));
    start ??= height;
    if (previous) {
      for (const limit of [-0.833, -6]) {
        if (height < limit === previous.height < limit) continue;
        const f = (limit - previous.height) / (height - previous.height);
        const rising = height > previous.height;
        const soft = limit === -6;
        events.push({
          name: soft
            ? rising
              ? 'Dawn'
              : 'Nightfall'
            : rising
              ? 'Sunrise'
              : 'Sunset',
          time: previous.time + (time - previous.time) * f,
          y: previous.y + (y - previous.y) * f,
          soft
        });
      }
    }
    previous = { time, height, y };
  }
  for (let i = 0; i < samples.length; i++) {
    const end = samples[i],
      from = samples[i - 1] ?? end;
    // Bound the cost of malformed files with extremely long stops.
    const steps = Math.max(
      1,
      Math.min(2880, Math.ceil((end.time - from.time) / 300))
    );
    for (let j = 1; j <= steps; j++) {
      const lerp = (key: keyof Sample) =>
        from[key] + ((end[key] - from[key]) * j) / steps;
      sample(lerp('time'), lerp('distance'), lerp('y'));
    }
  }
  return {
    start: start!,
    end: previous!.height,
    events: events.sort((a, b) => a.y - b.y)
  };
}

/**
 * The background and the labels that show daylight on the timeline.
 *
 * The background is a CSS gradient from the top, where the last sample is,
 * to the bottom: paper by day, amber in twilight, the night colour at night,
 * with a 60 px blend at sunrise and sunset and a tint between two events of a
 * twilight pair. Labels keep clear of each other and are left out where they
 * would run past `height`; `link` joins the two labels of a pair. Fewer
 * than two samples give no shading.
 */
export function daylight(
  points: TrackPoint[],
  samples: Sample[],
  height: number,
  clock: (seconds: number) => string
) {
  const labels: {
    name: string;
    path: string;
    time: string;
    y: number;
    soft: boolean;
    link: number | null;
  }[] = [];
  if (samples.length < 2) return { height, background: '', labels };
  const { start, end, events } = sunlight(points, samples);
  const amber = 'light-dark(#ffe3bf,#4c3021)';
  const colour = (angle: number) =>
    angle < -6 ? 'var(--night)' : angle < -0.833 ? amber : 'var(--paper)';
  const stops = [colour(end) + ' 0px'];
  let last = 0;
  const paired = (a: string | undefined, b: string | undefined) =>
    (a === 'Sunrise' && b === 'Dawn') || (a === 'Nightfall' && b === 'Sunset');
  let prior: string | undefined;
  for (const [i, event] of events.entries()) {
    const { name, time, soft, y } = event;
    const prev = events[i - 1];
    const next = events[i + 1];
    if (paired(prev?.name, name)) {
      stops.push('light-dark(#f3d9db,#40283b) ' + (prev.y + y) / 2 + 'px');
    }
    if (name === 'Sunset')
      stops.push(amber + ' ' + y + 'px', 'var(--paper) ' + (y + 60) + 'px');
    else if (name === 'Sunrise')
      stops.push('var(--paper) ' + (y - 60) + 'px', amber + ' ' + y + 'px');
    else stops.push('var(--night) ' + y + 'px');

    // Keep adjacent labels readable even when dusk falls during a short row.
    const offset = paired(name, next?.name)
      ? -Math.max(0, 76 - (next.y - y)) / 2
      : paired(prev?.name, name)
        ? Math.max(0, 76 - (y - prev.y)) / 2
        : 0;
    const centre = Math.max(last + 35, y + offset);
    if (centre + 31 > height) continue;
    labels.push({
      name,
      path: paths[name],
      time: clock(time),
      y: centre,
      soft,
      link: paired(prior, name) ? last : null
    });
    last = centre + 31;
    prior = name;
  }
  stops.push(colour(start) + ' 100%');
  return {
    height,
    labels,
    background: 'linear-gradient(' + stops.join(',') + ')'
  };
}
