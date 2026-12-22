// The demo and the simulator, in WebKit: the demo build never touches device
// location or saved rides.
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

function fixture(name: string) {
  return path.join(FIXTURES, name);
}

test('demo uses no device location or saved ride', async () => {
  const page = t.page;
  await t.openRide('waypoints/route-notes.gpx');
  await page.evaluate(
    "localStorage.setItem('gpeeks-companion:appearance', 'dark')"
  );
  await page.evaluate(
    "localStorage.setItem('gpeeks-companion:location-off', '1')"
  );
  await t.publish('demo');
  const demo = await t.context.newPage();
  await demo.addInitScript(`{
            window.touched = [];
            for (const [obj, keys] of [
                [navigator, ['permissions', 'geolocation', 'storage', 'serviceWorker']],
                [window, ['indexedDB', 'localStorage']]
            ]) {
                for (const key of keys) Object.defineProperty(obj, key, {
                    get() { touched.push(key); throw Error(key); }
                });
            }
        }`);
  await demo.goto(t.origin + '/demo/');
  await expect(demo.locator('#ride-title')).toHaveText('Evening ride', {
    timeout: 2000
  });
  await expect(demo.locator('#replace')).toBeVisible();
  await expect(demo.locator('#reload')).toBeHidden();
  await demo.locator('#settings').tap();
  await expect(demo.getByRole('radio', { name: 'System' })).toBeChecked();
  await demo.getByRole('radio', { name: 'Light' }).check();
  await demo.getByLabel('Track distance limit').selectOption('500');
  await demo.keyboard.press('Escape');
  await demo.locator('#timeline').tap();
  await expect(demo.locator('#gps-accuracy')).toHaveText('6 m');
  await demo.locator('#alarm-open').tap();
  await expect(demo.locator('#set-alarm')).toHaveText('Preview only');
  await expect(demo.locator('#alarm-sheet a[href]')).toHaveCount(0);
  expect(await demo.evaluate('touched')).toEqual([]);
  expect(
    await page.evaluate("localStorage.getItem('gpeeks-companion:appearance')")
  ).toBe('dark');
  await page.goto(t.url + '?demo=1');
  await t.expectRide(page, 'route-notes.gpx');
  await expect(page.locator('#replace')).toBeVisible();
});

test('simulator controls drive the timeline', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  const toggle = page.locator('#sim-toggle');
  const panel = page.locator('#sim-panel');
  await expect(panel).toBeHidden();
  // Play, pause and the time are in the pill, without the panel.
  const play = page.locator('#sim-play');
  const shown = page.locator('#sim-clock');
  await expect(shown).toBeVisible();
  await expect(shown).toHaveText('17:00');
  await page.locator('#sim-rate').evaluate((el) => {
    (el as HTMLSelectElement).value = '300';
    el.dispatchEvent(new Event('change'));
  });
  await play.tap();
  await expect(play).toHaveAccessibleName('Pause');
  await expect(shown).not.toHaveText('17:00');
  await play.tap();
  await expect(play).toHaveAccessibleName('Play');
  await expect(panel).toBeHidden();
  await page
    .locator('#sim-reset')
    .evaluate((el) => (el as HTMLElement).click());
  await toggle.tap();
  await expect(panel).toBeInViewport({ ratio: 1 });
  const here = page.locator('#here');
  await expect(here).toContainText('30.0 km left');
  const start = (await page.evaluate('rideTest.clock.now()')) as number;
  const position = page.locator('#sim-distance');
  const initial = Number(await position.inputValue());
  await page.locator('#sim-rate').selectOption('60');
  await play.tap();
  await toggle.tap();
  await expect(panel).toBeHidden();
  await page.waitForFunction(`rideTest.clock.now() > ${start + 5}`);
  await toggle.tap();
  await play.tap();
  await expect(play).toHaveAccessibleName('Play');
  expect(Number(await position.inputValue())).toBeGreaterThan(initial);
  const paused = (await page.evaluate('rideTest.clock.now()')) as number;
  const km = page.locator('#sim-km');
  await page.locator('#sim-next').tap();
  await expect(km).toContainText('30.0 /');
  await expect(here).toContainText('Reached');
  expect(await page.evaluate('rideTest.clock.now()')).toBeGreaterThan(paused);
  await page.locator('#sim-next').tap();
  await expect(km).toContainText('55.0 /');
  await expect(here).toContainText('Reached');
  await position.evaluate((el) => {
    (el as HTMLInputElement).value = 30000 as any;
    el.dispatchEvent(new Event('input'));
  });
  await expect(page.locator('#trip-distance')).toContainText('30.0');
  const signal = page.locator('#sim-signal');
  const accuracy = page.locator('#sim-accuracy');
  await signal.selectOption('off');
  await expect(here).toContainText('Off track');
  await signal.selectOption('lost');
  await expect(accuracy).toBeDisabled();
  await expect(page.locator('#gps-notice')).toContainText('GPS unavailable');
  await signal.selectOption('track');
  await accuracy.selectOption('120');
  await expect(page.locator('#gps-notice')).toContainText('Low GPS accuracy');
  await page.locator('#sim-reset').tap();
  await expect(page.locator('#gps-notice')).toBeHidden();
  await expect(here).toContainText('30.0 km left');
  expect(await page.evaluate('rideTest.clock.now()')).toBe(start);
  expect(Number(await position.inputValue())).toBe(initial);
  await page.locator('#sim-close').tap();
  await expect(panel).toBeHidden();
});

