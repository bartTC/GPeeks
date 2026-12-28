import { readFileSync } from 'node:fs';
import path from 'node:path';
import { expect } from '@playwright/test';
import type { Request } from 'playwright';
import { test } from 'vitest';
import { useCompanion, rideSaved } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

test('a saved surface shapes the offline plan until a different GPX replaces it', async () => {
  const page = await t.openControlledPage();
  await t.openRide('surface/hiking.gpx');
  await expect(page.locator('#storage')).toContainText(
    'Route available offline'
  );
  await t.context.setOffline(true);
  await page.reload();
  await t.expectRide(page, 'hiking.gpx');
  const times = await page.evaluate(() => {
    const { estimate } = rideTest.app.currentSession;
    const d = rideTest.app.currentRide.totalDistance;
    return [
      estimate.movingAt(d),
      estimate.movingAt(d, 9),
      estimate.movingAt(d / 2, 9)
    ];
  });
  const step = (6371000 * Math.PI * 0.0009) / 180;
  const factor = 4 + 1 / 0.95 + 1 / 0.9;
  expect(times[0]).toBeCloseTo((step * factor) / 1.25, 4);
  expect(times[1]).toBeCloseTo((6 * step) / 2.5, 4);
  expect(times[2]).toBeCloseTo((times[1] * (2 + 1 / 0.95)) / factor, 4);
  await page.locator('#settings').tap();
  await page.locator('#reset-ride').tap();
  await page.locator('#ride-reset .capsule').tap();
  await expect(page.locator('#ride-reset')).toBeHidden();
  expect(
    await page.evaluate(() => rideTest.app.currentSession.plan.finish.moving)
  ).toBeCloseTo((step * factor) / 1.25, 4);
  await t.openRide('surface/stale.gpx');
  expect(
    await page.evaluate(() => rideTest.app.currentRide.surface ?? [])
  ).toEqual([]);
});

// Abort after IndexedDB accepts the write, before the transaction commits.
async function abortNextSessionWrite() {
  await t.page.evaluate(() => {
    const put = IDBObjectStore.prototype.put;
    IDBObjectStore.prototype.put = function (value, key) {
      const request = put.call(this, value, key);
      if (key === 'session') {
        IDBObjectStore.prototype.put = put;
        request.onsuccess = () => this.transaction.abort();
      }
      return request;
    };
  });
}

test('a failed progress write warns, keeps the last save and allows another save', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  const advance = (latitude: number) =>
    page.evaluate((lat) => sendFix(lat, 13.09), latitude);
  await advance(53.1455);
  await expect(page.locator('#position')).toContainText('Lunch');
  const saved = () =>
    page.evaluate(async () => (await rideTest.storage.loadRide()).session);
  const before = await saved();
  expect(before.progress.at).toBe(true);
  await abortNextSessionWrite();
  await advance(53.155);
  await expect(page.locator('#storage')).toContainText(
    'Could not save your latest progress'
  );
  await expect(page.locator('#position')).toContainText('CP2 tight');
  expect(await saved()).toEqual(before);
  await advance(53.4155);
  expect((await saved()).progress.distance).toBeGreaterThan(
    before.progress.distance
  );
  await page.reload();
  await expect(page.locator('#position')).toContainText('Last fix');
  expect(
    await page.evaluate(() => rideTest.location.currentPosition.last.at.name)
  ).toBe('CP2 tight');
});

test('a failed reset keeps the finished ride open and on disk', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(54.3155, 13.09)');
  await expect(page.locator('#location')).toHaveText('Ride finished');
  await page.locator('#settings').tap();
  await page.locator('#reset-ride').tap();
  await abortNextSessionWrite();
  const dialog = page.locator('#ride-reset');
  await dialog.getByRole('button', { name: 'Reset ride' }).tap();
  await expect(dialog.getByRole('alert')).toContainText('Could not reset');
  await expect(page.locator('#location')).toHaveText('Ride finished');
  await page.reload();
  await t.expectRide(page, 'evening-ride.gpx');
  await expect(page.locator('#location')).toHaveText('Ride finished');
});

