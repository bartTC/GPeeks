// Ride checks of the Companion, in WebKit: speed changes, live stops, file opening and the open dialog through a rotation.
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { expectClose, nulls } from '../support/assert.ts';
import {
  openTimelineWithoutTimes,
  useCompanion,
  rideSaved
} from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';
import { openSpeedRide, speedScenarios } from '../support/speed.ts';

const t = useCompanion();

function fixture(name: string) {
  return path.join(FIXTURES, name);
}

test.each(speedScenarios)(
  'GPS fixes at $kmh km/h keep the saved 25 km/h forecast across a reload',
  async ({ kmh, afterHalfHour, afterHour }) => {
    const { page } = t;
    await t.mockRideLocation();
    await page.clock.setFixedTime('2027-07-23T09:00:00+02:00');
    await page.goto(t.url);
    const finish = await openSpeedRide(t);
    const average = page.locator('#pace .speed');
    const fix = async (km: number, arrival: string) => {
      await page.waitForFunction(() => typeof window.sendFix === 'function');
      await page.evaluate(
        ({ km, kmh }) => {
          sendFix(53 + (km * 1000) / 111195, 13, 5, kmh / 3.6);
        },
        { km, kmh }
      );
      await expect(page.locator('#here')).toContainText(
        `${(56 - km).toFixed(1)} km left`
      );
      await expect(finish).toBeVisible();
      await expect(finish).toHaveText(arrival);
      await expect(average).toBeVisible();
      await expect(average).toHaveText('Ø 25 km/h');
    };
    await fix(0, '11:14');
    await page.clock.setFixedTime('2027-07-23T09:30:00+02:00');
    await fix(kmh / 2, afterHalfHour);

    // Reopen the saved ride with no intervening GPS readings.
    await page.clock.setFixedTime('2027-07-23T10:00:00+02:00');
    await rideSaved(page);
    await page.reload();
    await t.expectRide(page, '56km.gpx');
    await page.locator('#timeline').tap();
    await expect(average).toBeVisible();
    await expect(average).toHaveText('Ø 25 km/h');
    await fix(kmh, afterHour);
    const saved = await page.evaluate(
      async () => (await rideTest.storage.loadRide()).session.speed
    );
    expect(saved).toMatchObject({ speed: 25, distance: 0 });
  }
);

test('one ride average preserves the climb and descent in the forecast', async () => {
  await t.openRide('waypoints/evening-ride.gpx');
  const result = await t.page.evaluate(() => {
    const s = rideTest.app.currentSession;
    const start = { distance: 0, now: 0 };
    const plan = s.forecast(start);
    const preview = s.forecast({ ...start, speed: 21 });
    const before = s.forecast(start);
    const applied = s.applySpeed(21, start);
    const summit = s.forecast({ distance: 15000, now: 4000 });
    return { plan, preview, before, applied, summit };
  });
  const { plan, preview, before, applied, summit } = result;
  expect(plan.speed).toBeCloseTo(22.9, 1);
  expect(before).toEqual(plan);
  expect(preview).toEqual(applied);
  expect(applied.speed).toBe(21);
  expect(summit.speed).toBe(21);
  expect(applied.finish.moving).toBeCloseTo(
    (applied.finish.distance * 3.6) / 21,
    5
  );
  const uphill = applied.next.moving - summit.next.moving;
  expect(uphill).toBeGreaterThan((15000 * 3.6) / 21);
  expect(summit.next.moving).toBeLessThan(
    ((summit.next.distance - 15000) * 3.6) / 21
  );
  expect(summit.finish.arrival).toBeCloseTo(
    4000 + applied.finish.moving - uphill,
    5
  );
});

test('a new file never inherits speed or invents missing rider settings', async () => {
  await t.openRide('waypoints/evening-ride.gpx');
  await t.page.evaluate(() =>
    rideTest.app.currentSession.applySpeed(30, { distance: 0, now: 0 })
  );
  for (const file of [
    'tracks/line-10km.gpx',
    'files/settings-odd.gpx',
    'tracks/no-elevation.gpx'
  ]) {
    await t.openRide(file);
    const page = t.page;
    await openTimelineWithoutTimes(page);
    await expect(page.locator('#pace')).toHaveText(
      'Set average speed for an estimate'
    );
    await expect(page.locator('.finish .timing:not(:empty)')).toHaveCount(0);
    await page.locator('#pace').tap();
    await expect(page.locator('#speed-whole')).toHaveAttribute(
      'aria-valuenow',
      '25'
    );
    await expect(
      page.getByRole('button', { name: 'Apply from here' })
    ).toBeEnabled();
    await page.keyboard.press('Escape');
    await expect(page.locator('.finish .timing:not(:empty)')).toHaveCount(0);
    await expect(page.locator('#pace')).toHaveText(
      'Set average speed for an estimate'
    );
    await page.keyboard.press('Escape');
  }
});

