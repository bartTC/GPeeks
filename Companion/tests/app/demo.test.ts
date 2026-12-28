// The demo and the simulator, in WebKit: the demo build never touches device
// location or saved rides.
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import {
  openTimelineAlarm,
  openTimelineWithoutTimes,
  useCompanion
} from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';
import { openSpeedRide, speedScenarios } from '../support/speed.ts';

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
  await expect(demo.getByRole('radio', { name: 'Auto' })).toBeChecked();
  await demo.getByRole('radio', { name: 'Light' }).check();
  await demo.getByLabel('Track distance limit').selectOption('500');
  await demo.keyboard.press('Escape');
  await demo.locator('#timeline').tap();
  await expect(demo.locator('#gps-accuracy')).toHaveCount(0);
  await openTimelineAlarm(demo);
  await expect(demo.locator('#set-alarm')).toHaveText('Preview only');
  await expect(demo.locator('#alarm-sheet a[href]')).toHaveCount(0);
  await expect(demo.locator('#set-alarm')).toHaveAttribute(
    'aria-disabled',
    'true'
  );
  await demo.keyboard.press('Escape');
  await demo.locator('.target .waypoint-pin').tap();
  await demo.locator('#map-detail .edit-properties').tap();
  const notice = demo.locator('#edit-notice');
  await expect(notice).toBeVisible();
  await expect(notice).toContainText('Changes are temporary');
  await notice.getByText('Continue').tap();
  await demo.locator('.property-editor input[type=text]').fill('Demo stop');
  await demo.locator('.property-editor .capsule').tap();
  await expect(demo.locator('#point-title')).toBeVisible();
  await expect(demo.locator('#point-title')).toHaveText('Demo stop');
  expect(await demo.evaluate('touched')).toEqual([]);
  expect(
    await page.evaluate("localStorage.getItem('gpeeks-companion:appearance')")
  ).toBe('dark');
  await page.goto(t.url + '?demo=1');
  await t.expectRide(page, 'route-notes.gpx');
  await expect(page.locator('#replace')).toBeVisible();
});

test('the simulator starts with a mix of surfaces in the ride overview', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#rider').tap();
  await page.getByRole('button', { name: 'Ride overview ETA and stops' }).tap();
  const surface = page.getByRole('img', { name: /^Route surface/ });
  await expect(surface).toBeVisible();
  await expect(surface).toHaveAccessibleName(
    'Route surface ahead. Asphalt 82.1 km, gravel 23.0 km, dirt 14.0 km, compacted 17.0 km, cobbles 3.0 km, unknown 1.0 km'
  );
});

test('after reload the alarm shows focus only on keyboard navigation', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  // Reloading while the app reads the sample file raises an unhandled
  // NotReadableError in WebKit, which fails the test.
  await expect(page.locator('#ride-title')).not.toBeEmpty();
  await page.reload();
  await page.locator('#timeline').tap();
  const timeline = page.locator('#ride-timeline');
  const alarm = timeline.getByRole('button', { name: 'Alarm', exact: true });
  await expect(timeline).toBeFocused();
  await expect(alarm).toHaveCSS('outline-style', 'none');
  // WebKit on macOS includes buttons in the tab order with Option held.
  await page.keyboard.press(process.platform === 'darwin' ? 'Alt+Tab' : 'Tab');
  await expect(alarm).toBeFocused();
  await expect(alarm).toHaveCSS('outline-style', 'solid');
  await page.keyboard.press('Enter');
  await expect(page.locator('#alarm-sheet')).toBeVisible();
});

test('the first leg has a rounded lower corner and the night colour reaches the top', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 714 });
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  const focus = page.locator('#leg-focus');
  await expect(focus.locator('.start')).toBeVisible();
  const corners = await focus.evaluate((el) => {
    const style = getComputedStyle(el, '::before');
    return [style.borderTopRightRadius, style.borderBottomRightRadius];
  });
  expect(corners).toEqual(['24px', '24px']);
  const light = page.locator('.finish-light');
  await expect(light).not.toBeInViewport();
  await page.evaluate(() => window.scrollTo(0, 0));
  await expect(light).toBeInViewport({ ratio: 1 });
  await expect(light).toHaveCSS('position', 'sticky');
  for (const colorScheme of ['light', 'dark'] as const) {
    await page.emulateMedia({ colorScheme });
    await expect(page.locator('html')).toHaveCSS('color-scheme', colorScheme);
    const colour = await light.evaluate(
      (el) => getComputedStyle(el).backgroundColor
    );
    const gradient = await page
      .locator('#daylight')
      .evaluate((el) => getComputedStyle(el).backgroundImage);
    expect(gradient).toContain('linear-gradient(' + colour);
  }
});

test('Find me stays near the bottom when the simulator moves away', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 660 });
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.evaluate(() => window.scrollTo(0, 0));
  const jump = page.locator('#find-me');
  await expect(jump).toHaveText('↓ Find me');
  const dock = page.locator('#sim-dock');
  const box = (await dock.boundingBox())!;
  const button = (await jump.boundingBox())!;
  expect(button.y + button.height).toBeLessThan(box.y);
  await page.mouse.move(box.x + 30, box.y + 20);
  await page.mouse.down();
  await page.mouse.move(box.x + 30, 30, { steps: 6 });
  await page.mouse.up();
  await expect(jump).toHaveCSS('bottom', '12px');
  await jump.tap();
  await expect(jump).toBeHidden();
});

