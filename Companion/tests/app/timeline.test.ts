import { readFileSync } from 'node:fs';
import path from 'node:path';
import { expect, type Locator, type Page } from '@playwright/test';
import { test } from 'vitest';
import { expectClose } from '../support/assert.ts';
import {
  openTimelineWithoutTimes,
  useCompanion,
  rideSaved
} from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

test('numbers follow the device region', async () => {
  for (const [locale, group, decimal] of [
    ['de-DE', '.', ','],
    ['en-US', ',', '.']
  ]) {
    const page = await t.browser.newPage({
      locale,
      viewport: { width: 390, height: 844 }
    });
    t.cleanup(() => page.close());
    await page.addInitScript(`{
                    Object.defineProperty(navigator, 'permissions', {value: {query: async () => ({state: 'granted'})}});
                    Object.defineProperty(navigator, 'geolocation', {value: {
                        watchPosition(ok) {
                            window.sendFix = () => ok({ timestamp: Date.now(),
                              coords: {latitude: -10, longitude: 0, accuracy: 5} });
                            return 1;
                        },
                        clearWatch() {}
                    }});
                }`);
    await page.goto(t.url);
    await page.setInputFiles('#file', {
      name: 'long.gpx',
      mimeType: 'application/gpx+xml',
      buffer: Buffer.from(`<gpx version="1.1"><trk><trkseg>
                      <trkpt lat="0" lon="0"><ele>0</ele></trkpt>
                      <trkpt lat="10" lon="0"><ele>2345</ele></trkpt>
                    </trkseg></trk></gpx>`)
    });
    const length = `1${group}111${decimal}9 km`;
    const ascent = `2${group}345 m`;
    await expect(page.locator('#distance'), locale).toHaveText(
      `1${group}112 km`,
      { timeout: 1500 }
    );
    await expect(page.locator('#ascent'), locale).toHaveText(ascent);
    await t.showMapDialog(page);
    await expect(page.locator('#map-stats'), locale).toContainText(length);
    await expect(page.locator('#map-stats'), locale).toContainText(ascent);
    await page.keyboard.press('Escape');
    await openTimelineWithoutTimes(page);
    await expect(page.locator('.leg.current'), locale).toHaveText(length);
    await page.locator('#pace').click();
    await expect(page.locator('#speed-decimal'), locale).toHaveText(decimal);
    await page
      .getByRole('spinbutton', { name: 'Whole km/h' })
      .pressSequentially('28');
    await page.getByRole('spinbutton', { name: 'Tenths' }).press('5');
    await page.getByRole('button', { name: 'Apply from here' }).click();
    await expect(page.locator('#pace .speed'), locale).toHaveText(
      `Ø 28${decimal}5 km/h`
    );
    await page.evaluate('sendFix()');
    await expect(page.locator('#here'), locale).toContainText(
      `1${group}111${decimal}9 km from track`
    );
    await expect(page.locator('#here'), locale).toContainText(
      `2${group}223${decimal}9 km direct`
    );
    await page.locator('.target .waypoint-pin').click();
    await expect(page.locator('#point-kind'), locale).toContainText(length);
    await expect(page.locator('#point-data'), locale).not.toContainText(ascent);
  }
});

// Tap the screen at the arrow, letting the browser choose the element beneath.
async function tapRider(page: Page) {
  const box = (await page.locator('#rider').boundingBox())!;
  await page.touchscreen.tap(box.x + box.width / 2, box.y + box.height / 2);
}

test('timeline rider stays on start while progress rounds to zero', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await t.openRide('tracks/line-10km.gpx');
  await openTimelineWithoutTimes(page);
  const start = page.locator('.start .waypoint-pin');
  const rider = page.locator('#rider');
  await expect(start).toBeVisible();
  await expect(rider).toBeHidden();

  const move = async (metres: number) => {
    await page.evaluate(
      (m: number) => sendFix(54.2255 + m / 111195, 13.09),
      metres
    );
    await page.evaluate(() => new Promise(requestAnimationFrame));
  };

  const centre = (node: Locator) =>
    node.evaluate((el: Element) => {
      const r = el.getBoundingClientRect();
      return [r.x + r.width / 2, r.y + r.height / 2];
    });

  for (const distance of [1, 0, 49]) {
    await move(distance);
    await expect(rider).toBeVisible();
    expect(await centre(rider)).toEqual(await centre(start));
    await expect(start).toBeHidden();
    await expect(start).not.toHaveText('✓');
  }

  await tapRider(page);
  const menu = page.getByRole('dialog', { name: 'Position options' });
  await expect(menu).toBeVisible();
  await expect(menu.getByRole('button').first()).toHaveAccessibleName(
    'Start Waypoint details'
  );
  await menu.getByRole('button', { name: 'Ride overview ETA and stops' }).tap();
  await expect(page.locator('#map-detail')).toBeHidden();
  await expect(page.locator('#preferences')).toBeHidden();
  await expect(
    page.getByRole('dialog', { name: 'Ride overview' })
  ).toBeVisible();
  await page.getByRole('button', { name: 'Close overview' }).tap();
  await move(51);
  await expect(start).toBeVisible();
  await expect(start).toHaveText('✓');
  await expect(page.locator('.start')).toHaveText('✓ Start');
  expect((await centre(rider))[1]).toBeLessThan((await centre(start))[1]);
});

// A 10 km line due north with one waypoint at 5 km, with or without a planned
// break there, so every position of the rider can be worked out from the
// metres ridden and the pins of its leg.
function midway(stop: boolean, mid = 5000) {
  const extension = stop
    ? '<extensions><gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" kind="food" stop="45"/></extensions>'
    : '';
  const points = Array.from(
    { length: 101 },
    (_, i) =>
      `<trkpt lat="${54.2255 + (i * 100) / 111195}" lon="13.09"><ele>100</ele></trkpt>`
  );
  return `<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">
<wpt lat="${54.2255 + mid / 111195}" lon="13.09"><name>Mid</name>${extension}</wpt>
<trk><name>Midway</name><trkseg>${points.join('\n')}</trkseg></trk></gpx>`;
}

/** Opens the midway ride in the timeline, with these distances in Settings. */
async function rideMidway(
  options: {
    stop?: boolean;
    mid?: number;
    limits?: Record<string, number>;
    reducedMotion?: 'reduce' | 'no-preference';
  } = {}
) {
  const page = t.page;
  await t.mockRideLocation();
  await page.emulateMedia({ reducedMotion: options.reducedMotion ?? 'reduce' });
  if (options.limits)
    await page.addInitScript(
      (limits: string) =>
        localStorage.setItem('gpeeks-companion:distances', limits),
      JSON.stringify(options.limits)
    );
  await page.goto(t.url);
  await page.setInputFiles('#file', {
    name: 'midway.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(midway(!!options.stop, options.mid))
  });
  await expect(page.locator('#ride-title')).toHaveText('Midway');
  await openTimelineWithoutTimes(page);
  const ride = async (metres: number) => {
    await page.evaluate(
      (m: number) => sendFix(54.2255 + m / 111195, 13.09),
      metres
    );
    await page.evaluate(() => new Promise(requestAnimationFrame));
  };
  const measure = (selector: string, edge: 'top' | 'centre' = 'centre') =>
    page.locator(selector).evaluate((el: Element, edge: string) => {
      const r = el.getBoundingClientRect();
      return edge === 'top' ? r.y : r.y + r.height / 2;
    }, edge);
  const rider = page.locator('#rider');
  /** Checks that the rider is as far from `from` towards `to` as `progress` says. */
  const expectBetween = async (
    metres: number,
    from: number,
    to: number,
    progress: number
  ) => {
    await expect(rider, `${metres} m`).toBeVisible();
    expectClose(await measure('#rider'), from - (from - to) * progress, {
      delta: 1
    });
  };
  return { page, ride, measure, rider, expectBetween };
}

test('the rider arrow and its tap target shift right only off track', async () => {
  const { page, ride, rider } = await rideMidway();
  const centreX = (node: Locator) =>
    node.evaluate((el) => {
      const box = el.getBoundingClientRect();
      return box.left + box.width / 2;
    });
  const arrow = rider.locator('svg');
  await ride(2500);
  await expect(arrow).toBeVisible();
  const axis = await centreX(page.locator('.target .waypoint-pin'));
  expect(await centreX(arrow)).toBe(axis);

  await page.evaluate(() => sendFix(54.2255 + 2500 / 111195, 13.093));
  const label = page.locator('#here .eyebrow');
  await expect(label).toHaveText('Off track');
  await expect(label).toBeVisible();
  expect(await centreX(arrow)).toBe(axis + 7);
  expect(await centreX(rider)).toBe(axis + 7);

  await ride(2600);
  await expect(label).toBeHidden();
  expect(await centreX(arrow)).toBe(axis);
  expect(await centreX(rider)).toBe(axis);
});

test('the off-track arrow offers waypoint details only when the circles overlap', async () => {
  await t.page.setViewportSize({ width: 320, height: 568 });
  await t.page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  const { page, ride, measure } = await rideMidway();
  await ride(2500);
  const nearStart = async (pixels: number) => {
    const height =
      (await measure('.previous .waypoint-pin')) -
      (await measure('.target .waypoint-pin'));
    await page.evaluate(
      (metres) => sendFix(54.2255 + metres / 111195, 13.093),
      (5000 * pixels) / height
    );
    await page.evaluate(() => new Promise(requestAnimationFrame));
  };
  await nearStart(60);
  await expect(page.locator('#here .eyebrow')).toHaveText('Off track');
  // The radii add up to 30 px. With a 7 px shift the circles touch at
  // a vertical separation of about 29.17 px.
  await nearStart(29.6);
  await tapRider(page);
  await expect(
    page.getByRole('dialog', { name: 'Ride overview' })
  ).toBeVisible();
  await page.getByRole('button', { name: 'Close overview' }).tap();
  await nearStart(28.5);
  await tapRider(page);
  const menu = page.getByRole('dialog', { name: 'Position options' });
  await expect(
    menu.getByRole('button', { name: 'Start Waypoint details' })
  ).toBeVisible();
});

test('a passed waypoint keeps its name and the leg length beside the track', async () => {
  const { page, ride } = await rideMidway();
  await setSpeed(page, 25);
  await expect(page.locator('.target dd')).toHaveText('12 min');
  await ride(6000);
  const previous = page.locator('.previous');
  await expect(previous).toBeVisible();
  await expect(previous).toHaveText('✓ Mid');
  const leg = page.locator('#leg-labels .leg').first();
  await expect(leg).toBeVisible();
  await expect(leg).toHaveText('5.0');
});