test('speed changes apply from here', async () => {
  await t.openRide('tracks/no-elevation.gpx');
  const result = nulls(
    await t.page.evaluate(async () => {
      const { currentSession: s, currentRide: ride } = (window as any).rideTest
        .app;
      const start = { distance: 0, now: 1000 };
      const before = s.forecast(start);
      const first = s.applySpeed('30', start);
      const slower = s.applySpeed('28,5', { distance: 2000, now: 1240 });
      const preview = s.forecast({ distance: 2000, now: 1240, speed: 30 });
      const after = s.forecast({ distance: 2000, now: 1240 });
      const later = s.applySpeed(30, { distance: 4850, now: 1600 });
      const finish = s.forecast({ distance: ride.totalDistance, now: 3000 });
      const invalid = ['', '0', '-1', '28.51', '100', '28 km/h', Infinity].map(
        (speed) => {
          try {
            s.applySpeed(speed, start);
            return false;
          } catch (e) {
            return e instanceof RangeError;
          }
        }
      );
      return {
        before,
        first,
        slower,
        preview,
        after,
        later,
        finish,
        invalid,
        changes: s.speedChanges
      };
    })
  );
  expect(result.before).toBeNull();
  const eta = result.first.finish.arrival;
  expectClose(result.preview.finish.arrival, eta);
  expect(result.slower).toEqual(result.after);
  // 2.85 km took 360 s instead of 342 s. Going back to 30 must keep the lost 18 s.
  expectClose(result.later.finish.arrival, eta + 18);
  expect(result.changes.map((x: any) => x.speed)).toEqual([30, 28.5, 30]);
  expect(result.invalid.every(Boolean)).toBeTruthy();
  expect(result.finish.finish.elapsed).toBe(0);
  expect(result.finish.finish.arrival).toBe(3000);
});

test('finish needs no speed or remaining wait', async () => {
  await t.openRide('tracks/no-elevation.gpx');
  const result = nulls(
    await t.page.evaluate(async () => {
      const { currentSession: session, currentRide: ride } = (window as any)
        .rideTest.app;
      const atFinish = {
        distance: ride.totalDistance,
        now: 3000,
        departure: 3200
      };
      const forecast = session.forecast(atFinish);
      try {
        session.applySpeed(28, atFinish);
      } catch (e) {
        if (!(e instanceof RangeError)) throw e;
      }
      return [forecast, session.speedChanges];
    })
  );
  expect(result.length).toBe(2);
  const [forecast, changes] = result;
  expect(forecast).not.toBeNull();
  expect(forecast.finish.elapsed).toBe(0);
  expect(forecast.finish.arrival).toBe(3000);
  expect(changes).toEqual([]);
});