test('60× playback lets the active box finish moving while fixes keep coming', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await expect(page.locator('#sim-rate')).toHaveValue('60');
  const result = await page.evaluate(async () => {
    const distance = document.querySelector<HTMLInputElement>('#sim-distance')!;
    const play = document.querySelector<HTMLButtonElement>('#sim-play')!;
    const box = document.querySelector('#leg-focus')!;
    // Start at CP1, then play through the departure towards Water.
    distance.value = '30000';
    distance.dispatchEvent(new Event('input'));
    await new Promise(requestAnimationFrame);
    await Promise.all(box.getAnimations().map((a) => a.finished));
    play.click();
    const deadline = performance.now() + 3000;
    while (!box.querySelector('.target')?.textContent?.includes('Water')) {
      if (performance.now() > deadline) throw new Error('Did not leave CP1');
      await new Promise(requestAnimationFrame);
    }
    const [glide] = box.getAnimations();
    const remaining = box.querySelector('.remaining')!.textContent!;
    const start = Number(distance.value);
    const completed = await glide.finished.then(
      () => true,
      () => false
    );
    play.click();
    return { completed, travelled: Number(distance.value) - start, remaining };
  });
  expect(result.completed).toBe(true);
  expect(result.travelled).toBeGreaterThan(0);
  await expect(page.locator('#here .remaining')).not.toHaveText(
    result.remaining
  );
});

test('playback leaves a fully visible leg in place after a small scroll', async () => {
  await t.publish('sim');
  const page = t.page;
  // The page has to be at least 30 px taller than the viewport for the scroll below.
  await page.setViewportSize({ width: 402, height: 640 });
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-distance').evaluate((el) => {
    (el as HTMLInputElement).value = '86100';
    el.dispatchEvent(new Event('input'));
  });
  const box = page.locator('#leg-focus');
  await expect(box.locator('.target')).toContainText('CP3 missed');
  // Safari can leave the short page scrolled by 30 px after CP2.
  await page.evaluate(() => window.scrollTo(0, 30));
  expect(await page.evaluate(() => window.scrollY)).toBe(30);
  await expect(box).toBeInViewport({ ratio: 1 });
  const remaining = page.locator('#here .remaining');
  const before = await remaining.innerText();
  await page.locator('#sim-play').tap();
  await expect(remaining).not.toHaveText(before);
  expect(await page.evaluate(() => window.scrollY)).toBe(30);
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
  await expect(km).toContainText('30.0 /');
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
// The first 30 km include a climb and a descent. At a 20 km/h ride
// average, the last downhill 5 km take less than 15 minutes.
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
  const atCp1 = (await page.evaluate(
    'rideTest.app.currentSession.forecast({distance: 0, now: rideTest.clock.now()}).next.arrival'
  )) as number;
  await page.locator('#sim-next').tap();
  await expect(here).toContainText('Reached');
  expect(await clock()).toBeCloseTo(atCp1, 3);
  await expect(shown).toHaveText('18:26');
  await move(5000);
  // At CP1 + 5 km, 82.0761 of the course's 367.1178 moving minutes
  // have elapsed. Scale that share to 140.1056 km at 20 km/h.
  expect(await clock()).toBeCloseTo(start + 5638.187, 2);
  // Back and forth, as a finger drags, ends where it began.
  for (const metres of [-5000, 3000, -3000, 5000, -5000]) await move(metres);
  expect(await clock()).toBeCloseTo(atCp1, 3);
  await expect(shown).toHaveText('18:26');
  await move(-10_000);
  expect(await clock()).toBeCloseTo(start + 4143.652, 2);
  await expect(shown).toHaveText('18:09');
  await setSpeed(5);
  await move(100_000);
  await expect(shown).toHaveText('14:13 +1');
  await expect(page.locator('#sim-now')).toHaveValue('14:13');
  await move(-100_000);
  await expect(shown).toHaveText('18:09');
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
  const now = page.locator('#sim-now');
  await expect(startField).toHaveValue('17:00');
  await startField.fill('14:00');
  await expect(now).toHaveValue('15:15');
  expect(await clock()).toBeCloseTo(planned - 3 * 3600, 3);
  await expect(here).toContainText('Reached');
  await move(-cp1);
  expect(await clock()).toBeCloseTo(start - 3 * 3600, 3);
  await expect(shown).toHaveText('14:00');
  await expect(now).toHaveValue('14:00');
  await page.locator('#sim-reset').tap();
  await expect(startField).toHaveValue('17:00');
  await expect(now).toHaveValue('17:00');
  await expect(shown).toHaveText('17:00');
});

test('invalid simulator times leave the clock and the ride unchanged', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  const start = page.locator('#sim-start');
  const now = page.locator('#sim-now');
  const error = page.locator('#sim-time-error');
  const clock = () => page.evaluate('rideTest.clock.now()');
  const initial = await clock();
  await now.fill('15:00');
  await expect(now).toHaveValue('17:00');
  await expect(error).toContainText('Current Time');
  expect(await clock()).toBe(initial);
  await now.fill('19:00');
  await expect(error).toBeHidden();
  const later = await clock();
  await start.fill('19:01');
  await expect(start).toHaveValue('17:00');
  await expect(error).toContainText('Start');
  expect(await clock()).toBe(later);
  await start.fill('19:00');
  await expect(error).toBeHidden();
  await expect(start).toHaveValue('19:00');
  await expect(now).toHaveValue('19:00');
  await now.fill('18:59');
  await expect(error).toBeVisible();
  await page.locator('#sim-reset').tap();
  await expect(error).toBeHidden();
  expect(await clock()).toBe(initial);
});

