// The dashboard of the Companion in WebKit: the ride it shows, the timeline,
// the location banner, and how the page fits a phone-sized screen.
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
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

/** The box of an element the tests measure; each one is on the page when it is asked for. */
async function boxOf(locator: Locator) {
  return (await locator.boundingBox())!;
}

test.each([
  ['waypoints/side-panel.gpx', 'Ride'],
  ['files/settings-hiking.gpx', 'Hike'],
  ['files/settings-running.gpx', 'Run']
])(
  'dashboard activity for %s is %s beside the planned start',
  async (file, activity) => {
    const page = t.page;
    await page.setViewportSize({ width: 430, height: 834 });
    await t.openRide(file);
    const label = page.locator('#ride-activity');
    await expect(label).toBeVisible();
    await expect(label).toHaveText(activity);
    await expect(label.locator('svg[aria-hidden="true"]')).toBeVisible();
    const start = page.locator('#ride-date');
    await expect(start).toBeVisible();
    // The comma is optional: WebKit on Linux formats en-GB dates without it.
    await expect(start).toHaveText(/^Fri,? 23 July 2027 · 06:00$/);
    await page.setViewportSize({ width: 320, height: 640 });
    await expect(start).toHaveText(/^Fri,? 23 Jul 2027 · 06:00$/);
    await expect(label).toBeInViewport({ ratio: 1 });
    await expect(start).toBeInViewport({ ratio: 1 });
  }
);

test('dashboard activity follows replacement files without a planned start', async () => {
  const page = t.page;
  const label = page.locator('#ride-activity');
  for (const [file, activity] of [
    ['timing/running-grades.gpx', 'Run'],
    ['timing/hiking-grades.gpx', 'Hike'],
    ['tracks/no-elevation.gpx', 'Ride']
  ]) {
    await t.openRide(file);
    await expect(label).toBeVisible();
    await expect(label).toHaveText(activity);
    await expect(page.locator('#ride-date')).toBeHidden();
  }
});

test('dashboard focuses on the active ride', async () => {
  const page = t.page;
  await t.openRide('waypoints/side-panel.gpx');
  await expect(page.getByRole('button', { name: 'Open GPX' })).toHaveCount(0);
  await expect(page.getByRole('heading', { name: 'Side panel' })).toBeVisible();
  await expect(page.locator('#distance')).toHaveText('15.0 km');
  await expect(page.locator('#ascent')).toHaveText('700 m');
  await expect(page.locator('#profile')).toBeVisible();
  await expect(page.locator('#map-slot .map-pin:visible')).toHaveCount(0);
  await expect(page.getByRole('heading', { name: 'GPX Loaded' })).toBeVisible();
  await expect(page.locator('#map-slot :is(button, a):visible')).toHaveCount(0);
  await page.getByRole('button', { name: '6 Waypoints' }).click();
  await expect(page.locator('#map-list ol .name')).toHaveText([
    'Finish',
    'Top',
    'Pass',
    'Old oak',
    'Bench',
    'Spring',
    'Start'
  ]);
  await expect(page.locator('#map-list ul .name')).toHaveText(['Farm shop']);
  await expect(page.locator('#map-list .planned .name')).toHaveText('Spring');
  await expect(page.locator('#map-list .break-total b')).toHaveText('10 min');
  await expect(page.locator('#map-list button')).toHaveCount(8);
  await page.getByRole('button', { name: 'Spring', exact: true }).click();
  await expect(page.locator('#point-note')).toHaveText('Tap behind the chapel');
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  await page.getByRole('button', { name: 'Open timeline' }).click();
  const timeline = page.getByRole('dialog', { name: 'Timeline' });
  await expect(timeline.locator('.waypoint').first()).toContainText('Finish');
  await expect(timeline.locator('.waypoint').last()).toContainText('Start');
  await expect(timeline).toContainText('10 min');
  await expect(timeline).toContainText('06:10');
  await expect(timeline).not.toContainText('Hidden spring');
  await page.keyboard.press('Escape');
  const [picker] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.getByRole('button', { name: 'Replace GPX' }).click()
  ]);
  await picker.setFiles(path.join(FIXTURES, 'tracks/no-elevation.gpx'));
  await t.expectRide(page, 'no-elevation.gpx');
  await expect(page.locator('#ride-date')).toBeHidden();
  await expect(page.locator('#profile')).toBeHidden();
  await expect(page.locator('#ascent')).toHaveText('—');
  await expect(page.locator('#map-slot .map-pin')).toHaveCount(0);
  await expect(page.locator('#ride-points')).toBeDisabled();
  await page.reload();
  await expect(page.locator('#dashboard')).toBeVisible();
  await t.expectRide(page, 'no-elevation.gpx');
});

