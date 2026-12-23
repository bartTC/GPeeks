/**
 * Day, twilight and night along the timeline.
 *
 * The timeline lays out each leg by distance. Use recorded and forecast
 * times to place sunrise and sunset (−0.833°), dawn and nightfall (−6°)
 * on that layout. The solar elevation and thresholds match Sun.swift and
 * DaylightPlan.swift on the Mac.
 */
import type { TrackPoint, Coordinates } from './types.ts';

const horizon = -0.833;
const civilTwilight = -6;
const refineWithin = 0.02; // degrees from a threshold
const maxSteps = 2880;

/**
 * A fix, arrival or departure in Unix seconds and metres from the start.
 * The vertical position `y` is in CSS pixels from the top of the track.
 */
export interface Sample {
  distance: number;
  time: number;
  y: number;
}
/**
 * Add a sample at each whole kilometre between known positions when a
 * cycling estimate is available.
 *
 * Interpolate time by the share of moving time and height by the share of
 * distance. This keeps sunset at the forecast place on a climb as the
 * rider approaches. Keeping both endpoints preserves pauses and breaks.
 */
export function along(
  samples: Sample[],
  movingAt?: (distance: number) => number
): Sample[] {
  if (!movingAt) return samples;
  const result: Sample[] = [];
  for (const [i, end] of samples.entries()) {
    const from = samples[i - 1];
    if (from && end.distance > from.distance) {
      const origin = movingAt(from.distance);
      const span = movingAt(end.distance) - origin;
      for (
        let distance = (Math.floor(from.distance / 1000) + 1) * 1000;
        span > 0 && distance < end.distance;
        distance += 1000
      ) {
        const share = (movingAt(distance) - origin) / span;
        const part =
          (distance - from.distance) / (end.distance - from.distance);
        result.push({
          distance,
          time: from.time + (end.time - from.time) * share,
          y: from.y + (end.y - from.y) * part
        });
      }
    }
    result.push(end);
  }
  return result;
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
 * Interpolate time and place between samples, keeping the rider stationary
 * during a stop. Check the sun every five minutes or less, more often near
 * the thresholds, capped at 2,880 steps per pair of samples. Return events
 * from top to bottom.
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
      for (const limit of [horizon, civilTwilight]) {
        if (height < limit === previous.height < limit) continue;
        const f = (limit - previous.height) / (height - previous.height);
        const rising = height > previous.height;
        const soft = limit === civilTwilight;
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
      Math.min(maxSteps, Math.ceil((end.time - from.time) / 300))
    );
    const interval = (end.time - from.time) / steps;
    let spare = maxSteps - steps;
    for (let j = 0; j < steps; j++) {
      // Near a daily maximum or minimum the sun can cross the same threshold
      // twice in five minutes. Only refine the small band around each limit.
      let parts = 1;
      if (
        previous &&
        interval > 60 &&
        spare > 0 &&
        (Math.abs(previous.height - horizon) < refineWithin ||
          Math.abs(previous.height - civilTwilight) < refineWithin)
      ) {
        parts = Math.min(Math.ceil(interval / 60), spare + 1);
        spare -= parts - 1;
      }
      for (let part = 1; part <= parts; part++) {
        const fraction = (j + part / parts) / steps;
        const lerp = (key: keyof Sample) =>
          from[key] + (end[key] - from[key]) * fraction;
        sample(lerp('time'), lerp('distance'), lerp('y'));
      }
    }
  }
  return {
    start: start!,
    end: previous!.height,
    // At one height, as while the rider stays, the later event is on top.
    events: events.sort((a, b) => a.y - b.y || b.time - a.time)
  };
}

/**
 * The background and the labels that show daylight on the timeline.
 *
 * The background is a CSS gradient from the top, where the last sample is,
 * down to the first: paper by day, amber in twilight, the night colour at
 * night, with a tint between two events of a twilight pair. The colour of
 * the first departure continues to the bottom. `topColour` gives the
 * browser the same solid colour as the top of the gradient. Each label's
 * `y` is the boundary of the twilight band. The text sits outside the band and
 * `link` joins its two boundaries. If both events fall at one position,
 * `edgeAt` places a hatched edge there instead of a gradient and labels.
 * A single sample gives the local colour without any transitions.
 */