test.each([
  { metres: 0, pin: 'previous', name: 'Start' },
  { metres: 4850, pin: 'target', name: 'Mid' },
  { metres: 5000, pin: 'target', name: 'Mid' },
  { metres: 5200, pin: 'previous', name: 'Mid' },
  { metres: 9840, pin: 'target', name: 'Finish' },
  { metres: 10000, pin: 'target', name: 'Finish' }
])(
  'arrow choice at $metres m offers the $pin pin and the overview',
  async ({ metres, pin, name }) => {
    const { page, ride, measure } = await rideMidway();
    await ride(metres);
    const finished = metres === 10000;
    if (finished)
      await expect(page.locator('#here')).toContainText('Finished!');
    await expect(page.locator('#rider')).toBeVisible();
    const offset = Math.abs(
      (await measure('#rider')) - (await measure('.' + pin + ' .waypoint-pin'))
    );
    if (metres === 0 || metres === 5000 || finished)
      expectClose(offset, 0, { delta: 1 });
    else {
      expect(offset).toBeGreaterThan(1);
      expect(offset).toBeLessThan(32);
    }

    const menu = page.getByRole('dialog', { name: 'Position options' });
    await tapRider(page);
    await expect(menu).toBeVisible({ timeout: 1200 });
    const options = menu.getByRole('button');
    await expect(options).toHaveCount(2);
    await expect(options.first()).toHaveAccessibleName(
      name + ' Waypoint details'
    );
    await expect(options.last()).toHaveAccessibleName(
      finished
        ? 'Ride overview Arrival and settings'
        : 'Ride overview ETA and stops'
    );
    await options.first().tap();
    await expect(menu).toBeHidden();
    await expect(page.locator('#point-title')).toBeVisible();
    await expect(page.locator('#point-title')).toHaveText(name);
    await page.getByRole('button', { name: 'Close details' }).tap();

    await tapRider(page);
    await options.last().tap();
    await expect(menu).toBeHidden();
    const sheet = page.getByRole('dialog', { name: 'Ride overview' });
    await expect(sheet).toBeVisible();
    if (finished) {
      await expect(sheet).toContainText('100% of 10.0 km');
      await expect(sheet).not.toContainText('Set average speed');
      await expect(sheet.getByText('Arrival')).toBeVisible();
      await expect(sheet.locator('summary')).toHaveText('Ride settings');
    }
    await page.getByRole('button', { name: 'Close overview' }).tap();

    await page.locator('.' + pin + ' .reached-name').tap();
    await expect(page.locator('#map-detail')).toBeVisible();
    await expect(page.locator('#point-title')).toHaveText(name);
  }
);

test('arrow choice keeps the waypoint tapped as the next leg begins', async () => {
  const { page, ride } = await rideMidway({ stop: true });
  await ride(5000);
  await tapRider(page);
  const menu = page.getByRole('dialog', { name: 'Position options' });
  await expect(menu).toBeVisible({ timeout: 1200 });
  await ride(7600);
  await expect(page.locator('.target .reached-name')).toHaveText('Finish');
  await menu.getByRole('button', { name: 'Mid Waypoint details' }).tap();
  await expect(page.locator('#point-title')).toHaveText('Mid');
  await page.getByRole('button', { name: 'Close details' }).tap();
  await page.locator('#rider').tap();
  await expect(
    page.getByRole('dialog', { name: 'Ride overview' })
  ).toBeVisible();
});

test.each([
  { edge: 'top', width: 320, height: 400, destination: 'details' },
  { edge: 'bottom', width: 320, height: 400, destination: 'overview' },
  { edge: 'top', width: 390, height: 568, destination: 'overview' },
  { edge: 'bottom', width: 390, height: 568, destination: 'details' }
])(
  'arrow choice at the $edge of a $width × $height viewport opens $destination',
  async ({ edge, width, height, destination }) => {
    const page = t.page;
    await page.setViewportSize({ width, height });
    await t.mockRideLocation();
    await page.emulateMedia({
      reducedMotion: 'reduce',
      colorScheme: width === 320 ? 'dark' : 'light'
    });
    await t.openRide('waypoints/all-kinds.gpx');
    await openTimelineWithoutTimes(page);
    await page.evaluate('sendFix(54.2678,13.09)');
    const rider = page.locator('#rider');
    await expect(page.locator('.target .reached-name')).toHaveText(
      'Checkpoint'
    );
    const menu = page.getByRole('dialog', { name: 'Position options' });
    // Scroll to the edge ourselves. Locator.tap() can scroll the button back into view.
    await rider.evaluate((el, edge) => {
      const box = el.getBoundingClientRect();
      window.scrollBy(0, edge === 'top' ? box.top : box.bottom - innerHeight);
    }, edge);
    const arrow = (await rider.boundingBox())!;
    const end = arrow.y + arrow.height;
    expectClose(edge === 'top' ? arrow.y : end, edge === 'top' ? 0 : height, {
      delta: 1
    });
    await tapRider(page);
    await expect(menu).toBeVisible();
    const box = (await menu.boundingBox())!;
    if (edge === 'top') expect(box.y).toBeGreaterThan(end);
    else expect(box.y + box.height).toBeLessThan(arrow.y);
    await expect(menu).toBeInViewport({ ratio: 1 });
    const { frame, pointer } = await menu.evaluate((el) => ({
      frame: getComputedStyle(el).outline,
      pointer: getComputedStyle(el, '::before').outline
    }));
    expect(frame).toContain('solid');
    expect(pointer).toBe(frame);
    const options = menu.getByRole('button');
    await expect(options.first()).toBeInViewport({ ratio: 1 });
    await expect(options.last()).toBeInViewport({ ratio: 1 });
    if (destination === 'details') {
      await options.first().tap();
      await expect(page.locator('#point-title')).toBeVisible();
      await expect(page.locator('#point-title')).toHaveText('Checkpoint');
    } else {
      await options.last().tap();
      await expect(
        page.getByRole('dialog', { name: 'Ride overview' })
      ).toBeVisible();
    }
  }
);

test('the position menu grows from its tip and fades back before opening details', async () => {
  const { page, ride, rider } = await rideMidway({
    reducedMotion: 'no-preference'
  });
  await ride(5000);
  // Stretch the transitions so the test can sample them without racing the clock.
  await page.addStyleTag({
    content:
      'dialog.menu, dialog.menu::backdrop { transition-duration: 60s !important }'
  });
  const menu = page.getByRole('dialog', { name: 'Position options' });
  const sample = () =>
    menu.evaluate((el) => {
      const animations = el.getAnimations({ subtree: true });
      const frames = [0.25, 0.75].map((fraction) => {
        for (const animation of animations) {
          animation.pause();
          animation.currentTime =
            fraction * Number(animation.effect!.getTiming().duration);
        }
        return {
          opacity: Number(getComputedStyle(el).opacity),
          backdrop: Number(getComputedStyle(el, '::backdrop').opacity),
          width: el.getBoundingClientRect().width
        };
      });
      for (const animation of animations) animation.finish();
      return frames;
    });
  await rider.tap();
  const [early, late] = await sample();
  expect(early.opacity).toBeLessThan(late.opacity);
  expect(early.width).toBeLessThan(late.width);
  expect(early.backdrop).toBeLessThan(late.backdrop);
  await menu.getByRole('button', { name: 'Mid Waypoint details' }).tap();
  await expect(page.locator('#map-detail')).toBeHidden();
  const [start, end] = await sample();
  expect(start.opacity).toBeGreaterThan(end.opacity);
  expect(start.width).toBeGreaterThan(end.width);
  expect(start.backdrop).toBeGreaterThan(end.backdrop);
  await expect(menu).toBeHidden();
  await expect(page.locator('#point-title')).toHaveText('Mid');
});

test.each(['reduce', 'no-preference'] as const)(
  'arrow choice dismisses without opening either sheet with motion set to %s',
  async (reducedMotion) => {
    const { page, ride, rider } = await rideMidway({ reducedMotion });
    await ride(5000);
    const menu = page.getByRole('dialog', { name: 'Position options' });
    await rider.tap();
    await expect(menu).toBeVisible();
    if (reducedMotion === 'reduce')
      expect(await menu.evaluate((el) => el.getAnimations().length)).toBe(0);
    await page.touchscreen.tap(315, 5);
    await expect(menu).toBeHidden();
    await rider.tap();
    await expect(menu).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(menu).toBeHidden();
    await expect(page.getByRole('dialog', { name: 'Timeline' })).toBeVisible();
    await expect(page.locator('#map-detail')).toBeHidden();
    await expect(page.locator('#overview-title')).toBeHidden();
  }
);

// The distances Settings offers, from the smallest to the largest.
const waypointLimits = [
  { radius: 50, leave: 75 },
  { radius: 100, leave: 150 },
  { radius: 250, leave: 300 },
  { radius: 500, leave: 550 }
];

test.each(
  waypointLimits.flatMap((limits) =>
    [false, true].map((stop) => ({ ...limits, stop }))
  )
)(
  'timeline rider glides over a waypoint (radius $radius m, leave beyond $leave m, break $stop)',
  async ({ stop, radius, leave }) => {
    const { ride, measure, expectBetween } = await rideMidway({
      limits: { arrivalRadiusMeters: radius },
      stop
    });
    const start = '.start .waypoint-pin',
      mid = '.target .waypoint-pin';

    // Up to the waypoint and through its radius: no stop short of it and no
    // step onto it. Past the pin it waits there, in sight, until the next leg
    // begins.
    for (const metres of [
      51,
      2500,
      5000 - radius - 20,
      5000 - radius + 10,
      5000,
      5000 + leave - 10
    ]) {
      await ride(metres);
      await expectBetween(
        metres,
        await measure(start),
        await measure(mid),
        Math.min(1, metres / 5000)
      );
    }

    // Once the next leg begins, the rider goes on from the pin it passed.
    for (const metres of [5000 + leave + 10, 7000]) {
      await ride(metres);
      await expectBetween(
        metres,
        await measure('.previous .waypoint-pin'),
        await measure('.finish .waypoint-pin'),
        (metres - 5000) / 5000
      );
    }
  }
);

test('turning back reopens the approach only beyond the outer radius', async () => {
  const { page, ride } = await rideMidway({ stop: true });
  const target = page.locator('.target');
  const here = page.locator('#here');
  for (const metres of [4902, 4880, 4851]) {
    await ride(metres);
    await expect(target).toContainText('You are here');
    await expect(here).toContainText('Reached');
  }
  for (const metres of [4840, 4880]) {
    await ride(metres);
    await expect(target).toContainText('Up next');
    await expect(here).toContainText(5000 - metres + ' m left');
  }
  await ride(4902);
  await expect(here).toContainText('Reached');
  await ride(5160);
  await expect(target).toContainText('Finish');
  await ride(4840);
  await expect(target).toContainText('Finish');
});

// A short leg before the waypoint and a long one after it, and the other way
// round: past the pin the rider must not run ahead at the scale of the leg it
// is leaving, only to fall back when the next leg begins.
test.each([
  { mid: 1000, next: 9000 },
  { mid: 9000, next: 1000 }
])(
  'timeline rider waits at a waypoint between legs of $mid m and $next m',
  async ({ mid }) => {
    const { ride, measure, expectBetween } = await rideMidway({ mid });
    for (const metres of [mid, mid + 140]) {
      await ride(metres);
      await expectBetween(
        metres,
        await measure('.start .waypoint-pin'),
        await measure('.target .waypoint-pin'),
        1
      );
    }
    await ride(mid + 160);
    await expectBetween(
      mid + 160,
      await measure('.previous .waypoint-pin'),
      await measure('.finish .waypoint-pin'),
      160 / (10000 - mid)
    );
  }
);

