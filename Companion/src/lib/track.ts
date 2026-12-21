import type { Coordinates, TrackPoint, Waypoint } from './types.ts';

// Distances and elevations are metres. Keep the same radius and noise filter as GPX.swift.
const radians = Math.PI / 180;

export function distanceBetween(a: Coordinates, b: Coordinates) {
  const dLat = (b.lat - a.lat) * radians;
  const dLon = (b.lon - a.lon) * radians;
  const h =
    Math.sin(dLat / 2) ** 2 + Math.cos(a.lat * radians) * Math.cos(b.lat * radians) * Math.sin(dLon / 2) ** 2;
  return 2 * 6371000 * Math.asin(Math.min(1, Math.sqrt(h)));
}

// Use the nearest recorded point for a saved waypoint, taking the first on a tie.
// This is independent of the rider's live GPS tolerance.
function locate(waypoint: Waypoint, points: TrackPoint[], limit: number) {
  const scale = Math.cos(waypoint.lat * radians);
  let best = Infinity;
  let nearest = points[0];
  for (const point of points) {
    const squared = (point.lat - waypoint.lat) ** 2 + ((point.lon - waypoint.lon) * scale) ** 2;
    if (squared < best) {
      best = squared;
      nearest = point;
    }
  }
  waypoint.offset = Math.sqrt(best) * 111195;
  waypoint.distance = waypoint.offset <= limit ? nearest.distance : null;
}

// At a segment boundary both ends have the same distance. Take the first one.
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

function pointIndex(points: TrackPoint[], distance: number) {
  let lo = lowerBound(points, distance);
  if (lo > 0 && distance - points[lo - 1].distance < points[lo].distance - distance) lo--;
  return lo;
}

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
  return { hasElevation: reference !== null, minElevation, maxElevation, ascent, descent };
}

export function sectionStats(points: TrackPoint[], from: number, to: number) {
  return {
    from,
    to,
    distance: to - from,
    ...heights(points, pointIndex(points, from), pointIndex(points, to))
  };
}

export function measureTrack(segments: TrackPoint[][], waypoints: Waypoint[], waypointLimit: number) {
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
    if (waypoint.hidden || waypoint.distance === null || waypoint.distance === from) continue;
    legs.push(sectionStats(points, from, waypoint.distance));
    from = waypoint.distance;
  }
  if (from < totalDistance) legs.push(sectionStats(points, from, totalDistance));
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
