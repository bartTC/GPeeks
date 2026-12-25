/**
 * Measures the track: distances along it, where the waypoints lie on it, and
 * the climbing between them.
 *
 * Distances and elevations are metres. The Earth radius and the noise filter
 * for ascent and descent are the same as in GPX.swift, so the Companion shows
 * the Mac app's numbers for the same file.
 */
import type { Coordinates, TrackPoint, Waypoint } from './types.ts';

const radians = Math.PI / 180;

/** Great-circle distance in metres between two positions, by the haversine formula. */
export function distanceBetween(a: Coordinates, b: Coordinates) {
  const dLat = (b.lat - a.lat) * radians;
  const dLon = (b.lon - a.lon) * radians;
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(a.lat * radians) *
      Math.cos(b.lat * radians) *
      Math.sin(dLon / 2) ** 2;
  return 2 * 6371000 * Math.asin(Math.min(1, Math.sqrt(h)));
}

/**
 * Check a distance from the GPX against the current geometry, as in
 * GPXLoader.selectedDistance. Centimetres can round either way at an endpoint.
 * Check both ends of a segment gap before interpolating within a segment.
 */
function selectedPosition(waypoint: Waypoint, points: TrackPoint[]) {
  const d = waypoint.distance;
  const last = points[points.length - 1].distance;
  if (d === null || d < 0 || d > last + 0.005) return;
  for (let i = lowerBound(points, d - 0.005); i < points.length; i++) {
    const point = points[i];
    if (point.distance > d + 0.005) break;
    if (Math.abs(point.distance - d) > 0.005) continue;
    const offset = distanceBetween(waypoint, point);
    if (offset <= 0.1) return { distance: point.distance, offset };
  }
  const i = lowerBound(points, d);
  if (!i || d > last) return;
  const a = points[i - 1],
    b = points[i];
  const fraction = (d - a.distance) / (b.distance - a.distance);
  const offset = distanceBetween(waypoint, {
    lat: a.lat + (b.lat - a.lat) * fraction,
    lon: a.lon + (b.lon - a.lon) * fraction
  });
  if (offset <= 0.1) return { distance: d, offset };
}

/**
 * Uses a valid selected visit, otherwise the nearest recorded track point,
 * taking the first on a tie.
 *
 * The search compares squared offsets in degrees, with longitude scaled for
 * the waypoint's latitude, which is close enough at waypoint distances. It
 * sets the waypoint's `offset` to the metres from that point and its
 * `distance` to the point's distance along the track, or null beyond
 * `limit`. The limit is the import setting, independent of the rider's live
 * GPS tolerance.
 */
function locate(waypoint: Waypoint, points: TrackPoint[], limit: number) {
  const selected = selectedPosition(waypoint, points);
  if (selected) {
    waypoint.offset = selected.offset;
    waypoint.distance = selected.distance;
    return;
  }
  const scale = Math.cos(waypoint.lat * radians);
  let best = Infinity;
  let nearest = points[0];
  for (const point of points) {
    const squared =
      (point.lat - waypoint.lat) ** 2 +
      ((point.lon - waypoint.lon) * scale) ** 2;
    if (squared < best) {
      best = squared;
      nearest = point;
    }
  }
  waypoint.offset = Math.sqrt(best) * 111195;
  waypoint.distance = waypoint.offset <= limit ? nearest.distance : null;
}

/**
 * Index of the first point at or beyond `distance`, by binary search.
 *
 * At a segment boundary both ends have the same distance; this returns the
 * first of them.
 */
export function lowerBound(points: TrackPoint[], distance: number) {
  let lo = 0;
  let hi = points.length - 1;
  while (lo < hi) {
    const mid = Math.floor((lo + hi) / 2);
    if (points[mid].distance < distance) lo = mid + 1;
    else hi = mid;
  }
  return lo;
}

/** Index of the track point nearest to `distance`. */
function pointIndex(points: TrackPoint[], distance: number) {
  let lo = lowerBound(points, distance);
  if (
    lo > 0 &&
    distance - points[lo - 1].distance < points[lo].distance - distance
  )
    lo--;
  return lo;
}

/**
 * Elevation range, ascent and descent between two point indices.
 *
 * A change counts only once the height has moved 3 m from the last counted
 * height, so small wobbles in the recorded heights do not add up to climbing
 * that is not there. Points without elevation are skipped, and
 * `hasElevation` is false when no point in the range has one.
 */
function heights(points: TrackPoint[], first: number, last: number) {
  let reference = null;
  let minElevation = null;
  let maxElevation = null;
  let ascent = 0;
  let descent = 0;
  for (let i = first; i <= last; i++) {
    const height = points[i].elevation;
    if (height === null) continue;
    minElevation = Math.min(minElevation ?? height, height);
    maxElevation = Math.max(maxElevation ?? height, height);
    reference ??= height;
    const delta = height - reference;
    if (Math.abs(delta) >= 3) {
      if (delta > 0) ascent += delta;
      else descent -= delta;
      reference = height;
    }
  }
  return {
    hasElevation: reference !== null,
    minElevation,
    maxElevation,
    ascent,
    descent
  };
}

/**
 * Distance and climbing of the stretch between two distances along the
 * track, measured between the track points nearest to each end.
 *
 * Gives the legs between waypoints and the climbing left to the next
 * waypoint in the timeline.
 */
export function sectionStats(points: TrackPoint[], from: number, to: number) {
  return {
    from,
    to,
    distance: to - from,
    ...heights(points, pointIndex(points, from), pointIndex(points, to))
  };
}

/**
 * Turns parsed segments and waypoints into a measured ride.
 *
 * Gives each point its distance from the start, places every waypoint on the
 * track, sorts the waypoints along the route with the off-track ones last,
 * and numbers them from 1 in that order, naming an unnamed one "Waypoint n".
 * The route is then split into legs at each visible waypoint with a new
 * distance, so waypoints at one place share a leg end and hidden or
 * off-track ones never split a leg.
 *
 * Points and waypoints are changed in place and returned. The result also
 * has the elevation range and climbing of the whole route, and `hasLine`:
 * whether any segment has the two points a route needs.
 */
export function measureTrack(
  segments: TrackPoint[][],
  waypoints: Waypoint[],
  waypointLimit: number
) {
  const points: TrackPoint[] = [];
  let totalDistance = 0;
  for (const segment of segments) {
    let previous;
    for (const point of segment) {
      if (previous) totalDistance += distanceBetween(previous, point);
      point.distance = totalDistance;
      points.push(point);
      previous = point;
    }
  }

  for (const waypoint of waypoints) locate(waypoint, points, waypointLimit);
  waypoints.sort((a, b) => (a.distance ?? Infinity) - (b.distance ?? Infinity));

  // Keep every waypoint, even when several share a position. Only a new
  // distance on the visible route starts another leg.
  const legs = [];
  let from = 0;
  for (const [index, waypoint] of waypoints.entries()) {
    waypoint.id = index + 1;
    if (!waypoint.name) waypoint.name = 'Waypoint ' + waypoint.id;
    if (
      waypoint.hidden ||
      waypoint.distance === null ||
      waypoint.distance === from
    )
      continue;
    legs.push(sectionStats(points, from, waypoint.distance));
    from = waypoint.distance;
  }
  if (from < totalDistance)
    legs.push(sectionStats(points, from, totalDistance));
  return {
    points,
    segments,
    waypoints,
    legs,
    totalDistance,
    hasLine: segments.some((segment) => segment.length >= 2),
    ...heights(points, 0, points.length - 1)
  };
}
