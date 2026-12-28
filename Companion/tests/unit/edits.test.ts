import { upcomingPoints } from '../../src/lib/breaks.ts';
import { routeRows } from '../../src/lib/route-rows.ts';
import { expect, test } from 'vitest';
import {
  editedTime,
  readEdits,
  RideProperties,
  wallTime
} from '../../src/lib/edits.ts';
import type { Ride } from '../../src/lib/types.ts';

test('cut-offs use the plan offset without changing an untouched instant', () => {
  const start = '2027-07-23T23:40:00+02:00';
  const cutoff = '2027-07-23T22:15:12Z';
  expect(wallTime(Date.parse(cutoff) / 1000, start)).toBe('2027-07-24T00:15');
  expect(editedTime('2027-07-24T00:15', cutoff, start)).toBe(cutoff);
  expect(editedTime('2027-07-24T00:20', cutoff, start)).toBe(
    '2027-07-24T00:20:00+02:00'
  );
  expect(editedTime('2027-02-30T00:20', cutoff, start)).toBeUndefined();
  expect(editedTime('', cutoff, start)).toBeNull();
});

test('damaged overrides cannot replace geometry, erase a name or invent a type', () => {
  const point = {
    id: 1,
    name: 'Well',
    kind: 'water',
    distance: 500,
    cutoff: '2027-07-23T22:15:00Z',
    endsStage: false
  };
  const ride = {
    waypoints: [point],
    settings: null,
    notes: 'GPX'
  } as unknown as Ride;
  const properties = new RideProperties(ride);
  const edits = readEdits(ride, {
    start: 'bad',
    notes: '',
    waypoints: {
      1: {
        name: ' ',
        kind: 'rocket',
        note: 'Refill',
        cutoff: null,
        distance: 0
      },
      2: { name: 'Lost' }
    }
  } as Parameters<typeof readEdits>[1]);
  expect(edits).toEqual({
    notes: '',
    waypoints: { 1: { note: 'Refill', cutoff: null } }
  });
  properties.apply(edits);
  expect(ride.waypoints[0]).toBe(point);
  expect(point).toMatchObject({
    name: 'Well',
    distance: 500,
    note: 'Refill',
    cutoff: null
  });
  properties.apply({ waypoints: { 1: { kind: 'checkpoint' } } });
  expect(point.endsStage).toBe(true);
  properties.apply({});
  expect(point).toMatchObject({
    kind: 'water',
    endsStage: false,
    cutoff: '2027-07-23T22:15:00Z'
  });
  expect(ride.notes).toBe('GPX');
});

test('the list and break preview have one finish even with multiple endpoint pins', () => {
  const ride = {
    totalDistance: 1000,
    points: [{ distance: 0 }, { distance: 1000 }],
    settings: { cutoff: '2027-07-24T11:00:00Z' },
    waypoints: [
      { id: 1, name: 'Water', distance: 990, endsStage: true },
      { id: 2, name: 'Pin', distance: 1000, cutoff: '2027-07-24T09:00:00Z' },
      { id: 3, name: 'Hotel', distance: 1000, cutoff: '2027-07-24T10:00:00Z' }
    ]
  } as unknown as Ride;
  expect(routeRows(ride).map((row) => row.id)).toEqual(['start', 1, 'finish']);
  const stops = upcomingPoints(ride, 0);
  expect(stops.map((row) => row.name)).toEqual(['Water', 'Hotel']);
  expect(stops.at(-1)?.cutoff).toBe('2027-07-24T11:00:00Z');
});