test('waypoint list keeps distances from the start independent of break edits', async () => {
  const page = t.page;
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#ride-points').tap();
  const list = page.locator('#map-list');
  await expect(list.locator('.name')).toHaveText([
    'Finish',
    'CP3 missed',
    'CP2 tight',
    'Water',
    'CP1 easy',
    'Start'
  ]);
  await expect(list.locator('.arrival .pair')).toHaveText([
    '140 km',
    '115 km',
    '85.1 km',
    '55.0 km',
    '30.0 km',
    '0 km'
  ]);
  await expect(list.locator('.deadline')).toHaveText([
    'Cut-off 00:30+1',
    'Cut-off 21:45',
    'Cut-off 20:50',
    'Cut-off 20:00'
  ]);
  await expect(list.locator('sup')).toHaveText('+1');
  await expect(
    list.locator('.break-more, .current, .deadline strong, .break-total')
  ).toHaveCount(0);
  await list.getByRole('button', { name: 'CP1 easy' }).tap();
  await page.locator('#map-detail .break-field').tap();
  await page.locator('#break-editor .action button').tap();
  await page.keyboard.press('Escape');
  await expect(list.locator('ol > li')).toHaveCount(6);
  await expect(list.locator('.planned .name')).toHaveText('CP1 easy');
  await expect(list.locator('.break-total b')).toHaveText('30 min');
  for (const width of [402, 320, 1024]) {
    await page.setViewportSize({ width, height: Math.max(740, width + 40) });
    const edges = await list
      .locator('.proposed, .break-total b')
      .evaluateAll((elements) =>
        elements.map((el) => el.getBoundingClientRect().right)
      );
    expect(Math.max(...edges) - Math.min(...edges)).toBeLessThan(1);
  }
  await expect(list.locator('.arrival .pair')).toHaveText([
    '140 km',
    '115 km',
    '85.1 km',
    '55.0 km',
    '30.0 km',
    '0 km'
  ]);
});

test('compact touch targets leave room to scroll', async () => {
  const page = t.page;
  await t.openRide('waypoints/side-panel.gpx');
  await page.locator('#map-slot').tap();
  await expect(page.locator('#map-view')).toBeHidden();
  const label = await boxOf(page.getByRole('heading', { name: 'GPX Loaded' }));
  await page.touchscreen.tap(
    label.x + label.width / 2,
    label.y + label.height / 2
  );
  await expect(page.locator('#map-view')).toBeHidden();
  for (const selector of ['#ride-points', '#timeline']) {
    await page.locator(selector).tap();
    const listing = page.locator(
      selector === '#ride-points' ? '#map-list' : '#timeline-track'
    );
    await listing.getByText('Spring', { exact: true }).tap();
    await expect(page.locator('#map-detail')).toBeHidden();
    await listing.getByRole('button', { name: 'Spring', exact: true }).tap();
    await expect(page.locator('#point-title')).toHaveText('Spring');
    await page.getByRole('button', { name: 'Close details' }).tap();
    if (selector === '#timeline')
      await page.getByRole('button', { name: 'More', exact: true }).tap();
    const close =
      selector === '#ride-points' ? 'Close list' : 'Back to dashboard';
    await page.getByRole('button', { name: close }).tap();
  }
});

