// Reloading the Companion: which release a reload loads, and what stays on
// the ride when it does, online, on a LAN server that disappears, or offline.
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

test('reload current release requires a double tap', async () => {
  await t.page.clock.install({ time: new Date('2027-07-23T12:00:00Z') });
  const page = await t.openControlledPage();
  await t.openRide('waypoints/side-panel.gpx');
  const button = page.locator('#reload');
  const current = 'You are on the latest version';
  await expect(button).toBeVisible();
  await expect(button).toHaveText(current);

  const tapWithoutReload = async () => {
    await button.tap();
    expect(await button.isEnabled()).toBe(true);
    expect((await button.innerText()).trim()).toBe(current);
  };

  // Keep the gap between taps independent of how fast WebKit runs on CI.
  await page.clock.pauseAt(new Date('2027-07-23T12:01:00Z'));
  await tapWithoutReload();
  // At 451 ms the tap starts a new pair. Exactly 450 ms still counts.
  await page.clock.runFor(451);
  await tapWithoutReload();
  await page.clock.runFor(450);
  await Promise.all([page.waitForEvent('load'), button.tap()]);
  await expect(button).toBeVisible();
  await expect(button).toHaveText(current);
  const title = page.locator('#ride-title');
  await expect(title).toBeVisible();
  await expect(title).toHaveText('Side panel');
});

test('reload page fetches the latest preview and restores the ride', async () => {
  // Like the iPhone's HTTP preview on the LAN, this page has no worker.
  const context = await t.browser.newContext({ serviceWorkers: 'block' });
  t.cleanup(() => context.close());
  const page = await context.newPage();
  page.setDefaultTimeout(5000);
  await page.goto(t.url);
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'waypoints/side-panel.gpx')
  );
  await expect(page.locator('#ride-title')).toHaveText('Side panel');
  const revision = await page.locator('#revision').innerText();
  expect(revision).toMatch(/^(?:[0-9a-f]{7,12}|local)$/);
  await t.publish('reloaded');
  await page.evaluate("document.dispatchEvent(new Event('visibilitychange'))");
  await expect(page.locator('#reload')).toContainText('Update');
  await expect(page).toHaveTitle('original GPeeks Companion');
  await page.locator('#reload').click();
  await expect(page).toHaveTitle('reloaded GPeeks Companion');
  await expect(page.locator('#ride-title')).toHaveText('Side panel');
  await expect(page.locator('#revision')).toHaveText(revision);
  await expect(page.locator('#reload')).toHaveText(
    'You are on the latest version'
  );
});

test('reload stays on the ride if the lan server disappears', async () => {
  const context = await t.browser.newContext({ serviceWorkers: 'block' });
  t.cleanup(() => context.close());
  const page = await context.newPage();
  await page.goto(t.url);
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'waypoints/side-panel.gpx')
  );
  await expect(page.locator('#ride-title')).toHaveText('Side panel');
  const button = page.locator('#reload');
  await expect(button).toHaveText('You are on the latest version');
  await context.setOffline(true);
  await button.dblclick();
  await expect(page.locator('#release')).toContainText('Retry');
  await expect(page.locator('#ride-title')).toHaveText('Side panel');
  await context.setOffline(false);
  await expect(button).toHaveText('You are on the latest version');
  const navigated = page.waitForNavigation();
  await button.dblclick();
  await navigated;
  await expect(page.locator('#ride-title')).toHaveText('Side panel');
});

test('reload activates waiting release and restores offline', async () => {
  const page = await t.openControlledPage();
  await t.openRide('waypoints/side-panel.gpx');
  await t.publish('manual');
  await page.evaluate("document.dispatchEvent(new Event('visibilitychange'))");
  await expect(page.locator('#reload')).toContainText('Update');
  await expect(page).toHaveTitle('original GPeeks Companion');
  await page.locator('#reload').tap();
  await expect(page).toHaveTitle('manual GPeeks Companion');
  await expect(page.locator('#ride-title')).toHaveText('Side panel');
  await expect(page.locator('#reload')).toHaveText(
    'You are on the latest version'
  );
  await t.context.setOffline(true);
  await page.reload();
  await expect(page).toHaveTitle('manual GPeeks Companion');
  await expect(page.locator('#ride-title')).toHaveText('Side panel');
});

test('reload checks immediately and keeps incomplete release out', async () => {
  const page = await t.openControlledPage();
  const button = page.locator('#reload');
  await expect(button).toHaveText('You are on the latest version');
  await t.publish('broken-reload');
  await button.tap();
  await button.tap();
  await expect(page.locator('#release')).toContainText('Retry');
  await expect(page).toHaveTitle('original GPeeks Companion');
  await t.publish('fixed');
  await page.locator('#reload').tap();
  await expect(page).toHaveTitle('fixed GPeeks Companion');
});
