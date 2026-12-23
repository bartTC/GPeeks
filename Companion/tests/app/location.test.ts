// Location permission, live position and the button that asks for it, checked against the Python suite.
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

test('first import asks once and replacement uses fresh location', async () => {
  const page = t.page;
  await page.addInitScript(`{
          window.permission = {state: 'prompt'};
          window.callbacks = [];
          window.cleared = [];
          Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
          Object.defineProperty(navigator, 'geolocation', {value: {
            watchPosition(next) { return callbacks.push(next) - 1; },
            clearWatch(id) { cleared.push(id); }
          }});
          window.fix = i => callbacks[i]({timestamp: Date.now(),
            coords: {latitude: 53.1455, longitude: 13.09, accuracy: 5}});
        }`);
  await page.goto(t.url);
  await page.setInputFiles('#file', {
    name: 'bad.gpx',
    mimeType: 'text/xml',
    buffer: Buffer.from('<gpx/>')
  });
  await expect(page.locator('#error')).toBeVisible();
  await page.keyboard.press('Escape');
  expect(await page.evaluate('callbacks.length')).toBe(0);
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  expect(await page.evaluate('callbacks.length')).toBe(1);
  await page.evaluate(
    "permission.state = 'granted'; permission.onchange(); fix(0)"
  );
  await expect(page.locator('#position')).toContainText('Lunch');
  await t.openRide('waypoints/side-panel.gpx');
  expect(await page.evaluate('callbacks.length')).toBe(2);
  expect(await page.evaluate('cleared')).toEqual([0]);
  await page.evaluate('fix(0)');
  await expect(page.locator('#position')).toHaveText('Finding position…');
  await page.locator('#settings').tap();
  await expect(page.locator('#ride-location #position')).toBeVisible();
  await page.locator('#location').tap();
  await page.getByRole('button', { name: 'Stop live location' }).tap();
  await t.openRide('tracks/line-10km.gpx');
  expect(await page.evaluate('callbacks.length')).toBe(2);
  await page.locator('#timeline').tap();
  await page.locator('#gps-notice button').tap();
  expect(await page.evaluate('callbacks.length')).toBe(3);
  await page.keyboard.press('Escape');
  await page.evaluate("permission.state = 'denied'; permission.onchange()");
  await t.openRide('waypoints/side-panel.gpx');
  expect(await page.evaluate('callbacks.length')).toBe(3);
  await page.locator('#timeline').tap();
  await expect(page.locator('#gps-notice')).toContainText('Location blocked');
});

test('old distance preferences keep the radius and ignore the saved buffer', async () => {
  const page = t.page;
  await page.addInitScript(() =>
    localStorage.setItem(
      'gpeeks-companion:distances',
      JSON.stringify({
        arrivalRadiusMeters: 250,
        departureBufferMeters: 250
      })
    )
  );
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.locator('#settings').tap();
  const panel = page.locator('#preferences');
  await expect(panel.getByLabel('Departure buffer')).toHaveCount(0);
  const radius = panel.getByLabel('Waypoint radius');
  await expect(radius).toHaveValue('250');
  await expect(radius).toHaveAccessibleDescription(/within 250 m\.$/);
  await radius.selectOption('100');
  const saved = await page.evaluate(() =>
    JSON.parse(localStorage.getItem('gpeeks-companion:distances')!)
  );
  expect(saved).not.toHaveProperty('departureBufferMeters');
});

