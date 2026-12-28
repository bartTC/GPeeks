/**
 * Reads a GPX file into the ride the Companion works with.
 *
 * Like GPXLoader on the Mac, it keeps only what it uses: the track segments,
 * or the route points when the file has no track, the waypoints, the name,
 * and GPeeks' own elements in the `urn:gpeeks:gpx:1` namespace (route
 * settings, waypoint details, hidden waypoints, title, surface and notes).
 * Every value is checked as it is read, so a malformed one becomes null instead
 * of a wrong number.
 */
import type { RideSettings, Waypoint } from './types.ts';
import { measureTrack } from './track.ts';
import { savedSurface } from './surface.ts';
import { endsStage, waypointKind } from './waypoints.ts';

const namespace = 'urn:gpeeks:gpx:1';

/**
 * Reads a GPX file, honouring its declared character encoding.
 *
 * Only the first 512 bytes are searched for the XML declaration; FileReader
 * then decodes the whole file with that encoding, or by its byte order mark,
 * or as UTF-8. Resolves to null for anything that is not a usable GPX file
 * and rejects on file read errors or incompatible GPeeks requirements.
 */
export async function readGPX(
  file: File,
  options: { waypointLimit?: number } = {}
) {
  // FileReader honours the BOM for UTF-16. Only a real XML declaration can
  // select a legacy encoding, never an example inside a comment.
  const header = await file.slice(0, 512).text();
  const encoding = /^<\?xml\s+[^?]*?\bencoding\s*=\s*["']([^"']+)["']/i.exec(
    header
  )?.[1];
  const xml = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as string);
    reader.onerror = () => reject(reader.error);
    reader.readAsText(file, encoding);
  });
  return parseGPX(xml, { ...options, filename: file.name });
}

/**
 * Direct children of that local name in the parent's own namespace, so that
 * elements of other namespaces, such as a device's extensions, are never
 * taken for GPX ones.
 */
function children(parent: Element, name: string) {
  return Array.from(parent.children).filter(
    (child) =>
      child.localName === name && child.namespaceURI === parent.namespaceURI
  );
}

/** Text of the last such child: a repeated element counts once, with its last value. */
function text(parent: Element, name: string) {
  return children(parent, name).at(-1)?.textContent;
}

/**
 * GPeeks' own elements of that name inside the parent's `<extensions>`.
 *
 * GPeeks declares its prefix on each of its elements. Only an element that
 * declares the GPeeks namespace itself counts, so a lookalike in a foreign
 * extension, a nested example or an inherited prefix is never read.
 */
function own(parent: Element, name: string, uri = namespace) {
  return children(parent, 'extensions').flatMap((group) =>
    Array.from(group.children).filter(
      (child) =>
        child.localName === name &&
        child.prefix &&
        child.getAttribute('xmlns:' + child.prefix) === uri
    )
  );
}

/** Distinguish an update from invalid data and ordinary file read errors. */
export class GPXCompatibilityError extends Error {
  constructor(readonly reason: 'newerReader' | 'invalidCompatibility') {
    super(
      reason === 'newerReader'
        ? 'This file requires a newer version of Companion. Go online and update Companion to open it.'
        : 'This file contains invalid GPeeks compatibility information.'
    );
  }
}

// Companion saves the original bytes and keeps ride edits separately. A
// higher writer level therefore never prevents it from reading the route.
function checkCompatibility(root: Element) {
  const entries = children(root, 'metadata').flatMap((metadata) =>
    own(metadata, 'compatibility', 'urn:gpeeks:compatibility:1')
  );
  if (!entries.length) return;
  const reader = entries[0].getAttribute('minReader') ?? '';
  const writer = entries[0].getAttribute('minWriter') ?? '';
  const level = /^[1-9][0-9]{0,8}$/;
  if (entries.length !== 1 || !level.test(reader) || !level.test(writer))
    throw new GPXCompatibilityError('invalidCompatibility');
  if (Number(reader) > 2) throw new GPXCompatibilityError('newerReader');
}

/**
 * A plain decimal number within the range, or null.
 *
 * Empty text, hexadecimal and the other forms `Number()` would also accept
 * are refused, so a stray value never becomes 0.
 */
function number(
  value: string | null | undefined,
  min = -Infinity,
  max = Infinity
) {
  const raw = value?.trim();
  if (!raw || !/^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(raw))
    return null;
  const n = Number(raw);
  return Number.isFinite(n) && n >= min && n <= max ? n : null;
}

/**
 * Coordinates and elevation of a `wpt`, `trkpt` or `rtept`, or null when a
 * coordinate is missing or out of range.
 *
 * A hidden waypoint, which is a GPeeks element, has its elevation in an
 * `ele` attribute instead of a child element. Elevations outside −500 to
 * 9,000 m are dropped as implausible.
 */
