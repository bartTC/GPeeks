// Compares the reports of the two apps. Neither side is taken as the right one.
import type { Entry, Place, Plan, Report } from './report.ts';

/** Times have to agree within this many seconds. */
const TOLERANCE = 0.01;

/** Positions along the track have to agree within this many metres. */
const DISTANCE_TOLERANCE = 0.01;

const entryFields = [
  'status',
  'sport',
  'surface',
  'waypoints',
  'plan'
] as const;
const placeFields = [
  'name',
  'kind',
  'symbol',
  'note',
  'lat',
  'lon',
  'elevation',
  'distance',
  'stop',
  'cutoff',
  'unreadableCutoff',
  'hidden',
  'endsStage'
] as const;
const planFields = [
  'movingEvery50m',
  'moving',
  'elapsed',
  'arrivals',
  'margins'
] as const;

export interface Comparison {
  /** One line per difference, with the file, the field and both values. */
  differences: string[];
  /** Compared waypoints. */
  waypoints: number;
  /** Compared plans by sport. */
  plans: Record<string, number>;
  /** Compared moving times along the routes. */
  samples: number;
}

/** Compares the entries of every path in `paths` and reports files on one side only. */
export function compareReports(
  swift: Report,
  companion: Report,
  paths: string[]
): Comparison {
  const result: Comparison = {
    differences: [],
    waypoints: 0,
    plans: {},
    samples: 0
  };
  const known = new Set(paths);
  for (const [app, report] of [
    ['Swift', swift],
    ['Companion', companion]
  ] as const) {
    for (const file of Object.keys(report.files))
      if (!known.has(file))
        result.differences.push(`${file}: only in the ${app} report`);
    for (const file of paths)
      if (!report.files[file])
        result.differences.push(`${file}: missing from the ${app} report`);
  }
  for (const file of paths) {
    const [mac, web] = [swift.files[file], companion.files[file]];
    if (mac && web && mac.status !== 'knownIssue')
      compareEntry(file, mac, web, result);
  }
  return result;
}

function compareEntry(
  file: string,
  mac: Entry,
  web: Entry,
  result: Comparison
) {
  const { differences } = result;
  if (!hasFields(file, entryFields, mac, web, differences)) return;
  for (const field of ['status', 'sport', 'surface'] as const)
    same(`${file}: ${field}`, mac[field], web[field], differences);
  if (mac.waypoints && web.waypoints)
    comparePlaces(file, mac.waypoints, web.waypoints, result);
  if (!mac.plan || !web.plan) {
    if (mac.plan !== web.plan)
      differences.push(
        `${file}: only ${mac.plan ? 'Swift' : 'Companion'} has a plan`
      );
    return;
  }
  if (!hasFields(`${file}: plan`, planFields, mac.plan, web.plan, differences))
    return;
  comparePlan(file, mac.plan, web.plan, differences);
  result.plans[mac.sport!] = (result.plans[mac.sport!] ?? 0) + 1;
  result.samples += mac.plan.movingEvery50m.length;
}

function comparePlaces(
  file: string,
  mac: Place[],
  web: Place[],
  result: Comparison
) {
  const { differences } = result;
  if (mac.length !== web.length) {
    same(`${file}: number of waypoints`, mac.length, web.length, differences);
    return;
  }
  mac.forEach((place, i) => {
    const where = `${file}: waypoint ${i + 1}`;
    if (!hasFields(where, placeFields, place, web[i], differences)) return;
    for (const field of placeFields) {
      if (
        field === 'distance' &&
        close(place.distance, web[i].distance, DISTANCE_TOLERANCE)
      )
        continue;
      same(`${where}: ${field}`, place[field], web[i][field], differences);
    }
  });
  result.waypoints += mac.length;
}

function comparePlan(
  file: string,
  mac: Plan,
  web: Plan,
  differences: string[]
) {
  // Only the first sample that differs: all after it carry the same error.
  const [swiftTimes, webTimes] = [mac.movingEvery50m, web.movingEvery50m];
  const first = swiftTimes.findIndex((time, i) => !close(time, webTimes[i]));
  if (swiftTimes.length !== webTimes.length)
    same(`${file}: samples`, swiftTimes.length, webTimes.length, differences);
  else if (first >= 0)
    time(
      `${file}: moving time at ${50 * (first + 1)} m`,
      swiftTimes[first],
      webTimes[first],
      differences
    );
  time(`${file}: moving time`, mac.moving, web.moving, differences);
  time(`${file}: elapsed time`, mac.elapsed, web.elapsed, differences);
  for (const field of ['arrivals', 'margins'] as const) {
    if (mac[field].length !== web[field].length)
      same(
        `${file}: number of ${field}`,
        mac[field].length,
        web[field].length,
        differences
      );
    else
      mac[field].forEach((value, i) =>
        time(`${file}: ${field} ${i + 1}`, value, web[field][i], differences)
      );
  }
}

/** A field left out by one app must not count as equal to one without a value. */
function hasFields(
  where: string,
  fields: readonly string[],
  mac: object,
  web: object,
  differences: string[]
) {
  const before = differences.length;
  for (const field of fields) {
    if (!(field in mac)) differences.push(`${where}: Swift has no ${field}`);
    if (!(field in web))
      differences.push(`${where}: Companion has no ${field}`);
  }
  return differences.length === before;
}

function close(a: number | null, b: number | null, tolerance = TOLERANCE) {
  if (a === null || b === null) return a === b;
  return Math.abs(a - b) < tolerance;
}

function time(
  where: string,
  mac: number | null,
  web: number | null,
  differences: string[]
) {
  if (!close(mac, web))
    differences.push(`${where}: Swift ${mac} s, Companion ${web} s`);
}

function same(
  where: string,
  mac: unknown,
  web: unknown,
  differences: string[]
) {
  const [a, b] = [JSON.stringify(mac), JSON.stringify(web)];
  if (a !== b) differences.push(`${where}: Swift ${a}, Companion ${b}`);
}
