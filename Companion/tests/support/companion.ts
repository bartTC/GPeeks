/**
 * The harness every app test file starts with: one WebKit and one server per
 * file, and for each test a fresh browser context on a phone-sized touch
 * screen with the original release published.
 *
 * It mirrors the Python suite it replaces. A test fails when a page in its
 * context raised an uncaught error, even if every assertion passed. Actions
 * and Playwright's expect wait at most five seconds. Cleanups a test
 * registers run after that check, last first, and before the context closes.
 */
import { readFile, readdir, mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {
  webkit,
  type Browser,
  type BrowserContext,
  type Page
} from 'playwright';
import { expect } from '@playwright/test';
import { afterAll, afterEach, beforeAll, beforeEach, inject } from 'vitest';
import { nulls } from './assert.ts';
import { FIXTURES } from './paths.ts';
import { releases, type Release } from './releases.ts';
import { TestServer } from './server.ts';

/**
 * Waits until `predicate` returns something truthy in the page, asking every
 * 50 ms, for at most `timeout` milliseconds.
 *
 * Playwright's waitForFunction does not await a promise: an async predicate
 * counts as true at once, in Python as in Node. The Python suite had such
 * waits that never waited; here they do.
 */
export async function waitUntil(
  page: Page,
  predicate: (arg?: any) => unknown,
  arg?: unknown,
  timeout = 5000
) {
  const until = Date.now() + timeout;
  while (!(await page.evaluate(predicate, arg))) {
    if (Date.now() > until)
      throw new Error(`Timed out after ${timeout} ms waiting for ${predicate}`);
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
}

/**
 * Waits until the app's first service worker is active.
 *
 * The limit is 20 seconds because the worker downloads the whole app before it
 * activates, which can take more than five seconds on GitHub's macOS runners.
 *
 * On a timeout the error carries the registration. `installing` means the
 * download is still running. `registered: false` means the install was
 * rejected, or has not started if the version line says "Checking…".
 */
export async function waitForWorker(page: Page) {
  try {
    await waitUntil(
      page,
      async () =>
        (await navigator.serviceWorker.getRegistration())?.active?.state ===
        'activated',
      undefined,
      20_000
    );
  } catch (error) {
    const found = await page.evaluate(async () => {
      const worker = await navigator.serviceWorker.getRegistration();
      return {
        registered: !!worker,
        installing: worker?.installing?.state,
        waiting: worker?.waiting?.state,
        active: worker?.active?.state,
        version: document.querySelector('#reload')?.textContent?.trim()
      };
    });
    throw new Error(`No active service worker: ${JSON.stringify(found)}`, {
      cause: error
    });
  }
}

/**
 * Waits until the app's saves so far are stored. Call it before reloading or
 * leaving a page whose changes the test expects to find again.
 *
 * The app shows a change before its IndexedDB transaction commits, and leaving
 * the page aborts the transaction. A read queues behind earlier writes to the
 * same store, so it returns only once they have ended.
 */
export async function rideSaved(page: Page) {
  await page.evaluate(async () => {
    await (window as any).rideTest.storage.loadRide();
  });
}

/** Open a fresh import without an estimate and leave its average unset. */
export async function openTimelineWithoutTimes(page: Page) {
  await page.locator('#timeline').click();
  await page.getByRole('button', { name: 'Continue without times' }).click();
  await expect(page.locator('#speed-sheet')).toBeHidden();
}

/** Open the general alarm from the capsule or its menu. */
export async function openTimelineAlarm(page: Page) {
  if (await page.getByRole('button', { name: 'Ride notes' }).isVisible())
    await page.getByRole('button', { name: 'More', exact: true }).tap();
  await page.getByRole('button', { name: 'Alarm', exact: true }).tap();
}

export interface Companion {
  browser: Browser;
  context: BrowserContext;
  /** The page of the test; openControlledPage replaces it. */
  page: Page;
  server: TestServer;
  origin: string;
  /** Where the app is served: `origin + '/ride/'`. */
  url: string;
  /** A temporary folder of the test's own. */
  root: string;
  /** Runs after the test, before its context closes; last registered, first run. */
  cleanup(fn: () => unknown): void;
  /** Serves a release built by releases.ts; a demo build is added under /demo/. */
  publish(version: Release): Promise<void>;
  /** Opens a GPX file from Fixtures on the dashboard and returns the ride without its points. */
  openRide(fixture: string): Promise<any>;
  expectRide(page: Page, filename: string): Promise<void>;
  showMapDialog(page: Page): Promise<void>;
  /** Grants location and accepts fixes with optional accuracy (m) and speed (m/s). */
  mockRideLocation(): Promise<void>;
  /** Opens a ride and runs a script against a RidePosition of its session; see the helpers it gets. */
  positionScenario(fixture: string, scenario: string): Promise<any>;
  /** Installs the service worker, then opens a new page that it controls. */
  openControlledPage(): Promise<Page>;
  /** A permission and geolocation stand-in that tests drive, then opens cutoffs-and-stops.gpx. */
  mockLocationRestart(): Promise<void>;
}

async function appFiles(folder: string) {
  const files = new Map<string, Buffer>();
  for (const entry of await readdir(folder, { withFileTypes: true })) {
    if (entry.isFile())
      files.set(
        '/' + entry.name,
        await readFile(path.join(folder, entry.name))
      );
  }
  files.set('/', files.get('/index.html')!);
  return files;
}

export function useCompanion(): Companion {
  const t = {} as Companion & { stack: (() => unknown)[]; errors: string[] };

  beforeAll(async () => {
    t.browser = await webkit.launch();
    t.server = new TestServer();
    await t.server.start();
    t.origin = t.server.origin;
    t.url = t.origin + '/ride/';
  });

  afterAll(async () => {
    await t.server?.stop();
    await t.browser?.close();
  });

  beforeEach(async () => {
    t.stack = [];
    t.root = await mkdtemp(path.join(os.tmpdir(), 'companion-test-'));
    t.stack.push(() => rm(t.root, { recursive: true, force: true }));
    t.server.redirects.clear();
    await t.publish('original');
    t.context = await t.browser.newContext({
      viewport: { width: 390, height: 844 },
      locale: 'en-US',
      hasTouch: true,
      isMobile: true
    });
    const context = t.context;
    t.stack.push(() => context.close());
    t.context.setDefaultTimeout(5000);
    t.errors = [];
    t.context.on('weberror', (error) => t.errors.push(String(error.error())));
    t.page = await t.context.newPage();
  });

  afterEach(async () => {
    try {
      expect(t.errors).toEqual([]);
    } finally {
      while (t.stack.length) await t.stack.pop()!();
    }
  });

  t.cleanup = (fn) => t.stack.push(fn);

  t.publish = async (version) => {
    const app = await appFiles(path.join(inject('releases'), version));
    const files = new Map(
      [...app].map(([name, data]) => ['/ride' + name, data])
    );
    // Outside the worker scope so tests can observe activation after closing the app.
    files.set('/observer.html', Buffer.from('<title>Observer</title>'));
    if ((releases[version] as { demo?: boolean }).demo) {
      for (const [name, data] of app) t.server.files.set('/demo' + name, data);
    } else {
      t.server.files = files;
    }
  };

  t.expectRide = async (page, filename) => {
    await page.waitForFunction(
      (name) => (window as any).rideTest?.app.currentRide?.filename === name,
      filename
    );
    await expect(page.locator('#dashboard')).toBeVisible();
  };

  t.openRide = async (fixture) => {
    const page = t.page;
    if (page.url() !== t.url) await page.goto(t.url);
    // Compare ride objects, not only filenames: a test can reopen the same file.
    const previous = await page.evaluateHandle(
      () => (window as any).rideTest?.app.currentRide
    );
    await page.setInputFiles('#file', path.join(FIXTURES, fixture));
    await page.waitForFunction(
      (ride) => (window as any).rideTest?.app.currentRide !== ride,
      previous
    );
    await t.expectRide(page, path.basename(fixture));
    return nulls(
      await page.evaluate(async () => {
        const { currentRide } = (window as any).rideTest.app;
        const { points, segments, ...ride } = currentRide;
        return ride;
      })
    );
  };

  t.showMapDialog = async (page) => {
    // Exercise the map in isolation. The dashboard preview is read-only.
    await page
      .locator('#map-view')
      .evaluate((dialog: HTMLDialogElement) => dialog.showModal());
    await expect(page.locator('#map-view #map-stage')).toBeVisible();
  };

  t.mockRideLocation = async () => {
    await t.page.addInitScript(`{
      Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'granted'})}});
      Object.defineProperty(navigator, 'geolocation', {value: {
        watchPosition(next) { window.sendFix = (lat, lon, accuracy=5, speed=null, heading=null) => next({
          timestamp: Date.now(), coords: {latitude: lat, longitude: lon, accuracy, speed, heading}
        }); return 0; },
        clearWatch() {}
      }});
    }`);
  };

  t.positionScenario = async (fixture, scenario) => {
    await t.openRide(fixture);
    return nulls(
      await t.page.evaluate(`(async () => {
      const { currentSession: session, currentRide: ride } = window.rideTest.app;
      const { RidePosition } = window.rideTest.position;
      const gps = new RidePosition(session);
      const north = m => m * 180 / (Math.PI * 6371000);
      const fix = (lat, lon, time, accuracy = 8, heading = null) => ({
        timestamp: time * 1000,
        coords: {latitude: lat, longitude: lon, accuracy, heading, speed: 6}
      });
      const move = (point, m, time, accuracy) =>
        gps.update(fix(point.lat + north(m), point.lon, time, accuracy), time);
      ${scenario}
    })()`)
    );
  };

  t.openControlledPage = async () => {
    // The first visit installs the worker. A new navigation uses it.
    const first = t.page;
    await first.goto(t.url);
    await waitForWorker(first);
    await first.evaluate(async () => {
      await navigator.serviceWorker.ready;
    });
    t.page = await t.context.newPage();
    const response = await t.page.goto(t.url);
    expect(response!.fromServiceWorker()).toBe(true);
    await first.close();
    return t.page;
  };

  t.mockLocationRestart = async () => {
    await t.page.addInitScript(`{
      window.permission = {state: location.search.slice(1) || 'prompt'};
      window.watches = 0;
      window.active = new Set();
      Object.defineProperty(navigator, 'permissions', {value: {query: async () => {
        if (permission.state === 'unknown') throw Error('Permission query unavailable');
        if (permission.state === 'pending') await new Promise(resolve => window.resolveQuery = resolve);
        return permission;
      }}});
      Object.defineProperty(navigator, 'geolocation', {value: {
        watchPosition(success, fail) {
          window.sendFix = success;
          window.rejectFix = fail;
          active.add(++watches);
          return watches;
        },
        clearWatch(id) { active.delete(id); }
      }});
      window.fix = (accuracy = 8) => sendFix({
        timestamp: Date.now(), coords: {latitude:53.1455, longitude:13.09, accuracy}
      });
    }`);
    await t.openRide('waypoints/cutoffs-and-stops.gpx');
  };

  return t;
}