function position(node: Element, hidden = false) {
  const lat = number(node.getAttribute('lat'), -90, 90);
  const lon = number(node.getAttribute('lon'), -180, 180);
  if (lat === null || lon === null) return null;
  const elevation = number(
    hidden ? node.getAttribute('ele') : text(node, 'ele'),
    -500,
    9000
  );
  return { lat, lon, elevation };
}

/**
 * An ISO 8601 time with seconds and an explicit zone, returned as it is, or
 * null.
 *
 * The text is kept, not converted, so its offset survives for showing times
 * in the plan's own time zone. A local wall time without a zone is ambiguous
 * and is refused.
 */
function timestamp(value: string | null | undefined) {
  if (
    !value ||
    !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-]\d\d:?\d\d)$/.test(value)
  )
    return null;
  return Number.isFinite(Date.parse(value)) ? value : null;
}

/**
 * The route plan from a `gpeeks:settings` element.
 *
 * An unknown sport is read as cycling, and only the inputs of the chosen
 * sport's model are read. Day and night shading needs a start time. A start
 * or cut-off that cannot be read is kept as text, so it can be shown as
 * invalid. A value out of range becomes null, and the forecast then takes
 * its default.
 */
function settings(node?: Element): RideSettings | null {
  if (!node) return null;
  const get = (key: string) => node.getAttribute(key);
  const start = timestamp(get('start'));
  const cutoff = timestamp(get('cutoff'));
  const sport = ['hiking', 'running'].includes(get('sport') ?? '')
    ? get('sport')!
    : 'cycling';
  const bike = get('bike');
  const plan = {
    start,
    cutoff,
    sport,
    dayNight: start !== null && get('daynight') === 'true',
    unreadableStart: start ? null : get('start')?.trim() || null,
    unreadableCutoff: cutoff ? null : get('cutoff')?.trim() || null,
    pauseMinutes: number(get('pause'), 0),
    fatigue: number(get('fatigue'), 0),
    offset: number(get('offset')) ?? 0
  };
  if (sport !== 'cycling') {
    return {
      ...plan,
      flatSpeed: number(get('flatspeed'), 0.1),
      climbRate: number(get('climbrate'), 1)
    };
  }
  return {
    ...plan,
    power: number(get('power'), 1),
    mass: number(get('mass'), 1),
    bike:
      bike === 'road' ||
      bike === 'gravel' ||
      bike === 'loaded' ||
      bike === 'mountain'
        ? bike
        : null,
    maxSpeed: number(get('maxspeed'), 1)
  };
}

/**
 * The name to use for the one the file shows, as `OriginalName` in GPX.swift.
 *
 * GPeeks keeps every name whole in an element of its own as well. A shown name
 * that is missing, or only the beginning of the stored name with the label
 * GPeeks wrote behind it, was cut, and the stored one counts. Any other was
 * given in another program and counts itself, without the label.
 */
function originalName(
  shown: string,
  stored: string | null | undefined,
  label: string | null = null
) {
  const name = shown.trim();
  const whole = stored?.trim();
  if (whole && (stored + (label ?? '')).trim().startsWith(name)) return whole;
  return label && name.endsWith(label) ? name.slice(0, -label.length) : name;
}

/** A stop given in minutes, in seconds; zero, negative or unreadable means no stop. */
function stopSeconds(value: string | null | undefined) {
  const minutes = number(value);
  if (minutes === null) return null;
  const seconds = minutes * 60;
  return seconds > 0 && Number.isFinite(seconds) ? seconds : null;
}

/**
 * One waypoint: a `<wpt>`, or a hidden waypoint, which is a GPeeks element
 * in the metadata.
 *
 * A `<wpt>` has its details in child elements and in a `gpeeks:waypoint`
 * extension; a hidden waypoint has all of them as attributes. The label
 * older files append to the name for a device (such as "by Sat 12:00") is taken
 * off again, and a name that was cut is restored. Stop and cut-off come from
 * the extension, or else from the "Cut-off …; Stop … min" comment GPeeks writes
 * for other programs. The kind is the saved kind, else what the file's `sym`
 * and `type` suggest, else what the name suggests.
 *
 * Returns null without valid coordinates. `measureTrack` checks the saved distance
 * and assigns the final distance, offset and id.
 */