// When a fix changes the rows, at the arrival radius and when the next leg
// begins, nothing may jump: in the first frame after the fix the rider, the
// pins and the edges of the active leg are where they were, and from there
// they glide to their new places. A short leg next to a long one moves the
// rows most.
test.each([
  { change: 'arrival', mid: 1000, before: 1000 - 105, after: 1000 - 95 },
  { change: 'arrival', mid: 9000, before: 9000 - 105, after: 9000 - 95 },
  { change: 'departure', mid: 1000, before: 1140, after: 1160 },
  { change: 'departure', mid: 9000, before: 9140, after: 9160 }
])(
  'timeline glides without a jump at the $change ($mid m of 10 km)',
  async ({ change, mid, before, after }) => {
    const { page, ride, measure, expectBetween } = await rideMidway({
      mid,
      reducedMotion: 'no-preference'
    });
    await ride(before);
    await page.waitForTimeout(700);
    const result = await page.evaluate(
      async (lat) => {
        const snapshot = () => {
          const centre = (el: Element | null | undefined) => {
            const r = el!.getBoundingClientRect();
            return r.y + r.height / 2;
          };
          const box = document.querySelector('#leg-focus')!;
          const r = box.getBoundingClientRect();
          // The highlight of the active leg may be drawn beyond the box.
          const shape = getComputedStyle(box, '::before');
          return {
            rider: centre(document.querySelector('#rider')),
            mid: centre(
              [...document.querySelectorAll('.waypoint')]
                .find((row) => row.textContent!.includes('Mid'))
                ?.querySelector('.waypoint-pin')
            ),
            start: centre(document.querySelector('.start .waypoint-pin')),
            finish: centre(document.querySelector('.finish .waypoint-pin')),
            top: r.top + (parseFloat(shape.top) || 0),
            bottom: r.bottom - (parseFloat(shape.bottom) || 0)
          };
        };
        const first = snapshot();
        sendFix(lat, 13.09);
        await new Promise(requestAnimationFrame);
        // While the rows glide, the rider stays in front of the pins and the
        // line: what is drawn at its middle and near its edges is the rider.
        const rider = document.querySelector<HTMLElement>('#rider')!;
        const r = rider.getBoundingClientRect();
        const x = r.x + r.width / 2;
        const hidden = [-16, 0, 16].filter(
          (dy) =>
            !rider.contains(
              document.elementFromPoint(x, r.y + r.height / 2 + dy)
            )
        );
        return { frames: [first, snapshot()], hidden };
      },
      54.2255 + after / 111195
    );
    const { frames, hidden } = result;
    expect(hidden, 'rider covered at these offsets').toEqual([]);
    for (const [name, value] of Object.entries(frames[1])) {
      const was = frames[0][name as keyof (typeof frames)[0]];
      expect(
        Math.abs(value - was),
        `${name} jumped from ${was} to ${value}`
      ).toBeLessThanOrEqual(name === 'rider' ? 4 : 3);
    }

    await page.waitForTimeout(700);
    if (change === 'arrival')
      await expectBetween(
        after,
        await measure('.start .waypoint-pin'),
        await measure('.target .waypoint-pin'),
        after / mid
      );
    else
      await expectBetween(
        after,
        await measure('.previous .waypoint-pin'),
        await measure('.finish .waypoint-pin'),
        (after - mid) / (10000 - mid)
      );
  }
);

// When the next leg begins, the waypoint just left glides down through the
// text of the active leg. It passes under that text, which has the colour of
// the box: where the two meet, only the text of the active leg can be seen.
test('timeline waypoint it leaves glides under the text of the active leg', async () => {
  const { page, ride } = await rideMidway({
    mid: 1000,
    reducedMotion: 'no-preference'
  });
  await ride(1140);
  await page.waitForTimeout(700);
  await page.evaluate((lat) => sendFix(lat, 13.09), 54.2255 + 1160 / 111195);
  await page.evaluate(() => new Promise(requestAnimationFrame));
  // Holds the glide at a moment, and gives the part of the screen where the
  // text of the waypoint lies over the text of the active leg.
  const overlapAt = (time: number) =>
    page.evaluate((time) => {
      for (const animation of document.getAnimations()) {
        animation.pause();
        animation.currentTime = time;
      }
      const union = (els: Element[]) => {
        const rects = els
          .map((el) => el.getBoundingClientRect())
          .filter((r) => r.width && r.height);
        return {
          left: Math.min(...rects.map((r) => r.left)),
          top: Math.min(...rects.map((r) => r.top)),
          right: Math.max(...rects.map((r) => r.right)),
          bottom: Math.max(...rects.map((r) => r.bottom))
        };
      };
      const text = union([
        ...document.querySelectorAll(
          '#here :is(.eyebrow, .remaining, .estimate)'
        )
      ]);
      const row = union([
        ...document.querySelectorAll(
          '.previous :is(.eyebrow, strong, small, .note)'
        )
      ]);
      const x = Math.max(text.left, row.left),
        y = Math.max(text.top, row.top);
      return {
        x,
        y,
        width: Math.min(text.right, row.right) - x,
        height: Math.min(text.bottom, row.bottom) - y
      };
    }, time);
  let best = { time: 0, clip: { x: 0, y: 0, width: 0, height: 0 } };
  // Not to the end: a finished glide can no longer be held.
  for (let time = 0; time <= 400; time += 20) {
    const clip = await overlapAt(time);
    if (clip.width > 0 && clip.height > best.clip.height && clip.height > 0)
      best = { time, clip };
  }
  expect(best.clip.height, 'the texts never meet').toBeGreaterThan(8);
  const clip = await overlapAt(best.time);
  const seen = await page.screenshot({ clip });
  await page.addStyleTag({
    content:
      '.previous :is(.eyebrow, strong, small, .note) { visibility: hidden }'
  });
  expect(
    (await page.screenshot({ clip })).equals(seen),
    `the waypoint shows through at ${best.time} ms`
  ).toBe(true);
});

/** Sets the moving average, so that the forecast is distance over speed. */
async function setSpeed(page: Page, kmh: number) {
  await page.locator('#pace').click();
  await page
    .getByRole('spinbutton', { name: 'Whole km/h' })
    .pressSequentially(String(kmh));
  await page.getByRole('spinbutton', { name: 'Tenths' }).press('Home');
  await page.getByRole('button', { name: 'Apply from here' }).click();
}

// The glow begins five minutes before the forecast arrival and is full at the
// arrival radius. With a speed set, the forecast is the distance left over
// that speed, so each value is worked out by hand: (300 s - time left) over
// (300 s - time from the radius to the pin).
test.each([
  // 30 km/h, 8.33 m/s: five minutes are 2.5 km.
  { kmh: 30, radius: 100, metres: 2000, glow: 0 },
  { kmh: 30, radius: 100, metres: 3750, glow: 150 / 288 },
  { kmh: 30, radius: 100, metres: 4500, glow: 240 / 288 },
  { kmh: 30, radius: 100, metres: 4950, glow: 1 },
  { kmh: 30, radius: 500, metres: 3750, glow: 150 / 240 },
  { kmh: 30, radius: 500, metres: 4600, glow: 1 },
  // 5 km/h on foot: five minutes are 417 m.
  { kmh: 5, radius: 100, metres: 4500, glow: 0 },
  { kmh: 5, radius: 100, metres: 4700, glow: 84 / 228 },
  // 99 km/h, the most the speed picker takes: five minutes are 8.25 km, more
  // than the whole leg, so it glows from the start of the leg on.
  {
    kmh: 99,
    radius: 100,
    metres: 1000,
    glow: (300 - 14400 / 99) / (300 - 144 / 39.6)
  }
])(
  'timeline rider glows five minutes before a waypoint ($kmh km/h, radius $radius m, $metres m)',
  async ({ kmh, radius, metres, glow }) => {
    const { page, ride } = await rideMidway({
      limits: { arrivalRadiusMeters: radius }
    });
    await ride(1);
    await setSpeed(page, kmh);
    await ride(metres);
    for (const selector of ['#rider', '#leg-focus .target']) {
      const value = await page
        .locator(selector)
        .evaluate((el: HTMLElement) =>
          parseFloat(el.style.getPropertyValue('--glow'))
        );
      expectClose(value, glow, { delta: 0.01 });
    }
  }
);

test('timeline rider fades to gold and back to blue', async () => {
  // As riders see it: the colour follows the glow gently, and when the next
  // leg begins the rider and the waypoint left behind fade back to blue,
  // without a blink as the rows move.
  const { page, ride } = await rideMidway({ reducedMotion: 'no-preference' });
  const mid = '#leg-focus .waypoint:has-text("Mid") .waypoint-pin span';
  const colour = (selector: string) =>
    page.locator(selector).evaluate((el: Element) => {
      const style = getComputedStyle(el);
      return style.backgroundImage;
    });
  await ride(1);
  await setSpeed(page, 30);
  await ride(1000);
  await page.waitForTimeout(800);
  const blue = await colour('#rider svg');
  expect(await colour(mid)).toBe(blue);

  await ride(4950);
  expect(await colour('#rider svg'), 'right after arriving').not.toBe(blue);
  await page.waitForTimeout(800);
  const gold = await colour('#rider svg');
  // The gold of the light theme, #f1b33c, at the top of the gradient.
  expect(gold).toContain('color(srgb 0.945098 0.701961 0.235294)');
  expect(await colour(mid)).toBe(gold);

  // The rows move: the pin left behind is drawn anew, and starts from gold.
  await ride(5160);
  expect(await colour(mid), 'right after leaving').not.toBe(blue);
  await page.waitForTimeout(800);
  expect(await colour('#rider svg')).toBe(blue);
  expect(await colour(mid)).toBe(blue);
});

test('timeline fills the screen behind the floating actions', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('tracks/line-10km.gpx');
  await page.evaluate('sendFix(54.2255, 13.09)');
  await openTimelineWithoutTimes(page);
  for (const [width, height] of [
    [390, 844],
    [320, 568]
  ]) {
    await page.setViewportSize({ width, height });
    const actions = page.getByRole('navigation', { name: 'Timeline actions' });
    const box = (await actions.boundingBox())!;
    expectClose(box.x + box.width, width - 14, { delta: 1 });
    expect(box.width).toBeLessThan(110);
    for (const button of await actions.getByRole('button').all()) {
      const area = (await button.boundingBox())!;
      expect(area.width).toBeGreaterThanOrEqual(44);
      expect(area.height).toBeGreaterThanOrEqual(44);
    }
    const track = (await page.locator('#timeline-track').boundingBox())!;
    expect(track.y).toBe(0);
    expectClose(track.height, height, { delta: 1 });
    const finish = page.locator('.finish');
    const top = (await finish.boundingBox())!.y;
    expect(
      (await finish.locator('.waypoint-pin').boundingBox())!.y - top
    ).toBeGreaterThanOrEqual(14);
    expect(
      (await finish.locator('.eyebrow').boundingBox())!.y - top
    ).toBeGreaterThanOrEqual(20);
  }
});

// WebKit's phone viewport has no native bars. Reserve their space explicitly.
async function openInsetTimeline(page: Page) {
  await page.setViewportSize({ width: 375, height: 655 });
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.locator('#ride-timeline').evaluate((el) => {
    el.style.setProperty('--timeline-top', '59px');
    el.style.setProperty('--timeline-bottom', '34px');
  });
  await page.locator('#timeline').tap();
}

test('a short ride without a start time keeps both ends inside the safe area', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('tracks/two-points.gpx');
  await page.evaluate('sendFix(54.1805, 13.09)');
  await openInsetTimeline(page);
  await page.getByRole('button', { name: 'Continue without times' }).tap();
  const finish = (await page.locator('.finish .waypoint-pin').boundingBox())!;
  const start = (await page.locator('#rider').boundingBox())!;
  expect(finish.y).toBeGreaterThanOrEqual(59);
  expect(start.y + start.height).toBeLessThanOrEqual(655 - 34);
});