test('timeline location banner tracks permission and accuracy', async () => {
  const page = t.page;
  await page.addInitScript(`{
            window.permission = {state: 'prompt'};
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => permission}});
            Object.defineProperty(navigator, 'geolocation', {value: {
              watchPosition(ok, fail) {
                window.fix = accuracy => ok({ timestamp: Date.now(),
                  coords: {latitude: 53.0555, longitude: 13.09, accuracy} });
                window.fail = code => fail({code});
                return 1;
              },
              clearWatch() {}
            }});
        }`);
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.locator('#settings').tap();
  await page.locator('#location').tap();
  await page.getByRole('button', { name: 'Stop live location' }).tap();
  await page.locator('#timeline').tap();
  const banner = page.locator('#gps-notice');
  await expect(banner).toContainText('Location disabled', { timeout: 1200 });
  await expect(page.locator('#here')).not.toContainText('location');
  const action = banner.locator('button');
  expect((await boxOf(action)).height).toBeGreaterThanOrEqual(44);
  const y = (await boxOf(banner)).y;
  await page.evaluate(() => window.scrollTo(0, 0));
  expect((await boxOf(banner)).y).toBe(y);
  await action.tap();
  await expect(banner).toContainText('Finding location');
  await page.evaluate('fix(120)');
  await expect(banner).toContainText('±120 m');
  await expect(
    page.getByRole('navigation', { name: 'Timeline actions' })
  ).not.toContainText('120 m');
  await page.evaluate('fix(5.8)');
  await expect(banner).toBeHidden();
  await expect(
    page.getByRole('navigation', { name: 'Timeline actions' })
  ).not.toContainText('6 m');
  await page.setViewportSize({ width: 320, height: 568 });
  await page.evaluate('fail(2)');
  await expect(banner).toContainText('GPS unavailable');
  const more = await boxOf(
    page.getByRole('button', { name: 'More', exact: true })
  );
  const notice = await boxOf(banner);
  expect(more.y).toBeGreaterThanOrEqual(notice.y + notice.height);
  await page.evaluate('fail(3)');
  await expect(banner).toContainText('No GPS signal');
  await page.evaluate('fail(1)');
  await expect(banner).toContainText('Location blocked');
  await page.evaluate("window.dispatchEvent(new Event('pageshow'))");
  await expect(banner).toContainText('Location blocked', { timeout: 1000 });
  await action.tap();
  await expect(page.locator('#access')).toBeVisible();
  await expect(page.locator('#access')).not.toContainText(
    'How live location works'
  );
  await page.evaluate("permission.state = 'granted'; permission.onchange()");
  await page.getByRole('button', { name: 'Close location' }).tap();
  await page.evaluate('fix(5)');
  await expect(banner).toBeHidden();
});

test('insecure preview avoids misleading permission prompt', async () => {
  const page = t.page;
  await page.addInitScript(`{
            Object.defineProperty(window, 'isSecureContext', {value: false});
            Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'denied'})}});
        }`);
  await t.openRide('tracks/line-10km.gpx');
  await openTimelineWithoutTimes(page);
  const banner = page.locator('#gps-notice');
  await expect(banner).toContainText('HTTPS', { timeout: 1200 });
  await expect(banner).not.toContainText('blocked');
  await expect(banner.locator('button')).toBeHidden();
});

test('only the dashboard background extends behind the browser bars', async () => {
  const page = t.page;
  await page.addInitScript(() => {
    Object.defineProperty(screen, 'height', { get: () => innerHeight + 160 });
  });
  await page.goto(t.url);
  for (const loaded of [false, true]) {
    if (loaded) await t.openRide('waypoints/evening-ride.gpx');
    const main = await boxOf(page.locator('main'));
    expect(main.y).toBeLessThanOrEqual(-62);
    expect(main.y + main.height).toBeGreaterThanOrEqual(844 + 98);
    for (const selector of [
      '#settings',
      loaded ? '#timeline' : '#open',
      '#release'
    ]) {
      const box = await boxOf(page.locator(selector));
      expect(box.y, selector).toBeGreaterThanOrEqual(0);
      expect(box.y + box.height, selector).toBeLessThanOrEqual(844);
    }
  }
});

test('Privacy opens the policy separately before and after a ride is loaded', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 480 });
  await page.goto(t.url);
  const privacy = page.getByRole('link', { name: 'Privacy', exact: true });
  for (const loaded of [false, true]) {
    if (loaded) await t.openRide('waypoints/side-panel.gpx');
    await expect(privacy).toBeVisible({ timeout: 1500 });
    await expect(privacy).toBeInViewport({ ratio: 1 });
    await expect(privacy).toHaveAttribute(
      'href',
      'https://gpeeks.app/go/privacy'
    );
    await expect(privacy).toHaveAttribute('target', '_blank');
    expect((await boxOf(privacy)).height).toBeGreaterThanOrEqual(44);
  }
});