test('saved progress records the route distance without the raw GPS fix', async () => {
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  const saved = await t.page.evaluate(async () => {
    sendFix(53.1455123, 13.0900123);
    return (await rideTest.storage.loadRide()).session;
  });
  expect(saved.progress.distance).toBeGreaterThan(0);
  expect(saved.progress.at).toBe(true);
  expect(JSON.stringify(saved)).not.toMatch(/53\.1455123|13\.0900123/);
});

test('a different session cannot supply speed or progress for the saved GPX', async () => {
  const page = t.page;
  await t.mockLocationRestart();
  await page.evaluate('fix()');
  await page.evaluate(async () => {
    const { session } = await rideTest.storage.loadRide();
    const open = indexedDB.open('gpeeks-companion:/ride/');
    await new Promise<void>((resolve, reject) => {
      open.onerror = () => reject(open.error);
      open.onsuccess = () => {
        const tx = open.result.transaction('active', 'readwrite');
        tx.objectStore('active').put(
          {
            ...session,
            id: 'another-ride',
            speed: { speed: 21, distance: 0, now: 100 }
          },
          'session'
        );
        tx.oncomplete = () => resolve();
        tx.onabort = () => reject(tx.error);
        open.result.close();
      };
    });
  });
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(
    await page.evaluate(() => rideTest.app.currentSession.speedChanges)
  ).toEqual([]);
  expect(
    await page.evaluate(() => rideTest.location.currentPosition.last)
  ).toBeNull();
  expect(await page.evaluate('watches')).toBe(0);
});

test('the next save reopens storage after another window requests an upgrade', async () => {
  const page = t.page;
  await t.openRide('tracks/two-points.gpx');
  await page.evaluate(
    () =>
      new Promise<void>((resolve, reject) => {
        // Cancel the upgrade once the app has closed its connection. The schema stays at v1.
        const open = indexedDB.open('gpeeks-companion:/ride/', 2);
        open.onblocked = () =>
          reject(new Error('The previous connection is still open'));
        open.onupgradeneeded = () => open.transaction!.abort();
        open.onerror = () =>
          open.error?.name === 'AbortError' ? resolve() : reject(open.error);
      })
  );
  await t.openRide('waypoints/evening-ride.gpx');
  await page.reload();
  await t.expectRide(page, 'evening-ride.gpx');
});

test('an active worker with a missing asset cannot promise offline availability', async () => {
  const page = await t.openControlledPage();
  const removed = await page.evaluate(async () => {
    const [key] = await caches.keys();
    const cache = await caches.open(key);
    return cache.delete('./icon-192.png');
  });
  expect(removed).toBe(true);
  const [ready] = await Promise.all([
    page.evaluate(
      () =>
        new Promise<boolean>((resolve) => {
          navigator.serviceWorker.addEventListener('message', ({ data }) => {
            if (data.type === 'offline-status') resolve(data.ready);
          });
        })
    ),
    t.openRide('tracks/route.gpx')
  ]);
  expect(ready).toBe(false);
  // Read once after the reply. A retry could wait out a false confirmation.
  expect(await page.locator('#storage').textContent()).not.toContain(
    'available offline'
  );
});

test('cloudflare html redirects allow offline navigation', async () => {
  // Cloudflare serves directory indexes at canonical URLs.
  t.server.redirects.set('/ride/index.html', '/ride/');
  t.cleanup(() => t.server.redirects.clear());
  const page = await t.openControlledPage();
  await t.context.setOffline(true);
  for (const path of ['', 'index.html', '?from=home']) {
    const response = await page.goto(t.url + path);
    expect(response!.fromServiceWorker()).toBeTruthy();
    await expect(page.getByRole('button', { name: 'Open GPX' })).toBeVisible();
    await expect(
      page.locator('#location-help [data-guide]').first()
    ).toBeAttached();
  }
  await page.setInputFiles('#file', path.join(FIXTURES, 'tracks/route.gpx'));
  await expect(page.locator('#storage')).toContainText(
    'Route available offline'
  );
});

