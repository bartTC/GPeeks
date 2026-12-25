// Following a ride's position along the track, checked against the Python suite's scenarios.
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { expectClose } from '../support/assert.ts';
import {
  openTimelineWithoutTimes,
  useCompanion
} from '../support/companion.ts';

const t = useCompanion();

test('a late fix cannot move the rider back or replace the last fix on resume', async () => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
    const lunch = ride.waypoints[1];
    const current = move(lunch, 500, 100);
    const older = fix(lunch.lat, lunch.lon, 99);
    const late = gps.update(older, 101);
    gps.unavailable('waiting');
    const resumed = gps.update(older, 102);
    return {current, late, resumed, fresh: move(lunch, 550, 103)};
  `
  );
  expect(result.current.target.name).toBe('CP2 tight');
  expect(result.late).toEqual(result.current);
  expect(result.resumed.status).toBe('stale');
  expect(result.resumed.distance).toBe(result.current.distance);
  expect(result.fresh.distance).toBeGreaterThan(result.current.distance);
});

test.each([
  ['unknown target', { target: 'missing' }],
  ['unknown confirmed waypoint', { confirmed: 'missing' }],
  ['negative distance', { distance: -1 }],
  ['distance beyond the target', { distance: 200000 }],
  ['future timestamp', { timestamp: Date.UTC(2100, 0, 1) / 1000 }],
  ['finish at an intermediate stop', { finished: true }]
] as const)('restore ignores progress with %s', async (_, damage) => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
    move(ride.waypoints[1], -500, 100);
    const saved = gps.snapshot();
    const restored = new RidePosition(session);
    restored.restore({...saved, ...${JSON.stringify(damage)}});
    const damaged = restored.snapshot();
    restored.restore(saved);
    return {damaged, restored: restored.state.target.name};
  `
  );
  expect(result.damaged).toBeNull();
  expect(result.restored).toBe('Lunch');
});

test('position projects inside edges without bridging gaps', async () => {
  const midpoint = await t.positionScenario(
    'tracks/two-points.gpx',
    `
            const [a, b] = ride.points;
            const p = gps.update(fix((a.lat + b.lat)/2, a.lon, 100), 100);
            return [p.status, p.distance / ride.totalDistance, p.offset];
        `
  );
  expect(midpoint[0]).toBe('on-track');
  expectClose(midpoint[1], 0.5);
  expectClose(midpoint[2], 0);
  const gap = await t.positionScenario(
    'tracks/two-segments.gpx',
    `
            const a = ride.segments[0].at(-1), b = ride.segments[1][0];
            return gps.update(fix((a.lat + b.lat)/2, a.lon, 100), 100);
        `
  );
  expect(gap.status).toBe('off-track');
  expect(gap.offset).toBeGreaterThan(990);
  const crossing = await t.positionScenario(
    'tracks/antimeridian.gpx',
    `
            return gps.update(fix(-16.8, -179.9995, 100), 100);
        `
  );
  expect(crossing.status).toBe('on-track');
  expectClose(crossing.distance, 10700, { delta: 50 });
});

test('position distant repeated road shows off track in timeline', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('tracks/same-climb-twice.gpx');
  // A point 600.26 km south of the repeated base of the climb, so that the
  // distance has to be rounded up to 600.3 km. The top is another 5.004 km
  // away. Both visits are equally near, but neither is within the track limit.
  await page.evaluate(
    'sendFix(54.2705 - 600260 * 180 / (Math.PI * 6371000), 13.09)'
  );
  await openTimelineWithoutTimes(page);
  const here = page.locator('#leg-focus #here');
  const notice = page.locator('#gps-notice');
  await expect(here).toContainText('Off track', { timeout: 1500 });
  await expect(here).toContainText('600.3 km from track');
  await expect(page.locator('#position')).toContainText(
    'Off track by 600.3 km'
  );
  await expect(here).toContainText('605.3 km direct');
  await expect(here).toContainText('Times are approximate');
  await expect(notice).toBeHidden();
  await page.evaluate('sendFix(54.2795, 13.09)');
  await expect(notice).toContainText('Route position unclear');
  await page.evaluate('sendFix(54.2795, 13.093)');
  await expect(here).toContainText('Off track');
  await expect(notice).toBeHidden();
  await page.getByRole('button', { name: 'More', exact: true }).tap();
  await page.getByRole('button', { name: 'Back to dashboard' }).tap();
  await page.locator('#settings').tap();
  await page.getByLabel('Track distance limit').selectOption('250');
  await page.getByRole('button', { name: 'Close settings' }).tap();
  await page.locator('#timeline').tap();
  await expect(notice).toContainText('Route position unclear');
});