test('dashboard status stays at bottom with and without a ride', async () => {
  const page = t.page;
  await page.goto(t.url);
  for (const loaded of [false, true]) {
    if (loaded) {
      await t.openRide('waypoints/side-panel.gpx');
      const label = page.getByRole('heading', { name: 'GPX Loaded' });
      await expect(label).toHaveText('GPX Loaded');
      await expect(label.locator('svg')).toBeVisible();
    }
    for (const [width, height] of [
      [390, 844],
      [430, 932],
      [320, 480]
    ]) {
      await page.setViewportSize({ width, height });
      const release = await boxOf(page.locator('#release'));
      expectClose(release.y + release.height, height - 8, { delta: 1 });
      await page
        .locator('.home-scroll')
        .evaluate((el: HTMLElement) => (el.scrollTop = el.scrollHeight));
      expect(await boxOf(page.locator('#release'))).toEqual(release);
      const last = await boxOf(page.locator(loaded ? '#replace' : '#location'));
      expect(last.y + last.height).toBeLessThanOrEqual(release.y + 1);
    }
  }
});

test('dashboard insets the loaded ride and aligns its badge with the map corner', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 660 });
  await t.openRide('waypoints/evening-ride.gpx');
  const header = await boxOf(page.locator('.home-header'));
  const map = await boxOf(page.locator('#map-slot'));
  const card = await boxOf(page.locator('.ride-info'));
  const label = page.getByRole('heading', { name: 'GPX Loaded' });
  const badge = await boxOf(label);
  expectClose(map.x, 40, { delta: 1 });
  expectClose(map.width, 322, { delta: 1 });
  expectClose(map.y - header.y - header.height, 32, { delta: 1 });
  expect(card.x).toBe(map.x);
  expect(card.width).toBe(map.width);
  expectClose(badge.x - map.x + badge.height / 2, 29, { delta: 1 });
  expectClose(badge.y - map.y + badge.height / 2, 29, { delta: 1 });
});

test('dashboard fits with browser bars and a two line title', async () => {
  const page = await t.openControlledPage();
  await page.setViewportSize({ width: 393, height: 650 });
  const data = await readFile(path.join(FIXTURES, 'waypoints/side-panel.gpx'));
  const title = '2026 UNBOUND Gravel 350 Mile';
  await page.setInputFiles('#file', {
    name: 'event.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(
      data.toString('latin1').replaceAll('Side panel', title),
      'latin1'
    )
  });
  await expect(page.locator('#ride-title')).toHaveText(title);
  await expect(page.locator('#storage')).toBeVisible();
  for (const [width, height, top, bottom] of [
    [393, 650, 0, 0],
    [390, 664, 0, 34],
    [430, 746, 0, 0],
    [393, 852, 59, 34],
    [375, 554, 0, 0],
    [320, 500, 0, 0]
  ]) {
    // subTest(width=..., height=...): the size is the message of each check
    const where = `width=${width} height=${height}`;
    await page.setViewportSize({ width, height });
    const main = page.locator('main');
    await main.evaluate(
      (el: HTMLElement, [top, bottom]: number[]) => {
        el.style.paddingBlock = top + 'px ' + bottom + 'px';
      },
      [top, bottom]
    );
    await expect(page.locator('#replace'), where).toBeInViewport({ ratio: 1 });
    expect(
      await main.evaluate(
        (el: HTMLElement) => el.scrollHeight <= el.clientHeight
      ),
      where
    ).toBeTruthy();
    const release = await boxOf(page.locator('#release'));
    expectClose(release.y + release.height, height - bottom - 8, { delta: 1 });
    const logo = await boxOf(page.locator('.home-header img'));
    const preview = await boxOf(page.locator('#map-slot'));
    expect(preview.y - logo.y - logo.height, where).toBeGreaterThanOrEqual(18);
    expect(preview.height, where).toBeLessThanOrEqual(preview.width * 0.43);
    const route = await boxOf(page.locator('#map-slot polyline'));
    const above = route.y - preview.y;
    const below = preview.height - route.height - above;
    expect(Math.min(above, below), where).toBeGreaterThanOrEqual(18);
    expectClose(above, below, { delta: 2 });
    const card = await boxOf(page.locator('.ride-info'));
    const gap =
      (await boxOf(page.locator('#replace'))).y - card.y - card.height;
    expect(gap, where).toBeGreaterThanOrEqual(15);
    for (const selector of [
      '#settings',
      '#ride-points',
      '#timeline',
      '#replace',
      '#reload'
    ]) {
      const rect = await boxOf(page.locator(selector));
      expect(rect.width, where).toBeGreaterThanOrEqual(44);
      expect(rect.width, where).toBeLessThanOrEqual(220);
      expect(rect.y, where).toBeGreaterThanOrEqual(top);
      expect(rect.height, where).toBeGreaterThanOrEqual(44);
      expect(rect.y + rect.height, where).toBeLessThanOrEqual(height - bottom);
    }
    if (height - top - bottom >= 640) {
      await expect(page.locator('#profile'), where).toBeVisible();
    }
  }
});