test('cold start offline and private file selection', async () => {
  const page = await t.openControlledPage();
  const requests: Request[] = [];
  t.context.on('request', (request) => requests.push(request));
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'waypoints/hidden.gpx')
  );
  await expect(page.locator('#ride-points b')).toHaveText('3');
  expect(await page.evaluate('rideTest.app.currentRide.waypoints.length')).toBe(
    6
  );
  await expect(page.locator('#storage')).toContainText(
    'Route available offline'
  );
  expect(
    requests.some((r) => r.method() !== 'GET' || r.url().includes('hidden.gpx'))
  ).toBeFalsy();
  await page.close();
  await t.context.setOffline(true);
  const cold = await t.context.newPage();
  const response = await cold.goto(t.url + '?from=home');
  expect(response!.fromServiceWorker()).toBeTruthy();
  await expect(cold.locator('#ride-points b')).toHaveText('3');
  expect(await cold.evaluate('rideTest.app.currentRide.waypoints.length')).toBe(
    6
  );
  expect(
    await cold.evaluate('document.images[0].naturalWidth > 0')
  ).toBeTruthy();
  await cold.setInputFiles(
    '#file',
    path.join(FIXTURES, 'tracks/two-points.gpx')
  );
  await expect(cold.locator('#ride-title')).toHaveText('Two points');
  expect(
    await cold.evaluate(`(async () => {
            try { await fetch('./not-an-asset'); return false; }
            catch { return true; }
        })()`)
  ).toBeTruthy();
});

test('offline restart in a new webkit process', async () => {
  const profile = path.join(t.root, 'profile');
  const first = await t.browser.browserType().launchPersistentContext(profile);
  try {
    const page = await first.newPage();
    await page.goto(t.url);
    await page.setInputFiles(
      '#file',
      path.join(FIXTURES, 'waypoints/route-notes.gpx')
    );
    await expect(page.locator('#storage')).toContainText(
      'Route available offline'
    );
    await page.locator('#timeline').click();
    await page.getByRole('button', { name: 'Ride notes' }).click();
    await page.locator('#ride-notes .edit-properties').click();
    await page.locator('#edit-notice').getByText('Continue').click();
    const text = page.locator('#ride-notes textarea');
    await text.fill((await text.inputValue()) + '\n\n**Pack a jacket**');
    await page.locator('.property-editor .capsule').click();
    await expect(page.locator('#ride-notes .ride-note')).toContainText(
      'Pack a jacket'
    );
  } finally {
    await first.close();
  }
  // No open page, worker process or in-memory database from the import survives.
  const second = await t.browser
    .browserType()
    .launchPersistentContext(profile, { offline: true });
  try {
    const cold = await second.newPage();
    const response = await cold.goto(t.url);
    expect(response!.fromServiceWorker()).toBeTruthy();
    await t.expectRide(cold, 'route-notes.gpx');
    const notes = await cold.evaluate(
      '(async () => window.rideTest.app.currentRide.notes)()'
    );
    expect(notes).toContain('Tyres 40 mm');
    await cold.locator('#timeline').click();
    await cold.getByRole('button', { name: 'Ride notes' }).click();
    const note = cold.locator('#ride-notes .ride-note');
    await expect(note).toBeVisible();
    await expect(note).toContainText('Pack a jacket');
    const list = cold.locator('#ride-notes ul');
    await expect(list).toBeVisible();
    await expect(list.locator('li')).toHaveText([
      'lights charged',
      'spare tube'
    ]);
  } finally {
    await second.close();
  }
});