test('setting Current Time keeps the start and position and advances from the new time', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  const start = page.locator('#sim-start');
  const now = page.locator('#sim-now');
  const shown = page.locator('#sim-clock');
  const distance = page.locator('#sim-distance');
  await page.locator('#sim-next').tap();
  const cp1 = await distance.inputValue();
  await now.fill('22:00');
  await expect(start).toHaveValue('17:00');
  await expect(shown).toHaveText('22:00');
  await expect(distance).toHaveValue(cp1);
  await expect(page.locator('.finish .timing')).toContainText('02:52 +1');
  await start.fill('16:00');
  await expect(now).toHaveValue('22:00');
  await page.locator('#sim-next').tap();
  await expect(shown).toHaveText('23:04');
  await page.locator('#sim-take-break').tap();
  await expect(now).toHaveValue('23:34');
  await now.fill('00:10');
  await expect(shown).toHaveText('23:34');
  await expect(page.locator('#sim-time-error')).toBeVisible();
  // Only after a real midnight crossing can the clock show the next morning.
  await page.locator('#sim-take-break').tap();
  await expect(shown).toHaveText('00:04 +1');
  await expect(page.locator('#sim-time-error')).toBeHidden();
  await now.fill('00:10');
  await expect(shown).toHaveText('00:10 +1');
  await expect(now).toHaveAccessibleName('Current Time');
  await expect(now).toHaveValue('00:10');
  await page.locator('#sim-close').tap();
  await openTimelineAlarm(page);
  await expect(page.locator('#alarm-hour .chosen')).toHaveText('00');
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('30');
  await expect(page.locator('#alarm-interval')).toHaveText('20 min');
  await page.keyboard.press('Escape');
  await page.locator('#sim-toggle').tap();
  await page.locator('#sim-reset').tap();
  await expect(start).toHaveValue('17:00');
  await expect(now).toHaveValue('17:00');
  await page.locator('#sim-next').tap();
  await now.fill('18:00');
  await expect(page.locator('.finish .timing')).toContainText('22:52');
  await page.locator('#sim-next').tap();
  await expect(shown).toHaveText('19:04');
  await page.locator('#sim-reset').tap();
  await now.fill('22:00');
  await expect(start).toHaveValue('17:00');
  await expect(distance).toHaveValue('0');
  await page.locator('#sim-rate').selectOption('300');
  await page.locator('#sim-play').tap();
  await page.waitForFunction(
    'Number(document.querySelector("#sim-distance").value) > 0'
  );
  await page.locator('#sim-play').tap();
  await expect(shown).toHaveText(/^22:/);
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
  const eta = page.locator('.finish .timing');
  await expect(shown).toHaveText('17:00');
  await expect(eta).toContainText('23:07');
  await page.locator('#sim-take-break').tap();
  await expect(shown).toHaveText('17:30');
  await expect(km).toContainText('0.0 /');
  await expect(eta).toContainText('23:37');
  await page.locator('#sim-next').tap();
  await expect(shown).toHaveText('18:45');
  await page.locator('#sim-break').selectOption('3600');
  await page.locator('#sim-take-break').tap();
  await expect(shown).toHaveText('19:45');
  await expect(km).toContainText('30.0 /');
  await expect(eta).toContainText('00:37 +1');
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

test('the break at Water previews cut-offs and the alarm uses simulated time', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.clock.setFixedTime(
    await page.evaluate('new Date(2026, 11, 22, 17, 53).toISOString()')
  );
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  await page.locator('#sim-break').selectOption('900');
  await page.locator('#sim-next').tap();
  await page.locator('#sim-next').tap();
  await expect(page.locator('#sim-start')).toHaveValue('17:00');
  await expect(page.locator('#sim-now')).toHaveValue('19:19');
  await page.locator('#sim-close').tap();
  await expect(page.locator('#sim-clock')).toHaveText('19:19');
  await page.locator('.target .reached-name').tap();
  await page.locator('.break-action').tap();
  await page
    .locator('#break-editor')
    .getByRole('button', { name: '20 min', exact: true })
    .tap();

  const cp3 = page
    .locator('#cutoff-list .stop')
    .filter({ hasText: 'CP3 missed' });
  await expect(cp3.locator('.current')).toHaveText('22:03');
  await expect(cp3.locator('.proposed')).toHaveText('22:23');
  await expect(cp3.locator('.late')).toHaveText('−38 min');
  await page.locator('#break-editor .action button').tap();
  await expect(page.locator('.leave')).toContainText('Today at 19:39');
  await page.locator('.waypoint-alarm').tap();
  const interval = page.locator('#alarm-interval');
  const minutes = page.locator('#alarm-minute .chosen');
  await expect(page.locator('#alarm-hour .chosen')).toHaveText('19');
  await expect(minutes).toHaveText('39');
  await expect(interval).toHaveText('20 min');
  await expect(page.locator('#alarm-options [aria-pressed=true]')).toHaveText(
    '20 min'
  );
  await page.locator('#alarm-options button').first().tap();
  await expect(minutes).toHaveText('29');
  await expect(interval).toHaveText('10 min');
  await expect(page.locator('#cutoff-list')).toHaveCount(0);
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  await openTimelineAlarm(page);
  await expect(page.locator('#alarm-hour .chosen')).toHaveText('19');
  await expect(minutes).toHaveText('39');
  await expect(interval).toHaveText('20 min');
  await page
    .locator('#sim-take-break')
    .evaluate((el) => (el as HTMLElement).click());
  await expect(page.locator('#sim-now')).toHaveValue('19:34');
  await expect(minutes).toHaveText('39');
  await expect(interval).toHaveText('5 min');
});