export function daylight(
  points: TrackPoint[],
  samples: Sample[],
  height: number,
  clock: (seconds: number) => string,
  now = samples[0]?.time,
  edgeAt: (y: number) => number = (y) => y
) {
  const labels: {
    name: string;
    path: string;
    time: string;
    y: number;
    soft: boolean;
    above: boolean;
    compact: boolean;
    link: number | null;
  }[] = [];
  if (!samples.length)
    return { height, background: '', topColour: '', labels, edges: [] };
  const { start, end, events } = sunlight(points, samples);
  const amber = 'light-dark(#ffe3bf,#4c3021)';
  const colour = (angle: number) =>
    angle < civilTwilight
      ? 'var(--night)'
      : angle < horizon
        ? amber
        : 'var(--paper)';
  const topColour = colour(end);
  if (samples.length === 1)
    return { height, background: topColour, topColour, labels, edges: [] };

  // There is no road behind the first fix. While waiting there, use the
  // latest known light at that spot, even if the wait spans a whole night.
  let from = 0;
  while (samples[from + 1]?.y === samples[0].y && samples[from + 1].time <= now)
    from++;
  const departure = samples[from];
  const initialLight = from
    ? elevation(departure.time, at(points, departure.distance))
    : start;
  const first = samples[0].y;
  const px = (y: number) => Math.min(y, first) + 'px';
  const stops = [topColour + ' 0px'];
  const paired = (a: string | undefined, b: string | undefined) =>
    (a === 'Sunrise' && b === 'Dawn') || (a === 'Nightfall' && b === 'Sunset');
  // At a standstill the whole twilight can pass at one place. Move both
  // boundaries together to the edge of the row and omit their labels.
  const edges = new Set<number>();
  const hidden = new Set<number>();
  for (let i = 1; i < events.length; i++) {
    const prev = events[i - 1],
      event = events[i];
    if (from && event.time <= departure.time) break;
    if (prev.y !== event.y || !paired(prev.name, event.name)) continue;
    const y = edgeAt(event.y);
    prev.y = event.y = y;
    hidden.add(i - 1);
    hidden.add(i);
    // A long stay can span both dusk and dawn, leaving no change.
    if (edges.has(y)) edges.delete(y);
    else edges.add(y);
  }
  for (const [i, { name, time, soft, y }] of events.entries()) {
    // Events during the initial wait have labels but no stretch of road.
    if (from && time <= departure.time) break;
    const prev = events[i - 1];
    if (paired(prev?.name, name) && prev.y !== y) {
      const dusk = name === 'Sunset';
      const span = y - prev.y;
      const warm =
        amber + ' ' + px(dusk ? y - span * 0.18 : prev.y + span * 0.18);
      const rose = 'light-dark(#f3d9db,#40283b) ' + px((prev.y + y) / 2);
      if (dusk) stops.push(rose, warm);
      else stops.push(warm, rose);
    } else if (
      (prev?.name === 'Sunrise' && name === 'Sunset') ||
      (prev?.name === 'Nightfall' && name === 'Dawn')
    ) {
      // Twilight can last all night in summer or be the only light in
      // winter. A stop spanning it returns to the same light on both sides.
      if (prev.y === y) {
        hidden.add(i - 1);
        hidden.add(i);
      } else {
        stops.push(amber + ' ' + px((prev.y + y) / 2));
      }
    }
    const boundary = soft ? 'var(--night)' : 'var(--paper)';
    stops.push(boundary + ' ' + px(y));
  }
  stops.push(colour(initialLight) + ' ' + px(first));

  // Time runs upwards. The later event sits above the band and the earlier
  // one below. When space is tight, put the icon beside the time.
  const fullHeight = 62,
    compactHeight = 35;
  let bottom = 0;
  for (const [i, { name, time, soft, y }] of events.entries()) {
    if (hidden.has(i)) continue;
    if (y > height) break;
    const above = name === 'Nightfall' || name === 'Sunrise';
    const next = events[i + 1]?.y;
    // Leave half the space between neighbouring bands for the next label.
    const room = above
      ? y - bottom
      : Math.min(height - y, next == null ? Infinity : (next - y) / 2);
    if (y < bottom || room < compactHeight) continue;
    const compact = room < fullHeight;
    const previous = labels.at(-1);
    labels.push({
      name,
      path: paths[name],
      time: clock(time),
      y,
      soft,
      above,
      compact,
      link:
        previous &&
        previous.y === events[i - 1]?.y &&
        paired(previous.name, name)
          ? previous.y
          : null
    });
    bottom = above ? y : y + (compact ? compactHeight : fullHeight);
  }
  return {
    height,
    topColour,
    edges: [...edges],
    labels,
    background: 'linear-gradient(' + stops.join(',') + ')'
  };
}