function waypoint(node: Element, hidden: boolean): Waypoint | null {
  const place = position(node, hidden);
  if (!place) return null;
  const extension = hidden ? node : own(node, 'waypoint').at(-1);
  const get = (key: string) => extension?.getAttribute(key) ?? null;
  const field = (key: string) => (hidden ? get(key) : text(node, key));
  const label = get('label');
  const name = originalName(field('name') ?? '', get('name'), label);
  const hints = Array.from(node.children)
    .filter(
      (child) =>
        child.namespaceURI === node.namespaceURI &&
        ['sym', 'type'].includes(child.localName)
    )
    .map((child) => child.textContent.trim())
    .filter(Boolean);
  const kind = waypointKind(get('kind'), hints, name);
  const stage = get('stage');
  const stageEnd = stage === 'true' ? true : stage === 'false' ? false : null;
  const comments = (field('cmt') ?? '').split(';').map((part) => part.trim());
  const cutoff =
    timestamp(get('cutoff')) ??
    timestamp(comments.find((part) => part.startsWith('Cut-off '))?.slice(8));
  const stop =
    stopSeconds(get('stop')) ??
    stopSeconds(
      comments.find((part) => /^Stop .+ min$/.test(part))?.slice(5, -4)
    );
  return {
    ...place,
    id: 0,
    distance: number(get('distance'), 0),
    offset: 0,
    name,
    kind,
    label,
    symbol: get('sym') ?? hints[0] ?? null,
    fileTypes: hints,
    // An explicitly empty note keeps device-only times out of the rider's notes.
    note: (get('desc') ?? field('desc')?.trim()) || null,
    hidden: hidden || get('hidden') === 'true',
    stageEnd,
    endsStage: endsStage(kind, stageEnd),
    stop,
    cutoff,
    unreadableCutoff: cutoff ? null : get('cutoff')?.trim() || null
  };
}

/** The valid points of a track segment or route, at distance 0 until `measureTrack` measures them. */
function points(group: Element, tag: string) {
  return children(group, tag)
    .map((node) => position(node))
    .filter((p) => p !== null)
    .map((p) => ({ ...p, distance: 0 }));
}

/**
 * Parses GPX text into a ride, or null when it is not a usable GPX file.
 *
 * A file is refused when it has a DOCTYPE, which GPX never needs and which
 * could declare entities, when it does not parse, when its root is not
 * `<gpx>`, or when it has no valid point. Track segments win over routes: a
 * route is read only when the file has no track point. The name is the first
 * one in the metadata, replaced by that of a track or route, or the title
 * GPeeks keeps where that name was cut, else the filename without its
 * extension. Waypoints farther than `waypointLimit` metres from the track get
 * no distance.
 *
 * A single point passes here; callers check `hasLine` before opening a ride.
 */
export function parseGPX(
  xml: string,
  { filename = '', waypointLimit = 1000 } = {}
) {
  if (/<!DOCTYPE/i.test(xml)) return null;
  const doc = new DOMParser().parseFromString(xml, 'application/xml');
  const root = doc.documentElement;
  if (root.localName !== 'gpx' || doc.querySelector('parsererror')) return null;

  checkCompatibility(root);
  const tracks = children(root, 'trk')
    .flatMap((track) => children(track, 'trkseg'))
    .map((segment) => points(segment, 'trkpt'))
    .filter((segment) => segment.length);
  const segments = tracks.length
    ? tracks
    : children(root, 'rte')
        .map((route) => points(route, 'rtept'))
        .filter((segment) => segment.length);
  if (!segments.length) return null;

  const waypoints = [];
  let name, title, plan, notes;
  for (const node of root.children) {
    if (node.namespaceURI !== root.namespaceURI) continue;
    if (node.localName === 'metadata') {
      name ??= text(node, 'name');
      plan = own(node, 'settings').at(-1) ?? plan;
      notes ??= own(node, 'notes')[0]?.textContent;
      title ??= own(node, 'title')[0]?.textContent;
      for (const entry of own(node, 'hidden'))
        waypoints.push(waypoint(entry, true));
    } else if (node.localName === 'wpt') {
      waypoints.push(waypoint(node, false));
    } else if (node.localName === 'trk' || node.localName === 'rte') {
      name = text(node, 'name') ?? name;
    }
  }
  const measured = measureTrack(
    segments,
    waypoints.filter((p) => p !== null),
    waypointLimit
  );
  const surface = savedSurface(
    children(root, 'metadata').flatMap((node) => own(node, 'surface')),
    segments,
    measured.totalDistance
  );
  return {
    filename,
    name: originalName(name ?? '', title) || filename.replace(/\.[^.]+$/, ''),
    kind: tracks.length ? 'track' : 'route',
    notes: notes ?? '',
    settings: settings(plan),
    ...(surface.length ? { surface } : {}),
    ...measured
  };
}