test('the page scrolls behind the bars and clears Start, Finish and the actions', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await openInsetTimeline(page);
  const track = page.locator('#timeline-track');
  const more = page.getByRole('button', { name: 'More', exact: true });
  const menu = page.getByRole('dialog', { name: 'More' });
  const initial = (await more.boundingBox())!;
  expect(initial.y).toBeGreaterThanOrEqual(59);

  async function checkVisible(...selectors: string[]) {
    for (const selector of selectors) {
      const element = page.locator(selector);
      await expect(element).toBeVisible();
      const box = (await element.boundingBox())!;
      expect(box.y, selector).toBeGreaterThanOrEqual(59);
      expect(box.y + box.height, selector).toBeLessThanOrEqual(655 - 34);
    }
  }

  expect(await page.evaluate(() => window.scrollY)).toBeGreaterThan(0);
  await checkVisible('#rider', '.start strong', '.start .timing');
  await page.evaluate(() => window.scrollTo(0, 0));
  await checkVisible(
    '#find-me',
    '.finish .waypoint-pin',
    '.finish strong',
    '.finish .times'
  );
  expect((await more.boundingBox())!.y).toBe(initial.y);
  await more.tap();
  await expect(menu.getByRole('button')).toHaveText([
    'Add ride notes',
    'Map',
    'Back to dashboard'
  ]);
  expect((await menu.boundingBox())!.y).toBeGreaterThanOrEqual(
    initial.y + initial.height
  );
  await page.keyboard.press('Escape');
  await expect(menu).toBeHidden();
  await more.tap();
  await page.touchscreen.tap(22, 400);
  await expect(menu).toBeHidden();
  await expect(track).toBeVisible();
  expect(await page.evaluate(() => window.scrollY)).toBe(0);
});

test('upcoming waypoints keep signed times below a duration-only break', async () => {
  const page = t.page;
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await page.locator('#timeline').tap();
  const upcoming = page.locator('#upcoming');
  const checkpoint = upcoming
    .locator('.waypoint')
    .filter({ hasText: 'CP3 missed' });
  await expect(upcoming.locator('.single dd')).toHaveText('19:19');
  await expect(upcoming.locator('.tight')).toHaveText('+10 min');
  await expect(checkpoint.locator('.late')).toHaveCSS(
    'color',
    'rgb(255, 129, 139)'
  );
  await checkpoint.locator('.waypoint-pin').tap();
  await page.locator('#map-detail .break-field').tap();
  await page.getByRole('button', { name: '30 min', exact: true }).tap();
  await page.locator('#break-editor .action button').tap();
  await page.keyboard.press('Escape');
  const pause = checkpoint.locator('.break-plan');
  await expect(pause).toHaveText('30 min break');
  await expect(checkpoint.locator('dt')).toHaveText([
    'Arrival',
    'Cut-off',
    'Margin'
  ]);
  await expect(checkpoint.locator('dd')).toHaveText([
    '22:03',
    '21:45',
    '−18 min'
  ]);
  await expect(upcoming.locator('.finish .timing')).toHaveText('23:37');
  for (const width of [393, 320]) {
    await page.setViewportSize({ width, height: 844 });
    // Measure in one frame as the timeline recentres after the resize.
    const { name, stripe, values } = await checkpoint.evaluate((el) => ({
      name: el.querySelector('strong')!.getBoundingClientRect().toJSON(),
      stripe: el.querySelector('.break-plan')!.getBoundingClientRect().toJSON(),
      values: [...el.querySelectorAll('dd')].map(
        (node) => node.getBoundingClientRect().top
      )
    }));
    expectClose(stripe.y + stripe.height / 2, name.y + name.height / 2, {
      delta: 1
    });
    expect(values[1]).toBe(values[0]);
    if (width <= 370) expect(values[2]).toBeGreaterThan(values[0]);
    else expect(values[2]).toBe(values[0]);
    expect(values[0]).toBeGreaterThan(stripe.y + stripe.height);
  }
  await pause.tap();
  await expect(page.locator('#map-detail .leave')).toBeVisible();
});

test('a long margin wraps beside its label at both active and upcoming waypoints', async () => {
  const page = t.page;
  await page.emulateMedia({ reducedMotion: 'reduce' });
  // The cut-offs are over three months old. Both arrivals are tomorrow.
  await page.clock.setFixedTime('2027-10-27T23:10:00+02:00');
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate(() => sendFix(53.0555, 13.1));
  await page.locator('#timeline').tap();
  for (const selector of ['#leg-focus .target', '#upcoming .finish']) {
    const times = page.locator(selector + ' .times');
    await expect(times).toBeVisible();
    await expect(times.locator('.timing')).toContainText(/^≈ .*\+1$/);
    await expect(times.locator('.margin')).toContainText(/^≈ −2,\d{3} h/);
    for (const width of [402, 460, 320]) {
      await page.setViewportSize({ width, height: 874 });
      const { arrival, cutoff, margin, label } = await times.evaluate(
        (table) => {
          const box = (query: string) =>
            table.querySelector(query)!.getBoundingClientRect().toJSON();
          return {
            arrival: box('.timing'),
            cutoff: box('.deadline'),
            margin: box('.margin'),
            label: box('div:last-child dt')
          };
        }
      );
      expect(cutoff.top).toBe(arrival.top);
      if (width === 460) {
        expect(margin.top).toBe(arrival.top);
        expect(label.bottom).toBeLessThanOrEqual(margin.top);
      } else {
        expect(label.top).toBeGreaterThan(arrival.bottom);
        expect(label.left).toBe(arrival.left);
        expect(label.right).toBeLessThanOrEqual(margin.left);
        expect(label.top).toBeLessThan(margin.bottom);
        expect(margin.top).toBeLessThan(label.bottom);
      }
    }
  }
});

test('waypoints keep the same minimum gap after notes and cut-offs', async () => {
  const page = t.page;
  await page.goto(t.url);
  const source = readFileSync(
    path.join(FIXTURES, 'waypoints/evening-ride.gpx'),
    'utf8'
  )
    .replace(
      '<name>Water</name>',
      '<name>Water</name><desc>Follow the gravel path behind the kiosk to the tap beside the gate.</desc>'
    )
    .replace('kind="water"', 'kind="water" cutoff="2027-07-23T20:00:00+02:00"');
  await page.setInputFiles('#file', {
    name: 'spacing.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(source)
  });
  await t.expectRide(page, 'spacing.gpx');
  await page.locator('#timeline').tap();
  const water = page
    .locator('#upcoming .waypoint')
    .filter({ hasText: 'Water' });
  const cp2 = page
    .locator('#upcoming .waypoint')
    .filter({ hasText: 'CP2 tight' });
  for (const height of [660, 844]) {
    await page.setViewportSize({ width: 402, height });
    const gap = async (above: Locator, below: Locator) => {
      const last = (await above.locator('.margin').boundingBox())!;
      return (await below.boundingBox())!.y - last.y - last.height;
    };
    expectClose(await gap(cp2, water.locator('strong')), 32, { delta: 1 });
    expectClose(await gap(water, page.locator('#leg-focus')), 32, { delta: 1 });
  }
});

test('Find me stays hidden while the full active leg is visible', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 660 });
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(53.69, 13.09)');
  await page.locator('#timeline').tap();
  const focus = page.locator('#leg-focus');
  await expect(focus.locator('.target')).toContainText('CP2 tight');
  const jump = page.locator('#find-me');
  const home = await page.evaluate(() => window.scrollY);
  await page.evaluate(() =>
    window.scrollTo(0, document.documentElement.scrollHeight)
  );
  await expect(focus).toBeInViewport({ ratio: 1 });
  expect(await page.evaluate(() => window.scrollY)).toBeGreaterThan(home + 40);
  await expect(jump).toBeHidden();
  await page.setViewportSize({ width: 402, height: 480 });
  await page.evaluate(() =>
    window.scrollTo(0, document.documentElement.scrollHeight)
  );
  await expect(jump).toHaveText('↑ Find me');
  await page.setViewportSize({ width: 402, height: 660 });
  await expect(jump).toBeHidden();
});

test('timeline fills available height on short rides', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await page.emulateMedia({ reducedMotion: 'reduce' });
  const track = page.locator('#timeline-track');

  const checkFit = async () => {
    const area = (await track.boundingBox())!;
    const finish = (await track.locator('.finish').boundingBox())!;
    const start = (await track.locator('.start').boundingBox())!;
    expectClose(finish.y, area.y, { delta: 1 });
    expectClose(start.y + start.height, area.y + area.height, { delta: 1 });
    expect(
      await page.evaluate(
        () => document.documentElement.scrollHeight === innerHeight
      )
    ).toBeTruthy();
    await expect(page.locator('#find-me')).toBeHidden();
  };

  await t.openRide('tracks/two-points.gpx');
  await openTimelineWithoutTimes(page);
  await checkFit();
  await page.evaluate('sendFix(54.248, 13.09)');
  await expect(page.locator('#gps-notice')).toBeHidden();
  await checkFit();

  const centre = async (selector: string) => {
    const box = (await track.locator(selector).boundingBox())!;
    return box.y + box.height / 2;
  };

  const midpoint =
    ((await centre('.finish .waypoint-pin')) +
      (await centre('.start .waypoint-pin'))) /
    2;
  expectClose(await centre('#rider'), midpoint, { delta: 1 });
  expectClose(await centre('.leg.current'), midpoint, { delta: 1 });
  await page.keyboard.press('Escape');

  await t.openRide('waypoints/route-notes.gpx');
  await page.evaluate('sendFix(54.230, 13.09)');
  await page.locator('#timeline').tap();
  await checkFit();
  const before = await centre('.target .waypoint-pin');
  await page.setViewportSize({ width: 390, height: 944 });
  await checkFit();
  expect(await centre('.target .waypoint-pin')).toBeGreaterThan(before);
  await page.evaluate('sendFix(54.26, 13.09)');
  await expect(track.locator('.target')).toContainText('CP1');
  await checkFit();
  await page.setViewportSize({ width: 320, height: 480 });
  expect(
    await page.evaluate(
      () => document.documentElement.scrollHeight > innerHeight
    )
  ).toBeTruthy();
  await page.setViewportSize({ width: 390, height: 844 });
  await checkFit();
});

test('timeline shortens only long inactive leg labels', async () => {
  const page = t.page;
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.locator('#timeline').tap();
  const labels = page.locator('#leg-labels .leg');
  await expect(labels.first()).toHaveText('40.0 km');
  await expect(labels.nth(1)).toHaveText('30', { timeout: 1000 });
  await expect(labels.first()).toHaveCSS('left', '16px');
  await page.keyboard.press('Escape');
  await t.openRide('waypoints/side-panel.gpx');
  await page.locator('#timeline').tap();
  await expect(labels.first()).toHaveText('1.5 km');
  await expect(labels.nth(4)).toHaveText('0.2');
});