test('offline one ride survives failed replacement', async () => {
  const page = t.page;
  await t.openRide('files/utf16.gpx');
  await page.evaluate(`(async () => {
            const { currentSession } = window.rideTest.app;
            currentSession.applySpeed(28.5, {distance: 500, now: 3000});
        })()`);
  await rideSaved(page);
  await page.setInputFiles('#file', []);
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'broken/truncated.gpx')
  );
  await expect(
    page.getByRole('dialog', { name: 'Cannot open GPX' })
  ).toBeVisible();
  await page.keyboard.press('Escape');
  // Fail after the file write, while replacing its associated ride state.
  await page.evaluate(`(() => {
            const put = IDBObjectStore.prototype.put;
            IDBObjectStore.prototype.put = function(value, key) {
                if (key === 'session') {
                    IDBObjectStore.prototype.put = put;
                    throw new DOMException('Storage full', 'QuotaExceededError');
                }
                return put.call(this, value, key);
            };
        })()`);
  await page.setInputFiles('#file', path.join(FIXTURES, 'tracks/route.gpx'));
  await expect(page.getByRole('dialog')).toContainText('storage');
  await t.expectRide(page, 'utf16.gpx');
  await rideSaved(page);
  await page.reload();
  await t.expectRide(page, 'utf16.gpx');
  expect(
    await page.evaluate(`(async () => {
            const { currentRide, currentSession } = window.rideTest.app;
            return [currentRide.name, currentSession.forecast({distance: 600, now: 3010}).speed];
        })()`)
  ).toEqual(['Umlauts äöü', 28.5]);
  await t.openRide('tracks/route.gpx');
  await rideSaved(page);
  await page.reload();
  await t.expectRide(page, 'route.gpx');
  expect(
    await page.evaluate(
      '(async () => window.rideTest.app.currentSession.speedChanges)()'
    )
  ).toEqual([]);
});

test('only the first on-track fix starts saved progress, even within 15 seconds', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  const progress = () =>
    page.evaluate(
      async () => (await rideTest.storage.loadRide()).session.progress
    );
  const reopen = async () => {
    await page.reload();
    await t.expectRide(page, 'cutoffs-and-stops.gpx');
    await page.waitForFunction(() => typeof window.sendFix === 'function');
  };
  await page.evaluate(() => sendFix(54.3155, 13.11));
  expect(await progress()).toBeNull();
  await reopen();
  expect(
    await page.evaluate(() => rideTest.location.currentPosition.last)
  ).toBeNull();
  await page.evaluate(() => sendFix(52.6055, 13.11));
  expect(await progress()).toBeNull();
  await page.clock.setFixedTime('2027-07-23T12:00:01Z');
  await page.evaluate(() => sendFix(52.6055, 13.09));
  expect((await progress()).distance).toBeCloseTo(10008, 0);
  await reopen();
  await page.evaluate(() => sendFix(53.55, 13.09));
  const joined = await progress();
  expect(joined.target).toBe(joined.confirmed);
  await reopen();
  await page.evaluate(() => sendFix(54.3155, 13.11));
  await page.locator('#timeline').tap();
  await expect(page.locator('.target strong')).toHaveText('Hotel');
  await expect(page.locator('#here')).toContainText('Off track');
});

test('offline progress resumes with a fresh location', async () => {
  const page = t.page;
  await t.mockLocationRestart();
  await page.evaluate('fix()');
  await expect(page.locator('#position')).toContainText('Lunch');
  // A browser can report prompt even when the new watch succeeds immediately.
  await rideSaved(page);
  await page.reload();
  await expect(page.locator('#position')).toContainText('Last fix');
  await page.waitForFunction('active.size === 1', undefined, { timeout: 1500 });
  await page.evaluate("window.dispatchEvent(new Event('pageshow'))");
  expect(await page.evaluate('watches')).toBe(1);
  await page.evaluate('fix()');
  await page.goto(t.url + '?granted');
  await expect(page.locator('#position')).toContainText('Last fix');
  await page.waitForFunction('watches === 1');
  expect(await page.evaluate('watches')).toBe(1);
  expect(
    await page.evaluate(`(async () => {
            const { currentPosition } = window.rideTest.location;
            return [currentPosition.state.at.name, currentPosition.forecast().wait];
        })()`)
  ).toEqual(['Lunch', 0]);
  await page.evaluate(
    `sendFix({timestamp: Date.now(), coords: {latitude:53.155, longitude:13.09, accuracy:8}})`
  );
  await expect(page.locator('#position')).toContainText('CP2 tight');
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.locator('#location').click();
  await page.getByRole('button', { name: 'Stop live location' }).click();
  await rideSaved(page);
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(await page.evaluate('watches')).toBe(0);
});

