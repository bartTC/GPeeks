// The route map of the Companion in WebKit: the dashboard preview, the map
// dialog with Apple's map or the fallback, its pins, the rider and the names.
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { expect } from '@playwright/test';
import type { Locator } from 'playwright';
import { test } from 'vitest';
import { expectClose } from '../support/assert.ts';
import {
  openTimelineWithoutTimes,
  useCompanion
} from '../support/companion.ts';
import { FIXTURES, ROOT } from '../support/paths.ts';

const t = useCompanion();

/** The box of an element the tests measure; each one is on the page when it is asked for. */
async function boxOf(locator: Locator) {
  return (await locator.boundingBox())!;
}

test('map dashboard fits only the track with distant pins', async () => {
  const page = t.page;
  await t.openRide('waypoints/off-track.gpx');
  const preview = page.locator('#map-slot #route-preview');
  const line = preview.locator('polyline');
  const far = page.locator('.map-pin[aria-label="50 km off"]');

  const checkCard = async () => {
    await expect(line).toHaveCSS('stroke', 'rgb(242, 51, 64)');
    const box = await boxOf(preview);
    const route = await boxOf(line);
    expectClose(route.x, box.x + box.width / 2, { delta: 2 });
    expectClose(route.y + route.height / 2, box.y + box.height / 2, {
      delta: 2
    });
    expectClose(route.y - box.y, 32, { delta: 2 });
    await expect(
      preview.locator('.map-pin:visible, .route-end:visible')
    ).toHaveCount(0);
    expect(
      await preview.evaluate(
        (el: HTMLElement) => el.scrollWidth === el.clientWidth
      )
    ).toBeTruthy();
  };

  await checkCard();
  await t.showMapDialog(page);
  await expect(far).toBeInViewport();
  await page.getByRole('button', { name: 'Back to timeline' }).tap();
  await expect(preview).toBeVisible();
  await checkCard();
});