test('dashboard fits long rides without wrapping units and restores the larger type', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 874 });
  await page.goto(t.url);
  for (const [km, climbs, text] of [
    [99.9, 1, '99.9 km'],
    [100.1, 1, '100 km'],
    [1000, 5, '1,000 km'],
    [12888, 55, '12,888 km'],
    [140.1, 1, '140 km']
  ] as const) {
    const points = Array.from({ length: 2 * climbs + 1 }, (_, i) => {
      const lon = ((km * i) / (2 * climbs * 6371)) * (180 / Math.PI);
      return `<trkpt lat="0" lon="${lon}"><ele>${i % 2 ? 2500 : 0}</ele></trkpt>`;
    });
    await page.setInputFiles('#file', {
      name: 'long.gpx',
      mimeType: 'application/gpx+xml',
      buffer: Buffer.from(
        `<gpx><wpt lat="0" lon="0"><name>Start</name></wpt><trk><trkseg>${points.join('')}</trkseg></trk></gpx>`
      )
    });
    await expect(page.locator('#distance')).toHaveText(text);
    await expect(page.locator('#ascent')).toHaveText(
      (climbs * 2500).toLocaleString('en-US') + ' m'
    );
    await expect
      .poll(() =>
        page.locator('.ride-stats').evaluate((row) => {
          const cells = Array.from(row.children, (cell) =>
            cell.getBoundingClientRect()
          );
          return cells.every(
            (cell, i) =>
              cell.top === cells[0].top &&
              (!i || cell.left >= cells[i - 1].right + 6) &&
              cell.right <= row.getBoundingClientRect().right + 1
          );
        })
      )
      .toBe(true);
  }
  await expect(page.locator('#distance')).toHaveCSS('font-size', '28px');
});

test('dashboard keeps units together on narrow screens and scales with the root font', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await t.openRide('waypoints/evening-ride.gpx');
  for (const id of ['distance', 'ascent']) {
    const value = page.locator('#' + id);
    await expect(value).toHaveCSS('font-size', '28px');
    const lines = await value.evaluate(
      (el) =>
        el.getBoundingClientRect().height /
        parseFloat(getComputedStyle(el).lineHeight)
    );
    expectClose(lines, 1, { delta: 0.05 });
  }
  await page.locator('#ride-points').click();
  const label = page.locator('#map-list .deadline').first();
  await expect(label).toHaveCSS('font-size', '14px');
  await page.evaluate(() => {
    document.documentElement.style.fontSize = '20px';
  });
  await expect(label).toHaveCSS('font-size', '17.5px');
  await expect(page.locator('#distance')).toHaveCSS('font-size', '35px');
  await expect
    .poll(async () => {
      const stats = page.locator('.ride-stats');
      const waypoints = await boxOf(page.locator('#ride-points'));
      const distance = await boxOf(page.locator('#distance'));
      return (
        waypoints.y > distance.y + distance.height &&
        (await stats.evaluate((row) => row.scrollWidth <= row.clientWidth))
      );
    })
    .toBe(true);
});

test('dashboard small screen and filename fallback', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto(t.url);
  await page.setInputFiles('#file', {
    name: 'Ride <test> & friends.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(
      '<gpx><trk><trkseg><trkpt lat="3" lon="4"/><trkpt lat="4" lon="5"/></trkseg></trk></gpx>'
    )
  });
  await expect(page.locator('#ride-title')).toHaveText('Ride <test> & friends');
  await expect(page.locator('#replace')).toBeInViewport();
  await expect(
    page.getByRole('button', { name: 'Open timeline' })
  ).toBeVisible();
  await openTimelineWithoutTimes(page);
  await expect(page.locator('#ride-timeline .endpoint')).toHaveCount(2);
  await page.keyboard.press('Escape');
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'broken/truncated.gpx')
  );
  await expect(page.locator('#error')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('#ride-title')).toHaveText('Ride <test> & friends');
});