test('the speed sheet opens at the bottom and tapping outside discards the preview', async () => {
  const page = t.page;
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  const sheet = page.locator('#speed-sheet');
  await expect(sheet).toBeHidden();
  const eta = page.locator('.finish .timing');
  const initial = await eta.innerText();
  await page.locator('#pace').tap();
  await expect(sheet.getByRole('heading')).toHaveText('Set average speed');
  await expect(sheet).not.toContainText('bike computer');
  await expect(sheet).toBeInViewport({ ratio: 1 });
  const box = (await sheet.boundingBox())!;
  expect(box.y + box.height).toBeCloseTo(page.viewportSize()!.height, 0);
  expect(box.width).toBe(page.viewportSize()!.width);
  const preview = sheet.locator('#speed-finish');
  await expect(preview).toHaveText('23:07');
  await expect(sheet.locator('.cutoff')).toHaveText([
    'Cut-off 00:30 +1',
    'Cut-off 20:00'
  ]);
  await expect(sheet.locator('.margin')).toHaveText([
    '1 h 23 min margin',
    '1 h 45 min margin'
  ]);
  await expect(sheet.locator('#speed-stops')).toHaveCount(0);
  await page.locator('#speed-whole').press('ArrowDown');
  await expect(preview).not.toHaveText('23:07');
  await expect(sheet.locator('.margin').first()).not.toHaveText(
    '1 h 23 min margin'
  );
  await expect(sheet.locator('.margin').last()).not.toHaveText(
    '1 h 45 min margin'
  );
  await expect(sheet.locator('#speed-delta')).toHaveCount(0);
  await page.touchscreen.tap(90, box.y / 2);
  await expect(sheet).toBeHidden();
  await expect(page.locator('#ride-timeline')).toBeVisible();
  await expect(page.locator('#pace .speed')).toHaveText('Ø 22.9 km/h');
  await expect(eta).toHaveText(initial);
});

test('the speed preview totals breaks between the finish and the next waypoint', async () => {
  const page = t.page;
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto(t.url);
  const ride = midway(true).replace(
    '<trk>',
    `<wpt lat="${54.2255 + 7500 / 111195}" lon="13.09"><name>Water</name>
      <extensions><gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" stop="15"/></extensions>
    </wpt><trk>`
  );
  await page.setInputFiles('#file', {
    name: 'breaks.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(ride)
  });
  await openTimelineWithoutTimes(page);
  await setSpeed(page, 20);
  await page.locator('#pace').tap();
  const preview = page.locator('#speed-forecast');
  await expect(preview).toHaveText(
    /Finish\s*1 h 30 min\s*Total planned breaks\s*1 h\s*Mid\s*15 min/
  );
  const wheel = page.locator('#speed-whole');
  const top = (await wheel.boundingBox())!.y;
  await wheel.pressSequentially('30');
  await expect(preview.locator('#speed-delta')).toHaveText('10 min earlier');
  await expect(preview.locator('#speed-next')).toHaveText('10 min');
  await expect(preview.locator('#speed-stops')).toHaveText('1 h');
  expectClose((await wheel.boundingBox())!.y, top, { delta: 1 });
  await wheel.pressSequentially('10');
  await expect(preview.locator('#speed-delta')).toHaveText('30 min later');
  await expect(preview.locator('#speed-finish')).toHaveText('2 h');
});

test('the speed preview includes only the breaks left and shows the finish once on the final leg', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await page.emulateMedia({ reducedMotion: 'reduce', colorScheme: 'dark' });
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.locator('#timeline').tap();
  await page.locator('#pace').tap();
  const sheet = page.locator('#speed-sheet');
  await expect(sheet.locator('#speed-stops')).toHaveText('8 h 45 min');
  await page.setViewportSize({ width: 320, height: 568 });
  await expect(sheet.locator('.primary')).toBeInViewport({ ratio: 1 });
  const wheel = sheet.locator('#speed-whole');
  const top = (await wheel.boundingBox())!.y;
  await wheel.press('5');
  await expect(sheet.locator('.margin.late').first()).toContainText('late');
  expectClose((await wheel.boundingBox())!.y, top, { delta: 1 });
  await page.keyboard.press('Escape');
  await page.evaluate('sendFix(54.15, 13.09)');
  await expect(page.locator('.target .waypoint-pin')).toHaveAccessibleName(
    'Finish'
  );
  await page.locator('#pace').tap();
  await expect(sheet.locator('.stop')).toHaveCount(1);
  await expect(sheet.locator('#speed-finish')).toBeVisible();
  await expect(sheet.locator('.cutoff')).toBeVisible();
});

test('the first timeline visit asks for speed once per import and keeps the manual preview', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await t.openRide('tracks/no-elevation.gpx');
  const sheet = page.locator('#speed-sheet');
  const timeline = page.locator('#timeline');
  const hint = page.locator('#pace');
  const skip = page.getByRole('button', { name: 'Continue without times' });
  await expect(sheet).toBeHidden();
  await timeline.tap();
  await expect(sheet).toBeVisible();
  await expect(sheet).toHaveAccessibleName('Set average speed');
  const reason = 'Companion uses your average speed to calculate riding times.';
  await expect(sheet.locator('p')).toBeVisible();
  await expect(sheet.locator('p')).toHaveText(reason);
  await expect(sheet).toHaveAccessibleDescription(reason);
  await expect(sheet).toBeFocused({ timeout: 1000 });
  await expect(sheet.locator('output')).toHaveCount(0);
  await expect(
    sheet.getByRole('button', { name: 'Use 25 km/h' })
  ).toBeInViewport({ ratio: 1 });
  await expect(skip).toBeInViewport({ ratio: 1 });
  await sheet.locator('#speed-whole').press('ArrowDown');
  await skip.tap();
  await expect(sheet).toBeHidden();
  await expect(hint).toBeVisible();
  await expect(hint).toHaveText('Set average speed for an estimate');
  await expect(page.locator('.finish dd')).toHaveCount(0);
  await hint.tap();
  await expect(sheet.locator('p')).toHaveCount(0);
  await expect(sheet.locator('#speed-finish')).toBeVisible();
  await expect(sheet.locator('#speed-finish')).toHaveText('24 min');
  await expect(
    sheet.getByRole('button', { name: 'Apply from here' })
  ).toBeVisible();
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  await timeline.tap();
  await expect(sheet).toBeHidden();
  await rideSaved(page);
  await page.reload();
  await timeline.tap();
  await expect(sheet).toBeHidden();
  await expect(hint).toHaveText('Set average speed for an estimate');
  await page.keyboard.press('Escape');
  await t.openRide('tracks/no-elevation.gpx');
  await timeline.tap();
  await expect(skip).toBeVisible();
  await sheet.getByRole('button', { name: 'Close speed' }).tap();
  await expect(sheet).toBeHidden();
  await expect(hint).toBeVisible();
  await rideSaved(page);
  await page.reload();
  await timeline.tap();
  await expect(sheet).toBeHidden();
});

test('the initial speed applies only on confirmation and survives a reload', async () => {
  const page = t.page;
  await t.openRide('waypoints/all-kinds.gpx');
  await page.locator('#timeline').tap();
  const sheet = page.locator('#speed-sheet');
  await expect(sheet).toBeVisible();
  const whole = sheet.locator('#speed-whole');
  await whole.press('Home');
  await expect(sheet.locator('button.primary')).toBeDisabled();
  await whole.pressSequentially('20');
  await expect(sheet.locator('output')).toHaveCount(0);
  await expect(page.locator('.finish dd')).toHaveCount(0);
  await sheet.getByRole('button', { name: 'Use 20 km/h' }).tap();
  await expect(sheet).toBeHidden();
  await expect(page.locator('#pace .speed')).toBeVisible();
  await expect(page.locator('#pace .speed')).toHaveText('Ø 20 km/h');
  await expect(page.locator('.finish dd')).toHaveText('30 min');
  await rideSaved(page);
  await page.reload();
  await page.locator('#timeline').tap();
  await expect(sheet).toBeHidden();
  await expect(page.locator('#pace .speed')).toHaveText('Ø 20 km/h');
});

test('speed wheels cover the picker and keep text readable', async () => {
  const page = t.page;
  await t.openRide('tracks/no-elevation.gpx');
  await openTimelineWithoutTimes(page);
  await page.locator('#pace').tap();
  const sheet = page.locator('#speed-sheet');
  await expect(sheet).toBeInViewport({ ratio: 1 });
  await expect(sheet.locator('#speed-next')).toHaveCount(0);
  const picker = sheet.locator('.speed-picker');
  const wheels = await sheet.getByRole('spinbutton').all();
  expect(wheels.length).toBe(2);
  const [whole, tenths] = wheels;
  for (const [width, height] of [
    [390, 844],
    [320, 568]
  ]) {
    await page.setViewportSize({ width, height });
    const box = (await picker.boundingBox())!;
    const middle = box.x + box.width / 2;
    const y = box.y + box.height / 2;
    const points: [number, Locator][] = [
      [box.x + 3, whole],
      [middle - 1, whole],
      [middle + 1, tenths],
      [middle * 2 - box.x - 3, tenths]
    ];
    for (const [x, wheel] of points) {
      for (const offset of [-44, 0, 44]) {
        expect(
          await wheel.evaluate(
            (el: Element, [x, y]: number[]) =>
              document.elementFromPoint(x, y) === el,
            [x, y + offset]
          )
        ).toBeTruthy();
      }
    }
    await page.touchscreen.tap(box.x + 4, y - 44);
    await expect(whole).toHaveAttribute('aria-valuenow', '24');
    await page.touchscreen.tap(box.x + box.width - 4, y + 44);
    await expect(tenths).toHaveAttribute('aria-valuenow', '1');
    await whole.press('ArrowUp');
    await tenths.press('Home');
    const unit = (await picker.locator('.speed-unit').boundingBox())!;
    await page.mouse.move(unit.x + 4, y);
    await page.mouse.down();
    await page.mouse.move(unit.x + 4, y - 44, { steps: 4 });
    await page.mouse.up();
    await expect(tenths).toHaveAttribute('aria-valuenow', '1');
    await tenths.press('Home');
    for (const selector of ['h2', 'output', 'button.primary']) {
      expect(
        await sheet
          .locator(selector)
          .evaluate((el: Element) => parseFloat(getComputedStyle(el).fontSize))
      ).toBeGreaterThanOrEqual(18);
    }
    expect(
      await sheet.evaluate((el: Element) => el.scrollWidth === el.clientWidth)
    ).toBeTruthy();
  }
});

test('speed wheels drag preview and cancel', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await t.openRide('tracks/no-elevation.gpx');
  await openTimelineWithoutTimes(page);
  await page.locator('#pace').tap();
  const whole = page.getByRole('spinbutton', { name: 'Whole km/h' });
  const fraction = page.getByRole('spinbutton', { name: 'Tenths' });
  await expect(whole).toHaveAttribute('aria-valuenow', '25', { timeout: 1200 });
  await expect(fraction).toHaveAttribute('aria-valuenow', '0');
  const before = await page.locator('#speed-sheet output').innerText();
  await expect(page.locator('#speed-sheet')).toBeInViewport({ ratio: 1 });
  const box = (await whole.boundingBox())!;
  const x = box.x + box.width / 2;
  const y = box.y + box.height / 2;
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x, y - 88, { steps: 6 });
  await page.mouse.up();
  await expect(whole).toHaveAttribute('aria-valuenow', '27');
  await expect(page.locator('#speed-sheet output')).not.toHaveText(before);
  expectClose((await whole.boundingBox())!.y, box.y, { delta: 1 });
  await fraction.press('ArrowUp');
  await expect(fraction).toHaveAttribute('aria-valuenow', '1');
  await expect(whole).toHaveAttribute('aria-valuenow', '27');
  await expect(
    page.getByRole('button', { name: 'Apply from here' })
  ).toBeInViewport();
  await page.getByRole('button', { name: 'Close speed' }).tap();
  await expect(page.locator('#pace')).toHaveText(
    'Set average speed for an estimate'
  );
  await page.locator('#pace').tap();
  await expect(whole).toHaveAttribute('aria-valuenow', '25');
  await expect(fraction).toHaveAttribute('aria-valuenow', '0');
});

