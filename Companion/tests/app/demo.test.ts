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
  await expect(demo.locator('#ride-title')).toHaveText('Cutoffs and stops', {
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
  await toggle.tap();
  await expect(panel).toBeInViewport({ ratio: 1 });
  const here = page.locator('#here');
  await expect(here).toContainText('10.0 km left');
  const start = (await page.evaluate('rideTest.clock.now()')) as number;
  const position = page.locator('#sim-distance');
  const initial = Number(await position.inputValue());
  await page.locator('#sim-rate').selectOption('60');
  const play = page.locator('#sim-play');
  await play.tap();
  await toggle.tap();
  await expect(panel).toBeHidden();
  await page.waitForFunction(`rideTest.clock.now() > ${start + 5}`);
  await toggle.tap();
  await play.tap();
  await expect(play).toHaveText('Play');
  expect(Number(await position.inputValue())).toBeGreaterThan(initial);
  const paused = (await page.evaluate('rideTest.clock.now()')) as number;
  await page.locator('#sim-next').tap();
  await expect(here).toContainText('Planned break');
  expect(await page.evaluate('rideTest.clock.now()')).toBeGreaterThan(paused);
  await page.locator('#sim-next').tap();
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
  await expect(here).toContainText('10.0 km left');
  expect(await page.evaluate('rideTest.clock.now()')).toBe(start);
  expect(Number(await position.inputValue())).toBe(initial);
  await page.locator('#sim-close').tap();
  await expect(panel).toBeHidden();
});

// A jump moves the clock by the time the distance takes at the forecast's
// speed, forwards and back, so the same place has the same time however one
// drags the slider. With 20 km/h set, the 10 km from the start of the sample
// to Lunch take 1800 s and 5 km take 900 s. The panel shows the clock in the
// offset of the planned start, +02:00, so the sample's noon UTC is 14:00 on
// the day of the start; at 5 km/h, 100 km take 20 h, to 10:00 the next day.
test('simulator jumps move the clock at the forecast speed', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  const here = page.locator('#here');
  await expect(here).toContainText('10.0 km left');
  const start = (await page.evaluate('rideTest.clock.now()')) as number;
  // By the estimate, with no speed set, 30 km ahead and back is no time.
  await page.locator('#sim-distance').evaluate((el) => {
    const input = el as HTMLInputElement;
    for (const metres of [30_000, -30_000]) {
      input.value = String(Number(input.value) + metres);
      input.dispatchEvent(new Event('input'));
    }
  });
  expect(await page.evaluate('rideTest.clock.now()')).toBeCloseTo(start, 3);
  const setSpeed = (speed: number) =>
    page.evaluate((speed) => {
      const { app, location, clock } = rideTest;
      app.currentSession.applySpeed(speed, {
        distance: location.currentPosition.state.distance,
        now: clock.now()
      });
    }, speed);
  await setSpeed(20);
  const clock = () => page.evaluate('rideTest.clock.now()') as Promise<number>;
  const shown = page.locator('#sim-clock');
  await expect(shown).toHaveText('14:00');
  const position = page.locator('#sim-distance');
  const move = (metres: number) =>
    position.evaluate((el, metres) => {
      const input = el as HTMLInputElement;
      input.value = String(Number(input.value) + metres);
      input.dispatchEvent(new Event('input'));
    }, metres);
  await page.locator('#sim-next').tap();
  await expect(here).toContainText('Planned break');
  expect(await clock()).toBeCloseTo(start + 1800, 3);
  await expect(shown).toHaveText('14:30');
  await move(5000);
  expect(await clock()).toBeCloseTo(start + 2700, 3);
  // Back and forth, as a finger drags, ends where it began.
  for (const metres of [-5000, 3000, -3000, 5000, -5000]) await move(metres);
  await expect(here).toContainText('Planned break');
  expect(await clock()).toBeCloseTo(start + 1800, 3);
  await expect(shown).toHaveText('14:30');
  await move(-10_000);
  expect(await clock()).toBeCloseTo(start, 3);
  await expect(shown).toHaveText('14:00');
  await setSpeed(5);
  await move(100_000);
  await expect(shown).toHaveText('10:00 +1');
  await move(-100_000);
  await expect(shown).toHaveText('14:00');
  await page.locator('#sim-reset').tap();
  await expect(shown).toHaveText('14:00');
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
  expect((await toggle.boundingBox())!.x).toBeLessThan(60);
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
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
});

test('demo clock positions and signal loss', async () => {
  await t.publish('demo');
  const page = t.page;
  await page.clock.install();
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await expect(page.locator('#here')).toContainText('10.0 km left');
  const start = (await page.evaluate('rideTest.clock.now()')) as number;
  const eta = await page.locator('#trip-time').innerText();
  // The sample is paused. Device time must not age its fix or advance its ETA.
  await page.clock.fastForward(120_000);
  await expect(page.locator('#gps-notice')).toBeHidden();
  expect(await page.evaluate('rideTest.clock.now()')).toBe(start);
  expect(await page.locator('#trip-time').innerText()).toBe(eta);
  await page.evaluate('rideTest.demoRide.advance(31)');
  await expect(page.locator('#gps-notice')).toContainText('out of date');
  await page.evaluate(() => {
    const { demoRide } = rideTest;
    demoRide.advance(569);
    demoRide.fix({ latitude: 53.0555, longitude: 13.09 });
  });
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
    'rideTest.demoRide.fix({latitude:53.0555, longitude:13.093})'
  );
  await expect(page.locator('#here')).toContainText('Off track');
  await page.evaluate(
    'rideTest.demoRide.fix({latitude:53.0555, longitude:13.09, accuracy:120})'
  );
  await expect(page.locator('#gps-notice')).toContainText('Low GPS accuracy');
  await page.evaluate('rideTest.demoRide.fail()');
  await expect(page.locator('#gps-notice')).toContainText('GPS unavailable');
  await page.evaluate(
    'rideTest.demoRide.fix({latitude:53.1455, longitude:13.09})'
  );
  await expect(page.locator('#here')).toContainText('Planned break');
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  expect(await page.evaluate('rideTest.clock.now()')).toBe(start);
  expect(
    await page.evaluate('rideTest.app.currentSession.speedChanges.length')
  ).toBe(0);
});
