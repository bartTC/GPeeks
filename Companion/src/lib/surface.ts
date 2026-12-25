/** Saved surface matches, in the same order as GPXSurface.swift. */
import type { Coordinates } from './types.ts';

const kinds = [
  'asphalt',
  'cobbles',
  'compacted',
  'gravel',
  'dirt',
  'unknown'
] as const;
/** Ground under one calculation stretch. */
export type Surface = (typeof kinds)[number];

/** The shared grid for grades and surfaces, including routes without heights. */
export function stretchCount(distance: number) {
  return Math.max(1, Math.min(20000, Math.floor(distance / 100)));
}

// Mix the segment lengths and coordinates only. Changing heights keeps the matches.
function trackID(segments: Coordinates[][]) {
  let value = 2166136261;
  function mix(word: number) {
    value = Math.imul(value ^ word, 16777619);
  }
  for (const segment of segments) {
    mix(segment.length);
    for (const point of segment) {
      mix(Math.floor(point.lat * 1e6 + 0.5));
      mix(Math.floor(point.lon * 1e6 + 0.5));
    }
  }
  return (value >>> 0).toString(16).padStart(8, '0');
}

/** Validate the entire optional block before using its midpoint matches. */
export function savedSurface(
  entries: Element[],
  segments: Coordinates[][],
  distance: number
): Surface[] {
  const block = entries[0];
  if (
    entries.length !== 1 ||
    distance <= 0 ||
    block.getAttribute('unit') !== 'm' ||
    block.childElementCount > 20000 ||
    block.getAttribute('track') !== trackID(segments)
  )
    return [];
  const count = stretchCount(distance);
  const step = distance / count;
  const result: Surface[] = [];
  let end = 0;
  for (const span of Array.from(block.children)) {
    const from = span.getAttribute('from') ?? '';
    const to = span.getAttribute('to') ?? '';
    const kind = span.getAttribute('kind') as Surface;
    if (
      span.localName !== 'span' ||
      span.prefix !== block.prefix ||
      span.namespaceURI !== block.namespaceURI ||
      span.childElementCount ||
      !/^[0-9]{1,15}$/.test(from) ||
      !/^[0-9]{1,15}$/.test(to) ||
      Number(from) !== end ||
      Number(to) <= end ||
      !kinds.includes(kind)
    )
      return [];
    end = Number(to);
    while (result.length < count && (result.length + 0.5) * step < end)
      result.push(kind);
  }
  return end === Math.max(1, Math.round(distance)) &&
    result.some((k) => k !== 'unknown')
    ? result
    : [];
}