// The clock is the start time and the moving time to the place of the
// slider, at the speed set or by the estimate, so the same place has the
// same time however one drags. The sample starts at 17:00 at +02:00.
// With 20 km/h set, the 30 km to CP1 take 5400 s (a few more, as the track
// measures CP1 at 30.02 km) and 5 km take 900 s; at 5 km/h, 100 km take
// 20 h, from 18:00 to 14:00 the next day.
test('simulator jumps move the clock at the forecast speed', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  const here = page.locator('#here');
  await expect(here).toContainText('30.0 km left');
  const start = (await page.evaluate('rideTest.clock.now()')) as number;
  expect(start).toBe(Date.parse('2027-07-23T17:00:00+02:00') / 1000);
  const clock = () => page.evaluate('rideTest.clock.now()') as Promise<number>;
  const shown = page.locator('#sim-clock');
  await expect(shown).toHaveText('17:00');
  const position = page.locator('#sim-distance');
  const move = (metres: number) =>
    position.evaluate((el, metres) => {
      const input = el as HTMLInputElement;
      input.value = String(Number(input.value) + metres);
      input.dispatchEvent(new Event('input'));
    }, metres);
  // By the estimate, with no speed set, 30 km ahead and back is no time.
  await move(30_000);
  await move(-30_000);
  expect(await clock()).toBeCloseTo(start, 3);
  const setSpeed = (speed: number) =>
    page.evaluate((speed) => {
      const { app, location, clock } = rideTest;
      app.currentSession.applySpeed(speed, {
        distance: location.currentPosition.state.distance,
        now: clock.now()
      });
    }, speed);
  await setSpeed(20);
  const cp1 = (await page.evaluate(
    'rideTest.app.currentSession.ride.waypoints[0].distance'
  )) as number;
  expect(cp1).toBeCloseTo(30_000, -2);
  const atCp1 = start + (cp1 * 3.6) / 20;
  await page.locator('#sim-next').tap();
  await expect(here).toContainText('Reached');
  expect(await clock()).toBeCloseTo(atCp1, 3);
  await expect(shown).toHaveText('18:30');
  await move(5000);
  expect(await clock()).toBeCloseTo(atCp1 + 900, 3);
  // Back and forth, as a finger drags, ends where it began.
  for (const metres of [-5000, 3000, -3000, 5000, -5000]) await move(metres);
  expect(await clock()).toBeCloseTo(atCp1, 3);
  await expect(shown).toHaveText('18:30');
  await move(-10_000);
  expect(await clock()).toBeCloseTo(atCp1 - 1800, 3);
  await expect(shown).toHaveText('18:00');
  await setSpeed(5);
  await move(100_000);
  await expect(shown).toHaveText('14:00 +1');
  await move(-100_000);
  await expect(shown).toHaveText('18:00');
  await page.locator('#sim-reset').tap();
  await expect(shown).toHaveText('17:00');
  // Riding by the estimate with no speed set reaches CP1 at its planned
  // arrival, as the sample has no pause per hour.
  const planned = (await page.evaluate(
    'rideTest.app.currentSession.plan.waypoints[0].arrival'
  )) as number;
  await page.locator('#sim-next').tap();
  await expect(here).toContainText('Reached');
  expect(await clock()).toBeCloseTo(planned, 3);
  // Three hours earlier a start, three hours earlier the same place.
  const startField = page.locator('#sim-start');
  await expect(startField).toHaveValue('17:00');
  await startField.fill('14:00');
  expect(await clock()).toBeCloseTo(planned - 3 * 3600, 3);
  await expect(here).toContainText('Reached');
  await move(-cp1);
  expect(await clock()).toBeCloseTo(start - 3 * 3600, 3);
  await expect(shown).toHaveText('14:00');
  await page.locator('#sim-reset').tap();
  await expect(startField).toHaveValue('17:00');
  await expect(shown).toHaveText('17:00');
});