test('settings slide up as the backdrop dims and respect reduced motion', async () => {
  const page = t.page;
  await page.goto(t.url);
  await page.addStyleTag({
    content: '.map-sheet[open] { animation-play-state: paused !important }'
  });
  const sheet = page.locator('#preferences');
  await page.locator('#settings').tap();
  const frames = await sheet.evaluate((el) => {
    const [opening] = el.getAnimations();
    const duration = Number(opening.effect!.getTiming().duration);
    return [0, 0.5, 1].map((fraction) => {
      opening.currentTime = fraction * duration;
      const { top, height } = el.getBoundingClientRect();
      return {
        visible: (window.innerHeight - top) / height,
        shade: Number(getComputedStyle(el, '::backdrop').opacity)
      };
    });
  });
  expect(frames[0].visible).toBeCloseTo(0);
  expect(frames[1].visible).toBeCloseTo(0.875);
  expect(frames[2].visible).toBeCloseTo(1);
  for (const { visible, shade } of frames) expect(shade).toBeCloseTo(visible);
  await page.keyboard.press('Escape');
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.locator('#settings').tap();
  await expect(sheet).toBeInViewport({ ratio: 1 });
  expect(await sheet.evaluate((el) => el.getAnimations().length)).toBe(0);
});

test('every sheet reserves the same space for the grip on short and tall screens', async () => {
  const page = t.page;
  await t.openRide('waypoints/route-notes.gpx');
  await page.locator('#ride-points').tap();
  await page.locator('#map-list').getByRole('button', { name: 'Well' }).tap();
  await page.locator('#map-detail .break-field').tap();
  await expect(page.locator('#break-editor')).toBeVisible();

  const headers = page.locator('.map-sheet > header');
  await expect(headers).toHaveCount(8);
  for (const height of [660, 850]) {
    await page.setViewportSize({ width: 402, height });
    const grips = await headers.evaluateAll((elements) =>
      elements.map((header) => {
        const grip = getComputedStyle(header, '::before');
        return {
          id: header.parentElement!.id,
          top: grip.top,
          height: grip.height,
          padding: getComputedStyle(header).paddingTop
        };
      })
    );
    for (const { id, ...grip } of grips) {
      expect(grip, id).toEqual({ top: '8px', height: '5px', padding: '23px' });
    }
  }
});

test('the close button and backdrop both slide the sheet down before closing', async () => {
  const page = t.page;
  await page.clock.install({ time: new Date('2027-07-23T12:00:00Z') });
  await page.goto(t.url);
  await page.clock.pauseAt(new Date('2027-07-23T12:01:00Z'));
  const sheet = page.locator('#preferences');
  for (const target of ['button', 'backdrop']) {
    await page.locator('#settings').tap();
    await expect(sheet).toBeInViewport({ ratio: 1 });
    const start = await boxOf(sheet);
    if (target === 'button')
      await sheet.getByRole('button', { name: 'Close settings' }).tap();
    else await page.touchscreen.tap(10, start.y / 2);
    await page.clock.runFor(64);
    await expect(sheet).toBeVisible();
    const midway = await boxOf(sheet);
    expect(midway.y).toBeGreaterThan(start.y);
    expect(midway.y).toBeLessThan(start.y + start.height);
    await page.clock.runFor(160);
    await expect(sheet).toBeHidden();
  }
});

test('dashboard appearance survives reload and follows system', async () => {
  const page = await t.openControlledPage();
  await page.emulateMedia({ colorScheme: 'light' });
  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(page.getByRole('radio', { name: 'Auto' })).toBeChecked();
  await page.getByRole('radio', { name: 'Dark' }).check();
  await expect(page.locator('html')).toHaveCSS('color-scheme', 'dark');
  await page.getByRole('button', { name: 'Close settings' }).click();
  await t.openRide('tracks/two-points.gpx');
  await t.context.setOffline(true);
  await page.reload();
  await expect(page.locator('#dashboard')).toBeVisible();
  await expect(page.locator('html')).toHaveCSS('color-scheme', 'dark');
  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(page.locator('.ride-info')).toHaveCSS(
    'background-color',
    'rgb(32, 34, 38)'
  );
  await expect(page.getByRole('radio', { name: 'Dark' })).toBeChecked();
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.getByRole('radio', { name: 'Light' }).check();
  await expect(page.locator('html')).toHaveCSS('color-scheme', 'light');
  await expect(page.locator('.ride-info')).toHaveCSS(
    'background-color',
    'rgb(255, 255, 255)'
  );
  await page.getByRole('radio', { name: 'Auto' }).check();
  await expect(page.locator('html')).toHaveCSS('color-scheme', 'dark');
  await page.emulateMedia({ colorScheme: 'light' });
  await expect(page.locator('html')).toHaveCSS('color-scheme', 'light');
});