test('position off track tie keeps progress on the return leg', async () => {
  const result = await t.positionScenario(
    'tracks/same-climb-twice.gpx',
    `
            const here = ride.points[10];
            const back = gps.update(fix(here.lat, here.lon, 100, 5, 180), 100);
            const far = gps.update(fix(here.lat, here.lon + 9, 4000), 4000);
            const poor = gps.update(fix(here.lat, here.lon + 9, 4010, 100), 4010);
            return [back, far, poor];
        `
  );
  expect(result.length).toBe(3);
  const [back, far, poor] = result;
  expect(far.status).toBe('off-track');
  expect(far.distance).toBe(back.distance);
  expect(far.target).toEqual(back.target);
  expect(poor.status).toBe('inaccurate');
});

test('position repeated road requires evidence', async () => {
  const result = await t.positionScenario(
    'tracks/same-climb-twice.gpx',
    `
            const here = ride.points[10];
            const unknown = gps.update(fix(here.lat, here.lon, 100), 100);
            const returning = gps.update(fix(here.lat, here.lon, 110, 5, 180), 110);
            const nearby = move(here, -10, 112);
            const afterGap = move(here, -20, 4000);
            return [unknown, returning, nearby, afterGap];
        `
  );
  expect(result.length).toBe(4);
  const [unknown, returning, nearby, afterGap] = result;
  expect(unknown.status).toBe('ambiguous');
  expect(unknown.distance).toBeNull();
  expectClose(returning.distance, 9000, { delta: 10 });
  expect(nearby.distance).toBeGreaterThan(returning.distance);
  expect(afterGap.status).toBe('ambiguous');
  expect(afterGap.timestamp).toBe(112);
});

test('position break and departure', async () => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
            const lunch = ride.waypoints[1];
            session.applySpeed(30, {distance: 0, now: 100});
            const approach = move(lunch, -500, 100);
            const expected = gps.forecast(100).next.departure;
            const arrive = move(lunch, -100, 148);
            const wait = gps.forecast(760).wait;
            const edge = move(lunch, 150, 770);
            const poor = move(lunch, 300, 771, 200);
            const past = move(lunch, 151, 772);
            const drift = move(lunch, 95, 773);
            const through = new RidePosition(session);
            through.update(fix(lunch.lat - north(500), lunch.lon, 100), 100);
            const resumed = through.update(fix(lunch.lat + north(4000), lunch.lon, 3600), 3600);
            return {approach, arrive, edge, poor, past, drift, resumed, wait, expected,
                later: through.forecast(3600), planned: lunch.stop};
        `
  );
  expect(result.approach.target.name).toBe('Lunch');
  expect(result.approach.at).toBeNull();
  expect(result.wait).toBe(result.expected - 760);
  expect(result.planned).toBe(2700);
  for (const key of ['arrive', 'edge', 'poor']) {
    expect(result[key].at.name).toBe('Lunch');
  }
  expect(result.poor.status).toBe('inaccurate');
  for (const key of ['past', 'drift', 'resumed']) {
    expect(result[key].at).toBeNull();
    expect(result[key].target.name).toBe('CP2 tight');
  }
  expect(result.later.wait).toBe(0);
  expect(result.later.next.stops).toBe(0);
});

test('position uses both boundaries in both directions for every waypoint radius', async () => {
  const cases = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
      const cp = ride.waypoints[0];
      return [[50,75],[100,150],[250,300],[500,550]].map(([radius,outer]) => {
        const tracker = new RidePosition(session, {arrivalRadiusMeters:radius});
        let time = 0;
        function state(m, accuracy = 5) {
          time += 60;
          const p = tracker.update(fix(cp.lat + north(m), cp.lon, time, accuracy),time);
          return p.target.id !== cp.id ? 'passed' : p.at ? 'reached' : 'approach';
        }
        return [state(-radius-1),state(-radius),state(-outer),state(-outer-1,200),
          state(-outer-1),state(-radius-1),state(-radius),state(outer),state(outer+1),state(-outer-1)];
      });
    `
  );
  for (const states of cases)
    expect(states).toEqual([
      'approach',
      'reached',
      'reached',
      'reached',
      'approach',
      'approach',
      'reached',
      'reached',
      'passed',
      'passed'
    ]);
});

