import { measureTrack } from './track.js';
import { endsStage, waypointKind } from './waypoints.js';

const namespace = 'urn:gpeeks:gpx:1';

export async function readGPX(file, options = {}) {
  // FileReader honours the BOM for UTF-16. Only a real XML declaration can
  // select a legacy encoding, never an example inside a comment.
  const header = await file.slice(0, 512).text();
  const encoding = /^<\?xml\s+[^?]*?\bencoding\s*=\s*["']([^"']+)["']/i.exec(header)?.[1];
  const xml = await new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result);
    reader.onerror = () => reject(reader.error);
    reader.readAsText(file, encoding);
  });
  return parseGPX(xml, { ...options, filename: file.name });
}

function children(parent, name) {
  return Array.from(parent.children).filter(child =>
    child.localName === name && child.namespaceURI === parent.namespaceURI);
}

function text(parent, name) {
  return children(parent, name).at(-1)?.textContent;
}

// GPeeks declares its prefix on the extension itself. Never read a lookalike
// from a foreign extension, a nested example or an inherited prefix.
function own(parent, name) {
  return children(parent, 'extensions').flatMap(group =>
    Array.from(group.children).filter(child => child.localName === name && child.prefix &&
      child.getAttribute('xmlns:' + child.prefix) === namespace));
}

function number(value, min = -Infinity, max = Infinity) {
  const raw = value?.trim();
  if (!raw || !/^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(raw)) return null;
  const n = Number(raw);
  return Number.isFinite(n) && n >= min && n <= max ? n : null;
}

function position(node, hidden = false) {
  const lat = number(node.getAttribute('lat'), -90, 90);
  const lon = number(node.getAttribute('lon'), -180, 180);
  if (lat === null || lon === null) return null;
  const elevation = number(hidden ? node.getAttribute('ele') : text(node, 'ele'), -500, 9000);
  return { lat, lon, elevation };
}

// Preserve the file's offset. A local wall time without a zone is ambiguous.
function timestamp(value) {
  if (!value || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-]\d\d:?\d\d)$/.test(value)) return null;
  return Number.isFinite(Date.parse(value)) ? value : null;
}

function settings(node) {
  if (!node) return null;
  const get = key => node.getAttribute(key);
  const start = timestamp(get('start'));
  const cutoff = timestamp(get('cutoff'));
  const sport = ['hiking', 'running'].includes(get('sport')) ? get('sport') : 'cycling';
  const bike = get('bike');
  const plan = {
    start, cutoff, sport, dayNight: start !== null && get('daynight') === 'true',
    unreadableStart: start ? null : get('start')?.trim() || null,
    unreadableCutoff: cutoff ? null : get('cutoff')?.trim() || null,
    pauseMinutes: number(get('pause'), 0), fatigue: number(get('fatigue'), 0),
    offset: number(get('offset')) ?? 0
  };
  if (sport !== 'cycling') {
    return { ...plan, flatSpeed: number(get('flatspeed'), 0.1), climbRate: number(get('climbrate'), 1) };
  }
  return {
    ...plan, power: number(get('power'), 1), mass: number(get('mass'), 1),
    bike: ['road', 'gravel', 'loaded', 'mountain'].includes(bike) ? bike : null,
    maxSpeed: number(get('maxspeed'), 1)
  };
}

function stopSeconds(value) {
  const minutes = number(value);
  if (minutes === null) return null;
  const seconds = minutes * 60;
  return seconds > 0 && Number.isFinite(seconds) ? seconds : null;
}

function waypoint(node, hidden) {
  const place = position(node, hidden);
  if (!place) return null;
  const extension = hidden ? node : own(node, 'waypoint').at(-1);
  const get = key => extension?.getAttribute(key) ?? null;
  const field = key => hidden ? get(key) : text(node, key);
  let name = field('name')?.trim() ?? '';
  const label = get('label');
  if (label && name.endsWith(label)) name = name.slice(0, -label.length);
  const hints = Array.from(node.children)
    .filter(child => child.namespaceURI === node.namespaceURI && ['sym', 'type'].includes(child.localName))
    .map(child => child.textContent.trim()).filter(Boolean);
  const kind = waypointKind(get('kind'), hints, name);
  const stage = get('stage');
  const stageEnd = stage === 'true' ? true : stage === 'false' ? false : null;
  const comments = (field('cmt') ?? '').split(';').map(part => part.trim());
  const cutoff = timestamp(get('cutoff')) ??
    timestamp(comments.find(part => part.startsWith('Cut-off '))?.slice(8));
  const stop = stopSeconds(get('stop')) ??
    stopSeconds(comments.find(part => /^Stop .+ min$/.test(part))?.slice(5, -4));
  return {
    ...place, name, kind, label, symbol: get('sym') ?? hints[0] ?? null, fileTypes: hints,
    note: field('desc')?.trim() || null, hidden: hidden || get('hidden') === 'true',
    stageEnd, endsStage: endsStage(kind, stageEnd), stop, cutoff,
    unreadableCutoff: cutoff ? null : get('cutoff')?.trim() || null
  };
}

function points(group, tag) {
  return children(group, tag).map(node => position(node)).filter(Boolean);
}

export function parseGPX(xml, { filename = '', waypointLimit = 1000 } = {}) {
  if (/<!DOCTYPE/i.test(xml)) return null;
  const doc = new DOMParser().parseFromString(xml, 'application/xml');
  const root = doc.documentElement;
  if (root.localName !== 'gpx' || doc.querySelector('parsererror')) return null;

  const tracks = children(root, 'trk').flatMap(track => children(track, 'trkseg'))
    .map(segment => points(segment, 'trkpt')).filter(segment => segment.length);
  const segments = tracks.length ? tracks :
    children(root, 'rte').map(route => points(route, 'rtept')).filter(segment => segment.length);
  if (!segments.length) return null;

  const waypoints = [];
  let name, plan, notes;
  for (const node of root.children) {
    if (node.namespaceURI !== root.namespaceURI) continue;
    if (node.localName === 'metadata') {
      name ??= text(node, 'name');
      plan = own(node, 'settings').at(-1) ?? plan;
      notes ??= own(node, 'notes')[0]?.textContent;
      for (const entry of own(node, 'hidden')) waypoints.push(waypoint(entry, true));
    } else if (node.localName === 'wpt') {
      waypoints.push(waypoint(node, false));
    } else if (node.localName === 'trk' || node.localName === 'rte') {
      name = text(node, 'name') ?? name;
    }
  }
  return {
    filename, name: name?.trim() || filename.replace(/\.[^.]+$/, ''),
    kind: tracks.length ? 'track' : 'route', notes: notes ?? '', settings: settings(plan),
    ...measureTrack(segments, waypoints.filter(Boolean), waypointLimit)
  };
}
