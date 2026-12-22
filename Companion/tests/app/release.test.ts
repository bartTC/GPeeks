// The service worker of the Companion in WebKit: what works offline on a first
// visit, and how a failed or deferred release is kept out until it is whole.
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion, waitUntil } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';
import path from 'node:path';

const t = useCompanion();

test('bundled controls and location help work offline', async () => {
  await t.context.addInitScript(`{
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'denied'})}});
            Object.defineProperty(navigator, 'userAgent', {value: 'iPhone Version/26.0 Safari/604.1'});
        }`);
  const page = await t.openControlledPage();
  await t.context.setOffline(true);
  await page.reload();
  await expect(page.locator('.welcome')).toHaveCSS('display', 'flex');
  await page.locator('#location').click();
  await expect(page.locator('#access')).toContainText('Website Settings', {
    timeout: 1200
  });
  await expect(
    page.getByText('Location Services', { exact: false }).first()
  ).toBeVisible();
  await page.getByRole('button', { name: 'Close location' }).click();
  await Promise.all([
    page.waitForEvent('filechooser'),
    page.getByRole('button', { name: 'Open GPX' }).click()
  ]);
});

test('first visit without worker recovers when online', async () => {
  const page = t.page;
  const worker = t.server.files.get('/ride/sw.js')!;
  t.server.files.delete('/ride/sw.js');
  await Promise.all([
    page.waitForEvent('console', {
      predicate: (msg) => msg.text().includes('Companion update unavailable')
    }),
    page.goto(t.url)
  ]);
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'tracks/two-points.gpx')
  );
  await expect(page.locator('#ride-title')).toHaveText('Two points');

  t.server.files.set('/ride/sw.js', worker);
  await page.evaluate("window.dispatchEvent(new Event('online'))");
  await waitUntil(
    page,
    async () =>
      (await navigator.serviceWorker.getRegistration())?.active?.state ===
      'activated'
  );
  await expect(page.locator('#ride-title')).toHaveText('Two points');
});

test('failed release and deferred update', async () => {
  const page = await t.openControlledPage();
  await page.evaluate(async () => {
    await caches.open('another-app');
  });
  await page.setInputFiles('#file', path.join(FIXTURES, 'tracks/route.gpx'));
  await expect(page.locator('#ride-title')).toHaveText('Route');
  await t.publish('incomplete');
  await page.evaluate(async () => {
    const registration = await navigator.serviceWorker.ready;
    await registration.update();
  });
  await waitUntil(
    page,
    async () => !(await navigator.serviceWorker.getRegistration())!.installing
  );
  expect(
    await page.evaluate(
      async () => !!(await navigator.serviceWorker.ready).waiting
    )
  ).toBeFalsy();
  await t.publish('updated');
  await page.evaluate("window.dispatchEvent(new Event('online'))");
  await waitUntil(
    page,
    async () => !!(await navigator.serviceWorker.getRegistration())!.waiting
  );
  await expect(page.locator('#ride-title')).toHaveText('Route');
  expect(await page.evaluate(async () => (await fetch('./')).text())).toContain(
    '<title>original '
  );

  // Observe activation without keeping an app page open or guessing a timeout.
  const observer = await t.context.newPage();
  await observer.goto(t.origin + '/observer.html');
  await page.close();
  await waitUntil(
    observer,
    async () =>
      await navigator.serviceWorker
        .getRegistration('/ride/')
        .then((r) => !r!.waiting && r!.active?.state === 'activated')
  );
  const keys = (await observer.evaluate('caches.keys()')) as string[];
  expect(keys.length).toBe(2);
  expect(keys).toContain('another-app');
  await t.context.setOffline(true);
  expect((await observer.goto(t.url))!.fromServiceWorker()).toBeTruthy();
  expect((await observer.title()).startsWith('updated ')).toBeTruthy();
  await expect(observer.locator('#ride-title')).toHaveText('Route');
});