/** What the timeline shows, in px from the top of the shading. */
const daylightView = () =>
  t.page.evaluate(() => {
    const layer = document.querySelector<HTMLElement>('#daylight')!;
    const top = layer.getBoundingClientRect().top;
    const middle = (node: Element) => {
      const box = node.getBoundingClientRect();
      return box.top + box.height / 2 - top;
    };
    const pin = (name: string) =>
      middle(
        [...document.querySelectorAll('#timeline-track .waypoint')]
          .find((row) => row.textContent!.includes(name))!
          .querySelector('.waypoint-pin')!
      );
    const marks = [...layer.querySelectorAll('.solar-mark')];
    const link = layer.querySelector('.solar-link')?.getBoundingClientRect();
    // A gradient stop has a theme colour and a pixel position.
    const background = layer.style.background.replace(/\s+/g, '');
    const stops = [
      ...background.matchAll(
        /(var\(--(?:paper|night)\)|light-dark\(#[a-f0-9]+,#[a-f0-9]+\))(-?[\d.]+)px/g
      )
    ].map(([, colour, y]) => ({ colour, y: Number(y) }));
    return {
      rider: middle(document.querySelector('#rider')!),
      start: pin('Start'),
      cp2: pin('CP2 tight'),
      cp3: pin('CP3 missed'),
      finish: pin('Finish'),
      link: link && { top: link.top - top, bottom: link.bottom - top },
      labels: [...layer.querySelectorAll('.solar')].map((label, i) => ({
        name: label.getAttribute('aria-label')!.split(' ')[0],
        y: middle(marks[i]),
        top: label.getBoundingClientRect().top - top,
        bottom: label.getBoundingClientRect().bottom - top
      })),
      stops
    };
  });

// The sun on the timeline as the sample's evening goes on, at CP2 (planned
// 20:40) with breaks of 30 min letting the time pass: sunset is about 21:21
// and nightfall about 22:09 along the way, and CP3 and the finish come 1 h
// 23 min and 2 h 27 min after the time at CP2. Each step says which labels
// show and between which pins, and how the light at the rider blends
// into the day on the road ridden.
test('simulator evening: the sun on the timeline as time passes', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  for (let i = 0; i < 3; i++) await page.locator('#sim-next').tap();
  await expect(page.locator('#sim-km')).toContainText('85.1 /');
  const shown = page.locator('#sim-clock');
  await expect(shown).toHaveText('20:40');
  await page.locator('#sim-close').tap();
  const night = 'var(--night)',
    amber = 'light-dark(#ffe3bf,#4c3021)',
    paper = 'var(--paper)';
  function daylightBehind(view: Awaited<ReturnType<typeof daylightView>>) {
    expect(view.stops.at(-1)?.colour).toBe(paper);
    for (const stop of view.stops.filter((s) => s.y >= view.rider + 1))
      expect(stop.colour).toBe(paper);
  }
  const names = (view: Awaited<ReturnType<typeof daylightView>>) =>
    view.labels.map((label) => label.name);
  const label = (
    view: Awaited<ReturnType<typeof daylightView>>,
    name: string
  ) => view.labels.find((l) => l.name === name)!.y;
  const takeBreak = async (time: string) => {
    await page.locator('#sim-take-break').evaluate((el) => {
      (el as HTMLElement).click();
    });
    await expect(shown).toHaveText(time);
    await page.waitForTimeout(900);
  };

  function checkBand(view: Awaited<ReturnType<typeof daylightView>>) {
    const [upper, lower] = view.labels;
    expect(upper.bottom).toBeLessThan(upper.y);
    expect(lower.top).toBeGreaterThan(lower.y);
    expect(view.link?.top).toBeCloseTo(upper.y, 0);
    expect(view.link?.bottom).toBeCloseTo(lower.y, 0);
    expect(upper.y).toBeCloseTo(
      view.stops.findLast((stop) => stop.colour === night)!.y,
      0
    );
    const warm = view.stops.find((stop) => stop.colour === amber)!;
    expect(warm.y).toBeGreaterThan(upper.y);
    expect(warm.y).toBeLessThan(lower.y);
    expect(lower.y).toBeCloseTo(
      view.stops.find((stop) => stop.colour === paper)!.y,
      0
    );
    for (const stop of view.stops.filter((s) => s.y >= lower.y))
      expect(stop.colour).toBe(paper);
  }

  // 20:40, by day: sunset before CP3 (22:03), nightfall after it.
  await page.waitForTimeout(900);
  let view = await daylightView();
  checkBand(view);
  expect(names(view)).toEqual(['Nightfall', 'Sunset']);
  expect(label(view, 'Sunset')).toBeGreaterThan(view.cp3);
  expect(label(view, 'Sunset')).toBeLessThan(view.rider);
  expect(label(view, 'Nightfall')).toBeGreaterThan(view.finish);
  expect(label(view, 'Nightfall')).toBeLessThan(view.cp3);
  daylightBehind(view);

  // 21:10, still day: both before CP3, now 22:33.
  await takeBreak('21:10');
  view = await daylightView();
  expect(names(view)).toEqual(['Nightfall', 'Sunset']);
  expect(label(view, 'Sunset')).toBeLessThan(view.rider);
  expect(label(view, 'Nightfall')).toBeGreaterThan(view.cp3);
  daylightBehind(view);

  // 21:40, twilight: sunset at CP2, nightfall before CP3.
  await takeBreak('21:40');
  view = await daylightView();
  expect(names(view)).toEqual(['Nightfall', 'Sunset']);
  expect(label(view, 'Nightfall')).toBeLessThan(view.rider);
  expect(label(view, 'Nightfall')).toBeGreaterThan(view.cp3);
  checkBand(view);
  expect(label(view, 'Sunset')).toBeCloseTo(view.rider, 0);

  // 22:10, night: nothing to come before the finish at 00:37.
  await takeBreak('22:10');
  view = await daylightView();
  expect(names(view)).toEqual([]);
  expect(view.link).toBeUndefined();
  const edge = page.locator('#daylight .night-edge');
  await expect(edge).toHaveCSS('height', '12px');
  await expect(edge).toHaveCSS('background-image', /repeating-linear-gradient/);
  const targetTop =
    (await page.locator('.target').boundingBox())!.y -
    (await page.locator('#daylight').boundingBox())!.y;
  expect(targetTop).toBeLessThan(view.rider);
  expect(view.stops.findLast((s) => s.colour === night)!.y).toBeCloseTo(
    targetTop,
    0
  );
  expect(view.stops.find((s) => s.colour === paper)!.y).toBeCloseTo(
    targetTop,
    0
  );
  daylightBehind(view);
});

// Riding the sample from CP2 (85.1 km) at the forecast's pace, the sunset
// (21:21) is where the forecast has the rider at that time, a place on the
// road: it stays at the same kilometre while the rider comes up to it. The
// leg to CP3 climbs, so an even pace between the pins would put it nearer
// the rider each step, and it would travel with them.
test('simulator: the sunset stays at its place as the rider comes up to it', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  for (let i = 0; i < 3; i++) await page.locator('#sim-next').tap();
  await expect(page.locator('#sim-km')).toContainText('85.1 /');
  const places: number[] = [];
  for (let metres = 86100; metres <= 104100; metres += 2000) {
    await page.locator('#sim-distance').evaluate((el, value) => {
      (el as HTMLInputElement).value = String(value);
      el.dispatchEvent(new Event('input'));
    }, metres);
    // Leaving CP2, its card glides from here to up next for a moment.
    await page.waitForTimeout(metres === 86100 ? 1200 : 300);
    // The kilometre of the sunset mark, from the pins of CP2 and CP3.
    const place = await page.evaluate(() => {
      const layer = document.querySelector('#daylight')!;
      const middle = (node: Element) => {
        const box = node.getBoundingClientRect();
        return box.top + box.height / 2;
      };
      const pin = (name: string) =>
        middle(
          [...document.querySelectorAll('#timeline-track .waypoint')]
            .find((row) => row.textContent!.includes(name))!
            .querySelector('.waypoint-pin')!
        );
      const sunset = layer.querySelector('.solar-mark:not(.soft)');
      if (!sunset) return null;
      const cp2 = pin('CP2 tight'),
        cp3 = pin('CP3 missed');
      return 85.1 + ((cp2 - middle(sunset)) / (cp2 - cp3)) * 30;
    });
    expect(place).not.toBeNull();
    places.push(place!);
  }
  expect(Math.max(...places) - Math.min(...places)).toBeLessThan(0.6);
  // And it is where the rider gets at sunset.
  await page.locator('#sim-distance').evaluate(
    (el, value) => {
      (el as HTMLInputElement).value = String(value);
      el.dispatchEvent(new Event('input'));
    },
    Math.round(places.at(-1)! * 1000)
  );
  await expect(page.locator('#sim-clock')).toHaveText(/^21:2[012]$/);
});