test('offline storage unavailable still opens files', async () => {
  const page = t.page;
  await page.addInitScript(
    "Object.defineProperty(window, 'indexedDB', {value: undefined})"
  );
  await t.openRide('tracks/route.gpx');
  await expect(page.locator('#storage')).toContainText('only');
  await expect(page.getByRole('button', { name: 'Replace GPX' })).toBeEnabled();
  const messages: string[] = [];

  page.once('dialog', async (dialog) => {
    messages.push(dialog.message());
    await dialog.dismiss();
  });
  const button = page.locator('#reload');
  await expect(button).toHaveText('You are on the latest version');
  await button.tap();
  expect(messages).toEqual([]);
  await button.tap();
  expect(messages[0]).toContain('not saved');
  await t.expectRide(page, 'route.gpx');
});

test('offline same name replaces bytes and resets progress', async () => {
  const page = t.page;
  await page.addInitScript(`Object.defineProperty(navigator, 'storage', {
            value: {persist() { throw new DOMException('Denied', 'SecurityError'); }}
        })`);
  await t.openRide('tracks/route.gpx');
  await expect(page.getByRole('dialog')).toHaveCount(0);
  await page.evaluate(`(async () => {
            const { currentSession } = window.rideTest.app;
            currentSession.applySpeed(25, {distance: 500, now: 3000});
        })()`);
  await page.setInputFiles('#file', {
    name: 'route.gpx',
    mimeType: 'application/gpx+xml',
    buffer: readFileSync(path.join(FIXTURES, 'tracks/two-points.gpx'))
  });
  await expect(page.locator('#ride-title')).toHaveText('Two points');
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Two points');
  expect(
    await page.evaluate(
      '(async () => window.rideTest.app.currentSession.speedChanges)()'
    )
  ).toEqual([]);
});

test('offline single copy and stale tab', async () => {
  const page = t.page;
  await t.openRide('tracks/two-points.gpx');
  const other = await t.context.newPage();
  await other.goto(t.url);
  await t.expectRide(other, 'two-points.gpx');
  await t.openRide('waypoints/route-notes.gpx');
  await other.evaluate(`(async () => {
            const { currentSession } = window.rideTest.app;
            currentSession.applySpeed(21, {distance: 500, now: 1000});
        })()`);
  await expect(other.locator('#storage')).toContainText('replaced');
  await page.reload();
  await t.expectRide(page, 'route-notes.gpx');
  expect(
    await page.evaluate(`(async () => {
            const { currentRide, currentSession } = window.rideTest.app;
            return [currentRide.notes.includes('Tyres'), currentSession.speedChanges.length];
        })()`)
  ).toEqual([true, 0]);
});