// A break taken in the simulator moves the clock and not the rider, and
// every forecast with it; going back before it undoes it. The sample's
// finish is planned at 23:07, CP1 at 18:15.
test('simulator break moves the clock and not the rider', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  const shown = page.locator('#sim-clock');
  const km = page.locator('#sim-km');
  const eta = page.locator('#trip-time');
  await expect(shown).toHaveText('17:00');
  await expect(eta).toHaveText('ETA 23:07');
  await page.locator('#sim-take-break').tap();
  await expect(shown).toHaveText('17:30');
  await expect(km).toContainText('0.0 /');
  await expect(eta).toHaveText('ETA 23:37');
  await page.locator('#sim-next').tap();
  await expect(shown).toHaveText('18:45');
  await page.locator('#sim-break').selectOption('3600');
  await page.locator('#sim-take-break').tap();
  await expect(shown).toHaveText('19:45');
  await expect(km).toContainText('30.0 /');
  await expect(eta).toHaveText('ETA 00:37 +1');
  const move = (metres: number) =>
    page.locator('#sim-distance').evaluate((el, metres) => {
      const input = el as HTMLInputElement;
      input.value = String(Number(input.value) + metres);
      input.dispatchEvent(new Event('input'));
    }, metres);
  await move(-1000);
  await move(1000);
  await expect(shown).toHaveText('19:45');
  await page.locator('#sim-reset').tap();
  await page.locator('#sim-next').tap();
  await expect(shown).toHaveText('18:15');
});