test('appearance fits three equal touch targets in one row on a narrow phone', async () => {
  const page = await t.openControlledPage();
  await page.setViewportSize({ width: 320, height: 640 });
  await page.locator('#settings').tap();
  await expect(page.locator('#preferences')).toHaveCSS('transform', 'none');
  const group = page.getByRole('group', { name: 'Appearance' });
  const labels = group.locator('label');
  await expect(labels).toHaveText(['Dark', 'Light', 'Auto']);
  const boxes = await labels.evaluateAll((nodes) =>
    nodes.map((node) => node.getBoundingClientRect().toJSON())
  );
  const title = (await group.getByText('Appearance').boundingBox())!;
  const row = (await group.boundingBox())!;
  expect(title.height).toBeLessThan(boxes[0].height);
  expect(title.x + title.width).toBeLessThan(boxes[0].left);
  expect(title.y + title.height / 2).toBeCloseTo(
    boxes[0].top + boxes[0].height / 2,
    0
  );
  expect(boxes[2].right).toBeCloseTo(row.x + row.width - 2, 0);
  for (const box of boxes) {
    expect(box.top).toBe(boxes[0].top);
    expect(box.width).toBeCloseTo(boxes[0].width, 0);
    expect(box.right).toBeLessThanOrEqual(320);
    expect(box.width).toBeGreaterThanOrEqual(44);
    expect(box.height).toBeGreaterThanOrEqual(44);
  }
  await labels.first().tap();
  await expect(group.getByRole('radio', { name: 'Dark' })).toBeChecked();
  await group.getByRole('radio', { name: 'Dark' }).press('ArrowRight');
  await expect(group.getByRole('radio', { name: 'Light' })).toBeChecked();
  await expect(group.locator('.capsule')).toHaveText('Light');
});

test('unit and distance controls have at least 44 × 44 CSS pixels to tap', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 680 });
  await page.goto(t.url);
  await page.locator('#settings').tap();
  const panel = page.locator('#preferences');
  // WebKit can report a fractional height while the sheet slides into view.
  await expect(panel).toHaveCSS('transform', 'none');
  for (const [role, name] of [
    ['radio', 'Metric'],
    ['radio', 'Imperial'],
    ['combobox', 'Track distance limit'],
    ['combobox', 'Waypoint radius'],
    ['combobox', 'GPS accuracy']
  ] as const) {
    const target = panel.getByRole(role, { name, exact: true });
    const { width, height } = await boxOf(target);
    expect(Math.min(width, height), name).toBeGreaterThanOrEqual(44);
  }
});

test('units persist across reloads while distances and GPS limits stay metric internally', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 680 });
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await page.locator('#settings').tap();
  const units = page.getByRole('group', { name: 'Units' });
  await expect(units.getByRole('radio', { name: 'Metric' })).toBeChecked();
  const imperial = units.getByRole('radio', { name: 'Imperial' });
  await imperial.check();
  const radius = page.getByLabel('Waypoint radius');
  await expect(radius).toHaveValue('100');
  await expect(radius).toHaveAccessibleDescription(/within 328 ft\.$/);
  await expect(page.locator('#position')).toContainText('±16 ft');
  await expect(page.locator('#distance')).toHaveText('87.1 mi');
  await expect(page.locator('#ascent')).toHaveText('4,891 ft');
  await page.reload();
  await expect(page.locator('#distance')).toHaveText('87.1 mi');
  await page.locator('#ride-points').tap();
  await expect(page.locator('#map-list .pair')).toHaveText([
    '87.1 mi',
    '71.5 mi',
    '52.9 mi',
    '34.2 mi',
    '18.7 mi',
    '0 mi'
  ]);
  await page.getByRole('button', { name: 'CP1 easy' }).tap();
  await expect(page.locator('#point-kind')).toContainText('18.7 mi');
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  await page.locator('#settings').tap();
  await expect(imperial).toBeChecked();
  await units.getByRole('radio', { name: 'Metric' }).check();
  await expect(radius).toHaveAccessibleDescription(/within 100 m\.$/);
  await expect(page.locator('#distance')).toHaveText('140 km');
  await expect(page.locator('#ascent')).toHaveText('1,491 m');
});