test('offline large file and damaged copy', async () => {
  const page = t.page;
  await page.goto(t.url);
  const xml = readFileSync(path.join(FIXTURES, 'tracks/line-10km.gpx'));
  const large = Buffer.from(
    xml
      .toString('latin1')
      .split('</gpx>')
      .join('<!--' + 'x'.repeat(4 * 1024 * 1024) + '--></gpx>'),
    'latin1'
  );
  await page.setInputFiles('#file', {
    name: 'big.gpx',
    mimeType: 'application/gpx+xml',
    buffer: large
  });
  await t.expectRide(page, 'big.gpx');
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Line 10km');
  const keys = await page.evaluate(`(async () => {
            const { loadRide, replaceRide } = window.rideTest.storage;
            const { file } = await loadRide();
            await replaceRide('broken.gpx', new ArrayBuffer(4));
            return [file.name, file.bytes.byteLength];
        })()`);
  expect(keys).toEqual(['big.gpx', large.byteLength]);
  await page.reload();
  await expect(page.locator('#storage')).toContainText('Open GPX');
  await expect(page.locator('#dashboard')).toBeHidden();
  await t.openRide('tracks/route.gpx');
});

test('reset cannot replace a different ride saved in another tab', async () => {
  const page = t.page;
  await t.openRide('tracks/two-points.gpx');
  await page.locator('#settings').tap();
  await page.locator('#reset-ride').tap();
  const other = await t.context.newPage();
  await other.goto(t.url);
  await t.expectRide(other, 'two-points.gpx');
  await other.setInputFiles(
    '#file',
    path.join(FIXTURES, 'waypoints/evening-ride.gpx')
  );
  await t.expectRide(other, 'evening-ride.gpx');
  await page.locator('#ride-reset .capsule').tap();
  await expect(page.locator('#ride-reset [role=alert]')).toContainText(
    'Reload'
  );
  await page.reload();
  await t.expectRide(page, 'evening-ride.gpx');
});

test('a finished run keeps its sport when reset', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('files/settings-running.gpx');
  await page.evaluate('sendFix(54.3155, 13.09)');
  await page.locator('#settings').tap();
  const status = page.locator('#location');
  await expect(status).toBeVisible();
  await expect(status).toHaveText('Run finished');
  await page.locator('#reset-ride').tap();
  const dialog = page.locator('#ride-reset');
  await expect(dialog).toBeVisible();
  await expect(dialog).toContainText('average pace');
  await dialog.getByRole('button', { name: 'Reset run' }).tap();
  await expect(dialog).toBeHidden();
  await expect(page.locator('#storage')).toBeVisible();
  await expect(page.locator('#storage')).toHaveText('Run reset');
  await page.locator('#settings').tap();
  await expect(status).toBeVisible();
  await expect(status).not.toHaveText('Run finished');
});

test('GPX compatibility checks preserve the saved ride on a failed import', async () => {
  const page = t.page;
  await t.openRide('compatibility/read-only.gpx');
  for (const [name, reason] of [
    ['future', 'newer version of Companion'],
    ['invalid', 'invalid GPeeks compatibility']
  ]) {
    await page.setInputFiles(
      '#file',
      path.join(FIXTURES, 'compatibility', name + '.gpx')
    );
    const error = page.getByRole('dialog', { name: 'Cannot open GPX' });
    await expect(error).toBeVisible({ timeout: 1500 });
    await expect(error).toContainText(reason);
    await page.keyboard.press('Escape');
    await t.expectRide(page, 'read-only.gpx');
    await page.reload();
    await t.expectRide(page, 'read-only.gpx');
  }
});

test('offline GPX compatibility warning leaves the original bytes available after an update', async () => {
  const page = await t.openControlledPage();
  const bytes = readFileSync(path.join(FIXTURES, 'compatibility/future.gpx'));
  await page.evaluate(
    async (data) =>
      rideTest.storage.replaceRide('future.gpx', new Uint8Array(data).buffer),
    Array.from(bytes)
  );
  await t.context.setOffline(true);
  await page.reload();
  await expect(page.locator('#storage')).toContainText(
    'newer version of Companion',
    { timeout: 1500 }
  );
  await expect(page.locator('#dashboard')).toBeHidden();
  const saved = await page.evaluate(async () =>
    Array.from(new Uint8Array((await rideTest.storage.loadRide()).file.bytes))
  );
  expect(saved).toEqual(Array.from(bytes));
});