// Riding the sample from CP2 (20:40) on to CP3 (22:03), the sun sets on
// the way (21:21, about 105.6 km). Behind the rider the timeline is coloured
// by when they were there: the sunset's amber lies on the road ridden, below
// the rider and above CP2, and the start (17:00) is day. At CP3 it is
// twilight. Sunset stays labelled below the rider and nightfall above.
test('simulator: the road ridden is coloured by when the rider was there', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  for (let i = 0; i < 3; i++) await page.locator('#sim-next').tap();
  for (let metres = 86100; metres <= 114100; metres += 1000)
    await page.locator('#sim-distance').evaluate((el, value) => {
      (el as HTMLInputElement).value = String(value);
      el.dispatchEvent(new Event('input'));
    }, metres);
  await page.locator('#sim-next').tap();
  await expect(page.locator('#sim-clock')).toHaveText('22:03');
  await page.locator('#sim-close').tap();
  await page.waitForTimeout(1200);
  const amber = 'light-dark(#ffe3bf,#4c3021)',
    paper = 'var(--paper)';
  let view = await daylightView();
  expect(view.labels.map((l) => l.name)).toEqual(['Nightfall', 'Sunset']);
  expect(view.labels[0].y).toBeLessThan(view.rider);
  expect(view.labels[1].y).toBeGreaterThan(view.rider);
  // The sunset on the road ridden.
  expect(
    view.stops.some(
      (stop) =>
        stop.colour === amber && stop.y > view.rider + 5 && stop.y < view.cp2
    )
  ).toBe(true);
  // Twilight at the rider: a stop near it is not paper.
  expect(
    view.stops.some(
      (stop) => stop.colour !== paper && Math.abs(stop.y - view.rider) < 40
    )
  ).toBe(true);
  // Day at the start, which is where the colours end.
  expect(view.stops.at(-1)).toEqual({ colour: paper, y: view.start });
  expect(view.stops.at(-2)!.colour).toBe(paper);

  // Back to 95 km, by the slider, and to its time: the rider has not been
  // past it yet. The sunset is ahead again, with its label, and the road
  // behind is day only.
  await page.locator('#sim-toggle').tap();
  await page.locator('#sim-distance').evaluate((el) => {
    (el as HTMLInputElement).value = '95000';
    el.dispatchEvent(new Event('input'));
  });
  await expect(page.locator('#sim-clock')).toHaveText('20:56');
  await page.locator('#sim-close').tap();
  await page.waitForTimeout(1200);
  view = await daylightView();
  expect(view.labels.map((l) => l.name)).toEqual(['Nightfall', 'Sunset']);
  for (const stop of view.stops.filter((s) => s.y > view.rider + 1))
    expect(stop.colour).toBe(paper);

  // Jump over both crossings in one step. The labels stay at the times
  // forecast for this pace and are now on the road behind the rider.
  const labels = page.locator('#daylight .solar');
  const times = await labels.allTextContents();
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.locator('#sim-distance').evaluate((el) => {
    (el as HTMLInputElement).value = '128000';
    el.dispatchEvent(new Event('input'));
  });
  await expect(page.locator('#leg-focus .target')).toContainText('Finish');
  await expect(labels).toHaveText(times);
  await expect(page.locator('#daylight .solar-link')).toHaveCount(1);
  view = await daylightView();
  expect(view.labels[0].y).toBeGreaterThan(view.rider);
  expect(view.labels[1].y).toBeGreaterThan(view.labels[0].y);
});