test('timeline and details follow ride replacement without reload', async () => {
  const page = t.page;
  await t.openRide('waypoints/route-notes.gpx');
  await page.locator('#timeline').tap();
  const target = page.locator('#leg-focus .target .waypoint-pin');
  await target.tap();
  await expect(page.locator('#point-title')).toHaveText('Well');
  await page.getByRole('button', { name: 'Close details' }).tap();
  await page.getByRole('button', { name: 'More', exact: true }).tap();
  await page.getByRole('button', { name: 'Back to dashboard' }).tap();

  await t.openRide('tracks/two-points.gpx');
  await expect(page.locator('#ride-points')).toBeDisabled();
  await openTimelineWithoutTimes(page);
  await expect(page.locator('#timeline-track .waypoint')).toHaveCount(2);
  await target.tap();
  await expect(page.locator('#point-title')).toHaveText('Finish');
  await page.getByRole('button', { name: 'Close details' }).tap();
  const actions = page.getByRole('navigation', { name: 'Timeline actions' });
  await expect(actions.getByRole('button', { name: 'Ride notes' })).toHaveCount(
    0
  );
  await actions.getByRole('button', { name: 'Alarm' }).tap();
  await expect(page.locator('#alarm-sheet')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('#ride-timeline')).toBeVisible();
});

test('ride notes format Markdown and only load a picture after a tap', async () => {
  const { page } = t;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  const requests: string[] = [];
  await page.route('https://images.example/**', async (route) => {
    requests.push(route.request().url());
    if (requests.length === 1) return route.abort();
    await route.fulfill({
      contentType: 'image/svg+xml',
      body: '<svg xmlns="http://www.w3.org/2000/svg" width="900" height="300"><rect width="900" height="300" fill="green"/></svg>'
    });
  });
  const notes = `# Ferry
**Last boat** at *18:30*
[Timetable](https://ferry.example/boats)

![Pier](https://images.example/pier)

###### Packing
- Tickets
- <no> cash

<img src="https://images.example/hidden">
[Unsafe](javascript:alert(1))`;
  const xml = midway(false).replace(
    '<wpt ',
    `<metadata><extensions><g:notes xmlns:g="urn:gpeeks:gpx:1"><![CDATA[${notes}]]></g:notes></extensions></metadata><wpt `
  );
  await page.goto(t.url);
  await page.setInputFiles('#file', {
    name: 'ferry.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(xml)
  });
  await openTimelineWithoutTimes(page);
  await page.getByRole('button', { name: 'Ride notes' }).tap();
  const sheet = page.locator('#ride-notes');
  const link = sheet.getByRole('link', { name: 'Timetable' });
  await expect(link).toBeVisible();
  await expect(link).toHaveAttribute('href', 'https://ferry.example/boats');
  await expect(link).toHaveAttribute('rel', 'noopener noreferrer');
  await expect(sheet.getByRole('link', { name: 'Unsafe' })).toHaveCount(0);
  await expect(sheet.locator('em')).toHaveText('18:30');
  await expect(sheet.locator('p strong')).toHaveText('Last boat');
  await expect(sheet.locator('li')).toHaveText(['Tickets', '<no> cash']);
  for (const name of ['Ferry', 'Packing']) {
    const heading = sheet.getByRole('heading', { name });
    await expect(heading).toBeVisible();
    await expect(heading).toHaveCSS('font-size', '20px');
    expect(
      await heading.evaluate((el) => Number(getComputedStyle(el).fontWeight))
    ).toBeGreaterThanOrEqual(600);
  }
  await expect(sheet.locator('img')).toHaveCount(0);
  expect(requests).toEqual([]);
  await sheet.getByRole('button', { name: /images\.example/ }).tap();
  const retry = sheet.getByRole('button', { name: /Retry image/ });
  await expect(retry).toBeVisible();
  await retry.tap();
  const picture = sheet.getByRole('img', { name: 'Pier' });
  await expect(picture).toBeVisible();
  expect(requests).toEqual([
    'https://images.example/pier',
    'https://images.example/pier'
  ]);
  expect(
    await picture.evaluate(
      (img) => img.clientWidth <= img.parentElement!.clientWidth
    )
  ).toBe(true);
  expect(await sheet.evaluate((el) => el.scrollWidth <= el.clientWidth)).toBe(
    true
  );
  expect(await page.evaluate('rideTest.app.currentRide.notes')).toBe(notes);
  await sheet.getByRole('button', { name: 'Close notes' }).tap();
  await expect(sheet).toBeHidden();
});

test('Markdown notes show links and ferry prices in detail and plain text on the timeline', async () => {
  const { page } = t;
  await page.emulateMedia({ colorScheme: 'light' });
  await t.openRide('waypoints/markdown-notes.gpx');
  await page.locator('#timeline').tap();
  await page.getByRole('button', { name: 'Ride notes' }).tap();
  const sheet = page.locator('#ride-notes');
  await expect(
    sheet.getByRole('heading', { name: 'Ferry crossing' })
  ).toBeVisible();
  await expect(sheet.locator('ul ul strong')).toBeVisible();
  await expect(sheet.locator('ul ul strong')).toHaveText('valve');
  await expect(sheet.locator('blockquote blockquote')).toBeVisible();
  await expect(sheet.locator('blockquote blockquote')).toHaveText(
    'Walk down the ramp.'
  );
  await expect(sheet.getByRole('link', { name: 'pier signs' })).toHaveAttribute(
    'href',
    'https://www.openstreetmap.org/#map=16/54.2885/13.09'
  );
  await expect(
    sheet.getByRole('link', { name: 'Companion guide' })
  ).toHaveAttribute('href', 'https://gpeeks.app/docs/companion/');
  await expect(
    sheet.getByRole('button', { name: /GPeeks icon/ })
  ).toBeVisible();
  await sheet.getByRole('button', { name: 'Close notes' }).tap();
  const target = page.locator('#leg-focus .target');
  await expect(target.locator('.note')).toBeVisible();
  await expect(target.locator('.note')).toHaveText('Refill · Map');
  await expect(target.locator('a')).toHaveCount(0);
  await target.getByRole('button', { name: 'Read note for Well' }).tap();
  const note = page.locator('#point-note');
  await expect(note.locator('strong')).toBeVisible();
  await expect(note.locator('strong')).toHaveText('Refill');
  const link = note.getByRole('link', { name: 'Map' });
  await expect(link).toBeVisible();
  await expect(link).toHaveAttribute(
    'href',
    'https://www.openstreetmap.org/#map=16/54.2435/13.09'
  );
  await expect(link).toHaveAttribute('target', '_blank');
  // The sheet slides into view. WebKit rounds its transformed bounds to
  // fractional pixels, while the link's layout height stays constant.
  await expect(link).toHaveCSS('min-height', '44px');
  expect(await link.evaluate((el) => el.clientHeight)).toBeGreaterThanOrEqual(
    44
  );
  await page.keyboard.press('Escape');
  await page
    .getByRole('button', { name: 'Read note for Ferry checkpoint' })
    .tap();
  await expect(note.getByRole('table')).toBeVisible();
  await expect(note.locator('td')).toHaveText(['Rider', '€4', 'Bike', '€2']);
  await expect(note.locator('code')).toBeVisible();
  await expect(note.locator('code')).toHaveText('FERRY-42');
  await expect(note.locator('blockquote')).toBeVisible();
  await expect(note.locator('blockquote')).toHaveText(
    'Keep the ticket for the return crossing.'
  );
});

test('literal code and unfinished Markdown leave the timeline usable', async () => {
  const { page } = t;
  await page.setViewportSize({ width: 320, height: 568 });
  await t.openRide('waypoints/markdown-notes.gpx');
  await page.locator('#timeline').tap();
  const note = page.locator('#point-note');
  await page.getByRole('button', { name: 'Read note for Landing' }).tap();
  await expect(note.locator('pre code')).toBeVisible();
  await expect(note.locator('pre code')).toContainText(
    '**Bring** [paper](ticket.pdf)'
  );
  await expect(note.getByRole('link', { name: 'local file' })).toHaveCount(0);
  await expect(note.locator('img, button, b')).toHaveCount(0);
  await expect(note.getByRole('link', { name: 'Landing stage' })).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(note).toBeHidden();
  await page.getByRole('button', { name: 'Read note for Café' }).tap();
  await expect(note).toBeVisible();
  await expect(note).toContainText('東京 · مرحبا');
  await expect(note).toContainText('Missing picture');
  await expect(note.locator('pre code')).toBeVisible();
  await expect(note.locator('pre code')).toHaveText(
    'Waiting for the return time…'
  );
  await expect(note.locator('img, button')).toHaveCount(0);
  expect(await note.evaluate((el) => el.scrollWidth <= el.clientWidth)).toBe(
    true
  );
  await page.keyboard.press('Escape');
  await expect(note).toBeHidden();
  await expect(page.getByRole('button', { name: 'Ride notes' })).toBeVisible();
});

test('timeline notes plan and manual speed', async () => {
  const page = t.page;
  await t.openRide('waypoints/route-notes.gpx');
  await page.locator('#timeline').tap();
  const view = page.getByRole('dialog', { name: 'Timeline' });
  await expect(view.getByText('route-notes.gpx')).toBeHidden();
  await expect(view.locator('#here')).toContainText('Route plan');
  await page.getByRole('button', { name: 'Ride notes' }).tap();
  await expect(page.locator('#ride-notes strong')).toHaveText(
    'route-notes.gpx'
  );
  await expect(page.locator('#ride-notes')).toContainText(
    '2.5 bar & <no> mudguards'
  );
  await page.keyboard.press('Escape');
  await expect(
    view.getByRole('button', { name: 'Alarm', exact: true })
  ).toHaveCount(0);
  await view.getByRole('button', { name: 'More', exact: true }).tap();
  const menu = page.getByRole('dialog', { name: 'More' });
  await expect(menu.getByRole('button')).toHaveText([
    'Alarm',
    'Map',
    'Back to dashboard'
  ]);
  await menu.getByRole('button', { name: 'Alarm' }).tap();
  await expect(page.locator('#alarm-sheet')).toBeVisible();
  await page.keyboard.press('Escape');
  await view.locator('#pace').tap();
  await page
    .getByRole('spinbutton', { name: 'Whole km/h' })
    .pressSequentially('28');
  const fraction = page.getByRole('spinbutton', { name: 'Tenths' });
  await fraction.press('4');
  const fractionBox = (await fraction.boundingBox())!;
  await fraction.tap({ position: { x: 25, y: fractionBox.height / 2 + 44 } });
  await expect(fraction).toHaveAttribute('aria-valuenow', '5');
  await page.getByRole('button', { name: 'Apply from here' }).tap();
  await expect(view.locator('#pace .speed')).toHaveText('Ø 28.5 km/h');
  await rideSaved(page);
  await page.reload();
  await expect(page.locator('#ride-title')).toHaveText('Route notes');
  await page.locator('#timeline').tap();
  await expect(view.locator('#pace .speed')).toHaveText('Ø 28.5 km/h');
  await expect(view.locator('.finish .timing')).toContainText(/\d{2}:\d{2}/);
});

