// Only the map uses the light and dark AppKit colours. The timeline inherits
// the current ride state. Both use the same paths as WaypointKind on the Mac.
import adjustments from './waypoint-icons/adjustments.json';
import type { Ride, Waypoint } from './types.ts';
import { routeFinish, routeStart } from './route-rows.ts';
import { offsetMinutes } from './time.ts';

const colours: Record<string, [string, string]> = {
  start: ['198c3b', '198c3b'],
  food: ['ff8d28', 'ff9230'],
  water: ['0088ff', '0091ff'],
  shop: ['34c759', '30d158'],
  toilet: ['ac7f5e', 'b78a66'],
  lodging: ['cb30e0', 'db34f2'],
  shelter: ['00825d', '39ce9c'],
  turnaround: ['275ce1', '739dff'],
  camping: ['00c3d0', '00d2e0'],
  checkpoint: ['ff383c', 'ff4245'],
  summit: ['6155f5', '6d7cff'],
  danger: ['d98c00', 'd98c00'],
  parking: ['2666bf', '2666bf'],
  ferry: ['00c0e8', '3cd3fe'],
  transport: ['ff2d55', 'ff375f'],
  fuel: ['00c8b3', '00dac3'],
  other: ['8e8e93', '98989d']
};

// Vite inlines the shared drawings so the timeline and both maps work offline.
const drawings = import.meta.glob<string>('./waypoint-icons/*.svg', {
  eager: true,
  query: '?raw',
  import: 'default'
});
const paths = new Map<string, string>([['start', 'M6 3l15 9-15 9z']]);
for (const [file, svg] of Object.entries(drawings)) {
  const kind = file.slice('./waypoint-icons/'.length, -'.svg'.length);
  const path = new DOMParser()
    .parseFromString(svg, 'image/svg+xml')
    .querySelector('path')
    ?.getAttribute('d');
  if (path) paths.set(kind, path);
}

/** The SVG path of a kind's symbol. Unknown kinds use the generic pin. */
export function waypointPath(kind: string) {
  return paths.get(kind) ?? paths.get('other')!;
}

/** Centre the artwork within the fixed map marker. Match WaypointKind.iconRect. */
function waypointGlyph(kind: string) {
  const path = waypointPath(kind);
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  const adjustment = Object.hasOwn(adjustments, kind)
    ? adjustments[kind as keyof typeof adjustments]
    : { size: 0, x: 0, y: 0 };
  const side = String(17 + adjustment.size);
  svg.setAttribute('width', side);
  svg.setAttribute('height', side);
  svg.style.transform = `translate(${adjustment.x}px, ${adjustment.y}px)`;
  svg.setAttribute('fill', 'currentColor');
  svg.setAttribute('fill-rule', 'evenodd');
  svg.setAttribute('aria-hidden', 'true');
  const shape = document.createElementNS(svg.namespaceURI, 'path');
  shape.setAttribute('d', path);
  svg.append(shape);
  return svg;
}

/** Build both maps' labels in riding order, keeping the original editable waypoints. */
export function mapPins(ride: Ride, points: Waypoint[]) {
  const { finish, destination } = routeFinish(ride);
  let number = 0,
    from = 0;
  return [...points, routeStart(ride)].map((point) => {
    // Match Stages.swift. A checkpoint beside the start or the last stage
    // boundary does not create another stage. Off-track points never count.
    let stage: number | undefined;
    if (
      point.endsStage &&
      point.distance !== null &&
      point.distance - from >= 50
    ) {
      stage = ++number;
      from = point.distance;
    }
    let deadline = '';
    const cutoff = point === destination ? finish.cutoff : point.cutoff;
    if (cutoff) {
      const offset = offsetMinutes(ride.settings?.start || cutoff);
      const local = new Date(Date.parse(cutoff) + offset * 60000);
      const day = local.toLocaleDateString('en-GB', {
        weekday: 'short',
        timeZone: 'UTC'
      });
      deadline = day + ' ' + local.toISOString().slice(11, 16);
    }
    return { point, stage, deadline };
  });
}

/** An annotation shared by the Apple map and the offline GPX drawing. */
export type MapPin = ReturnType<typeof mapPins>[number];

/** The Mac map's waypoint pill, with a flag for the cut-off and a dark stage badge. */
export function mapSymbol({ point, stage, deadline }: MapPin) {
  const [light, dark] = colours[point.kind] ?? colours.other;
  const pill = document.createElement('span');
  pill.className = 'map-symbol';
  pill.style.setProperty('--pin', 'light-dark(#' + light + ', #' + dark + ')');
  const dot = document.createElement('span');
  dot.className = 'pin-dot';
  dot.append(waypointGlyph(point.kind));
  pill.append(dot);
  if (point.id === 'start') {
    pill.classList.add('map-start');
    pill.append(point.name);
  }
  if (deadline) {
    const time = document.createElement('span');
    time.className = 'map-cutoff';
    time.textContent = deadline;
    pill.append(time);
  }
  if (stage) {
    const badge = document.createElement('span');
    badge.className = 'map-stage-number';
    badge.textContent = String(stage);
    pill.append(badge);
  }
  return pill;
}

/** The dot that marks the rider on either map. */
export function riderDot() {
  const dot = document.createElement('span');
  dot.className = 'map-rider';
  dot.setAttribute('role', 'img');
  dot.setAttribute('aria-label', 'Your location');
  return dot;
}