// At 17.2 km, moving the start from 19:00 to 21:30 puts the rider at
// 22:25. The ride now started in twilight, with nightfall on the road
// behind. Waiting 2 h 30 min here gives the same clock but a different sky.
test('simulator: night behind the rider after a late start or a long break', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  const start = page.locator('#sim-start');
  const shown = page.locator('#sim-clock');
  const move = (metres: number) =>
    page.locator('#sim-distance').evaluate((el, m) => {
      (el as HTMLInputElement).value = String(m);
      el.dispatchEvent(new Event('input'));
    }, metres);
  await start.fill('19:00');
  await move(17200);
  await expect(shown).toHaveText('19:55');
  await start.fill('21:30');
  await expect(shown).toHaveText('22:25');
  await expect(page.locator('#daylight .solar')).toHaveCount(1);
  await expect(page.locator('#daylight .solar')).toHaveAttribute(
    'aria-label',
    /^Nightfall 22:/
  );
  const late = await daylightView();
  expect(late.stops.at(-1)?.colour).toBe('light-dark(#ffe3bf,#4c3021)');
  const night = late.stops.findLast((s) => s.colour === 'var(--night)')!;
  expect(night.y).toBeGreaterThan(late.rider + 10);
  expect(night.y).toBeLessThan(late.start);

  await start.fill('19:00');
  await expect(shown).toHaveText('19:55');
  await expect(page.locator('#daylight .solar')).toHaveCount(2);
  await page.locator('#sim-break').selectOption('7200');
  await page.locator('#sim-take-break').tap();
  await page.locator('#sim-break').selectOption('1800');
  await page.locator('#sim-take-break').tap();
  await expect(shown).toHaveText('22:25');
  await expect(page.locator('#leg-focus .target .timing')).toContainText(
    '22:45'
  );
  await expect(page.locator('#daylight .solar')).toHaveCount(0);
  await expect(page.locator('#daylight .night-edge')).toHaveCount(1);
  const pause = await daylightView();
  const dusk = pause.stops.findLast((s) => s.colour === 'var(--night)')!;
  expect(dusk.y).toBeCloseTo(pause.rider, 0);
  expect(pause.stops.find((s) => s.colour === 'var(--paper)')!.y).toBeCloseTo(
    pause.rider,
    0
  );
  expect(pause.stops.at(-1)?.colour).toBe('var(--paper)');
  await move(21000);
  await expect(page.locator('#here .remaining')).toContainText('9.0 km');
  const riding = await daylightView();
  expect(
    riding.stops.findLast((s) => s.colour === 'var(--night)')!.y
  ).toBeGreaterThan(riding.rider + 10);
  // The hatch stays on the road behind, even at the finish.
  const labels = page.locator('#daylight .solar');
  const edge = page.locator('#daylight .night-edge');
  await move(83000);
  await expect(page.locator('#leg-focus .target')).toContainText('CP2 tight');
  await expect(labels).toHaveCount(0);
  await expect(edge).toHaveCount(1);
  await page.locator('#sim-close').tap();
  await page.locator('#sim-distance').evaluate((el) => {
    const input = el as HTMLInputElement;
    input.value = input.max;
    input.dispatchEvent(new Event('input'));
  });
  await expect(page.locator('#here')).toContainText('Finished!');
  await expect(labels).toHaveCount(0);
  await expect(edge).toHaveCount(1);
});

test('a planned night at the hotel is inline and riding through removes its delay and hatch', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto(t.origin + '/demo/');
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.locator('#replace').tap()
  ]);
  await chooser.setFiles(fixture('waypoints/cutoffs-and-stops.gpx'));
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  await page.locator('#sim-start').fill('11:00');
  await page.locator('#sim-close').tap();
  const move = (metres: number) =>
    page.locator('#sim-distance').evaluate((el, m) => {
      (el as HTMLInputElement).value = String(m);
      el.dispatchEvent(new Event('input'));
    }, metres);
  await move(139800);
  const target = page.locator('.target');
  const plan = target.locator('.break-plan');
  const stripe = page.locator('#daylight .night-edge');
  await expect(plan).toContainText('8 h break');
  await expect(plan).toContainText('Leave 01:07 +1');
  await expect(page.locator('.finish .timing')).toContainText('03:57 +1');
  await expect(stripe).toHaveCount(1);
  await expect(page.locator('#daylight .solar')).toHaveCount(0);
  for (const width of [410, 320]) {
    await page.setViewportSize({ width, height: 812 });
    await page.evaluate(() => new Promise(requestAnimationFrame));
    const box = (await stripe.boundingBox())!;
    expect(box.width).toBe(width);
    expect(box.y + box.height).toBeCloseTo((await target.boundingBox())!.y, 0);
    const name = (await target.locator('strong').boundingBox())!;
    const side = (await plan.boundingBox())!;
    expect(side.x).toBeGreaterThan(name.x + name.width);
    expect(side.x + side.width).toBeLessThan(width);
    expect(side.y).toBeLessThan(name.y);
    expect(side.y + side.height).toBeGreaterThan(name.y + name.height);
  }
  // Just before arrival, the approach is already part of both forecasts.
  await plan.tap();
  await page.locator('.break-field').tap();
  const finish = page
    .locator('#cutoff-list .stop')
    .filter({ hasText: 'Finish' });
  await expect(finish.locator('.current')).toHaveCount(0);
  await expect(finish.locator('.proposed')).toHaveText('03:57+1');
  await page.locator('#break-minute').press('ArrowUp');
  await expect(finish.locator('.proposed')).toHaveText('03:58+1');
  await expect(finish.locator('.current')).toHaveText('03:57+1');
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  await move(140100);
  await expect(target).toContainText('You are here');
  await expect(plan).toContainText('Leave 01:07 +1');
  await expect(stripe).toHaveCount(1);
  await expect(page.locator('#break-alarm')).toHaveCount(0);
  await plan.tap();
  await page.locator('.waypoint-alarm').tap();
  await expect(page.locator('#alarm-hour .chosen')).toHaveText('01');
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('07');
  await expect(page.locator('#alarm-sheet .tomorrow')).toHaveText('Tomorrow');
  await expect(page.locator('#set-alarm')).toHaveText('Preview only');
  await expect(page.locator('#set-alarm')).not.toHaveAttribute('href');
  await page.keyboard.press('Escape');
  await page.locator('.break-field').tap();
  await page.getByRole('button', { name: 'Remove break' }).tap();
  await expect(stripe).toHaveCount(0);
  await expect(page.locator('.finish .timing')).toContainText('19:57');
  await page.getByText('Undo').tap();
  await expect(stripe).toHaveCount(1);
  await expect(page.locator('.finish .timing')).toContainText('03:57 +1');
  await page.keyboard.press('Escape');
  await move(141000);
  await expect(target).toContainText('CP3 missed');
  await expect(stripe).toHaveCount(0);
  await expect(page.locator('.finish .timing')).toContainText('19:57');
  const past = page.locator('.previous .break-plan');
  await expect(past).toContainText('8 h break');
  await expect(past).not.toContainText('Leave');
  await page.setViewportSize({ width: 375, height: 660 });
  const dock = page.locator('#sim-dock');
  await expect
    .poll(async () => {
      const pause = (await past.boundingBox())!;
      return pause.y + pause.height <= (await dock.boundingBox())!.y;
    })
    .toBe(true);
  await past.tap();
  await expect(page.locator('#point-title')).toHaveText('Hotel');
});