test('simulator custom file rewind and drag', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.locator('#replace').tap()
  ]);
  await chooser.setFiles(fixture('tracks/no-elevation.gpx'));
  await t.expectRide(page, 'no-elevation.gpx');
  await page.locator('#timeline').tap();
  const toggle = page.locator('#sim-toggle');
  const panel = page.locator('#sim-panel');
  const box = (await toggle.boundingBox())!;
  await page.mouse.move(box.x + 20, box.y + 20);
  await page.mouse.down();
  await page.mouse.move(42, 680, { steps: 8 });
  await page.mouse.up();
  await expect(panel).toBeHidden();
  expect((await page.locator('#sim-dock').boundingBox())!.x).toBeLessThan(60);
  await toggle.tap();
  await expect(panel).toBeInViewport({ ratio: 1 });
  await page.locator('#sim-next').tap();
  await expect(page.locator('#here')).toContainText('Finished!');
  await expect(page.locator('#sim-play')).toBeDisabled();
  await page.locator('#sim-distance').evaluate((el) => {
    (el as HTMLInputElement).value = 0 as any;
    el.dispatchEvent(new Event('input'));
  });
  await expect(page.locator('#sim-play')).toBeEnabled();
  await expect(page.locator('#here')).toContainText('To waypoint');
  await page.setViewportSize({ width: 320, height: 500 });
  await expect(panel).toBeInViewport({ ratio: 1 });
  await page.keyboard.press('Escape');
  await expect(panel).toBeHidden();
  await expect(page.locator('#ride-timeline')).toBeVisible();
  await page.keyboard.press('Escape');
  await page.locator('#timeline').tap();
  await toggle.tap();
  await expect(panel).toBeVisible();
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Evening ride');
});

test('demo clock positions and signal loss', async () => {
  await t.publish('demo');
  const page = t.page;
  await page.clock.install();
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await expect(page.locator('#here')).toContainText('30.0 km left');
  const start = (await page.evaluate('rideTest.clock.now()')) as number;
  // Places of the sample: 5 km along it, and CP1.
  const [lat, lon] = (await page.evaluate(() => {
    const { points } = rideTest.app.currentSession.ride;
    const p = points.find(
      (point: { distance: number }) => point.distance >= 5000
    )!;
    return [p.lat, p.lon];
  })) as [number, number];
  const cp1 = (await page.evaluate(() => {
    const p = rideTest.app.currentSession.ride.waypoints[0];
    return [p.lat, p.lon];
  })) as [number, number];
  const eta = await page.locator('#trip-time').innerText();
  // The sample is paused. Device time must not age its fix or advance its ETA.
  await page.clock.fastForward(120_000);
  await expect(page.locator('#gps-notice')).toBeHidden();
  expect(await page.evaluate('rideTest.clock.now()')).toBe(start);
  expect(await page.locator('#trip-time').innerText()).toBe(eta);
  await page.evaluate('rideTest.demoRide.advance(31)');
  await expect(page.locator('#gps-notice')).toContainText('out of date');
  await page.evaluate(
    ([latitude, longitude]) => {
      const { demoRide } = rideTest;
      demoRide.advance(569);
      demoRide.fix({ latitude, longitude });
    },
    [lat, lon]
  );
  await expect(page.locator('#gps-notice')).toBeHidden();
  await expect(page.locator('#trip-time')).not.toHaveText(eta);
  expect(
    await page.evaluate('rideTest.location.currentPosition.state.timestamp')
  ).toBe(start + 600);
  await page.locator('#pace').tap();
  await page.getByRole('button', { name: 'Apply from here' }).tap();
  expect(
    await page.evaluate('rideTest.app.currentSession.speedChanges.at(-1).now')
  ).toBe(start + 600);
  await page.evaluate(
    ([latitude, longitude]) => rideTest.demoRide.fix({ latitude, longitude }),
    [lat, lon + 0.003]
  );
  await expect(page.locator('#here')).toContainText('Off track');
  await page.evaluate(
    ([latitude, longitude]) =>
      rideTest.demoRide.fix({ latitude, longitude, accuracy: 120 }),
    [lat, lon]
  );
  await expect(page.locator('#gps-notice')).toContainText('Low GPS accuracy');
  await page.evaluate('rideTest.demoRide.fail()');
  await expect(page.locator('#gps-notice')).toContainText('GPS unavailable');
  await page.evaluate(
    ([latitude, longitude]) => rideTest.demoRide.fix({ latitude, longitude }),
    cp1
  );
  await expect(page.locator('#here')).toContainText('Reached');
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Evening ride');
  expect(await page.evaluate('rideTest.clock.now()')).toBe(start);
  expect(
    await page.evaluate('rideTest.app.currentSession.speedChanges.length')
  ).toBe(0);
});