test('returning to a break keeps the original departure across a reload', async () => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
      const lunch = ride.waypoints[1];
      session.applySpeed(30, {distance: 0, now: 100});
      move(lunch,-500,100);
      const expected = gps.forecast(100).next.departure;
      move(lunch,-98,150);
      move(lunch,-160,750);
      const back = gps.forecast(750);
      const resumed = new RidePosition(session);
      resumed.restore(gps.snapshot());
      resumed.update(fix(lunch.lat-north(120), lunch.lon, 760),760);
      const again = resumed.forecast(760);
      resumed.update(fix(lunch.lat-north(98), lunch.lon, 770),770);
      const wait = resumed.forecast(770).wait;
      resumed.update(fix(lunch.lat-north(160), lunch.lon, 4000),4000);
      const expired = resumed.forecast(4000);
      return {expected,back,again,wait,expired};
    `
  );
  for (const forecast of [result.back, result.again]) {
    expect(forecast.next.departure).toBe(result.expected);
    expectClose(
      forecast.waypoints[1].stops,
      result.expected - forecast.next.arrival
    );
  }
  expect(result.wait).toBe(result.expected - 770);
  expect(result.expired.next.departure).toBe(result.expired.next.arrival);
  expect(result.expired.waypoints[1].stops).toBe(0);
});

test('returning to a stop first seen on arrival keeps the wait unknown', async () => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
      const lunch = ride.waypoints[1];
      move(lunch, 0, 100);
      // Outside the outer radius in a straight line, but only 130 m back on the route.
      const east = lunch.lon + north(90) / Math.cos(lunch.lat * Math.PI / 180);
      const near = gps.update(fix(lunch.lat-north(130), east, 150),150);
      const off = gps.update(fix(lunch.lat-north(170), east + 0.01, 200),200);
      move(lunch,-160,250);
      const back = gps.forecast(250);
      move(lunch,-95,300);
      return {near,off,back,again:gps.forecast(300)};
    `
  );
  expect(result.near.at.name).toBe('Lunch');
  expect(result.off.status).toBe('off-track');
  expect(result.off.at.name).toBe('Lunch');
  expect(result.back.next.departure).toBeNull();
  expect(result.back.waypoints[1].stops).toBe(0);
  expect(result.back.approximate).toBe(true);
  expect(result.again.wait).toBe(0);
  expect(result.again.approximate).toBe(true);
});