test('simulator reset at night shades the start before moving without an ETA', async () => {
  await t.publish('sim');
  const page = t.page;
  // The undated track starts at the device time. Midnight UTC is night
  // here, and without elevations or a set speed there is only one fix.
  await page.clock.setFixedTime('2027-07-23T00:00:00Z');
  await page.goto(t.origin + '/demo/');
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.locator('#replace').tap()
  ]);
  await chooser.setFiles(fixture('tracks/no-elevation.gpx'));
  await t.expectRide(page, 'no-elevation.gpx');
  await openTimelineWithoutTimes(page);
  await page.locator('#sim-toggle').tap();
  const layer = page.locator('#daylight');
  await page.locator('#sim-break').selectOption('28800');
  await page.locator('#sim-take-break').tap();
  await expect(layer).toHaveAttribute('style', /var\(--paper\)/);
  await page.locator('#sim-reset').tap();
  await expect(page.locator('#sim-distance')).toHaveValue('0');
  await expect(page.locator('.finish .timing:not(:empty)')).toHaveCount(0);
  await expect(layer).toHaveAttribute('style', /var\(--night\)/);
  await expect(layer).toBeEmpty();
});

/** Set an independent speed in the standalone simulator. */
async function rideAt(kmh: number) {
  await t.publish('sim');
  const page = t.page;
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto(t.origin + '/demo/');
  const finish = await openSpeedRide(t);
  const toggle = page.locator('#sim-toggle');
  await toggle.tap();
  const speed = page.locator('#sim-speed');
  const app = page.locator('#sim-app-speed');
  const sync = page.getByRole('button', { name: 'Sync with App' });
  await expect(speed).toBeVisible();
  await expect(speed).toHaveText('25 km/h');
  await expect(app).toBeVisible();
  await expect(app).toHaveText('25 km/h');
  await speed.tap();
  const picker = page.getByRole('dialog', { name: 'Simulated speed' });
  await expect(picker).toBeVisible();
  await picker
    .getByRole('spinbutton', { name: 'Whole km/h' })
    .pressSequentially(String(kmh));
  await picker.getByRole('button', { name: `Use ${kmh} km/h` }).tap();
  await expect(speed).toHaveText(`${kmh} km/h`);
  await expect(sync).toBeVisible();
  await expect(app).toHaveText('25 km/h');
  const move = (km: number) =>
    page.locator('#sim-distance').evaluate((input, km) => {
      (input as HTMLInputElement).value = String(km * 1000);
      input.dispatchEvent(new Event('input'));
    }, km);
  return { page, move, finish, toggle, app, speed, sync };
}

test.each(speedScenarios)(
  'simulator rides at $kmh km/h while Companion forecasts at 25',
  async ({ kmh, afterHalfHour, afterHour }) => {
    const { page, move, finish, app, speed } = await rideAt(kmh);
    await move(kmh / 2);
    await expect(page.locator('#sim-clock')).toHaveText('09:30');
    await expect(finish).toHaveText(afterHalfHour);
    await move(kmh);
    await expect(page.locator('#sim-clock')).toHaveText('10:00');
    await expect(finish).toHaveText(afterHour);
    await expect(speed).toHaveText(`${kmh} km/h`);
    await expect(app).toHaveText('25 km/h');
    await expect(page.locator('#pace .speed')).toHaveText('Ø 25 km/h');
  }
);

test('syncing the simulator changes only the ride from here on', async () => {
  const { page, move, toggle, app, speed, sync } = await rideAt(28);
  await move(28);
  await expect(page.locator('#sim-clock')).toHaveText('10:00');
  await page.locator('#sim-close').tap();
  await page.locator('#pace').tap();
  await page.locator('#speed-whole').pressSequentially('20');
  await page.getByRole('button', { name: 'Apply from here' }).tap();
  await toggle.tap();
  await expect(app).toHaveText('20 km/h');
  await expect(speed).toHaveText('28 km/h');
  await move(42);
  await expect(page.locator('#sim-clock')).toHaveText('10:30');
  await sync.tap();
  await expect(speed).toHaveText('20 km/h');
  await expect(page.locator('.sim-link')).toContainText('Synced');
  await expect(page.locator('#sim-clock')).toHaveText('10:30');
  await move(52);
  await expect(page.locator('#sim-clock')).toHaveText('11:00');
  await move(14);
  await expect(speed).toHaveText('28 km/h');
  await expect(page.locator('#sim-clock')).toHaveText('09:30');
  await move(52);
  await expect(speed).toHaveText('20 km/h');
  await expect(page.locator('#sim-clock')).toHaveText('11:00');
  await page.locator('#sim-reset').tap();
  await expect(app).toHaveText('Not set');
  await expect(speed).toHaveText('25 km/h');
});