test('distance settings apply immediately persist and reset', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(53.14, 13.093)');
  await expect(page.locator('#position')).toContainText('Off track');
  await page.locator('#settings').tap();
  const panel = page.locator('#preferences');
  await expect(panel.locator('#distances select')).toHaveCount(3, {
    timeout: 1000
  });
  const track = panel.getByLabel('Track distance limit');
  await expect(track.locator('option')).toHaveText(['100 m', '250 m', '500 m']);
  for (const [name, value] of [
    ['Track distance limit', '100 m'],
    ['Waypoint radius', '100 m'],
    ['GPS accuracy', '50 m']
  ]) {
    const control = panel.getByRole('combobox', { name });
    expect((await control.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(control).toHaveAccessibleDescription(new RegExp(value));
  }
  await track.selectOption('250');
  await expect(track).toHaveAccessibleDescription(
    'Marks positions more than 250 m from the route as “Off track”.'
  );
  await expect(page.locator('#position')).toContainText('On track');
  const radius = panel.getByLabel('Waypoint radius');
  for (const metres of [250, 500, 50]) {
    await radius.selectOption(String(metres));
    await expect(radius).toHaveAccessibleDescription(
      `Marks the next waypoint as “Reached” when you come within ${metres} m.`
    );
  }
  await panel.getByLabel('GPS accuracy').selectOption('25');
  await expect(panel.getByLabel('GPS accuracy')).toHaveAccessibleDescription(
    'Ignores GPS readings with an estimated error greater than 25 m and keeps the last reliable position.'
  );
  await page.evaluate('sendFix(53.1455, 13.09, 35)');
  await expect(page.locator('#position')).toContainText('Low accuracy');
  await page.evaluate('sendFix(53.1455, 13.09)');
  await expect(page.locator('#position')).toContainText('Planned break');
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  await page.locator('#settings').tap();
  await expect(panel.getByLabel('GPS accuracy')).toHaveValue('25');
  await expect(track).toHaveValue('250');
  await expect(panel.getByLabel('Waypoint radius')).toHaveValue('50');
  await panel.getByRole('button', { name: 'Reset distances' }).tap();
  await expect(radius).toHaveAccessibleDescription(/within 100 m\.$/);
  await expect(panel.getByLabel('GPS accuracy')).toHaveValue('50');
  await expect(track).toHaveValue('100');
  await expect(track).toHaveAccessibleDescription(
    new RegExp('100 m.*Off track')
  );
  await expect(panel.getByLabel('Waypoint radius')).toHaveValue('100');
});

test('live position only while visible', async () => {
  const page = t.page;
  await page.clock.install();
  await page.addInitScript(`{
            window.permission = {state: 'granted'};
            window.watches = [];
            window.cleared = [];
            window.hidePage = hidden => {
                Object.defineProperty(document, 'hidden', {configurable: true, value: hidden});
                document.dispatchEvent(new Event('visibilitychange'));
            };
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
            Object.defineProperty(navigator, 'geolocation', {value: {
                watchPosition(success, fail) { return watches.push({success, fail}) - 1; },
                clearWatch(id) { cleared.push(id); }
            }});
            window.send = (i, accuracy, age = 0) => watches[i].success({
                timestamp: Date.now() - age * 1000,
                coords: {latitude: 53.1455, longitude: 13.09, accuracy}
            });
        }`);
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  expect(await page.evaluate('watches.length')).toBe(1);
  const status = page.locator('#position');
  await page.evaluate('send(0,350)');
  await expect(status).toContainText('Low accuracy');
  await expect(status).toContainText('350 m');
  await page.evaluate('send(0,7)');
  await expect(status).toContainText('Lunch');
  await expect(status).toContainText('7 m');
  await page.clock.fastForward(31_000);
  await expect(status).toContainText('Outdated');
  await expect(status).toContainText('Last fix');
  await page.evaluate('send(0,7)');
  await expect(status).toContainText('Lunch');
  await page.evaluate('watches[0].fail({code: 2})');
  await expect(status).toContainText('Location unavailable');
  await expect(status).toContainText('Last fix');
  await page.evaluate('watches[0].fail({code: 3})');
  await expect(status).toContainText('timed out');
  await page.evaluate(
    "hidePage(true); hidePage(false); window.dispatchEvent(new Event('pageshow'))"
  );
  await page.waitForFunction('watches.length === 2');
  expect(await page.evaluate('cleared')).toEqual([0]);
  await page.evaluate('send(1,10,60)');
  await expect(status).toContainText('Outdated');
  await page.evaluate('send(1,9); watches[0].fail({code:1})');
  await expect(status).toContainText('Lunch');
  await page.evaluate("permission.state = 'denied'; permission.onchange()");
  await expect(status).toContainText('Location blocked');
  expect(await page.evaluate('cleared')).toEqual([0, 1]);
  await page.evaluate('send(1,2)');
  await expect(status).toContainText('Location blocked');
  await page.evaluate("permission.state = 'granted'; permission.onchange()");
  expect(await page.evaluate('watches.length')).toBe(3);
  await page.evaluate('send(2,8)');
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.locator('#location').click();
  await page.getByRole('button', { name: 'Stop live location' }).click();
  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(status).toBeHidden();
  await page.locator('#location').click();
  await page.getByRole('button', { name: 'Use live location' }).click();
  await t.openRide('tracks/line-10km.gpx');
  await page.evaluate('send(3,8)');
  expect(await page.evaluate('cleared')).toEqual([0, 1, 2, 3]);
  expect(await page.evaluate('watches.length')).toBe(5);
  await expect(status).toHaveText('Finding position…');
  expect(await page.evaluate('localStorage.length')).toBe(0);
});

test('location requires an explicit action', async () => {
  const page = t.page;
  await page.addInitScript(`{
            window.permission = {state: 'prompt'};
            window.requests = 0;
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
            Object.defineProperty(navigator, 'geolocation', {value: {
                getCurrentPosition(ok, fail) {
                    requests++;
                    window.success = ok;
                    window.fail = fail;
                }
            }});
        }`);
  await page.goto(t.url);
  await page.getByRole('button', { name: 'Enable location' }).click();
  expect(await page.evaluate('requests')).toBe(0);
  await page.getByRole('button', { name: 'Allow location' }).click();
  await expect(page.locator('#request')).toBeHidden();
  await page.evaluate("document.dispatchEvent(new Event('visibilitychange'))");
  await expect(page.locator('#location')).toHaveText('Checking location…');
  await page.evaluate('fail({code: 3})');
  await expect(page.locator('#location')).toHaveText('Location not found');
  await page.getByRole('button', { name: 'Try again' }).click();
  await page.evaluate('fail({code: 1})');
  await expect(page.locator('#location')).toHaveText('Location blocked');
  await page.getByRole('button', { name: 'Try again' }).click();
  await page.evaluate(
    'success({coords:{latitude: 12, longitude: 34, accuracy: 600},timestamp:Date.now()})'
  );
  await expect(page.locator('#access-info')).toContainText('600 m');
  await page.getByRole('button', { name: 'Try again' }).click();
  await page.evaluate(
    'success({coords:{latitude: 12, longitude: 34, accuracy: 8},timestamp:Date.now()})'
  );
  await expect(page.locator('#access-info')).toContainText('8 m');
  await expect(page.locator('#location')).toHaveText('Location allowed');
  await expect(page.locator('#request')).toBeHidden();
  await page.evaluate("permission.state = 'denied'; permission.onchange()");
  await expect(page.locator('#location')).toHaveText('Location blocked');
  await page.evaluate(
    "permission.state = 'granted'; document.dispatchEvent(new Event('visibilitychange'))"
  );
  await expect(page.locator('#location')).toHaveText('Location allowed');
  expect(await page.evaluate('requests')).toBe(4);
  expect(await page.evaluate('localStorage.length')).toBe(0);
});

test('opening files without location support', async () => {
  const page = t.page;
  await page.addInitScript(`{
            Object.defineProperty(navigator, 'permissions', {value: undefined});
            Object.defineProperty(navigator, 'geolocation', {configurable: true, value: {
                getCurrentPosition() { throw new Error('Location disabled'); }
            }});
        }`);
  await page.goto(t.url);
  await page.getByRole('button', { name: 'Check location access' }).click();
  await page
    .getByRole('button', { name: 'Check location', exact: true })
    .click();
  await expect(page.locator('#location')).toHaveText('Location unavailable');
  await page.getByRole('button', { name: 'Close location' }).click();
  await page.evaluate(() => {
    Object.defineProperty(navigator, 'geolocation', { value: undefined });
    document.dispatchEvent(new Event('visibilitychange'));
  });
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'tracks/line-10km.gpx')
  );
  await expect(page.locator('#ride-title')).toHaveText('Line 10km');
});