test('the loaded GPX badge leaves the whole track visible', async () => {
  const page = t.page;
  await page.goto(t.url);
  await page.setViewportSize({ width: 402, height: 660 });
  await page.setInputFiles('#file', {
    name: 'loop.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(`<gpx><trk><trkseg>
      <trkpt lat="1" lon="1"/><trkpt lat="1" lon="4"/>
      <trkpt lat="0" lon="4"/><trkpt lat="0" lon="1"/>
      <trkpt lat="1" lon="1"/>
    </trkseg></trk></gpx>`)
  });
  const line = page.locator('#map-slot polyline');
  await expect(line).toBeVisible();
  // The dashboard is centred and moves up when the offline status appears below
  // it, so a single reading of the boxes can mix positions from before and after.
  await expect(async () => {
    const badge = await boxOf(page.locator('#map-heading'));
    const track = await boxOf(line);
    const map = await boxOf(page.locator('#map-slot'));
    expect(track.y).toBeGreaterThan(badge.y + badge.height);
    expect(track.y + track.height).toBeLessThan(map.y + map.height);
  }).toPass({ timeout: 5000 });
});

test('the map extends under both bars while the route and controls stay clear', async () => {
  const page = t.page;
  await page.addInitScript(() => {
    Object.defineProperty(screen, 'height', { get: () => innerHeight + 160 });
  });
  await page.setViewportSize({ width: 402, height: 714 });
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(52.5155, 13.09)');
  await page.locator('#timeline').tap();
  await page.evaluate(() => window.scrollTo(0, 30));
  await page.getByRole('button', { name: 'More', exact: true }).tap();
  await page.getByRole('button', { name: 'Map', exact: true }).tap();
  const map = page.locator('#map-view');
  const canvas = await boxOf(map.locator('#route-preview'));
  expect(canvas.y).toBeLessThanOrEqual(-62);
  expect(canvas.y + canvas.height).toBeGreaterThanOrEqual(714 + 98);
  const fit = await boxOf(map.locator('#fit-route'));
  const zoom = await boxOf(map.locator('#preview-tools'));
  expect(fit.y).toBe(8);
  expect(zoom.y + zoom.height).toBe(714 - 14);
  const line = await boxOf(map.locator('polyline'));
  expect(line.y).toBeGreaterThan(fit.y + fit.height + 50);
  expect(line.y + line.height).toBeLessThan(zoom.y);
  await map.getByRole('button', { name: 'Back to timeline' }).tap();
  await expect.poll(() => page.evaluate(() => window.scrollY)).toBe(30);
  await page.keyboard.press('Escape');
  await expect
    .poll(async () => (await boxOf(page.locator('main'))).y)
    .toBeLessThanOrEqual(-62);
  await expect(page.locator('#release')).toBeInViewport({ ratio: 1 });
});

test('the timeline map shares break edits and reopens at the rider at the last zoom', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await page.locator('#timeline').tap();
  const map = page.locator('#map-view');
  const preview = map.locator('#route-preview');
  const line = preview.locator('polyline');
  const back = map.getByRole('button', { name: 'Back to timeline' });
  const open = async () => {
    await page.getByRole('button', { name: 'More', exact: true }).tap();
    await page.getByRole('button', { name: 'Map', exact: true }).tap();
    await expect(preview).toBeVisible();
  };
  await open();
  const viewport = await boxOf(preview);
  // Measure the path itself. WebKit includes the stroke in Playwright's
  // bounding box for a vertical line, scaled differently after scrolling.
  const pathBox = () =>
    line.evaluate((el) => {
      const { y, height } = el.getBoundingClientRect();
      return { y, height };
    });
  const overview = await pathBox();
  expect(viewport.height).toBe(page.viewportSize()!.height);
  expect(overview.y).toBeGreaterThan((await boxOf(back)).height);
  await expect(map.getByRole('button', { name: 'Waypoints' })).toHaveCount(0);
  expect(overview.y + overview.height + 22).toBeLessThan(
    (await boxOf(map.locator('#zoom-in'))).y
  );
  await expect(map.getByRole('button', { name: 'More' })).toHaveCount(0);
  await expect(preview.locator('.map-stage-number')).toHaveText([
    '1',
    '2',
    '3',
    '4'
  ]);
  await expect(preview.locator('.map-cutoff')).toHaveText([
    'Fri 20:00',
    'Fri 20:50',
    'Fri 21:45',
    'Sat 00:30'
  ]);
  await preview.getByRole('button', { name: 'Start', exact: true }).tap();
  await expect(page.locator('#point-title')).toHaveText('Start');
  await page.keyboard.press('Escape');
  await preview.getByRole('button', { name: 'CP1 easy' }).tap();
  const detail = page.locator('#map-detail');
  await expect(detail).toContainText('Cut-off');
  await detail.locator('.break-action').tap();
  await page
    .locator('#break-editor')
    .getByRole('button', { name: '20 min', exact: true })
    .tap();
  await page.locator('#break-editor .action button').tap();
  await expect(detail.locator('.break-field')).toContainText('20 min');
  await detail.getByRole('button', { name: 'Close details' }).tap();
  await map.locator('#zoom-in').tap();
  await map.locator('#zoom-in').tap();
  const zoomed = await pathBox();
  expectClose(zoomed.height, overview.height * 4, { delta: 2 });
  await back.tap();
  await expect(page.locator('#ride-timeline .target')).toContainText('20 min');
  await page.evaluate('sendFix(53.0655, 13.09)');
  await open();
  const dot = await boxOf(preview.locator('.map-rider'));
  expectClose(dot.x + dot.width / 2, viewport.width / 2, { delta: 1 });
  expectClose(dot.y + dot.height / 2, viewport.height / 2, { delta: 1 });
  expectClose((await pathBox()).height, zoomed.height, { delta: 1 });
  await map.locator('#fit-route').tap();
  expectClose((await pathBox()).height, overview.height, { delta: 1 });
  await back.tap();
  await page.evaluate('sendFix(53.0555, 13.09)');
  await open();
  const start = await boxOf(preview.locator('.map-rider'));
  expectClose(start.y + start.height / 2, viewport.height / 2, { delta: 1 });
  expectClose((await pathBox()).height, overview.height, { delta: 1 });
  await page.keyboard.press('Escape');
  await expect(page.locator('#ride-timeline')).toBeVisible();
});

test('stage badges respect GPX overrides and do not require a deadline', async () => {
  const page = t.page;
  await t.openRide('waypoints/stages.gpx');
  await t.showMapDialog(page);
  const pin = (name: string) =>
    page.locator('#route-preview').getByRole('button', { name, exact: true });
  await expect(pin('Water, ends a stage')).toHaveText('1');
  await expect(pin('Checkpoint')).toHaveText('2');
  await expect(pin('Checkpoint, ends none')).toHaveText('');
  await expect(pin('Water')).toHaveText('');
  await expect(pin('Hotel')).toHaveText('3');
  await expect(page.locator('.map-cutoff')).toHaveCount(0);
});

async function mockAppleMaps() {
  await t.publish('apple');
  // A controlling service worker bypasses WebKit's request interception on reload.
  await t.page.addInitScript(() =>
    Object.defineProperty(navigator, 'serviceWorker', { value: undefined })
  );
  // Exercise the real loader and UI without an Apple account or remote requests.
  const sdk = `
            const script = document.currentScript;
            window.mapkit = Object.assign(new EventTarget(), {
              token: script.dataset.token,
              Coordinate: class { constructor(lat, lon) { this.lat = lat; this.lon = lon; } },
              Style: class { constructor(options) { Object.assign(this, options); } },
              Padding: class {
                constructor(top = 0, right = 0, bottom = 0, left = 0) {
                  Object.assign(this, {top, right, bottom, left});
                }
              },
              PolylineOverlay: class {
                constructor(path, {style}) { Object.assign(this, {path, style}); }
              },
              Annotation: class extends EventTarget {
                #selected = false;
                #selecting = false;
                get selected() { return this.#selected; }
                set selected(value) {
                  // MapKit ignores selection changes inside a select handler.
                  if (!this.#selecting) this.#selected = value;
                }
                tap() {
                  if (this.selected) return;
                  this.selected = true;
                  this.#selecting = true;
                  this.dispatchEvent(new Event('select'));
                  this.#selecting = false;
                }
                constructor(location, factory, options) {
                  super();
                  Object.assign(this, options, {coordinate: location, node: factory()});
                }
              },
              Map: class {
                constructor(element, options) {
                  window.testMap = this;
                  this.options = options;
                  this.colorScheme = options.colorScheme;
                  this.mapType = 'standard';
                  // MapKit adjusts the camera when it sees the new width.
                  // Its observer can run after the app's resize observer.
                  queueMicrotask(() => {
                    let width = element.clientWidth;
                    this.observer = new ResizeObserver(() => {
                      if (element.clientWidth > width && width > 0) {
                        this.cameraDistance *= element.clientWidth / width;
                      }
                      width = element.clientWidth;
                    });
                    this.observer.observe(element);
                  });
                }
                addOverlays(lines) { this.lines = lines; }
                pins = [];
                addAnnotations(pins) { this.pins.push(...pins); }
                removeAnnotations(pins) { this.pins = this.pins.filter(p => !pins.includes(p)); }
                showItems(items, { padding }) {
                  this.count = items.length;
                  this.routePadding = padding;
                  this.center = {lat: 54.2, lon: 13.09};
                  this.cameraDistance = 25000;
                }
                destroy() { this.observer.disconnect(); this.destroyed = true; }
              }
            });
            window[script.dataset.callback]();
        `;
  await t.context.route('https://cdn.apple-mapkit.com/**', (route) =>
    route.fulfill({ contentType: 'text/javascript', body: sdk })
  );
}

async function enableMaps(enabled = true) {
  const page = t.page;
  await page.getByRole('button', { name: 'Settings' }).click();
  const toggle = page.getByRole('switch', { name: 'Apple Maps' });
  await toggle.setChecked(enabled);
  await page.getByRole('button', { name: 'Close settings' }).click();
}

test('no external requests before consent or on the dashboard, even with a saved preference', async () => {
  await mockAppleMaps();
  const page = t.page;
  const requests: string[] = [];
  t.context.on('request', (req) => {
    const url = new URL(req.url());
    if (url.protocol.startsWith('http') && url.origin !== t.origin)
      requests.push(url.origin + url.pathname);
  });
  await t.openRide('waypoints/side-panel.gpx');
  await t.showMapDialog(page);
  await page.evaluate(() => window.dispatchEvent(new Event('online')));
  await page.getByRole('button', { name: 'Back to timeline' }).click();
  await expect(page.locator('#map-slot #route-preview')).toBeVisible();
  expect(requests).toEqual([]);
  await enableMaps();
  await page.reload();
  await t.expectRide(page, 'side-panel.gpx');
  await page.evaluate(() => window.dispatchEvent(new Event('online')));
  await expect(page.locator('#map-slot #route-preview')).toBeVisible();
  expect(requests).toEqual([]);
  await t.showMapDialog(page);
  await expect(page.locator('#apple-map')).toBeVisible();
  expect(requests).toEqual([
    'https://cdn.apple-mapkit.com/mk/6/mapkit.core.js'
  ]);
  await page.getByRole('button', { name: 'Back to timeline' }).click();
  await expect(page.locator('#map-slot #route-preview')).toBeVisible();
  await enableMaps(false);
  await page.reload();
  await t.expectRide(page, 'side-panel.gpx');
  await t.showMapDialog(page);
  await page.evaluate(() => window.dispatchEvent(new Event('online')));
  await expect(page.locator('#map-view #route-preview')).toBeVisible();
  expect(requests).toHaveLength(1);
});

test('revoking Apple Maps in another window restores the local map immediately', async () => {
  await mockAppleMaps();
  const page = t.page;
  await t.openRide('waypoints/side-panel.gpx');
  await enableMaps();
  await t.showMapDialog(page);
  await expect(page.locator('#apple-map')).toBeVisible();
  const other = await t.context.newPage();
  await other.goto(t.url);
  await other.getByRole('button', { name: 'Settings' }).click();
  const toggle = other.getByRole('switch', { name: 'Apple Maps' });
  await expect(toggle).toBeChecked();
  await toggle.uncheck();
  await expect(page.locator('#map-view #route-preview')).toBeVisible();
  expect(await page.evaluate('testMap.destroyed')).toBe(true);
  await page.evaluate(() => window.dispatchEvent(new Event('online')));
  await expect(page.locator('#apple-map')).toBeHidden();
});

test.each(['Apple Maps', 'the offline map'])(
  'tapping the same pin after closing details reopens it on %s',
  async (renderer) => {
    const page = t.page;
    const apple = renderer === 'Apple Maps';
    if (apple) await mockAppleMaps();
    await t.openRide('waypoints/side-panel.gpx');
    if (apple) await enableMaps();
    await t.showMapDialog(page);
    if (apple) await expect(page.locator('#apple-map')).toBeVisible();
    const spring = "testMap.pins.find(pin => pin.title === 'Spring')";
    if (apple) await expect.poll(() => page.evaluate(`!!${spring}`)).toBe(true);
    const detail = page.locator('#map-detail');
    for (const tap of [1, 2]) {
      if (apple) await page.evaluate(`${spring}.tap()`);
      else
        await page.getByRole('button', { name: 'Spring', exact: true }).tap();
      const title = detail.locator('#point-title');
      await expect(title, `Spring details on tap ${tap}`).toBeVisible();
      await expect(title).toHaveText('Spring');
      await detail.getByRole('button', { name: 'Close details' }).tap();
      await expect(detail).toHaveCount(0);
    }
  }
);

test('MapKit failures keep the route usable and a later connection restores Apple Maps', async () => {
  const page = t.page;
  await mockAppleMaps();
  await t.context.route(
    'https://cdn.apple-mapkit.com/**',
    (route) => route.abort(),
    { times: 1 }
  );
  // The warning rather than Playwright's requestfailed event: the app ignores
  // a new connection until its own handler has seen the script fail.
  const failed = page.waitForEvent('console', (message) =>
    message.text().includes('MapKit could not start')
  );
  await t.openRide('waypoints/side-panel.gpx');
  await enableMaps();
  await t.showMapDialog(page);
  await failed;
  const apple = page.locator('#apple-map');
  const spring = page.getByRole('button', { name: 'Spring', exact: true });
  await expect(spring).toBeVisible();
  await expect(apple).toBeHidden();
  await page.evaluate(() => window.dispatchEvent(new Event('online')));
  await expect(apple).toBeVisible();
  await page.evaluate("mapkit.dispatchEvent(new Event('error'))");
  await expect(apple).toBeHidden();
  await expect(page.locator('#zoom-in')).toBeVisible();
  await spring.tap();
  await expect(page.locator('#map-detail')).toContainText(
    'Tap behind the chapel'
  );
});

test('map loads apple on demand and falls back offline', async () => {
  await mockAppleMaps();
  await t.page.addInitScript(() => {
    Object.defineProperty(screen, 'height', { get: () => innerHeight + 160 });
  });

  const checkRoute = async (
    colour: string,
    top = 32,
    side = 32,
    bottom = 32
  ) => {
    const padding = await page.evaluate('testMap.routePadding');
    expect(padding).toEqual({
      top,
      right: side,
      bottom,
      left: side
    });
    expect(await page.evaluate('testMap.lines[0].style.strokeColor')).toBe(
      colour
    );
  };

  const page = t.page;
  await t.mockRideLocation();
  await page.goto(t.url);
  await expect(page.locator('script[data-token]')).toHaveCount(0);
  await t.openRide('waypoints/side-panel.gpx');
  await expect(page.locator('#map-slot #route-preview')).toBeVisible();
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.getByRole('radio', { name: 'Dark' }).check();
  await page.getByRole('switch', { name: 'Apple Maps' }).check();
  await page.keyboard.press('Escape');
  await page.locator('#map-slot').tap();
  await expect(page.locator('#map-view')).toBeHidden();
  await expect(page.locator('script[data-token]')).toHaveCount(0);
  await t.showMapDialog(page);
  await expect(page.locator('#apple-map')).toBeVisible();
  await expect(page.locator('#route-preview')).toBeHidden();
  expect(await page.evaluate('testMap.colorScheme')).toBe('dark');
  expect(await page.evaluate('mapkit.token')).toBe('test-token');
  expect(await page.evaluate('testMap.count')).toBe(8);
  await checkRoute('#0678f9', 118, 86, 86);
  expect(await page.evaluate('testMap.padding')).toEqual({
    top: 160,
    right: 0,
    bottom: 160,
    left: 0
  });
  // Let both resize observers and the follow-up frame finish before comparing.
  await page.evaluate(
    () =>
      new Promise<void>((resolve) =>
        requestAnimationFrame(() => requestAnimationFrame(() => resolve()))
      )
  );
  const firstZoom = await page.evaluate('testMap.cameraDistance');
  await page.locator('#fit-route').tap();
  expect(firstZoom).toBe(await page.evaluate('testMap.cameraDistance'));
  expect(await page.evaluate('testMap.options')).toMatchObject({
    showsMapTypeControl: false,
    showsZoomControl: false,
    showsUserLocationControl: false,
    showsCompass: 'hidden',
    showsScale: 'hidden'
  });
  const type = page.getByRole('combobox', { name: 'Map type' });
  const button = await boxOf(type);
  const back = await boxOf(
    page.getByRole('button', { name: 'Back to timeline' })
  );
  expect(button.x + button.width).toBe(back.x + back.width);
  expect(button.y + button.height).toBe(page.viewportSize()!.height - 14);
  expect(button.width).toBeGreaterThanOrEqual(44);
  expect(button.height).toBeGreaterThanOrEqual(44);
  await expect(type).toHaveValue('standard');
  for (const value of ['satellite', 'hybrid']) {
    await type.selectOption(value);
    expect(await page.evaluate('testMap.mapType')).toBe(value);
    expect(await page.evaluate('testMap.cameraDistance')).toBe(firstZoom);
  }
  expect(await page.evaluate('testMap.pins.length')).toBe(7);
  expect(
    await page.evaluate(
      "testMap.pins.find(p=>p.title === 'Start').node.textContent"
    )
  ).toBe('Start');
  expect(
    await page.evaluate(
      "testMap.pins.find(p=>p.title === 'Top').node.querySelector('.map-stage-number').textContent"
    )
  ).toBe('2');
  await page.evaluate('testMap.cameraDistance = 1200');
  await page.getByRole('button', { name: 'Back to timeline' }).tap();
  await expect(page.locator('#map-slot #route-preview')).toBeVisible();
  expect(await page.evaluate('testMap.destroyed')).toBe(true);
  await t.showMapDialog(page);
  await expect(page.locator('#apple-map')).toBeVisible();
  await expect(type).toHaveValue('hybrid');
  expect(await page.evaluate('testMap.pins.length')).toBe(7);
  await expect.poll(() => page.evaluate('testMap.cameraDistance')).toBe(1200);
  expect(await page.evaluate('testMap.lines[0].path.length')).toBe(151);
  expect(await page.evaluate('testMap.pins[0].title')).toBe('Spring');
  expect(
    await page.evaluate("testMap.pins[0].node.matches('.map-symbol')")
  ).toBeTruthy();
  await page.evaluate('sendFix(54.29, 13.09)');
  expect(await page.evaluate('testMap.pins.length')).toBe(8);
  expect(await page.evaluate('testMap.pins.at(-1).node.className')).toBe(
    'map-rider'
  );
  await page.evaluate('sendFix(54.292, 13.09)');
  expect(await page.evaluate('testMap.pins.at(-1).coordinate.lat')).toBe(
    54.292
  );
  // Wait for the first good fix on return, then let the rider pan freely.
  expect(await page.evaluate('testMap.center.lat')).toBe(54.29);
  await expect.poll(() => page.evaluate('testMap.cameraDistance')).toBe(1200);
  await page.locator('#map-locate').tap();
  expect(await page.evaluate('testMap.count')).toBe(9);
  await page.evaluate('testMap.cameraDistance = 650');
  await page.getByRole('button', { name: 'Back to timeline' }).tap();
  await expect(page.locator('#map-slot #route-preview')).toBeVisible();
  await page.evaluate('sendFix(54.295, 13.09)');
  await t.showMapDialog(page);
  await expect(page.locator('#apple-map')).toBeVisible();
  expect(await page.evaluate('testMap.center')).toEqual({
    lat: 54.295,
    lon: 13.09
  });
  await expect.poll(() => page.evaluate('testMap.cameraDistance')).toBe(650);
  await page.evaluate("testMap.pins.find(pin => pin.title === 'Spring').tap()");
  await expect(page.locator('#point-title')).toHaveText('Spring');
  await page.getByRole('button', { name: 'Close details' }).click();
  await expect(page.locator('#map-detail')).toHaveCount(0);
  await t.context.setOffline(true);
  await expect(page.locator('#apple-map')).toBeHidden();
  await expect(type).toBeHidden();
  await expect(page.locator('#zoom-in')).toBeVisible();
  expect(await page.evaluate('testMap.destroyed')).toBeTruthy();
  await expect(page.locator('#route-preview .map-rider')).toBeVisible();
  await page.getByRole('button', { name: 'Spring', exact: true }).click();
  await expect(page.locator('#map-detail')).toContainText(
    'Tap behind the chapel'
  );
});

test('map flags keep their category colours on opaque grey in both appearances', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 640 });
  await t.openRide('waypoints/all-kinds.gpx');
  await t.showMapDialog(page);
  for (const colorScheme of ['light', 'dark'] as const) {
    await page.emulateMedia({ colorScheme, reducedMotion: 'reduce' });
    for (const [label, colour] of [
      ['Water', 'rgb(0, 145, 255)'],
      ['Shelter', 'rgb(57, 206, 156)'],
      ['Turnaround', 'rgb(115, 157, 255)']
    ]) {
      const flag = page.locator(`.map-pin[aria-label="${label}"] .map-symbol`);
      await expect(flag).toBeVisible();
      await expect(flag).toHaveCSS('background-color', 'rgb(28, 28, 30)');
      await expect(flag).toHaveCSS('border-top-color', colour);
      await expect(flag.locator('.pin-dot')).toHaveCSS(
        'background-color',
        'rgba(0, 0, 0, 0)'
      );
      await expect(flag.locator('svg')).toHaveCSS('fill', colour);
    }
  }
});

test('map glyphs are optically centred inside fixed 24 px markers', async () => {
  await t.openRide('waypoints/all-kinds.gpx');
  await t.showMapDialog(t.page);
  const shapes = await t.page
    .locator('.map-pin:not(.start-pin)')
    .evaluateAll((pins) =>
      Object.fromEntries(
        pins.map((pin) => {
          const disc = pin.querySelector('.pin-dot')!.getBoundingClientRect();
          const svg = pin.querySelector('svg')!.getBoundingClientRect();
          return [
            pin.getAttribute('aria-label'),
            [
              disc.width,
              disc.height,
              svg.width,
              svg.height,
              svg.x + svg.width / 2 - disc.x - disc.width / 2,
              svg.y + svg.height / 2 - disc.y - disc.height / 2
            ]
          ];
        })
      )
    );
  const standard = [24, 24, 17, 17, 0, 0];
  expect(shapes).toEqual({
    Food: standard,
    Water: standard,
    Camping: standard,
    Parking: standard,
    Ferry: standard,
    Transport: standard,
    Other: standard,
    Turnaround: standard,
    Shelter: [24, 24, 16, 16, -1, 0],
    Fuel: [24, 24, 17, 17, 1, 0],
    Checkpoint: [24, 24, 15, 15, 1, 0],
    Lodging: [24, 24, 15, 15, 0, 0],
    Shop: [24, 24, 16, 16, 0, 0],
    Toilet: [24, 24, 16, 16, 0, 0],
    Summit: [24, 24, 16, 16, 0, -1],
    Danger: [24, 24, 17, 17, 0, -1]
  });
});

test('timeline uses map motifs and keeps ride colours', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/all-kinds.gpx');
  await t.showMapDialog(page);
  const shapes = (els: Element[]) =>
    Object.fromEntries(
      els.map((el) => [
        el.getAttribute('aria-label'),
        el.querySelector('path')!.getAttribute('d')
      ])
    );
  const expected = await page
    .locator('.map-pin:not(.start-pin)')
    .evaluateAll(shapes);
  expect(Object.keys(expected).length).toBe(16);
  for (const [label, shape] of Object.entries(expected)) {
    const file = path.join(
      ROOT,
      'Shared/Icons/Waypoints',
      label.toLowerCase() + '.svg'
    );
    const svg = await readFile(file, 'utf8');
    expect(svg, label).toContain(`d="${shape}"`);
  }
  await page.getByRole('button', { name: 'Back to timeline' }).tap();
  await openTimelineWithoutTimes(page);
  const pins = page.locator('.waypoint:not(.endpoint) .waypoint-pin');
  expect(await pins.evaluateAll(shapes)).toEqual(expected);
  const warning = page.locator('.waypoint-pin[aria-label="Danger"]');
  const colour = (el: Element) => getComputedStyle(el).backgroundColor;
  const muted = await page
    .locator('.waypoint-pin[aria-label="Water"] span')
    .evaluate(colour);
  await expect(warning.locator('span')).toHaveCSS('background-color', muted);
  await page.evaluate('sendFix(54.27, 13.09)');
  await expect(page.locator('.target .waypoint-pin')).toHaveAccessibleName(
    'Danger'
  );
  await expect(warning.locator('span')).not.toHaveCSS(
    'background-color',
    muted
  );
  await expect(warning.locator('path')).toHaveAttribute(
    'd',
    expected['Danger']
  );
  await page.evaluate('sendFix(54.2732, 13.09)');
  await expect(warning).toHaveText('✓');
});

test('the first offline map view fits the route even when the rider is far away', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(53.0555, 9.5)');
  await t.showMapDialog(page);
  const line = page.locator('#route-preview polyline');
  const first = await boxOf(line);
  await page.locator('#fit-route').tap();
  expect(first).toEqual(await boxOf(line));
  await page.locator('#map-locate').tap();
  await expect(page.locator('.map-rider')).toBeInViewport();
  expect((await boxOf(line)).height).toBeLessThan(first.height);
});

test('map all kinds and live dot only on expanded map', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/all-kinds.gpx');
  await page.evaluate('sendFix(54.235, 13.09)');
  await expect(page.locator('#map-slot .map-rider')).toHaveCount(0);
  await t.showMapDialog(page);
  const icons = page.locator('.map-pin:not(.start-pin) .map-symbol path');
  await expect(icons).toHaveCount(16);
  expect(
    await icons.evaluateAll(
      (els: Element[]) => new Set(els.map((el) => el.getAttribute('d'))).size
    )
  ).toBe(16);
  const dot = page.locator('#route-preview .map-rider');
  await expect(dot).toBeInViewport();
  const top = (await boxOf(dot)).y;
  await page.evaluate('sendFix(54.25, 13.09)');
  expect((await boxOf(dot)).y).toBeLessThan(top);
  await page.evaluate('sendFix(54.25, 13.09, 120)');
  await expect(dot).toHaveCount(0);
  await expect(page.locator('#map-locate')).toBeHidden();
  await page.evaluate('sendFix(54.25, 13.5)');
  await page.locator('#map-locate').tap();
  await expect(dot).toBeInViewport();
  await page.getByRole('button', { name: 'Back to timeline' }).tap();
  await expect(dot).toHaveCount(0);
  await page.locator('#ride-points').tap();
  await expect(page.locator('#map-list .pin').first()).toHaveAccessibleName(
    'Finish'
  );
  await expect(page.locator('#map-list .map-symbol')).toHaveCount(0);
});

test.each([
  ['Android', 'Android', 'Linux armv8l', 5, false],
  ['Windows', 'Windows NT 10.0', 'Win32', 0, false],
  ['Mac Safari', 'Macintosh Safari', 'MacIntel', 0, true],
  ['Mac Chrome', 'Macintosh Chrome Safari', 'MacIntel', 0, true],
  ['iPad in desktop mode', 'Macintosh', 'MacIntel', 5, true],
  ['iPhone', 'iPhone CriOS', 'iPhone', 5, true]
] as const)(
  'waypoint map links on %s',
  async (_, userAgent, platform, maxTouchPoints, apple) => {
    const page = t.page;
    await page.addInitScript(
      (values) => {
        for (const [key, value] of Object.entries(values))
          Object.defineProperty(navigator, key, { value });
      },
      { userAgent, platform, maxTouchPoints }
    );
    await t.openRide('waypoints/side-panel.gpx');
    await page.locator('#ride-points').tap();
    await page
      .locator('#map-list')
      .getByRole('button', { name: 'Spring', exact: true })
      .tap();
    await page.getByRole('button', { name: 'Open in Maps' }).tap();
    const menu = page.locator('#map-options');
    await expect(
      menu.getByRole('link', { name: 'Google Maps' })
    ).toHaveAttribute(
      'href',
      'https://www.google.com/maps/search/?api=1&query=54.284%2C13.09'
    );
    const appleLink = menu.getByRole('link', { name: 'Apple Maps' });
    if (apple)
      await expect(appleLink).toHaveAttribute(
        'href',
        'https://maps.apple.com/?ll=54.284%2C13.09&q=Spring'
      );
    else await expect(appleLink).toHaveCount(0);
  }
);

test('map waypoint metadata and hidden points', async () => {
  const page = t.page;
  await t.openRide('waypoints/side-panel.gpx');
  await t.showMapDialog(page);
  const view = page.getByRole('dialog', { name: 'Route map' });
  await expect(view).toBeVisible();
  await expect(view.locator('.map-pin')).toHaveCount(7);
  await expect(view.getByRole('button', { name: 'Hidden spring' })).toHaveCount(
    0
  );
  await view.getByRole('button', { name: 'Spring', exact: true }).click();
  const detail = page.getByRole('dialog', { name: 'Spring', exact: true });
  for (const text of [
    'Water · 1.5 km from start',
    'Tap behind the chapel',
    '10 min'
  ]) {
    await expect(detail).toContainText(text);
  }
  await expect(detail.locator('dt')).toHaveText(['Planned arrival']);
  await expect(detail.locator('.interval')).toHaveCount(0);
  await expect(detail.locator('.leave')).toContainText('Planned Departure:');
  await expect(detail.locator('.leave')).toHaveCSS('text-align', 'center');
  // The striped field shares the text column and sits just below the timing rows.
  const note = detail.locator('#point-note');
  const field = detail.locator('.break-row');
  await expect(note).toHaveCSS('font-size', '24px');
  await expect(field).toHaveCSS(
    'background-image',
    /repeating-linear-gradient/
  );
  await expect(detail).toHaveCSS('transform', 'none');
  const column = await boxOf(note);
  const timings = await boxOf(detail.locator('#point-data'));
  const stripe = await boxOf(field);
  expect(stripe.x).toBe(column.x);
  expect(stripe.width).toBe(column.width);
  expect(stripe.height).toBe(54);
  expect(stripe.y - timings.y - timings.height).toBeCloseTo(12, 0);
  await expect(
    detail.getByRole('button', { name: 'Close details' }).locator('svg')
  ).toBeVisible();
  await detail.getByRole('button', { name: 'Open in Maps' }).tap();
  await expect(page.locator('#map-options')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(detail).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(view).toBeVisible();
  await view.getByRole('button', { name: 'Top', exact: true }).click();
  const top = page.getByRole('dialog', { name: 'Top', exact: true });
  for (const text of [
    'Checkpoint',
    'Cut-off',
    '06:10',
    'Late',
    'Planned arrival'
  ]) {
    await expect(top).toContainText(text);
  }
  await page.keyboard.press('Escape');
  await view.getByRole('button', { name: 'Farm shop', exact: true }).click();
  const shop = page.getByRole('dialog', { name: 'Farm shop', exact: true });
  await expect(shop).toContainText('Off track');
  await expect(shop).not.toContainText('Planned arrival');
  await page.keyboard.press('Escape');
  await page.getByRole('button', { name: 'Back to timeline' }).click();
  await expect(view).toBeHidden();
  await t.expectRide(page, 'side-panel.gpx');
});

test('waypoint details put the margin between arrival and cut-off across midnight', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#ride-points').tap();
  const list = page.locator('#map-list');
  const data = page.locator('#point-data');
  for (const [name, arrival, margin, cutoff, day] of [
    ['CP1 easy', '18:15', '1 h 45 min', '20:00', 'Today'],
    ['Finish', '23:07', '1 h 23 min', '00:30', 'Tomorrow']
  ]) {
    await list.getByRole('button', { name, exact: true }).tap();
    await expect(data.locator('dt')).toHaveText([
      'Planned arrival',
      'Margin',
      'Cut-off'
    ]);
    await expect(data.locator('dd b')).toHaveText([arrival, margin, cutoff]);
    await expect(data.locator('.day')).toHaveText(['Today', day]);
    await expect(page.locator('#map-detail')).toHaveCSS('transform', 'none');
    for (const width of [402, 320]) {
      await page.setViewportSize({ width, height: 720 });
      await page.emulateMedia({
        colorScheme: width === 402 ? 'dark' : 'light'
      });
      const [left, middle, right] = await Promise.all(
        (await data.locator('dd b').all()).map(boxOf)
      );
      expect(left.x + left.width).toBeLessThan(middle.x);
      expect(middle.x + middle.width).toBeLessThan(right.x);
      expectClose(middle.x + middle.width / 2, width / 2, { delta: 2 });
      expectClose(left.y, right.y, { delta: 1 });
    }
    await page.keyboard.press('Escape');
  }
});

test('start details show the plan to the finish with whatever the file supplies', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T14:30:00Z');
  await page.goto(t.url);
  const fixture = (name: string) =>
    readFile(path.join(FIXTURES, name + '.gpx'), 'utf8');
  // 3 km at 5 km/h take 36 minutes. Add 6 min/h and stops of 15 and 5 minutes.
  const hike = await fixture('timing/hiking-midnight');
  const flat = await fixture('tracks/no-elevation');
  const finishCutoff = ' cutoff="2027-07-24T01:10:00+02:00"';
  const start = '2027-07-23T23:40:00+02:00';
  const plan = [
    ['Start', '23:40 Today'],
    ['Planned time', '1 h'],
    ['Arrival', '00:40 Tomorrow'],
    ['Distance', '3.0 km'],
    ['Ascent', '0 m']
  ];
  const cases = {
    'plan.gpx': [hike, [...plan, ['Finish cut-off', 'Tomorrow 01:10']]],
    'no-cutoff.gpx': [hike.replace(finishCutoff, ''), plan],
    'no-start.gpx': [
      hike.replace(` start="${start}"`, ''),
      [
        ['Time to finish', '1 h'],
        ['Distance', '3.0 km'],
        ['Ascent', '0 m'],
        ['Finish cut-off', 'Tomorrow 01:10']
      ]
    ],
    'no-average.gpx': [
      flat.replace(
        '</metadata>',
        `<extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="${start}"/></extensions></metadata>`
      ),
      [
        ['Start', 'Today 23:40'],
        ['Distance', '10.0 km']
      ]
    ],
    // 5 km at 7 %, down the same road and up again.
    'track-only.gpx': [
      await fixture('tracks/same-climb-twice'),
      [
        ['Distance', '15.0 km'],
        ['Ascent', '700 m']
      ]
    ],
    // The cut-off belongs to the last waypoint, not to the route.
    'waypoint-cutoff.gpx': [
      await fixture('waypoints/evening-ride'),
      [
        ['Start', '17:00 Today'],
        ['Planned time', '6 h 7 min'],
        ['Arrival', '23:07 Today'],
        ['Distance', '140.1 km'],
        ['Ascent', '1,491 m'],
        ['Finish cut-off', 'Tomorrow 00:30']
      ]
    ]
  } as const;
  const data = page.locator('#point-data');
  for (const [name, [gpx, rows]] of Object.entries(cases)) {
    await page.setInputFiles('#file', {
      name,
      mimeType: 'application/gpx+xml',
      buffer: Buffer.from(gpx)
    });
    await t.expectRide(page, name);
    // The waypoint list needs waypoints. The map has a start pin for any track.
    await t.showMapDialog(page);
    await page
      .locator('#map-view')
      .getByRole('button', { name: 'Start', exact: true })
      .tap();
    await expect(page.locator('#point-kind'), name).toHaveText('Start');
    await expect(data.locator('dt'), name).toHaveText(rows.map(([key]) => key));
    await expect(data.locator('dd'), name).toHaveText(
      rows.map(([, value]) => value)
    );
    await expect(data.locator('.interval'), name).toHaveCount(
      rows.some(([key]) => key === 'Planned time') ? 1 : 0
    );
    if (name !== 'waypoint-cutoff.gpx') {
      await page.keyboard.press('Escape');
      await page.keyboard.press('Escape');
      await expect(page.locator('#dashboard')).toBeVisible();
    }
  }
  for (const width of [402, 320]) {
    await page.setViewportSize({ width, height: 720 });
    const [left, middle, right] = await Promise.all(
      (await data.locator('.interval b').all()).map(boxOf)
    );
    expect(left.x + left.width).toBeLessThan(middle.x);
    expect(middle.x + middle.width).toBeLessThan(right.x);
    expectClose(middle.x + middle.width / 2, width / 2, { delta: 2 });
  }
});

test('start details keep the plan while the rider moves on', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T22:10:00Z');
  await t.mockRideLocation();
  await t.openRide('timing/hiking-midnight.gpx');
  await page.evaluate('sendFix(54.2975, 13.09)');
  await page.locator('#ride-points').tap();
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'Start', exact: true })
    .tap();
  await expect(page.locator('#point-kind')).toHaveText('Start · 1.0 km ago');
  await expect(page.locator('#point-data .interval b')).toHaveText([
    '23:40',
    '1 h',
    '00:40'
  ]);
});

test('waypoint cut-offs use the ride day across midnight in the start offset', async () => {
  const page = t.page;
  await t.openRide('waypoints/side-panel.gpx');
  await page.locator('#ride-points').tap();
  const top = page
    .locator('#map-list')
    .getByRole('button', { name: 'Top', exact: true });
  const cutoff = page
    .locator('#point-data div')
    .filter({ hasText: 'Cut-off' })
    .locator('dd');
  // The ride uses UTC+02:00. Its midnight falls at 22:00 UTC.
  for (const [now, text] of [
    ['2027-07-21T21:59:00Z', '23 Jul'],
    ['2027-07-22T21:59:59Z', 'Tomorrow'],
    ['2027-07-22T22:00:00Z', 'Today'],
    ['2027-07-23T22:00:00Z', '23 Jul']
  ] as const) {
    await page.clock.setFixedTime(now);
    await top.click();
    await expect(cutoff.locator('b')).toHaveText('06:10');
    await expect(cutoff.locator('.day')).toHaveText(text);
    await expect(page.locator('#point-data .late dt')).toHaveText('Late');
    await page.keyboard.press('Escape');
  }
});

test('waypoint heading follows progress without repeating the distance below', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  // The rider arrow covers the pin at the waypoint. The list stays accessible.
  await page.locator('#ride-points').tap();
  for (const [lat, text] of [
    [52.6415, 'in 26.0 km'],
    [52.8755, 'Reached'],
    [52.8845, '1.0 km ago']
  ] as const) {
    await page.evaluate((lat) => sendFix(lat, 13.09), lat);
    await page
      .locator('#map-list')
      .getByRole('button', { name: 'CP1 easy', exact: true })
      .click();
    await expect(page.locator('#point-kind')).toHaveText(
      'Checkpoint · ' + text
    );
    await expect(page.locator('#point-data')).not.toContainText('Along route');
    await page.keyboard.press('Escape');
  }
});

test('map offline segments zoom and overlaps', async () => {
  const page = await t.openControlledPage();
  await t.context.setOffline(true);
  await t.openRide('tracks/two-segments-apart.gpx');
  await t.showMapDialog(page);
  const view = page.getByRole('dialog', { name: 'Route map' });
  await expect(view.locator('polyline')).toHaveCount(2);
  await expect(view.locator('.map-pin')).toHaveCount(1);
  await expect(view.locator('.start-pin')).toHaveText('Start');
  await page.getByRole('button', { name: 'Zoom in' }).click();
  expect(
    await page
      .locator('#route-preview')
      .evaluate((el: HTMLElement) => el.scrollWidth > el.clientWidth)
  ).toBeTruthy();
  await page.getByRole('button', { name: 'Fit route' }).click();
  expect(
    await page
      .locator('#route-preview')
      .evaluate((el: HTMLElement) => el.scrollWidth === el.clientWidth)
  ).toBeTruthy();
  await page.keyboard.press('Escape');
  await t.openRide('waypoints/overlapping.gpx');
  await page.locator('#ride-points').click();
  const listing = page.getByRole('dialog', { name: 'Waypoints' });
  await expect(listing.locator('#map-list button')).toHaveCount(14);
  await expect(listing.locator('#map-list .pair').first()).toHaveText(
    '10.0 km'
  );
  await page.setViewportSize({ width: 320, height: 540 });
  await expect(
    listing.getByRole('button', { name: 'Start', exact: true })
  ).not.toBeInViewport();
  await listing
    .getByRole('button', { name: 'Same spot 1', exact: true })
    .click();
  await expect(page.locator('#point-title')).toHaveText('Same spot 1');
  expect(await listing.evaluate((el) => el.scrollTop)).toBeGreaterThan(0);
  await expect(page.locator('#map-detail')).toBeVisible();
});

test('map names render as text', async () => {
  await t.openRide('waypoints/names.gpx');
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.locator('#ride-points').click();
  await page
    .locator('#map-list')
    .getByRole('button', { name: /Bakery/ })
    .click();
  await expect(page.locator('#map-detail')).toContainText(
    'Bakery <Müller> & Sons "on the corner"'
  );
  await page.keyboard.press('Escape');
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'x'.repeat(300) })
    .click();
  await expect(page.locator('#map-detail')).toContainText('x'.repeat(300));
  expect(
    await page
      .locator('#map-detail')
      .evaluate((el: HTMLElement) => el.scrollWidth <= el.clientWidth)
  ).toBeTruthy();
});
