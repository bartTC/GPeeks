// The symbols of the waypoint kinds. Map and timeline share the drawings. Only
// the map uses the light and dark AppKit colours. The timeline inherits the
// current ride state. Each entry is the light colour, the dark colour and an
// SVG path in a 24-unit square.
import type { Ride, Waypoint } from './types.ts';
import { routeFinish, routeStart } from './route-rows.ts';
import { offsetMinutes } from './time.ts';

const symbols: Record<string, [string, string, string]> = {
  start: ['198c3b', '198c3b', 'M6 3l15 9-15 9z'],
  food: [
    'ff8d28',
    'ff9230',
    'M3 2h1.6v6h1.6V2h1.6v6h1.6V2H11v7q0 3-2.6 3.8V22H5.6v-9.2Q3 12 3 9ZM18 2h2v20h-3v-8h-3Q14 5 18 2Z'
  ],
  water: [
    '0088ff',
    '0091ff',
    'M12 1C10 5 4.5 10 4.5 15a7.5 7.5 0 0 0 15 0C19.5 10 14 5 12 1Z'
  ],
  shop: [
    '34c759',
    '30d158',
    'M1 3h4l.7 3H23l-3 9H8l.5 2H20v2H7L3.5 5H1ZM11 21a2 2 0 1 1-4 0 2 2 0 0 1 4 0M20 21a2 2 0 1 1-4 0 2 2 0 0 1 4 0'
  ],
  toilet: [
    'ac7f5e',
    'b78a66',
    'M3 2h6v9H3zm7 7h12v2H10zm-7 4h19q-1 5-7 6l1 3H5l1-5q-3-1-3-4'
  ],
  lodging: [
    'cb30e0',
    'db34f2',
    'M2 5q0-2 2-2h16q2 0 2 2v6h-2V8h-7v3h-2V8H4v3H2zM1 14q0-2 2-2h18q2 0 2 2v7h-3v-3H4v3H1z'
  ],
  camping: [
    '00c3d0',
    '00d2e0',
    'M8 3l2-1 2 3 2-3 2 1-2.7 4L23 21H1L10.7 7ZM12 12l-4 9h8Z'
  ],
  checkpoint: [
    'ff383c',
    'ff4245',
    'M2 2h2v20H2zM4 3h4v4H4zm8 0h4v4h-4zM8 7h4v4H8zm8 0h4v4h-4zM4 11h4v4H4zm8 0h4v4h-4zM4 2h17v14H4V2zm1 1v12h15V3z'
  ],
  summit: ['6155f5', '6d7cff', 'M0 20 9 4l5 8 3-5 7 13ZM9 8l-3 5 3-1.6 3 1.6Z'],
  danger: [
    'd98c00',
    'd98c00',
    'M10.5 3q1.5-2.6 3 0L23 20q.6 1.5-1.5 1.5h-19Q.4 21.5 1 20ZM10.6 8l.4 7h2l.4-7ZM13.4 18a1.4 1.4 0 1 0-2.8 0 1.4 1.4 0 1 0 2.8 0'
  ],
  parking: [
    '2666bf',
    '2666bf',
    'M6 2h7a7 7 0 0 1 0 14h-3v6H6ZM10 6v6h3a3 3 0 0 0 0-6Z'
  ],
  ferry: [
    '00c0e8',
    '3cd3fe',
    'M10 1h4v3h5v6l-3-1V7H8v2l-3 1V4h5ZM2 13l10-3 10 3-3 6-3-2-4 2-4-2-3 2ZM1 20q3 2 7-1 4 3 8 0 4 3 7 1v2q-3 2-7-1-4 3-8 0-4 3-7 1Z'
  ],
  transport: [
    'ff2d55',
    'ff375f',
    'M4 6q0-4 4-4h8q4 0 4 4v10q0 3-3 3l3 3h-4l-2-3h-4l-2 3H4l3-3q-3 0-3-3ZM7 6v6h10V6ZM9 15.5a1.3 1.3 0 1 0-2.6 0 1.3 1.3 0 1 0 2.6 0M17.6 15.5a1.3 1.3 0 1 0-2.6 0 1.3 1.3 0 1 0 2.6 0'
  ],
  fuel: [
    '00c8b3',
    '00dac3',
    'M3 4q0-2 2-2h8q2 0 2 2v7q3 0 3 3v3a1 1 0 0 0 2 0v-7l-2-2V6l-2-2 1.5-1.5L22 7v10a3 3 0 0 1-6 0v-3q0-1-1-1v7h1v2H2v-2h1ZM6 5v5h6V5Z'
  ],
  other: [
    '8e8e93',
    '98989d',
    'M11 13a6 6 0 1 1 2 0v8l-1 2-1-2ZM12 5a2 2 0 1 0-4 0 2 2 0 1 0 4 0'
  ]
};

/** The SVG path of a kind's symbol; an unknown kind gets the one of "other". */
export function waypointPath(kind: string) {
  return (symbols[kind] ?? symbols.other)[2];
}

/** A kind's symbol as a 20 px SVG in the current text colour. */
function waypointGlyph(kind: string) {
  const path = waypointPath(kind);
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('width', '20');
  svg.setAttribute('height', '20');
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
  const [light, dark] = symbols[point.kind] ?? symbols.other;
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
