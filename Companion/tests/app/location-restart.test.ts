import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';

const t = useCompanion();

test('location restore needs prior access and respects denial', async () => {
  const page = t.page;
  await t.mockLocationRestart();
  // A file alone does not prove that the rider ever allowed location.
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  expect(await page.evaluate('watches')).toBe(0);
  await page.locator('#timeline').tap();
  const banner = page.locator('#gps-notice');
  await expect(banner).toContainText('Enable location', { timeout: 1200 });
  await banner.locator('button').tap();
  await page.evaluate('fix()');
  await expect(banner).toBeHidden();
  await page.goto(t.url + '?pending');
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  expect(await page.evaluate('watches')).toBe(0);
  await page.evaluate("permission.state = 'denied'; resolveQuery()");
  await expect(page.locator('#location')).toHaveText('Location blocked');
  expect(await page.evaluate('watches')).toBe(0);
  await page.goto(t.url);
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  expect(await page.evaluate('watches')).toBe(0);
});

test('location restarts after poor fix without permission api', async () => {
  const page = t.page;
  await t.mockLocationRestart();
  await page.evaluate('fix(120)');
  await expect(page.locator('#position')).toContainText('Low accuracy');
  await page.goto(t.url + '?unknown');
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  await page.waitForFunction('active.size === 1', undefined, { timeout: 1500 });
  await page.evaluate('rejectFix({code: 1})');
  await expect(page.locator('#location')).toHaveText('Location blocked');
  await page.evaluate("window.dispatchEvent(new Event('pageshow'))");
  expect(await page.evaluate('[watches, active.size]')).toEqual([1, 0]);
  await expect(page.locator('#location')).toHaveText('Location blocked', {
    timeout: 1000
  });
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Cutoffs and stops');
  expect(await page.evaluate('watches')).toBe(0);
});

test('location legacy progress and finished ride', async () => {
  const page = t.page;
  await t.mockLocationRestart();
  await page.evaluate('fix()');
  await page.evaluate(`(async () => {
            const storage = rideTest.storage;
            const {file} = await storage.loadRide();
            await storage.updateRide(file.id, {liveLocation: undefined});
        })()`);
  await page.reload();
  await page.waitForFunction('active.size === 1', undefined, { timeout: 1500 });
  await page.evaluate(`sendFix({timestamp: Date.now(),
            coords: {latitude:54.3155, longitude:13.09, accuracy:8}})`);
  await expect(page.locator('#position')).toContainText('Finished!');
  expect(await page.evaluate('active.size')).toBe(0);
  await page.reload();
  await expect(page.locator('#position')).toContainText('Finished!');
  expect(await page.evaluate('watches')).toBe(0);
  await page.locator('#settings').tap();
  await page.locator('#location').tap();
  await expect(page.locator('#request')).toBeHidden({ timeout: 1000 });
});
