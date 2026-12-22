// When the rider was where: the trail a ride keeps for the colours of the
// road ridden, in Node.
import { expect, test } from 'vitest';
import { RideSession } from '../../src/lib/forecast.ts';
import type { Ride } from '../../src/lib/types.ts';

/** A ride with nothing in it: the trail needs none of it. */
const session = () =>
  new RideSession({
    points: [],
    waypoints: [],
    segments: [],
    totalDistance: 0,
    settings: null
  } as unknown as Ride);

test('a point for each 100 m ridden on, the last one moving within them', () => {
  const ride = session();
  ride.pass(0, 1000);
  ride.pass(150, 1030);
  ride.pass(200, 1040);
  ride.pass(240, 1050);
  ride.pass(300, 1060);
  expect(ride.trail).toEqual([
    { distance: 0, time: 1000 },
    { distance: 150, time: 1030 },
    { distance: 240, time: 1050 },
    { distance: 300, time: 1060 }
  ]);
});

test('staying keeps the arrival and moves the latest time on', () => {
  const ride = session();
  ride.pass(0, 1000);
  ride.pass(500, 1100);
  ride.pass(500, 1200);
  ride.pass(500, 1300);
  ride.pass(500, 1300);
  expect(ride.trail).toEqual([
    { distance: 0, time: 1000 },
    { distance: 500, time: 1100 },
    { distance: 500, time: 1300 }
  ]);
});

test('going back, or back in time, drops what lies past it', () => {
  const ride = session();
  for (const [distance, time] of [
    [0, 1000],
    [1000, 1200],
    [2000, 1400],
    [3000, 1600]
  ])
    ride.pass(distance, time);
  // Back to 1.5 km, as the simulator's slider goes, with its clock.
  ride.pass(1500, 1300);
  expect(ride.trail).toEqual([
    { distance: 0, time: 1000 },
    { distance: 1000, time: 1200 },
    { distance: 1500, time: 1300 }
  ]);
  // The same place at an earlier time: the rider was not there yet.
  ride.pass(1500, 1250);
  expect(ride.trail.at(-1)).toEqual({ distance: 1500, time: 1250 });
  expect(ride.trail).toHaveLength(3);
});