test('active leg keeps the three times and the compact ride data in their own rows', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await page.locator('#timeline').tap();
  const target = page.locator('#leg-focus .target');
  const estimate = page.locator('#here .estimate');
  await expect(target.locator('dt')).toHaveText([
    'Arrival',
    'Cut-off',
    'Margin'
  ]);
  await expect(target.locator('dd')).toHaveText([
    '18:15',
    '20:00',
    '+1 h 45 min'
  ]);
  await expect(estimate.locator('.gain')).toHaveText('297 m');
  await expect(page.getByRole('navigation').locator('#pace')).toHaveCount(0);
  await expect(estimate.locator('.speed')).toHaveText('Ø 22.9 km/h');
  const sizes = (row: Locator) =>
    row
      .locator('dt, dd')
      .evaluateAll((cells) =>
        cells.map((cell) => getComputedStyle(cell).fontSize)
      );
  await expect(page.locator('.previous strong')).toHaveCSS('font-size', '18px');
  await expect(page.locator('.previous .timing')).toHaveCSS(
    'font-size',
    '14px'
  );
  await page.setViewportSize({ width: 890, height: 740 });
  const columns = (row: Locator) =>
    row
      .locator('dd')
      .evaluateAll((cells) =>
        cells.map((cell) => cell.getBoundingClientRect().left)
      );
  const checkpoint = page
    .locator('#upcoming .waypoint')
    .filter({ hasText: 'CP2 tight' });
  expect(await columns(target)).toEqual(await columns(checkpoint));
  for (const width of [430, 393, 375, 370, 320]) {
    await page.setViewportSize({ width, height: 740 });
    const expected = ['14px', '20px', '14px', '18px', '14px', '16px'];
    expect(await sizes(target)).toEqual(expected);
    expect(await sizes(page.locator('#upcoming .finish'))).toEqual(expected);
    await expect(estimate).toHaveCSS('font-size', '16px');
    await expect(page.locator('#here .remaining')).toHaveCSS(
      'font-size',
      '38px'
    );
    const values = target.locator('dd');
    expect(
      await values.evaluateAll((cells) =>
        cells.every(
          (cell) =>
            cell.clientHeight <=
              parseFloat(getComputedStyle(cell).lineHeight) &&
            cell.scrollWidth <= cell.clientWidth
        )
      )
    ).toBe(true);
    // The times share a top edge. The speed capsule is taller than the values
    // beside it, so the ride data shares its centre line.
    for (const [cells, part] of [
      [target.locator('dd'), 0],
      [estimate.locator(':scope > span'), 0.5]
    ] as const) {
      const tops = await cells.evaluateAll(
        (nodes, part) =>
          nodes.map((node) => {
            const { top, height } = node.getBoundingClientRect();
            return Math.round(top + part * height);
          }),
        part
      );
      expect(tops).toHaveLength(3);
      expect(tops[1]).toBe(tops[0]);
      if (width <= 370) expect(tops[2]).toBeGreaterThan(tops[0]);
      else expect(tops[2]).toBe(tops[0]);
    }
  }
  await estimate.locator('.speed').tap();
  await expect(page.locator('#speed-sheet')).toBeVisible();
  await expect(page.locator('#speed-whole')).toHaveAttribute(
    'aria-valuenow',
    '22'
  );
  await expect(page.locator('#speed-tenths')).toHaveAttribute(
    'aria-valuenow',
    '9'
  );
  await expect(page.locator('#speed-delta')).toHaveCount(0);
  await page.keyboard.press('Escape');
  await page.evaluate('sendFix(53.1455, 13.09)');
  await expect(estimate.locator('.speed')).toHaveText('Ø 22.9 km/h');
  await setSpeed(page, 30);
  await expect(estimate.locator('.speed')).toHaveText('Ø 30 km/h');
  await page.evaluate('sendFix(53.2355, 13.09)');
  await expect(estimate.locator('.speed')).toHaveText('Ø 30 km/h');
});

test('a break and an invalid cut-off leave room for the note without empty columns', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 640 });
  const ride = midway(true)
    .replace('stop="45"', 'stop="45" cutoff="bad"')
    .replace(
      'Mid</name>',
      'Forest campsite</name><desc>Follow the gravel path behind the kiosk. Water is available next to the gate at the far end of the field.</desc>'
    );
  await page.goto(t.url);
  await page.setInputFiles('#file', {
    name: 'campsite.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(ride)
  });
  await openTimelineWithoutTimes(page);
  const target = page.locator('#leg-focus .target');
  await expect(target.locator('dt')).toHaveCount(0);
  await expect(target.locator('.invalid')).toHaveText('Invalid cut-off');
  await expect(target.locator('.break-plan')).toContainText('45 min');
  await expect(target.locator('.note')).toContainText('Follow the gravel path');
  const note = await target.locator('.note').boundingBox();
  const pause = await target.locator('.break-plan').boundingBox();
  const invalid = await target.locator('.invalid').boundingBox();
  expect(note!.y).toBeGreaterThan(pause!.y + pause!.height);
  expect(invalid!.y).toBeGreaterThan(note!.y + note!.height);
  await expect(target.locator('.note')).toHaveCSS('font-size', '24px');
  await expect(target.locator('.note')).toHaveCSS('border-left-width', '0px');
  expectClose(note!.height, 2 * 24 * 1.32, { delta: 1 });
  expect(await target.evaluate((el) => el.scrollWidth <= el.clientWidth)).toBe(
    true
  );
  const more = target.getByRole('button', {
    name: 'Read note for Forest campsite'
  });
  await expect(more).toBeVisible({ timeout: 1200 });
  await page.touchscreen.tap(note!.x + 25, note!.y + 10);
  await expect(page.locator('#point-note')).toHaveText(
    'Follow the gravel path behind the kiosk. Water is available next to the gate at the far end of the field.'
  );
  await expect(page.locator('#point-note')).toHaveCSS('font-size', '24px');
  await page.keyboard.press('Escape');
  await page.setViewportSize({ width: 900, height: 640 });
  await expect(more).toHaveCount(0);
  await page.setViewportSize({ width: 320, height: 640 });
  await more.locator('svg').tap();
  await expect(page.locator('#point-title')).toHaveText('Forest campsite');
});

test('a short note sits flush under the active waypoint title before the time', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 760 });
  await t.openRide('waypoints/side-panel.gpx');
  await page.locator('#timeline').tap();
  const target = page.locator('#leg-focus .target');
  const note = target.locator('.note');
  await expect(note).toContainText('Tap behind the chapel');
  await expect(note).toHaveCSS('font-size', '24px');
  await expect(target.locator('.read-note')).toHaveCount(0);
  const title = (await target.locator('strong').boundingBox())!;
  const text = (await note.boundingBox())!;
  const timing = (await target.locator('.times').boundingBox())!;
  expect(text.x).toBe(title.x);
  expect(text.y).toBeGreaterThan(title.y + title.height);
  expect(timing.y).toBeGreaterThan(text.y + text.height);
  await target.locator('.waypoint-pin').tap();
  await expect(page.locator('#point-note')).toHaveCSS('font-size', '24px');
});

test('timeline without elevation or start uses elapsed time', async () => {
  const page = t.page;
  await t.openRide('tracks/no-elevation.gpx');
  await openTimelineWithoutTimes(page);
  await expect(page.locator('#here .gain')).toHaveCount(0);
  await expect(page.locator('.target dl')).toHaveCount(0);
  await expect(page.locator('#here .estimate')).toHaveText(
    'Set average speed for an estimate'
  );
  await page.locator('#pace').tap();
  const speed = page.getByRole('spinbutton', { name: 'Whole km/h' });
  await speed.press('Home');
  await page.getByRole('spinbutton', { name: 'Tenths' }).press('Home');
  const apply = page.getByRole('button', { name: 'Apply from here' });
  await expect(apply).toBeDisabled();
  await speed.pressSequentially('25');
  await apply.tap();
  await expect(page.locator('.target dt')).toHaveText('From start');
  await expect(page.locator('.target dd')).toHaveText('24 min');
  await expect(page.locator('#here .gain')).toHaveCount(0);
  await expect(page.locator('#daylight')).toBeEmpty();
});

