// The comparison `just gpx parity` makes, on small reports made up here.
import { expect, test } from 'vitest';
import { compareReports } from '../parity/compare.ts';
import type { Entry, Place, Report } from '../parity/report.ts';

function place(): Place {
  return {
    name: 'Spring',
    kind: 'water',
    symbol: 'Water',
    note: null,
    lat: 53.6,
    lon: 13.2,
    elevation: 100,
    distance: 60,
    stop: 300,
    cutoff: 1800000000,
    unreadableCutoff: null,
    hidden: false,
    endsStage: false
  };
}

/** 120 m in 24 s, a waypoint with a cut-off and a finish without one. */
function entry(): Entry {
  return {
    status: 'read',
    sport: 'cycling',
    surface: ['gravel'],
    waypoints: [place()],
    plan: {
      movingEvery50m: [10, 20],
      moving: 24,
      elapsed: 30,
      arrivals: [12],
      margins: [600, null]
    }
  };
}

const refused: Entry = {
  status: 'refused',
  sport: null,
  surface: null,
  waypoints: null,
  plan: null
};

/** Changes one side of two equal reports of one file and returns the differences. */
function differences(change: (entry: Entry) => void) {
  const swift: Report = { files: { 'a.gpx': entry() } };
  const companion: Report = { files: { 'a.gpx': entry() } };
  change(companion.files['a.gpx']);
  return compareReports(swift, companion, ['a.gpx']).differences;
}

test('equal reports have no differences and are counted', () => {
  const files = { 'a.gpx': entry(), 'b.gpx': refused };
  expect(compareReports({ files }, { files }, ['a.gpx', 'b.gpx'])).toEqual({
    differences: [],
    waypoints: 1,
    plans: { cycling: 1 },
    samples: 2
  });
});

test('times may differ by less than 0.01 seconds', () => {
  expect(differences((e) => (e.plan!.moving = 24.009))).toEqual([]);
  expect(differences((e) => (e.plan!.moving = 24.011))).toEqual([
    'a.gpx: moving time: Swift 24 s, Companion 24.011 s'
  ]);
});

test('only the first differing moving time along a route is reported', () => {
  expect(differences((e) => (e.plan!.movingEvery50m = [11, 21]))).toEqual([
    'a.gpx: moving time at 50 m: Swift 10 s, Companion 11 s'
  ]);
});

const others: Partial<Place> = {
  name: 'Well',
  kind: 'food',
  symbol: null,
  note: 'Cold',
  lat: 53.7,
  lon: 13.3,
  elevation: null,
  distance: 61,
  stop: null,
  cutoff: 1800000001,
  unreadableCutoff: 'noon',
  hidden: true,
  endsStage: true
};

test.each(Object.entries(others))(
  'another %s of a waypoint is a difference',
  (field, value) => {
    const before = JSON.stringify(place()[field as keyof Place]);
    expect(
      differences((e) => Object.assign(e.waypoints![0], { [field]: value }))
    ).toEqual([
      `a.gpx: waypoint 1: ${field}: Swift ${before}, Companion ${JSON.stringify(value)}`
    ]);
  }
);

test('a waypoint may lie less than 0.01 m further along the track', () => {
  expect(differences((e) => (e.waypoints![0].distance = 60.009))).toEqual([]);
  expect(differences((e) => (e.waypoints![0].distance = null))).toEqual([
    'a.gpx: waypoint 1: distance: Swift 60, Companion null'
  ]);
});

test('a missing waypoint or a field left out of one is a difference', () => {
  expect(differences((e) => e.waypoints!.pop())).toEqual([
    'a.gpx: number of waypoints: Swift 1, Companion 0'
  ]);
  expect(
    differences((e) => {
      delete (e.waypoints![0] as Partial<Place>).note;
    })
  ).toEqual(['a.gpx: waypoint 1: Companion has no note']);
});

test('a missing sample, arrival or margin is a difference', () => {
  expect(
    differences((e) => {
      e.plan!.movingEvery50m.pop();
      e.plan!.arrivals.pop();
      e.plan!.margins.pop();
    })
  ).toEqual([
    'a.gpx: samples: Swift 2, Companion 1',
    'a.gpx: number of arrivals: Swift 1, Companion 0',
    'a.gpx: number of margins: Swift 2, Companion 1'
  ]);
});

test('a cut-off on one side only is a difference', () => {
  expect(differences((e) => (e.plan!.margins = [null, null]))).toEqual([
    'a.gpx: margins 1: Swift 600 s, Companion null s'
  ]);
});

test('a plan on one side only is a difference', () => {
  expect(differences((e) => (e.plan = null))).toEqual([
    'a.gpx: only Swift has a plan'
  ]);
});

test('a field one app leaves out is a difference', () => {
  expect(
    differences((e) => {
      delete (e as Partial<Entry>).surface;
    })
  ).toEqual(['a.gpx: Companion has no surface']);
});

test('a file read by one app and refused by the other is a difference', () => {
  const swift = { files: { 'a.gpx': entry() } };
  const companion = { files: { 'a.gpx': refused } };
  expect(compareReports(swift, companion, ['a.gpx']).differences).toContain(
    'a.gpx: status: Swift "read", Companion "refused"'
  );
});

test('both reports have to cover exactly the fixtures', () => {
  expect(
    compareReports(
      { files: { 'a.gpx': entry(), 'old.gpx': entry() } },
      { files: {} },
      ['a.gpx']
    ).differences
  ).toEqual([
    'old.gpx: only in the Swift report',
    'a.gpx: missing from the Companion report'
  ]);
});

test('a file the Mac app is known to misread is not compared', () => {
  const swift = { files: { 'a.gpx': { ...refused, status: 'knownIssue' } } };
  const companion = { files: { 'a.gpx': entry() } };
  expect(compareReports(swift as Report, companion, ['a.gpx'])).toEqual({
    differences: [],
    waypoints: 0,
    plans: {},
    samples: 0
  });
});
