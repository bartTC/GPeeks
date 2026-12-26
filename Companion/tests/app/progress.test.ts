/**
 * WebKit cases for Documentation/companion-progress.md. Keep each describe
 * name identical to its level-two heading and each test name identical to
 * one Situation in that section. Change both files together. Assert the
 * behaviour independently of the prose. Proposed outcomes are design notes.
 * Run from the repository root with `just companion-test browser progress.test.ts`.
 */
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { expect } from '@playwright/test';
import { describe, test } from 'vitest';
import { expectClose } from '../support/assert.ts';
import { useCompanion, rideSaved } from '../support/companion.ts';
import { ROOT } from '../support/paths.ts';

// Compare Vitest's collected tests with the article, independently of the
// inputs and expected results below. The proposed states have no Situation column.
test('Every documented ride situation has exactly one regression test', async ({
  task
}) => {
  const article = await readFile(
    join(ROOT, 'Documentation/companion-progress.md'),
    'utf8'
  );
  const documented: string[] = [];
  let section = '';
  let situations = false;
  for (const line of article.replace(/<!--[\s\S]*?-->/g, '').split(/\r?\n/)) {
    if (line.startsWith('## ')) section = line.slice(3).trim();
    if (!line.startsWith('|')) {
      situations = false;
      continue;
    }
    const label = line.split('|')[1].trim();
    if (label === 'Situation') situations = true;
    else if (situations && !/^:?-+:?$/.test(label))
      documented.push(section + ' > ' + label);
  }
  const collected = task.file.tasks.flatMap((group) => {
    if (group.id === task.id) return [];
    if (group.type !== 'suite') return [group.name];
    return group.tasks.map((item) => {
      expect(item.type, item.name).toBe('test');
      expect(item.mode, item.name).not.toBe('todo');
      return group.name + ' > ' + item.name;
    });
  });
  expect(documented.length).toBeGreaterThan(0);
  for (const names of [documented, collected]) {
    const duplicates = names.filter((name, i) => names.indexOf(name) !== i);
    expect(duplicates, 'Duplicate ride situations').toEqual([]);
  }
  expect(collected.sort()).toEqual(documented.sort());
});

const t = useCompanion();
const checkpoints = 'waypoints/cutoffs-and-stops.gpx';
// Each return is measured from Lunch. CP1 is about 30 km before it,
// CP2 about 30 km ahead, and Finish about 130.1 km ahead.
async function checkPassages(modes: string[]) {
  for (const { metres, passed, next, reached } of [
    { metres: -31000, passed: 0, next: 'CP1 easy', reached: false },
    { metres: -500, passed: 1, next: 'Lunch', reached: false },
    { metres: 0, passed: 1, next: 'Lunch', reached: true },
    { metres: 150, passed: 1, next: 'Lunch', reached: false },
    { metres: 151, passed: 2, next: 'CP2 tight', reached: false },
    { metres: 32000, passed: 3, next: 'Hotel', reached: false },
    { metres: 130100, passed: 5, next: 'Finish', reached: false }
  ]) {
    const cases = await t.positionScenario(
      checkpoints,
      `
      const [cp, lunch, , hotel] = ride.waypoints;
      return ${JSON.stringify(modes)}.map(mode => {
        let rider = new RidePosition(session);
        if (mode.includes('detour'))
          rider.update(fix(cp.lat - north(2000), cp.lon, 100), 100);
        if (mode !== 'first fix')
          rider.update(fix(hotel.lat, hotel.lon + 1, 200), 200);
        if (mode === 'reopened detour') {
          const saved = rider.snapshot();
          rider = new RidePosition(session);
          rider.restore(saved);
        }
        const state = rider.update(fix(lunch.lat + north(${metres}), lunch.lon, 900), 900);
        const saved = rider.snapshot();
        return {mode, target: state.target.name, reached: !!state.at, finished: saved.finished,
          confirmed: saved.confirmed === state.target.id,
          editable: ride.waypoints.slice(0, 5).map(point => rider.canEditBreak(point))};
      });
    `
    );
    for (const row of cases) {
      expect(row, row.mode + ' at ' + metres + ' m').toMatchObject({
        target: next,
        reached,
        confirmed: true,
        finished: next === 'Finish'
      });
      expect(row.editable, row.mode + ' at ' + metres + ' m').toEqual(
        [0, 1, 2, 3, 4].map((i) => i >= passed)
      );
    }
  }
}