// The same 111 km near Tromsø as in DaylightPlanTests on the Mac. From 04:00 UTC
// the faster ride ends before dawn. The slower ride includes both crossings
// of −6° but the sun never reaches the horizon.
test('a slower forecast brings polar twilight into the timeline in both themes', async () => {
  const { page } = t;
  await page.addInitScript(
    "localStorage.setItem('gpeeks-companion:location-off', '1')"
  );
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto(t.url);
  const points = Array.from(
    { length: 101 },
    (_, i) =>
      `<trkpt lat="${i % 2 ? 69.66 : 69.65}" lon="18.96"><ele>0</ele></trkpt>`
  ).join('');
  await page.setInputFiles('#file', {
    name: 'polar.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(`<gpx version="1.1"><metadata><extensions>
      <g:settings xmlns:g="urn:gpeeks:gpx:1" start="2027-12-21T04:00:00Z" daynight="true"/>
      </extensions></metadata><trk><trkseg>${points}</trkseg></trk></gpx>`)
  });
  await openTimelineWithoutTimes(page);
  const layer = page.locator('#daylight');
  const labels = layer.locator('.solar');
  await setSpeed(page, 30);
  await expect(layer).toHaveCSS('background-image', /linear-gradient/);
  await expect(labels).toHaveCount(0);
  await setSpeed(page, 10);
  await expect(labels).toHaveCount(2);
  for (const [label, event, minutes] of [
    [labels.first(), 'Nightfall', 12 * 60 + 53],
    [labels.last(), 'Dawn', 8 * 60 + 31]
  ] as const) {
    const [name, time] = (await label.getAttribute('aria-label'))!.split(' ');
    expect(name).toBe(event);
    const [hour, minute] = time.split(':').map(Number);
    expectClose(hour * 60 + minute, minutes, { delta: 2 });
  }
  for (const colorScheme of ['light', 'dark'] as const) {
    await page.emulateMedia({ colorScheme });
    await expect(page.locator('html')).toHaveCSS('color-scheme', colorScheme);
    const night = await page
      .locator('.finish-light')
      .evaluate((el) => getComputedStyle(el).backgroundColor);
    const amber =
      colorScheme === 'light' ? 'rgb(255, 227, 191)' : 'rgb(76, 48, 33)';
    const gradient = await layer.evaluate(
      (el) => getComputedStyle(el).backgroundImage
    );
    expect(gradient).toContain(amber);
    expect(new Set(gradient.match(/rgb\([^)]+\)/g))).toEqual(
      new Set([night, amber])
    );
  }
  await setSpeed(page, 30);
  await expect(labels).toHaveCount(0);
  await expect(layer).not.toHaveCSS('background-image', /rgb\(76, 48, 33\)/);
});

test('timeline live daylight without a planned start', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T19:10:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-without-start.gpx');
  await page.locator('#timeline').tap();
  await expect(page.locator('.target dt')).toHaveText([
    'From start',
    'Cut-off'
  ]);
  // Without a start time the cut-off follows the phone's time zone.
  const cutoff = await page.locator('.target .deadline').innerText();
  const layer = page.locator('#daylight');
  await expect(layer).toHaveCSS('background-image', 'none');
  await page.evaluate('sendFix(54.2264, 13.09)');
  await expect(page.locator('.target dt')).toHaveText([
    'Arrival',
    'Cut-off',
    'Margin'
  ]);
  await expect(layer.locator('.solar[aria-label^="Sunset"]')).toBeVisible({
    timeout: 1500
  });
  await expect(layer).not.toHaveCSS('background-image', 'none');
  await page.evaluate('sendFix(54.3155, 13.09)');
  await expect(layer).toHaveCSS('background-image', 'none');
  const first = page.locator('#passed .waypoint').filter({ hasText: 'CP1' });
  await expect(first).toBeVisible();
  await expect(first).toHaveText('✓ CP1 Cut-off ' + cutoff);
});

test('timeline live leg break off track and finish', async () => {
  const page = t.page;
  // Scrolling back to the start must take part of the active leg out of view.
  await page.setViewportSize({ width: 390, height: 480 });
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await page.locator('#timeline').tap();
  const view = page.getByRole('dialog', { name: 'Timeline' });
  const focus = view.locator('#leg-focus');
  await expect(focus.locator('.target')).toContainText('Lunch', {
    timeout: 1500
  });
  await expect(focus.locator('.target .break-plan')).toContainText('45 min');
  await expect(focus.locator('.target .split dt')).toHaveText('Arrival');
  await expect(focus.locator('#here')).toContainText('10.0 km left');
  const checkpoint = focus.locator('.previous');
  await expect(checkpoint).toBeVisible();
  await expect(checkpoint).toHaveText('✓ CP1 easy Cut-off 12:00');
  await expect(view.locator('.finish .timing')).toContainText('+1');
  await expect(view.locator('.night-edge')).toHaveCount(1);
  await expect(view.locator('.solar[aria-label^="Sunset"]')).toHaveCount(0);
  await expect(view.locator('.late').first()).toBeAttached();
  await page.evaluate('sendFix(53.0555, 13.093)');
  await expect(focus).toContainText('Off track');
  await expect(focus).toBeVisible();
  const arrival = focus.locator('.target .timing');
  await expect(arrival).toBeVisible();
  await expect(arrival).toHaveText(/^≈ \d{2}:\d{2}$/);
  await expect(focus).toContainText('direct');
  await tapRider(page);
  await expect(
    page.getByRole('dialog', { name: 'Ride overview' })
  ).toContainText('≈');
  await page.getByRole('button', { name: 'Close overview' }).tap();
  await expect(page.locator('#preferences')).toBeHidden();
  await expect(page.locator('#map-detail')).toBeHidden();
  await page.evaluate('sendFix(53.0555, 13.09)');
  await expect(focus).not.toContainText('Off track');
  await expect(arrival).toHaveText(/^\d{2}:\d{2}$/);
  await view.locator('#pace').tap();
  await page
    .getByRole('spinbutton', { name: 'Whole km/h' })
    .pressSequentially('30');
  await page.getByRole('spinbutton', { name: 'Tenths' }).press('Home');
  await page.getByRole('button', { name: 'Apply from here' }).tap();
  await expect(focus.locator('.target .break-plan')).toContainText(
    'Leave 15:13'
  );
  const eta = await view.locator('.finish .timing').innerText();
  await page.evaluate('sendFix(53.1455, 13.09)');
  await expect(focus.locator('#here')).toContainText('Reached');
  await expect(focus.locator('#pace .speed')).toHaveText('Ø 30 km/h');
  await expect(focus.locator('.target .break-plan')).toContainText('45 min');
  await expect(focus.locator('.target .break-plan')).toContainText(
    'Leave 15:13'
  );
  await expect(view.locator('#rider')).toBeVisible();
  await focus.locator('.target .reached-name').tap();
  await expect(page.locator('#preferences')).toBeHidden();
  await expect(page.locator('#point-title')).toHaveText('Lunch');
  await page.getByRole('button', { name: 'Close details' }).tap();
  await expect(view.locator('.finish .timing')).toHaveText(eta, {
    timeout: 1000
  });
  await setSpeed(page, 21);
  await expect(focus.locator('#pace .speed')).toHaveText('Ø 21 km/h');
  await page.evaluate('sendFix(53.148, 13.09)');
  await expect(focus.locator('.target')).toContainText('CP2 tight');
  await expect(focus.locator('#pace .speed')).toHaveText('Ø 21 km/h');
  await expect(focus.locator('.previous .break-plan')).toContainText('45 min');
  await page.evaluate(() =>
    window.scrollTo(0, document.documentElement.scrollHeight)
  );
  await expect(focus).not.toBeInViewport({ ratio: 1 });
  await expect(view.locator('#find-me')).toBeVisible();
  await page.evaluate('sendFix(53.149, 13.09)');
  await expect(focus.locator('#here')).toContainText('29.6 km left');
  await expect(view.locator('#find-me')).toBeVisible();
  await view.locator('#find-me').tap();
  await expect(view.locator('#find-me')).toBeHidden();
  await page.evaluate('sendFix(54.3155, 13.09)');
  await expect(focus.locator('#here')).toContainText('Finished');
  await expect(view.locator('#pace')).toBeDisabled();
});

test.each([
  ['hiking', '5 km/h', 'Whole km/h', 'Tenths', '5.1 km/h'],
  ['running', '6:00 min/km', 'Minutes per km', 'Seconds', '6:01 min/km']
])(
  'a %s plan opens with its own average and accepts a correction',
  async (sport, average, first, second, corrected) => {
    const page = t.page;
    await page.setViewportSize({ width: 320, height: 568 });
    await page.emulateMedia({ reducedMotion: 'reduce', colorScheme: 'dark' });
    await page.goto(t.url);
    const settings = `<metadata><extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" sport="${sport}" flatspeed="${sport === 'running' ? 10 : 5}" fatigue="0"/></extensions></metadata>`;
    await page.setInputFiles('#file', {
      name: 'on-foot.gpx',
      mimeType: 'application/gpx+xml',
      buffer: Buffer.from(midway(false).replace('<wpt', settings + '<wpt'))
    });
    await page.locator('#timeline').tap();
    const pace = page.locator('#pace .speed');
    await expect(pace).toBeVisible();
    await expect(pace).toHaveText('Ø ' + average);
    await pace.tap();
    await expect(page.getByRole('spinbutton', { name: first })).toBeVisible();
    await page.getByRole('spinbutton', { name: second }).press('ArrowUp');
    await page.getByRole('button', { name: 'Apply from here' }).tap();
    await expect(pace).toBeVisible();
    await expect(pace).toHaveText('Ø ' + corrected);
  }
);

test('a hike without heights offers a walking speed and remembers a skip on reset', async () => {
  const page = t.page;
  await page.goto(t.url);
  await page.setInputFiles('#file', {
    name: 'hike.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(`<gpx version="1.1"><metadata><extensions>
      <g:settings xmlns:g="urn:gpeeks:gpx:1" sport="hiking"/>
      </extensions></metadata><trk><trkseg><trkpt lat="54" lon="13"/>
      <trkpt lat="54.09" lon="13"/></trkseg></trk></gpx>`)
  });
  await page.locator('#timeline').tap();
  const sheet = page.locator('#speed-sheet');
  await expect(sheet.locator('p')).toBeVisible();
  await expect(sheet.locator('p')).toHaveText(
    'Companion uses your average speed to calculate hiking times.'
  );
  await expect(
    sheet.getByRole('button', { name: 'Use 4.5 km/h' })
  ).toBeVisible();
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  await page.locator('#settings').tap();
  await page.locator('#reset-ride').tap();
  await page.locator('#ride-reset .capsule').tap();
  await page.locator('#timeline').tap();
  await expect(sheet).toBeHidden();
  await expect(page.locator('#pace')).toHaveText(
    'Set average speed for an estimate'
  );
});

test('finishing before the first timeline visit skips the speed prompt', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('tracks/no-elevation.gpx');
  await page.evaluate('sendFix(54.3155,13.09)');
  await expect(page.locator('#location')).toHaveText('Ride finished');
  await page.locator('#timeline').tap();
  await expect(page.locator('#speed-sheet')).toBeHidden();
  await expect(page.locator('#here')).toBeVisible();
  await expect(page.locator('#here')).toContainText('Finished!');
});

test('a run without heights asks for pace in miles and restores it on reload', async () => {
  const page = t.page;
  await page.addInitScript(() =>
    localStorage.setItem('gpeeks-companion:units', 'imperial')
  );
  await page.goto(t.url);
  const xml = midway(false)
    .replaceAll('<ele>100</ele>', '')
    .replace(
      '<wpt',
      '<metadata><extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" sport="running"/></extensions></metadata><wpt'
    );
  await page.setInputFiles('#file', {
    name: 'no-heights.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(xml)
  });
  await page.locator('#timeline').tap();
  const pace = page.locator('#pace');
  await expect(pace).toBeVisible();
  await expect(pace).toHaveText('Set average pace for an estimate');
  const prompt = page.getByRole('dialog', { name: 'Set average pace' });
  await expect(prompt).toBeVisible();
  await expect(prompt.locator('p')).toBeVisible();
  await expect(prompt.locator('p')).toHaveText(
    'Companion uses your average pace to calculate running times.'
  );
  await expect(
    page.getByRole('spinbutton', { name: 'Minutes per mi' })
  ).toHaveAttribute('aria-valuenow', '9');
  const seconds = page.getByRole('spinbutton', { name: 'Seconds' });
  await expect(seconds).toHaveAttribute('aria-valuenow', '39');
  await seconds.press('ArrowUp');
  await prompt.getByRole('button', { name: 'Use 9:40 min/mi' }).tap();
  await expect(pace).toContainText('9:40 min/mi');
  await rideSaved(page);
  await page.reload();
  await page.locator('#timeline').tap();
  await expect(pace).toBeVisible();
  await expect(pace).toContainText('9:40 min/mi');
});

test('Reset below Finished! restarts the ride without leaving the timeline', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  const timeline = page.locator('#ride-timeline');
  const here = page.locator('#here');
  const reset = here.getByRole('button', { name: 'Reset ride' });
  await page.evaluate('sendFix(53.1455, 13.09)');
  await expect(here).toContainText('20.0 km left');
  await expect(reset).toBeHidden();

  await page.evaluate('sendFix(54.3155, 13.09)');
  await expect(here).toContainText('Finished!');
  await expect(here.locator('.visit')).toHaveCount(0);
  await expect(reset).toBeVisible();
  expect((await reset.boundingBox())!.height).toBeGreaterThanOrEqual(44);

  // Cancelling keeps the finish.
  const confirm = page.getByRole('dialog', { name: 'Reset ride?' });
  await reset.tap();
  await confirm.getByRole('button', { name: 'Cancel' }).tap();
  await expect(confirm).toBeHidden();
  await expect(here).toContainText('Finished!');

  await reset.tap();
  await confirm.getByRole('button', { name: 'Reset ride' }).tap();
  await expect(confirm).toBeHidden();
  await expect(timeline).toBeVisible();
  await expect(here).toContainText('30.0 km');
  await expect(here).not.toContainText('Finished!');
  await expect(reset).toBeHidden();

  // Live location resumes from the notice, and the same timeline follows it.
  const notice = page.locator('#gps-notice');
  await expect(notice).toContainText('Ride reset');
  await notice.getByRole('button', { name: 'Enable' }).tap();
  await page.evaluate('sendFix(53.1455, 13.09)');
  await expect(here).toContainText('20.0 km left');
  await expect(notice).toBeHidden();
});