test('live stops and midnight', async () => {
  await t.page.goto(t.url);
  const result = nulls(
    await t.page.evaluate(async () => {
      const { RideSession } = (window as any).rideTest.forecast;
      const ride = {
        points: [],
        totalDistance: 30000,
        settings: { pauseMinutes: 10, cutoff: '2027-07-24T01:00:00Z' },
        waypoints: [
          {
            id: 1,
            distance: 5000,
            stop: 900,
            cutoff: '2027-07-24T01:30:00+02:00'
          },
          { id: 2, distance: 10000, stop: 300, hidden: true },
          { id: 3, distance: 15000, cutoff: '2027-07-24T00:10:00Z' },
          { id: 4, distance: 15000, stop: 600, cutoff: '2027-07-24T00:05:00Z' },
          // The route closes at 01:00. An earlier time on its finish pin cannot trigger a second warning.
          {
            id: 5,
            distance: 30000,
            stop: 7200,
            cutoff: '2027-07-24T00:01:00Z'
          },
          { id: 6, distance: null, stop: 7200 }
        ]
      };
      const s = new RideSession(ride);
      const now = Date.parse('2027-07-23T23:00:00Z') / 1000;
      const start = s.applySpeed(30, { distance: 0, now });
      const halt = s.forecast({
        distance: 0,
        now: now + 600,
        approximate: true
      });
      const at = { distance: 5000, now: now + 1200 };
      const unknown = s.forecast(at);
      const remaining = s.forecast({ ...at, departure: start.next.departure });
      const overrun = s.forecast({
        ...at,
        now: now + 1800,
        departure: start.next.departure
      });
      const through = s.forecast({ distance: 5500, now: now + 660 });
      const preview = s.forecast({ ...at, departure: at.now + 1800 });
      return {
        start,
        halt,
        unknown,
        remaining,
        overrun,
        through,
        preview,
        again: s.forecast(at)
      };
    })
  );
  const start = result.start;
  expect(start.next.margin).toBe(1200);
  expect(start.next.state).toBe('ok');
  expect(start.finish.elapsed).toBe(3600 + 1800);
  expect(start.finish.margin).toBe(1800);
  expect(start.waypoints.length).toBe(5);
  expect(start.waypoints[2].arrival).toBe(start.waypoints[3].arrival);
  expect(start.critical.id).toBe(4);
  expect(start.critical.margin).toBe(900);
  expect(result.halt.critical.margin).toBe(300);
  expect(result.halt.approximate).toBeTruthy();
  expect(result.unknown.approximate).toBeTruthy();
  expect(result.unknown.finish.elapsed).toBe(3000 + 900);
  expect(result.remaining.finish.arrival).toBe(start.finish.arrival);
  expect(result.overrun.finish.arrival).toBe(start.finish.arrival + 300);
  expect(result.through.finish.arrival).toBe(start.finish.arrival - 900);
  expect(result.preview.critical.margin).toBe(-600);
  expect(result.preview.critical.state).toBe('late');
  expect(result.unknown).toEqual(result.again);
});

test('segments and coordinates', async () => {
  const page = t.page;
  await page.goto(t.url);
  const a = '<trkpt lat="-90" lon="180"/>';
  const b = '<trkpt lat="90" lon="-180"/>';
  const track = `<trk><trkseg>${a}${b}</trkseg></trk>`;
  const invalid = [
    `<!DOCTYPE gpx><gpx>${track}</gpx>`,
    `<gpx><extensions>${track}</extensions></gpx>`,
    `<gpx><trk xmlns="urn:other"><trkseg>${a}${b}</trkseg></trk></gpx>`
  ];
  for (const value of ['', ' ', 'NaN', '0x10', '90.1', '-91']) {
    invalid.push(`<gpx><rte><rtept lat="${value}" lon="0"/></rte></gpx>`);
  }
  invalid.push('<gpx><rte><rtept lat="0" lon="-180.1"/></rte></gpx>');
  const valid = `<gpx><wpt lat="0" lon="1"/>${track}</gpx>`;
  const results = nulls(
    await page.evaluate(
      async (cases) => {
        const { parseGPX } = (window as any).rideTest.gpx;
        return cases.map((xml) => parseGPX(xml));
      },
      [valid, ...invalid]
    )
  );
  expect(results[0].points.length).toBe(2);
  expect(results[0].waypoints.length).toBe(1);
  invalid.forEach((xml, index) => {
    expect(results[index + 1], xml).toBeNull();
  });
});

test('only a continuous line can replace the current ride', async () => {
  const page = t.page;
  await page.goto(t.url);
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.getByRole('button', { name: 'Open GPX' }).click()
  ]);
  await chooser.setFiles(fixture('tracks/route.gpx'));
  await t.expectRide(page, 'route.gpx');
  await expect(page.locator('#ride-points b')).toHaveText('0');
  expect(await page.evaluate('rideTest.app.currentRide.points.length')).toBe(
    11
  );
  await page.setInputFiles('#file', []); // Cancel.
  await t.expectRide(page, 'route.gpx');

  const point = '<trkseg><trkpt lat="3" lon="4"/></trkseg>';
  const singletons = {
    name: 'gap.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(`<gpx><trk>${point}${point}</trk></gpx>`)
  };
  for (const file of [
    fixture('tracks/one-point.gpx'),
    singletons,
    fixture('broken/truncated.gpx')
  ]) {
    await page.setInputFiles('#file', file as any);
    await expect(
      page.getByRole('dialog', { name: 'Cannot open GPX' })
    ).toBeVisible();
    await t.expectRide(page, 'route.gpx');
    expect(
      await page.evaluate(
        async () => (window as any).rideTest.app.currentRide.kind
      )
    ).toBe('route');
    await page.keyboard.press('Escape');
  }
  await page.setInputFiles('#file', fixture('waypoints/finish-at-the-top.gpx'));
  await t.expectRide(page, 'finish-at-the-top.gpx');
  await expect(page.locator('#ride-points b')).toHaveText('1');
  expect(await page.evaluate('rideTest.app.currentRide.points.length')).toBe(
    101
  );
  await expect(page.getByRole('button', { name: 'Replace GPX' })).toBeEnabled();
});