describe('Progress along the route', () => {
  test('New ride, no GPS reading', async () => {
    const plan = await t.positionScenario(
      checkpoints,
      `
      return {
        state: gps.state, saved: gps.snapshot(), first: gps.forecastOrPlan().next.id,
        firstId: ride.waypoints[0].id,
        editable: ride.waypoints.slice(0, 5).map(p => gps.canEditBreak(p))
      };
      `
    );
    expect(plan.state).toMatchObject({ status: 'waiting', distance: null });
    expect(plan.first).toBe(plan.firstId);
    expect(plan.saved).toBeNull();
    expect(plan.editable).toEqual([true, true, true, true, true]);
  });

  test('First reading off track', async () => {
    const first = await t.positionScenario(
      checkpoints,
      `
      const hotel = ride.waypoints[3];
      return gps.update(fix(hotel.lat, hotel.lon + 0.02, 100), 100);
      `
    );
    expect(first).toMatchObject({
      status: 'off-track',
      distance: 0,
      target: { name: 'CP1 easy' }
    });
    expectClose(first.offset, 1314, { delta: 5 });
    expectClose(first.remaining, 100100, { delta: 50 });
  });

  test('Further readings off track before joining', async () => {
    const fixes = await t.positionScenario(
      checkpoints,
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

  test('First match at a distinct start', async () => {
    const start = await t.positionScenario(
      checkpoints,
      'return move(ride.points[0],0,100);'
    );
    expect(start).toMatchObject({
      status: 'on-track',
      distance: 0,
      target: { name: 'CP1 easy' },
      at: null
    });
  });

  test('First match partway along the route', () =>
    checkPassages(['first fix', 'first off track']));
  test('Rider leaves the track', async () => {
    const away = await t.positionScenario(
      checkpoints,
      `
      const [, lunch, , hotel] = ride.waypoints;
      move(lunch, -500, 100);
      const state = gps.update(fix(hotel.lat, hotel.lon + 1, 200), 200);
      return {state, limit: lunch.distance, editable: gps.canEditBreak(lunch)};
      `
    );
    expect(away.state).toMatchObject({
      status: 'off-track',
      distance: away.limit,
      target: { name: 'Lunch' },
      at: null
    });
    expect(away.editable).toBe(true);
  });

  test('Rider rejoins the same leg', async () => {
    const result = await t.positionScenario(
      checkpoints,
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
    expect(result.back.target.name).toBe('Lunch');
    expectClose(result.back.remaining, 500, { delta: 1 });
    expect(result.done.status).toBe('finished');
    expect(result.finish.finish.arrival).toBe(20000);
  });

  test('Rider rejoins several legs ahead', () =>
    checkPassages(['detour', 'reopened detour']));
  test('Rider turns back before passage', async () => {
    const result = await t.positionScenario(
      checkpoints,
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

  // Ride past Lunch, turn around and return. Its 45 minutes must never be
  // charged again. The only remaining stop is the eight-hour night at Hotel.
  async function backtrack() {
    return t.positionScenario(
      checkpoints,
      `
      const lunch = ride.waypoints[1];
      session.applySpeed(25, {distance: 0, now: 100});
      move(lunch, -500, 100);
      move(lunch, 0, 180);
      move(lunch, 500, 300);
      return [0, -2000, 0, 500].map((m, i) => {
        const time = 600 + i * 300;
        const state = move(lunch, m, time);
        const forecast = gps.forecast(time);
        return {
          target: state.target.name, at: state.at, editable: gps.canEditBreak(lunch),
          remaining: state.remaining, stops: forecast.finish.stops, arrival: forecast.next.arrival
        };
      });
      `
    );
  }
  test('Rider returns to a passed waypoint', async () => {
    const [back] = await backtrack();
    expect(back).toMatchObject({
      target: 'CP2 tight',
      at: null,
      editable: false,
      stops: 8 * 3600
    });
  });

  test('Rider backtracks into the previous leg', async () => {
    const [back, earlier] = await backtrack();
    expectClose(earlier.remaining, 30023, { delta: 2 });
    expect(earlier.remaining).toBe(back.remaining);
    expect(earlier.editable).toBe(false);
    expectClose(earlier.arrival - back.arrival, 300, { delta: 0.001 });
  });

  test('Rider rejoins the current leg', async () => {
    const [back, , again, ahead] = await backtrack();
    expectClose(again.arrival - back.arrival, 600, { delta: 0.001 });
    expectClose(again.remaining - ahead.remaining, 500, { delta: 1 });
    expect(ahead).toMatchObject({
      target: 'CP2 tight',
      stops: 8 * 3600,
      editable: false
    });
  });

  test('Stale, inaccurate or ambiguous reading', async () => {
    const states = await t.positionScenario(
      checkpoints,
      `
      const end = ride.points.at(-1);
      const read = (lon, time, accuracy, now) => {
        const state = gps.update(fix(end.lat, lon, time, accuracy), now);
        return [state.status, state.distance, state.target.name, gps.snapshot()];
      };
      return [read(end.lon + 1, 100, 5, 100), read(end.lon, 110, 51, 110),
        read(end.lon, 120, 5, 151), read(end.lon + 1, 160, 5, 160)];
    `
    );
    expect(states).toEqual([
      ['off-track', 0, 'CP1 easy', null],
      ['inaccurate', 0, 'CP1 easy', null],
      ['stale', 0, 'CP1 easy', null],
      ['off-track', 0, 'CP1 easy', null]
    ]);
  });

  test('App reopens', async () => {
    await t.mockRideLocation();
    await t.openRide(checkpoints);
    const before = await t.page.evaluate(() => {
      sendFix(53.155, 13.09);
      const gps = rideTest.location.currentPosition;
      rideTest.location.editBreak(gps.session.ride.waypoints[3], 1200);
      return gps.state.distance;
    });
    await rideSaved(t.page);
    await t.page.reload();
    await t.expectRide(t.page, 'cutoffs-and-stops.gpx');
    const saved = await t.page.evaluate(() => {
      const gps = rideTest.location.currentPosition;
      const [, lunch, , hotel] = gps.session.ride.waypoints;
      return [
        gps.state.distance,
        gps.state.target.name,
        gps.canEditBreak(lunch),
        hotel.stop
      ];
    });
    expect(saved).toEqual([before, 'CP2 tight', false, 1200]);
  });

  test('Ride resets', async () => {
    const page = t.page;
    await t.mockRideLocation();
    await t.openRide('waypoints/evening-ride.gpx');
    await page.evaluate('sendFix(53.1455,13.09)');
    await page.evaluate(() => {
      const { app, location } = rideTest;
      const session = app.currentSession;
      location.editBreak(session.ride.waypoints[0], 1200);
      session.applySpeed(21, { distance: 10000, now: Date.now() / 1000 });
    });
    await page.evaluate('sendFix(54.3155,13.09)');
    await expect(page.locator('#location')).toHaveText('Ride finished');
    const previous = await page.evaluate(
      async () => (await rideTest.storage.loadRide()).file.id
    );
    await page.locator('#settings').tap();
    const confirm = page.locator('#ride-reset');
    await page.locator('#reset-ride').tap();
    await confirm.getByRole('button', { name: 'Cancel' }).tap();
    await expect(page.locator('#location')).toHaveText('Ride finished');
    await page.locator('#reset-ride').tap();
    await confirm.getByRole('button', { name: 'Reset ride' }).tap();
    await expect(page.locator('#preferences')).toBeHidden();
    // Neither a callback from the previous watch nor an old tab may restore the finish.
    await page.evaluate('sendFix(54.3155,13.09)');
    expect(
      await page.evaluate(
        (id) =>
          rideTest.storage.updateRide(id, { progress: { finished: true } }),
        previous
      )
    ).toBe(false);
    expect(
      await page.evaluate(() => rideTest.location.currentPosition.last)
    ).toBeNull();
    await rideSaved(page);
    await page.reload();
    await t.expectRide(page, 'evening-ride.gpx');
    expect(await page.evaluate('typeof window.sendFix')).toBe('undefined');
    expect(
      await page.evaluate(() => {
        const session = rideTest.app.currentSession;
        return [
          session.ride.waypoints[0].stop,
          session.speed,
          session.speedChanges[0].distance,
          session.trail.length,
          rideTest.location.currentPosition.index
        ];
      })
    ).toEqual([1200, 21, 0, 0, 0]);
    await page.locator('#timeline').tap();
    await expect(page.locator('#here')).toContainText('30.0 km');
    await page
      .locator('#gps-notice')
      .getByRole('button', { name: 'Enable' })
      .tap();
    await page.evaluate('sendFix(53.1455,13.09)');
    await expect(page.locator('#here')).toContainText('20.0 km left');
    await rideSaved(page);
    await page.reload();
    await t.expectRide(page, 'evening-ride.gpx');
    await page.waitForFunction('typeof window.sendFix === "function"');
  });
});

// Small routes near the equator. Coordinates are metres north and east
// of the origin. A station refers to the index of a track point.
type Point = [north: number, east: number];
async function openRoute(
  points: Point[],
  stations: number[] = [],
  selected?: number
) {
  const page = t.page;
  const start = Date.UTC(2027, 6, 23, 6);
  await page.clock.setFixedTime(new Date(start));
  await t.mockRideLocation();
  await page.goto(t.url);
  const degrees = (m: number) => (m * 180) / (Math.PI * 6371000);
  const coords = ([n, e]: Point) => `lat="${degrees(n)}" lon="${degrees(e)}"`;
  const stops = stations
    .map(
      (i) => `<wpt ${coords(points[i])}><name>Station ${i}</name>
    <extensions><g:waypoint xmlns:g="urn:gpeeks:gpx:1" kind="food" stop="30"${selected === undefined ? '' : ' distance="' + selected + '" '}/></extensions></wpt>`
    )
    .join('');
  const track = points.map((point) => `<trkpt ${coords(point)}/>`).join('');
  await page.setInputFiles('#file', {
    name: 'route.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(
      `<gpx version="1.1">${stops}<trk><trkseg>${track}</trkseg></trk></gpx>`
    )
  });
  await t.expectRide(page, 'route.gpx');
  await page.waitForFunction(() => typeof window.sendFix === 'function');
  return async (
    seconds: number,
    north: number,
    east: number,
    heading: number | null = null
  ) => {
    await page.clock.setFixedTime(new Date(start + seconds * 1000));
    return page.evaluate(
      ({ lat, lon, heading }) => {
        sendFix(lat, lon, 5, 6, heading);
        const gps = rideTest.location.currentPosition;
        return { ...gps.state, passed: gps.index, saved: gps.snapshot() };
      },
      { lat: degrees(north), lon: degrees(east), heading }
    );
  };
}

async function reopenRoute() {
  await rideSaved(t.page);
  await rideSaved(t.page);
  await t.page.reload();
  await t.expectRide(t.page, 'route.gpx');
  await t.page.waitForFunction(() => typeof window.sendFix === 'function');
}

describe('A waypoint at a figure-eight crossing', () => {
  // The two visits to (0,0) run east and south respectively.
  const eight = (selected?: number) =>
    openRoute(
      [
        [0, -1000],
        [0, 0],
        [0, 1000],
        [1000, 1000],
        [1000, 0],
        [0, 0],
        [-1000, 0],
        [-1000, -1000],
        [0, -1000]
      ],
      [1],
      selected
    );
  async function firstPass() {
    const fix = await eight();
    await fix(0, 0, -200);
    await fix(25, 0, 0);
    const after = await fix(50, 0, 200);
    return { fix, after };
  }
  test('Stop assigned to the second crossing at km 5', async () => {
    const fix = await eight(5000);
    await fix(0, 0, -200);
    const first = await fix(25, 0, 0);
    expect(first).toMatchObject({ at: null, passed: 0 });
    expectClose(first.remaining, 4000, { delta: 0.1 });
    expect(await fix(50, 0, 200)).toMatchObject({ passed: 0 });
    await fix(600, 200, 0);
    expect(await fix(625, 0, 0)).toMatchObject({
      at: { name: 'Station 1', stop: 1800 },
      passed: 0
    });
  });

  test('First reading at the crossing, no heading', async () => {
    const fix = await eight();
    expect(await fix(0, 0, 0)).toMatchObject({
      status: 'ambiguous',
      distance: null,
      passed: 0,
      saved: null
    });
  });

  test('First crossing after a clear approach from km 0.8, 25 seconds earlier', async () => {
    const fix = await eight();
    await fix(0, 0, -200);
    const crossing = await fix(25, 0, 0);
    expect(crossing).toMatchObject({
      status: 'on-track',
      at: { name: 'Station 1', stop: 1800 },
      passed: 0
    });
    expectClose(crossing.distance, 1000, { delta: 0.1 });
  });

  test('Rider continues to km 1.2 on a straight road', async () => {
    const { after } = await firstPass();
    expect(after).toMatchObject({
      passed: 1,
      target: { id: 'finish' },
      at: null
    });
    expectClose(after.remaining, 6800, { delta: 0.1 });
  });

  test('Second crossing after a clear approach from km 4.8, 25 seconds earlier', async () => {
    const { fix } = await firstPass();
    await fix(600, 200, 0);
    const crossing = await fix(625, 0, 0);
    expect(crossing).toMatchObject({
      status: 'on-track',
      target: { id: 'finish' },
      at: null,
      passed: 1
    });
    expectClose(crossing.remaining, 3000, { delta: 0.1 });
  });

  test('Last reading at km 1.2, then the crossing several minutes later without a heading', async () => {
    const { fix, after } = await firstPass();
    const unclear = await fix(600, 0, 0);
    expect(unclear).toMatchObject({
      status: 'ambiguous',
      distance: after.distance,
      passed: 1,
      target: { id: 'finish' },
      saved: after.saved
    });
  });

  test('Next clear reading at km 5.2', async () => {
    const { fix } = await firstPass();
    await fix(600, 0, 0);
    const clear = await fix(625, -200, 0);
    expect(clear).toMatchObject({
      status: 'on-track',
      target: { id: 'finish' },
      passed: 1
    });
    expectClose(clear.remaining, 2800, { delta: 0.1 });
  });

  test('First passage unconfirmed, heading identifies km 5', async () => {
    const fix = await eight();
    await fix(0, 0, -200);
    const crossing = await fix(600, 0, 0, 180);
    expectClose(crossing.matched, 5000, { delta: 0.1 });
    expect(crossing).toMatchObject({
      target: { name: 'Station 1' },
      remaining: 0,
      at: null,
      passed: 0
    });
    expect(await fix(625, -200, 0)).toMatchObject({
      passed: 1,
      target: { id: 'finish' }
    });
  });
});

// Three sides of a square, optionally returning to Start on the fourth.
function square(loop: boolean, stations: number[] = [], side = 1112) {
  const points: Point[] = [
    [0, 0],
    [side, 0],
    [side, side],
    [0, side]
  ];
  if (loop) points.push([0, 0]);
  return openRoute(points, stations);
}

describe('Routes with distinct start and finish points', () => {
  test('No intermediate waypoints', async () => {
    const fix = await square(false);
    expect(await fix(0, 0, 0)).toMatchObject({
      status: 'on-track',
      distance: 0,
      target: { id: 'finish' }
    });
  });

  test('Rider follows the route to the finish', async () => {
    const fix = await square(false, [1]);
    await fix(0, 0, 0);
    expect((await fix(200, 1112, 0)).at.name).toBe('Station 1');
    expect((await fix(400, 1112, 1112)).passed).toBe(1);
    expect((await fix(600, 0, 1112)).status).toBe('finished');
  });
  async function finishWithoutStops(shortcut: boolean) {
    const fix = await square(false);
    expect(await fix(0, 0, 0)).toMatchObject({
      status: 'on-track',
      distance: 0,
      target: { id: 'finish' }
    });
    if (shortcut) {
      expect((await fix(120, 556, 556)).status).toBe('off-track');
      expect((await fix(300, -222, 1112)).status).toBe('off-track');
      await expect(t.page.locator('#location')).toHaveText('Live location');
    } else {
      await reopenRoute();
    }
    expect((await fix(600, 0, 1112)).status).toBe('finished');
    await expect(t.page.locator('#location')).toHaveText('Ride finished');
  }
  test('Rider takes a shortcut from start to finish', () =>
    finishWithoutStops(true));
  test('App stays closed between start and finish', () =>
    finishWithoutStops(false));
  test('First reading at the finish', async () => {
    const fix = await square(false, [1, 2]);
    expect(await fix(0, 0, 1112)).toMatchObject({
      status: 'finished',
      passed: 2,
      saved: { finished: true }
    });
  });

  test('Nearest point is the finish, but the rider is off track', async () => {
    const fix = await square(false);
    expect(await fix(0, -222, 1112)).toMatchObject({
      status: 'off-track',
      distance: 0,
      saved: null
    });
  });

  test('All intermediate waypoints skipped', async () => {
    const fix = await square(false, [1, 2]);
    await fix(0, 0, 0);
    const finish = await fix(600, 0, 1112);
    expect(finish).toMatchObject({
      status: 'finished',
      passed: 2,
      at: null,
      saved: { target: 'finish', visited: false }
    });
  });
});

// These groups exercise the current rules. In particular a fix on the
// final approach cannot reveal whether the rider really completed a lap.
describe('Loops with intermediate waypoints', () => {
  const loop = () => square(true, [1, 2]);
  test('First reading at the shared start and finish', async () => {
    const fix = await loop();
    expect(await fix(0, 0, 0)).toMatchObject({
      status: 'ambiguous',
      passed: 0,
      saved: null
    });
  });

  test('Repeated readings at the start', async () => {
    const fix = await loop();
    await fix(0, 0, 0);
    expect(await fix(10, 0, 0)).toMatchObject({
      status: 'ambiguous',
      passed: 0,
      saved: null
    });
  });

  test('GPS drift towards the final approach', async () => {
    const fix = await loop();
    await fix(0, 0, 0);
    // Both legs remain plausible within the reported 5 m accuracy.
    // A larger drift can mimic a real arrival. Its handling is still open.
    expect(await fix(5, 0, 4)).toMatchObject({
      status: 'ambiguous',
      passed: 0,
      saved: null
    });
  });

  test('First clear match partway around the loop', async () => {
    const fix = await loop();
    expect(await fix(0, 1112, 556)).toMatchObject({
      status: 'on-track',
      passed: 1,
      target: { name: 'Station 2' }
    });
  });

  test('Rider leaves the start off track and returns without a route match', async () => {
    const fix = await loop();
    await fix(0, 0, 0);
    expect((await fix(60, 556, 556)).status).toBe('off-track');
    expect(await fix(180, 0, 0)).toMatchObject({
      status: 'ambiguous',
      distance: 0,
      passed: 0,
      saved: null
    });
  });

  test('Several waypoints passed before returning', async () => {
    const fix = await loop();
    await fix(0, 1112, 556);
    const last = await fix(300, 0, 222);
    expect(last.passed).toBe(2);
    expect(await fix(900, 0, 0)).toMatchObject({
      status: 'ambiguous',
      distance: last.distance,
      passed: 2,
      target: { id: 'finish' }
    });
  });

  test('Last waypoint passed, app reopened at the shared point', async () => {
    const fix = await loop();
    const last = await fix(0, 0, 222);
    await reopenRoute();
    expect(await fix(10, 0, 0)).toMatchObject({
      status: 'ambiguous',
      distance: last.distance,
      passed: 2,
      target: { id: 'finish' }
    });
  });

  test('App closed for the entire loop', async () => {
    const fix = await loop();
    await fix(0, 0, 0);
    await reopenRoute();
    expect(await fix(3600, 0, 0)).toMatchObject({
      status: 'ambiguous',
      passed: 0,
      saved: null
    });
  });
});

describe('Loops without intermediate waypoints', () => {
  test('First reading at the shared point', async () => {
    const fix = await square(true);
    expect((await fix(0, 0, 0)).status).toBe('ambiguous');
    expect((await fix(1, 0, 0, 0)).status).toBe('on-track');
  });

  test('Rider stays at the start for an hour', async () => {
    const fix = await square(true);
    expect((await fix(0, 0, 0)).status).toBe('ambiguous');
    expect((await fix(3600, 0, 0)).status).toBe('ambiguous');
    await expect(t.page.locator('#location')).toHaveText('Live location');
  });

  test('Rider goes off track and returns without riding on the route', async () => {
    const fix = await square(true);
    await fix(0, 0, 0);
    expect((await fix(90, 556, 556)).status).toBe('off-track');
    expect(await fix(300, 0, 0)).toMatchObject({
      status: 'ambiguous',
      distance: 0,
      saved: null
    });
  });

  test('Clear match midway around the loop', async () => {
    const fix = await square(true);
    const midway = await fix(0, 1112, 1112);
    expect(midway.status).toBe('on-track');
    expectClose(midway.saved.distance, 2224, { delta: 0.1 });
  });

  test('Clear final approach followed by arrival', async () => {
    const fix = await square(true);
    expect((await fix(0, 222, 0)).status).toBe('on-track');
    const returning = await fix(900, 0, 222);
    expect(returning.status).toBe('on-track');
    expectClose(returning.remaining, 222, { delta: 1 });
    expect((await fix(915, 0, 0)).status).toBe('finished');
    await expect(t.page.locator('#location')).toHaveText('Ride finished');
  });

  test('Last match 222 m before the finish, arrival 10 minutes later', async () => {
    const fix = await square(true);
    await fix(0, 0, 222);
    const late = await fix(600, 0, 0);
    expect(late.status).toBe('ambiguous');
    expectClose(late.remaining, 222, { delta: 1 });
  });
  test.each([
    [
      'Last match at km 95 of a 100 km loop, then the shared point',
      0,
      5000,
      95000
    ],
    [
      'Last match at km 2 of the same loop, then the shared point',
      2000,
      0,
      2000
    ]
  ] as const)('%s', async (_, north, east, metres) => {
    const fix = await square(true, [], 25000);
    const prior = await fix(0, north, east);
    expectClose(prior.distance, metres, { delta: 1 });
    expect(await fix(3600, 0, 0)).toMatchObject({
      status: 'ambiguous',
      distance: prior.distance,
      saved: prior.saved
    });
  });

  test('Only the start and finish were observed', async () => {
    const fix = await square(true);
    // A northbound start is clear. A later stationary fix at the same
    // coordinates could be either end of the route.
    expect(await fix(0, 0, 0, 0)).toMatchObject({
      status: 'on-track',
      distance: 0
    });
    expect(await fix(3600, 0, 0)).toMatchObject({
      status: 'ambiguous',
      distance: 0,
      saved: { finished: false }
    });
  });
});