test('position custom radii and first check during stop', async () => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
            const [cp, lunch] = ride.waypoints;
            gps.setLimits({arrivalRadiusMeters: 250});
            const before = move(cp, -265, 50);
            const cpVisit = move(cp, -250, 60);
            const at = move(lunch, -245, 4000);
            const first = new RidePosition(session);
            first.update(fix(lunch.lat, lunch.lon, 5000), 5000);
            const unknown = first.forecast(5000);
            const hold = move(lunch, 300, 4500);
            const leave = move(lunch, 301, 4501);
            return {before,cpVisit,at,unknown,hold,leave};
        `
  );
  expect(result.before.at).toBeNull();
  expect(result.cpVisit.at.name).toBe('CP1 easy');
  expect(result.at.at.name).toBe('Lunch');
  expect(result.unknown.wait).toBe(0);
  expect(result.unknown.approximate).toBeTruthy();
  expect(result.hold.at.name).toBe('Lunch');
  expect(result.leave.at).toBeNull();
});

test('position off track quality and finish', async () => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
            const lunch = ride.waypoints[1], end = ride.points.at(-1);
            const east = m => lunch.lon + north(m) / Math.cos(lunch.lat * Math.PI / 180);
            move(lunch,-500,100);
            const initialMargin = gps.forecast(100).critical.margin;
            const boundary = gps.update(fix(lunch.lat - north(500), east(90), 101),101);
            const outside = gps.update(fix(lunch.lat + north(500), east(180), 110),110);
            const rough = gps.forecast(110);
            const bad = move(end,0,120,1000);
            const stale = gps.update(fix(end.lat,end.lon,121),180);
            const back = move(lunch,-500,580);
            const eta = gps.forecast(580);
            const done = move(end,0,20000);
            return {initialMargin,boundary,outside,rough,bad,stale,back,eta,done,finish:gps.forecast(21000)};
        `
  );
  expect(result.boundary.status).toBe('on-track');
  const outside = result.outside;
  expect(outside.status).toBe('off-track');
  expect(outside.target.name).toBe('Lunch');
  expectClose(outside.remaining, 531, { delta: 2 });
  expect(result.rough.approximate).toBeTruthy();
  expect(result.rough.next.id).toBe(outside.target.id);
  expectClose(result.initialMargin - result.eta.critical.margin, 480);
  expect(result.bad.status).toBe('inaccurate');
  expect(result.stale.status).toBe('stale');
  expect(result.bad.distance).toBe(outside.distance);
  expect(result.back.status).toBe('on-track');
  expect(result.done.status).toBe('finished');
  expect(result.finish.finish.arrival).toBe(20000);
});