test('read failure and retry of same file', async () => {
  const page = t.page;
  await page.goto(t.url);
  await page.evaluate(() => {
    const read = FileReader.prototype.readAsText;
    FileReader.prototype.readAsText = function () {
      FileReader.prototype.readAsText = read;
      this.dispatchEvent(new Event('error'));
    };
  });
  const file = fixture('tracks/two-points.gpx');
  await page.setInputFiles('#file', file);
  await expect(page.getByRole('dialog')).toContainText('downloaded');
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.getByRole('button', { name: 'Choose another file' }).click()
  ]);
  await chooser.setFiles(file);
  await expect(page.locator('#ride-title')).toHaveText('Two points');
  await expect(page.locator('#file')).toHaveValue('');
});

test('long filename is plain text and stays on screen', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.goto(t.url);
  const name = '<b>' + 'x'.repeat(140) + '.gpx';
  await page.setInputFiles('#file', {
    name,
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(
      readFileSync(fixture('tracks/long-600km.gpx'), 'utf8').replace(
        '</metadata>',
        '<extensions><gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Long ride</gpeeks:notes></extensions></metadata>'
      )
    )
  });
  await t.expectRide(page, name);
  expect(await page.evaluate('rideTest.app.currentRide.points.length')).toBe(
    6001
  );
  await expect(page.locator('#ride-points b')).toHaveText('0');
  await openTimelineWithoutTimes(page);
  await page.getByRole('button', { name: 'Ride notes' }).tap();
  await expect(page.locator('#ride-notes strong')).toHaveText(name);
  expect(
    await page
      .locator('#ride-notes')
      .evaluate((el: Element) => el.scrollWidth <= el.clientWidth)
  ).toBeTruthy();
});

test('rotation preserves the open dialog', async () => {
  const page = t.page;
  await page.goto(t.url);
  await page.locator('#location').click();
  await page.setViewportSize({ width: 844, height: 390 });
  const upright = page.getByRole('dialog', { name: 'Turn your phone upright' });
  await expect(upright).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(upright).toBeVisible();
  await page.setViewportSize({ width: 320, height: 568 });
  await expect(upright).toBeHidden();
  await page.getByRole('button', { name: 'Close location' }).click();
  await expect(page.getByRole('button', { name: 'Open GPX' })).toBeInViewport();
});

test('the mph wheels preserve the ride plan and convert a changed speed once', async () => {
  const page = t.page;
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#settings').tap();
  await page.getByRole('radio', { name: 'Imperial' }).check();
  await page.keyboard.press('Escape');
  await page.locator('#timeline').tap();
  await expect(page.locator('.leg.current')).toHaveText('18.7 mi');
  await expect(page.locator('#pace .speed')).toHaveText('Ø 14.2 mph');
  await expect(page.locator('#pace .gain')).toHaveText('975 ft');
  await page.locator('#pace').tap();
  const whole = page.getByRole('spinbutton', { name: 'Whole mph' });
  const fraction = page.getByRole('spinbutton', { name: 'Tenths' });
  const submit = page.getByRole('button', { name: 'Apply from here' });
  await expect(whole).toHaveAttribute('aria-valuenow', '14');
  await expect(fraction).toHaveAttribute('aria-valuenow', '2');
  await expect(page.locator('#speed-finish')).toHaveText('23:07');
  await submit.tap();
  expect(await page.evaluate(() => rideTest.app.currentSession.speed)).toBe(
    22.9
  );
  await page.locator('#pace').tap();
  await whole.press('End');
  await fraction.press('End');
  await expect(whole).toHaveAttribute('aria-valuenow', '62');
  await expect(fraction).toHaveAttribute('aria-valuenow', '1');
  await whole.pressSequentially('18');
  await fraction.press('Home');
  await expect(page.locator('#speed-finish')).not.toHaveText('23:07');
  await submit.tap();
  await expect(page.locator('#pace .speed')).toHaveText('Ø 18 mph');
  expect(await page.evaluate(() => rideTest.app.currentSession.speed)).toBe(29);
  await rideSaved(page);
  await page.reload();
  await page.locator('#settings').tap();
  await page.getByRole('radio', { name: 'Metric' }).check();
  await page.keyboard.press('Escape');
  await page.locator('#timeline').tap();
  await expect(page.locator('#pace .speed')).toHaveText('Ø 29 km/h');
});