test('simulator plays without inventing an app average or finish time', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await page.goto(t.origin + '/demo/');
  await page.setInputFiles('#file', fixture('tracks/no-elevation.gpx'));
  await t.expectRide(page, 'no-elevation.gpx');
  await openTimelineWithoutTimes(page);
  const play = page.locator('#sim-play');
  await expect(play).toBeEnabled();
  await play.tap();
  await page.waitForFunction(
    'Number(document.querySelector("#sim-distance").value)>0'
  );
  await play.tap();
  await page.locator('#sim-toggle').tap();
  await expect(page.locator('#sim-speed')).toHaveText('25 km/h');
  await expect(page.locator('#sim-app-speed')).toHaveText('Not set');
  await expect(page.locator('#sim-distance')).toBeEnabled();
  await expect(page.locator('#sim-next')).toBeEnabled();
  await page.locator('#sim-speed').tap();
  await page
    .getByRole('spinbutton', { name: 'Whole km/h' })
    .pressSequentially('28');
  await page.getByRole('button', { name: 'Use 28 km/h' }).tap();
  await expect(page.locator('#sim-speed')).toHaveText('28 km/h');
  await expect(page.locator('#sim-app-speed')).toHaveText('Not set');
  await expect(page.locator('#pace')).toHaveText(
    'Set average speed for an estimate'
  );
  await expect(page.locator('.finish .timing:not(:empty)')).toHaveCount(0);
  await page.getByRole('button', { name: 'Use default' }).tap();
  await expect(page.locator('#sim-speed')).toHaveText('25 km/h');
  await expect(page.locator('#sim-app-speed')).toHaveText('Not set');
  await page.locator('#sim-next').tap();
  await expect(page.locator('#here')).toContainText('Finished!');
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
  await openTimelineWithoutTimes(page);
  await expect(page.locator('#sim-play')).toBeEnabled();
  await page.locator('#pace').tap();
  await page.locator('#speed-whole').pressSequentially('21');
  await page.getByRole('button', { name: 'Apply from here' }).tap();
  await expect(page.locator('#sim-play')).toBeEnabled();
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
  await expect(page.locator('#here .remaining')).toContainText('km left');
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
  const eta = await page.locator('.finish .timing').innerText();
  // The sample is paused. Device time must not age its fix or advance its ETA.
  await page.clock.fastForward(120_000);
  await expect(page.locator('#gps-notice')).toBeHidden();
  expect(await page.evaluate('rideTest.clock.now()')).toBe(start);
  expect(await page.locator('.finish .timing').innerText()).toBe(eta);
  await page.evaluate((time) => rideTest.demoRide.setTime(time), start + 31);
  await expect(page.locator('#gps-notice')).toContainText('out of date');
  await page.evaluate(
    ([latitude, longitude, time]) => {
      const { demoRide } = rideTest;
      demoRide.setTime(time);
      demoRide.fix({ latitude, longitude });
    },
    [lat, lon, start + 600]
  );
  await expect(page.locator('#gps-notice')).toBeHidden();
  await expect(page.locator('.finish .timing')).not.toHaveText(eta);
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

test('simulator uses the selected units while sending metric fixes', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#settings').tap();
  await page.getByRole('radio', { name: 'Imperial' }).check();
  await page.keyboard.press('Escape');
  await page.locator('#timeline').tap();
  await page.getByRole('button', { name: 'Simulator settings' }).tap();
  await expect(page.locator('#sim-speed')).toHaveText('14.2 mph');
  await expect(page.locator('#sim-km')).toHaveText('0.0 / 87.1 mi');
  await expect(page.locator('#sim-distance')).toHaveAttribute(
    'aria-valuetext',
    '0.0 mi'
  );
  const accuracy = page.locator('#sim-accuracy');
  await expect(accuracy.locator('option:checked')).toHaveText('±20 ft');
  await accuracy.selectOption('120');
  await expect(page.locator('#gps-notice')).toContainText('±394 ft');
  await page.reload();
  await expect(page.locator('#distance')).toHaveText('140 km');
});

test('Reset ride returns the simulator to the start with its chosen speed', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  await page.locator('#sim-next').tap();
  await expect(page.locator('#sim-km')).toContainText('30.0 /');
  await page.evaluate(() =>
    rideTest.app.currentSession.applySpeed(24, {
      distance: 30000,
      now: rideTest.clock.now()
    })
  );
  await page.locator('#sim-close').tap();
  await page.keyboard.press('Escape');
  await page.locator('#settings').tap();
  await page.locator('#reset-ride').tap();
  await page.locator('#ride-reset .capsule').tap();
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  await expect(page.locator('#sim-km')).toContainText('0.0 /');
  await expect(page.locator('#sim-clock')).toHaveText('17:00');
  await expect(page.locator('#sim-speed')).toHaveText('24 km/h');
  await expect(page.locator('#here')).toContainText('30.0 km left');
});

test('simulator uses the pace of the saved mixed surface', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  await page.setInputFiles('#file', fixture('surface/running.gpx'));
  await t.expectRide(page, 'running.gpx');
  await page.locator('#timeline').tap();
  await page.locator('#sim-toggle').tap();
  // Six equal lengths at 6:00 min/km, one at 95% speed and one at 90%.
  // 360 × (4 + 1/0.95 + 1/0.90) / 6 = 369.82 seconds per km.
  await expect(page.locator('#sim-speed')).toHaveText('6:10 min/km');
  await expect(page.locator('#pace .speed')).toHaveText('Ø 6:10 min/km');
});

test('simulator follows a running plan without a manual speed', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.goto(t.origin + '/demo/');
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.locator('#replace').tap()
  ]);
  await chooser.setFiles(fixture('files/settings-running.gpx'));
  await t.expectRide(page, 'settings-running.gpx');
  await page.locator('#timeline').tap();
  await expect(page.locator('#sim-play')).toBeEnabled();
  const pace = page.locator('#pace .speed');
  await expect(pace).toBeVisible();
  await expect(pace).toHaveText(/^Ø \d+:\d\d min\/km$/);
  const shown = (await pace.innerText()).slice(2);
  await page.locator('#sim-toggle').tap();
  const speed = page.locator('#sim-speed');
  await expect(speed).toBeVisible();
  await expect(speed).toHaveText(shown);
  await page.locator('#sim-next').tap();
  // The first waypoint is 2 km away on the flat, just over ten minutes.
  await expect(page.locator('#sim-clock')).toHaveText('06:10');
  await speed.tap();
  const picker = page.getByRole('dialog', { name: 'Simulated pace' });
  await picker.getByRole('spinbutton', { name: 'Minutes per km' }).press('6');
  await picker.getByRole('spinbutton', { name: 'Seconds' }).press('Home');
  await picker.getByRole('button', { name: 'Use 6:00 min/km' }).tap();
  await expect(speed).toHaveText('6:00 min/km');
  await expect(page.locator('#sim-app-speed')).toHaveText(shown);
  await expect(pace).toHaveText('Ø ' + shown);
});