test('Further readings off track before joining', async () => {
  const fixes = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
    const [cp, lunch, , hotel] = ride.waypoints;
    return [[hotel, 101], [lunch, 4000], [ride.points.at(-1), 1000000],
      [cp, 200]].map(([point, east], i) => {
      const time = 100 + i * 60;
      const lon = point.lon + north(east) / Math.cos(point.lat * Math.PI / 180);
      const state = gps.update(fix(point.lat, lon, time), time);
      const forecast = gps.forecast(time);
      return {state, saved: gps.snapshot(), next: forecast.next.id,
        approximate: forecast.approximate, stops: forecast.finish.stops,
        editable: gps.canEditBreak(cp)};
    });
  `
  );
  for (const fix of fixes) {
    expect(fix.state).toMatchObject({
      status: 'off-track',
      distance: 0,
      matched: 0,
      at: null,
      target: { name: 'CP1 easy' }
    });
    expect(fix.saved).toBeNull();
    expect(fix.next).toBe(fix.state.target.id);
    expect(fix.approximate).toBe(true);
    expect(fix.stops).toBe((45 + 480) * 60);
    expect(fix.editable).toBe(true);
  }
  expectClose(fixes[0].state.offset, 101, { delta: 0.01 });
  expectClose(fixes[3].state.remaining, 200, { delta: 1 });
});

test('a saved provisional target from an older ride cannot pass a waypoint', async () => {
  const result = await t.positionScenario(
    'waypoints/cutoffs-and-stops.gpx',
    `
      const [cp, lunch] = ride.waypoints;
      gps.restore({confirmed: cp.id, target: lunch.id, distance: lunch.distance - 500,
        timestamp: 100, at: false, finished: false});
      const saved = gps.snapshot();
      const off = gps.update(fix(lunch.lat, lunch.lon + 1, 200), 200);
      return {saved, off};
    `
  );
  expect(result.saved).toBeNull();
  expect(result.off.distance).toBe(0);
  expect(result.off.target.name).toBe('CP1 easy');
});

test('the timeline and break editor agree before joining and after skipping stops', async () => {
  const page = t.page;
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  const fix = (lat: number, lon: number) =>
    page.evaluate(([lat, lon]) => sendFix(lat, lon), [lat, lon]);
  const target = page.locator('#leg-focus .target strong');
  const checks = page.locator('.waypoint-pin').filter({ hasText: '✓' });
  const here = page.locator('#here');
  const lunch = page.getByRole('button', { name: 'Lunch', exact: true });
  const editor = page.locator('#map-detail .break-field');

  // Nearest to Hotel, a hundred kilometres past the first checkpoint.
  await fix(53.7755, 13.11);
  await page.locator('#timeline').tap();
  await expect(here).toBeVisible();
  await expect(here).toContainText('Off track');
  await expect(here).toContainText('1.3 km from track');
  await expect(here).toContainText('100.1 km direct');
  await expect(target).toBeVisible();
  await expect(target).toHaveText('CP1 easy');
  await expect(checks).toHaveCount(0);
  await expect(page.locator('.start .waypoint-pin')).toBeHidden();
  await expect(page.locator('#rider')).toBeVisible();
  const start = (await page.locator('.start .waypoint-pin').boundingBox())!;
  const rider = (await page.locator('#rider').boundingBox())!;
  expectClose(rider.y, start.y, { delta: 1 });
  await lunch.tap();
  await expect(editor).toBeVisible();
  await page.getByRole('button', { name: 'Close details' }).tap();

  // Join between CP1 and Lunch. A detour near Finish cannot pass Lunch.
  await fix(53.0555, 13.09);
  await expect(target).toHaveText('Lunch');
  await expect(here).not.toContainText('Off track');
  await fix(54.3155, 13.11);
  await expect(here).toContainText('Off track');
  await expect(target).toHaveText('Lunch');
  await expect(checks).toHaveCount(2); // Start and CP1
  await fix(53.55, 13.09);
  await expect(target).toHaveText('Hotel');
  await expect(here).not.toContainText('Off track');
  await expect(checks).toHaveCount(4); // Start, CP1, Lunch, CP2
  await expect(lunch).toBeVisible();
  await expect(lunch).toHaveText('✓');
  await lunch.tap();
  await expect(page.locator('#point-title')).toBeVisible();
  await expect(page.locator('#point-title')).toHaveText('Lunch');
  await expect(editor).toBeHidden();
});

test('position track limit and uncertainty', async () => {
  const results = await t.positionScenario(
    'tracks/two-points.gpx',
    `
            const a = ride.points[0];
            const east = m => a.lon + north(m) / Math.cos(a.lat * Math.PI / 180);
            const check = (m, time, accuracy) => gps.update(fix(a.lat, east(m), time, accuracy),time);
            const edge = check(100, 100, 50);
            const off = check(101, 110, 8);
            gps.setLimits({trackLimitMeters: 250});
            const back = check(101, 120, 8);
            const poor = check(500, 140, 51);
            const invalid = check(500, 150, NaN);
            return [edge,off,back,poor,invalid];
        `
  );
  expect(results.map((p: any) => p.status)).toEqual([
    'on-track',
    'off-track',
    'on-track',
    'inaccurate',
    'unavailable'
  ]);
  expect(results.at(-1).timestamp).toBe(120);
});

test('a slow hiker can advance on a known leg without trusting a heading at a crossing', async () => {
  const [unknown, located, next] = await t.positionScenario(
    'tracks/same-climb-twice.gpx',
    `
 const here=ride.points[10];
 const slow=(time,lat)=>{
 const update=fix(lat,here.lon,time,5,0);
 update.coords.speed=0.5;
 return gps.update(update,time);
 };
 const unknown=slow(100,here.lat);
 const located=gps.update(fix(here.lat,here.lon,110,5,180),110);
 return [unknown,located,slow(130,here.lat-north(10))];
 `
  );
  expect(unknown.status).toBe('ambiguous');
  expectClose(located.distance, 9000, { delta: 10 });
  expectClose(next.distance - located.distance, 10, { delta: 1 });
});
