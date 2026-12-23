import { readFileSync } from 'node:fs';
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

test('alarm preferences and shortcut guide', async () => {
  const page = t.page;
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.locator('#settings').tap();
  const defaultAlarm = page.getByRole('combobox', {
    name: 'Default alarm duration',
    exact: true
  });
  await expect(page.locator('#preferences')).not.toContainText(
    'cutoffs-and-stops.gpx'
  );
  await expect(defaultAlarm).toHaveValue('20');
  await defaultAlarm.selectOption('5');
  await page.locator('#reset-distances').click();
  await page.locator('#alarm-help').tap();
  const guide = page.locator('#shortcut');
  await expect(guide.locator('textarea')).toBeHidden();
  await page.clock.setFixedTime(
    await page.evaluate('new Date(2027, 6, 23, 23, 55).toISOString()')
  );
  await page.evaluate(() => {
    document.addEventListener('click', (event) => {
      if ((event.target as Element).closest('#test-shortcut')) {
        event.preventDefault();
        window.testURL = (event.target as HTMLAnchorElement).href;
      }
    });
    Object.defineProperty(navigator, 'clipboard', {
      value: { writeText: async (value: string) => (window.promptCopy = value) }
    });
  });
  await guide.locator('#test-shortcut').tap();
  expect(await page.evaluate('testURL')).toBe(
    'shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=00%3A05'
  );
  await expect(guide.locator('#test-time')).toHaveText('00:05');
  await expect(page.locator('#alarm-help')).toContainText('Set up');
  await guide.locator('#shortcut-failed').tap();
  await guide.getByText('Show prompt').tap();
  await expect(guide.locator('textarea')).toHaveValue(
    /GPeeks Alarm.*Shortcut Input.*Alarms/
  );
  await guide.locator('#copy-prompt').tap();
  expect(await page.evaluate('promptCopy')).toBe(
    await guide.locator('textarea').inputValue()
  );
  await expect(guide.locator('#create-shortcut')).toBeVisible();
  await expect(guide.locator('#create-shortcut')).toHaveAttribute(
    'href',
    'shortcuts://create-shortcut'
  );
  await expect(page.locator('#alarm-help')).toContainText('Set up');
  await expect(guide.locator('#copy-prompt')).toContainText('Copied');
  await guide.locator('#back-to-test').tap();
  await expect(guide.locator('#test-shortcut')).toBeInViewport();
  await guide.locator('#test-shortcut').tap();
  await guide.locator('#shortcut-confirm').tap();
  await expect(page.locator('#preferences')).toBeVisible();
  await expect(page).toHaveURL(t.url);
  await page.reload();
  await page.locator('#settings').tap();
  await expect(page.locator('#alarm-help')).toContainText('Marked ready');
  await expect(defaultAlarm).toHaveValue('5');
  await page.locator('#alarm-help').tap();
  await page.locator('#forget-shortcut').tap();
  await guide.locator('#shortcut-back').tap();
  await expect(page.locator('#preferences')).toBeVisible();
  await expect(page.locator('#alarm-help')).toContainText('Set up');
  await page.keyboard.press('Escape');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  await expect(page.locator('#alarm-interval')).toHaveText('5 min');
  await expect(page.locator('#alarm-options button')).toHaveText([
    '10 min',
    '20 min',
    '30 min'
  ]);
});

test('alarm shortcut manual steps and copy fallback', async () => {
  const page = await t.openControlledPage();
  await page.setViewportSize({ width: 320, height: 568 });
  await page.locator('#settings').tap();
  await page.locator('#alarm-help').tap();
  const guide = page.locator('#shortcut');
  await expect(page).toHaveURL(t.url + '#alarm-setup');
  await expect(page.locator('dialog[open]')).toHaveCount(0);
  await expect(page.locator('.phone')).toBeHidden();
  await expect(guide.locator('section:visible')).toHaveCount(3);
  await expect(guide.locator('li:visible')).toHaveCount(3);
  for (const [width, height] of [
    [320, 568],
    [390, 844]
  ]) {
    await page.setViewportSize({ width, height });
    expect((await guide.boundingBox())!.height).toBe(height);
    expect(
      await guide.evaluate((el: Element) => el.scrollWidth <= el.clientWidth)
    ).toBeTruthy();
  }
  await page.setViewportSize({ width: 320, height: 568 });
  await page.evaluate(() => {
    Object.defineProperty(navigator, 'clipboard', { value: undefined });
    (document as any).execCommand = () => false;
  });
  await guide.locator('#copy-prompt').tap();
  await expect(guide.locator('textarea')).toBeVisible();
  await expect(guide.locator('#copy-status')).toContainText('Select Copy');
  await expect(guide.locator('#open-shortcut')).toHaveAttribute(
    'href',
    'shortcuts://open-shortcut?name=GPeeks%20Alarm'
  );
  await expect(guide.locator('li b:first-child')).toHaveText([
    'Get Dates from Input',
    'Create Alarm',
    'Open Tab'
  ]);
  await guide.locator('#back-to-test').scrollIntoViewIfNeeded();
  await expect(guide.locator('#shortcut-back')).toBeInViewport();
  await page.goBack();
  await expect(page.locator('#preferences')).toBeVisible();
  await expect(page.locator('#alarm-help')).toContainText('Set up');
  await page.goForward();
  await expect(guide).toBeVisible();
  await t.context.setOffline(true);
  expect((await page.reload())!.fromServiceWorker()).toBeTruthy();
  await expect(guide).toBeVisible();
  await guide.locator('#shortcut-back').tap();
  await expect(page.locator('#preferences')).toBeVisible();
});

test('alarm guide direct link returns to settings', async () => {
  const page = t.page;
  await page.goto(t.url + '?from=home#alarm-setup');
  await expect(page.locator('#shortcut')).toBeVisible();
  await page.locator('#shortcut-back').tap();
  await expect(page).toHaveURL(t.url + '?from=home');
  await expect(page.locator('#preferences')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('#open')).toBeVisible();
});

test('alarm two requests across midnight', async () => {
  const page = t.page;
  await page.clock.setFixedTime(
    await page.evaluate('new Date(2027, 6, 23, 23, 50).toISOString()')
  );
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  await expect(page.locator('#alarm-sheet .capsule')).toHaveText(['Set alarm']);
  const buttons = page.locator('#alarm-options button');
  await expect(buttons).toHaveText(['10 min', '20 min', '30 min']);
  await expect(page.locator('#alarm-sheet header #alarm-interval')).toHaveText(
    '20 min'
  );
  await expect(page.locator('#alarm-sheet .tomorrow')).toHaveText('Tomorrow');
  await expect(page.locator('#alarm-hour .chosen')).toHaveText('00');
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('10');
  // Inspect the handoff while keeping all tests inside WebKit.
  await page.evaluate(`document.addEventListener('click', e => {
            if (e.target.id === 'set-alarm') {
                e.preventDefault();
                window.requested = e.target.href;
            }
        })`);
  const prefix =
    'shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=';
  await buttons.last().tap();
  await page.locator('#set-alarm').tap();
  await expect(page.locator('#alarm-sheet')).toBeHidden();
  expect(await page.evaluate('requested')).toBe(prefix + '00%3A20');
  await page.locator('#alarm-open').tap();
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('20');
  await page.locator('#alarm-minute').press('ArrowUp');
  await page.locator('#set-alarm').tap();
  expect(await page.evaluate('requested')).toBe(prefix + '00%3A21');
});

test('alarm finish deadline and ride without cutoffs', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('tracks/line-10km.gpx');
  await page.evaluate('sendFix(54.2255, 13.09)');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  const list = page.locator('#cutoff-list');
  await expect(list.locator('.name')).toHaveText(['Finish']);
  await expect(page.locator('#alarm-options .risky')).toHaveCount(0);
  await expect(page.locator('.alarm-more')).toHaveCount(0);
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  // A 20-minute ride with 43 minutes until the finish closes.
  const source = readFileSync(
    path.join(FIXTURES, 'tracks/line-10km.gpx'),
    'utf8'
  ).replace(
    '</metadata>',
    '<extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" ' +
      'cutoff="2027-07-23T12:43:00Z"/></extensions></metadata>'
  );
  await page.setInputFiles('#file', {
    name: 'finish.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(source)
  });
  await t.expectRide(page, 'finish.gpx');
  await page.evaluate('sendFix(54.2255, 13.09)');
  await page.locator('#timeline').tap();
  await page.locator('#pace').tap();
  await page.locator('#speed-whole').pressSequentially('30');
  await page.locator('#speed-tenths').press('Home');
  await page.getByRole('button', { name: 'Apply from here' }).tap();
  await page.locator('#alarm-open').tap();
  await expect(page.locator('#alarm-options .risky')).toHaveText('30 min');
  await expect(list).toContainText('Finish');
  await expect(list.locator('.tight')).toHaveText('3 min');
  await page.locator('#alarm-options .risky').tap();
  await expect(list).toContainText('7 min late');
  await page.locator('#alarm-minute').press('End');
  await page.locator('#alarm-minute').press('ArrowUp');
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('00');
  await page.evaluate('sendFix(54.3155, 13.09)');
  await expect(list).toBeHidden();
});

test('the alarm action stays visible with Safari controls and an expanded list', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 660 });
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  const action = page.locator('#set-alarm');
  const more = page.locator('.alarm-more');
  await expect(action).toBeInViewport({ ratio: 1 });
  await expect(more).toBeInViewport({ ratio: 1 });
  await more.tap();
  await expect(page.locator('#cutoff-list .extra .name')).toBeInViewport();
  await page.setViewportSize({ width: 320, height: 568 });
  await expect(action).toBeInViewport({ ratio: 1 });
  await page.locator('#cutoff-list .stop').last().scrollIntoViewIfNeeded();
  await expect(page.locator('#alarm-heading')).toBeInViewport({ ratio: 1 });
  await expect(action).toBeInViewport({ ratio: 1 });
  await page.keyboard.press('Escape');
  await page.locator('#alarm-open').tap();
  await expect(page.locator('#alarm-hour')).toBeInViewport({ ratio: 1 });
  await expect(more).toBeInViewport({ ratio: 1 });
  await expect(action).toBeInViewport({ ratio: 1 });
});

test('the alarm shows the next two deadlines first and expands in route order', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  const sheet = page.locator('#alarm-sheet');
  const stops = sheet.locator('li:not([inert]) .name');
  const more = sheet.locator('.alarm-more');
  const gap = sheet.locator('li:first-child');
  const connector = () =>
    gap.evaluate((el) => getComputedStyle(el, '::before').backgroundImage);
  await expect(stops).toHaveText(['Finish', 'CP2 tight', 'CP1 easy']);
  await expect(sheet.locator('.name').filter({ hasText: 'Water' })).toHaveCount(
    0
  );
  await expect(more).toHaveText('1 more stop');
  await expect(sheet.locator('li:not([inert]) .name, .alarm-more')).toHaveText([
    'Finish',
    '1 more stop',
    'CP2 tight',
    'CP1 easy'
  ]);
  await expect(sheet.locator('.deadline sup')).toHaveText('+1');
  expect(await connector()).toContain('radial-gradient');
  await expect(sheet.locator('#alarm-options .risky')).toHaveCount(3);
  await more.tap();
  await expect(stops).toHaveText([
    'Finish',
    'CP3 missed',
    'CP2 tight',
    'CP1 easy'
  ]);
  await expect(sheet.locator('.extra .name')).toBeInViewport();
  expect(await connector()).toBe('none');
  await expect(more).toHaveCount(0);
  await expect
    .poll(() =>
      sheet.evaluate((el) => Math.round(el.getBoundingClientRect().bottom))
    )
    .toBe(568);
  expect(await sheet.evaluate((el) => el.scrollWidth - el.clientWidth)).toBe(0);
  await page.touchscreen.tap(160, 30);
  await expect(sheet).toBeHidden();
  await page.locator('#alarm-open').tap();
  await expect(more).toBeVisible();
  expect(await connector()).toContain('radial-gradient');
});

test('each gap opens only the stops at that point in the route', async () => {
  const page = t.page;
  await page.goto(t.url);
  const source = readFileSync(
    path.join(FIXTURES, 'waypoints/evening-ride.gpx'),
    'utf8'
  ).replace('kind="water"', 'kind="water" stage="true"');
  await page.setInputFiles('#file', {
    name: 'gaps.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(source)
  });
  await t.expectRide(page, 'gaps.gpx');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  const list = page.locator('#cutoff-list');
  const rows = list.locator('li:not([inert]) .name, .alarm-more');
  await expect(rows).toHaveText([
    'Finish',
    '1 more stop',
    'CP2 tight',
    '1 more stop',
    'CP1 easy'
  ]);
  await list.locator('.alarm-more').last().tap();
  await expect(rows).toHaveText([
    'Finish',
    '1 more stop',
    'CP2 tight',
    'Water',
    'CP1 easy'
  ]);
  await list.locator('.alarm-more').tap();
  await expect(rows).toHaveText([
    'Finish',
    'CP3 missed',
    'CP2 tight',
    'Water',
    'CP1 easy'
  ]);
});

test('without deadlines the first two stage ends take the available places', async () => {
  const page = t.page;
  await page.goto(t.url);
  const source = readFileSync(
    path.join(FIXTURES, 'waypoints/evening-ride.gpx'),
    'utf8'
  ).replace(/ cutoff="[^"]+"/g, '');
  await page.setInputFiles('#file', {
    name: 'stages.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(source)
  });
  await t.expectRide(page, 'stages.gpx');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  const list = page.locator('#cutoff-list');
  await expect(list.locator('li:not([inert]) .name')).toHaveText([
    'Finish',
    'CP2 tight',
    'CP1 easy'
  ]);
  await expect(list.locator('.deadline')).toHaveCount(0);
  await expect(page.locator('#alarm-options .risky')).toHaveCount(0);
});

test('alarm break replaces wait and preserves live eta', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(53.0555, 13.09)');
  await page.locator('#timeline').tap();
  await page.locator('#leg-focus .target .break-plan').tap();
  await expect(page.locator('#map-detail')).toBeVisible();
  await expect(page.locator('#alarm-sheet')).toBeHidden();
  await page.keyboard.press('Escape');
  await page.evaluate('sendFix(53.1455, 13.09)');
  await expect(page.locator('.target')).toContainText('You are here');
  await page.locator('#alarm-open').tap();
  await expect(page.locator('#alarm-interval')).toHaveText('45 min');
  await expect(page.locator('#alarm-options button')).toHaveText([
    '10 min',
    '20 min',
    '30 min'
  ]);
  const eta = (await page.locator('.finish .timing').textContent())!;
  await expect(page.locator('#alarm-options .risky')).toHaveCount(3);
  const list = page.locator('#cutoff-list');
  const visible = list.locator('li:not([inert]) .name');
  await expect(visible).toHaveText(['Finish', 'CP3 missed', 'CP2 tight']);
  const more = page.locator('.alarm-more');
  await expect(list.locator('li:not([inert]) .name, .alarm-more')).toHaveText([
    'Finish',
    'CP3 missed',
    '1 more stop',
    'CP2 tight'
  ]);
  await more.tap();
  await expect(visible).toHaveText([
    'Finish',
    'CP3 missed',
    'Hotel',
    'CP2 tight'
  ]);
  await expect(list.locator('.extra .name')).toBeInViewport();
  await expect(more).toHaveCount(0);
  await expect(list.locator('.extra')).toHaveJSProperty('inert', false);
  const cp2 = list.locator('.stop').filter({ hasText: 'CP2 tight' });
  const expected = await page.evaluate(() => {
    const result = rideTest.location.currentPosition.forecast();
    function stamp(t: number) {
      return new Date(Math.round((t + 7200) / 60) * 60000)
        .toISOString()
        .slice(11, 16);
    }
    const arrival = result.next.arrival;
    return {
      current: stamp(arrival),
      planned: stamp(arrival - result.wait + 45 * 60),
      short: stamp(arrival - result.wait + 10 * 60)
    };
  });
  await expect(cp2.locator('.current')).toContainText(expected.current);
  await expect(cp2.locator('.proposed')).toContainText(expected.planned);
  await page.locator('#alarm-options button').first().tap();
  await expect(cp2.locator('.proposed')).toContainText(expected.short);
  await expect(more).toHaveCount(0);
  await expect(visible).toHaveCount(4);
  await expect(cp2.locator('.current')).toContainText(expected.current);
  await expect(page.locator('#alarm-interval')).toHaveText('10 min');
  await page.keyboard.press('Escape');
  await expect(page.locator('.finish .timing')).toHaveText(eta);
});

test('the split break button opens the departure alarm without editing the plan', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T20:03:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(53.1455, 13.09)');
  await page.locator('#timeline').tap();
  await page.locator('.target .reached-name').tap();
  const sheet = page.locator('#map-detail');
  await sheet.locator('.break-action').tap();
  await page.locator('#break-editor').getByText('20 min').tap();
  await expect(sheet.locator('.leave')).toHaveText(
    'Planned Departure: Today at 22:23'
  );
  await page.clock.setFixedTime('2027-07-23T20:10:00Z');
  await page.evaluate('sendFix(53.1455, 13.09)');
  const alarm = sheet.getByRole('button', { name: /Set alarm for break/ });
  await alarm.tap();
  await expect(page.locator('#break-editor')).toBeHidden();
  await expect(page.locator('#alarm-interval')).toHaveText('13 min');
  await expect(page.locator('#alarm-options button')).toHaveText([
    '10 min',
    '20 min',
    '30 min'
  ]);
  const local = await page.evaluate(() =>
    new Date('2027-07-23T20:23:00Z').toTimeString().slice(0, 5)
  );
  const link = page.locator('#set-alarm');
  await expect(link).toHaveAttribute(
    'href',
    'shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=' +
      encodeURIComponent(local)
  );
  await page.locator('#alarm-options button').first().tap();
  await page.keyboard.press('Escape');
  await expect(sheet).toBeVisible();
  await expect(sheet.locator('.break-action')).toContainText('20 min');
  await alarm.tap();
  await expect(page.locator('#alarm-interval')).toHaveText('13 min');
  await page.evaluate(() => {
    document.addEventListener('click', (e) => {
      if ((e.target as Element).closest('#set-alarm')) e.preventDefault();
    });
  });
  await link.tap();
  await expect(sheet.getByRole('status')).toContainText(
    'Alarm requested · ' + local
  );
  await expect(sheet.locator('.leave')).toContainText('Today at 22:23');
  // An explicit break edit takes priority over recalling the last alarm.
  await sheet.locator('.break-action').tap();
  await page.locator('#break-editor').getByText('30 min').tap();
  await alarm.tap();
  await expect(page.locator('#alarm-interval')).toHaveText('23 min');
});

test('a future break uses the ride plan before the first fix and shifts only later arrivals', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  await page.locator('.break-field').tap();
  await page.locator('#break-editor').getByText('20 min').tap();
  await expect(page.locator('.leave')).toContainText('18:35');
  await page.locator('.waypoint-alarm').tap();

  const list = page.locator('#cutoff-list');
  const current = list.locator('li:not([inert]) .current');
  const proposed = list.locator('li:not([inert]) .proposed');
  const planned = ['23:27', '21:00', '18:15'];
  await expect(current).toHaveText(planned);
  await expect(proposed).toHaveText(planned);
  await expect(page.locator('#alarm-interval')).toHaveText('1 h 35 min');
  await page.locator('#alarm-minute').pressSequentially('50');
  await expect(proposed).toHaveText(['23:42', '21:15', '18:15']);
  await expect(current).toHaveText(planned);
  await expect(list.locator('li:not([inert]) .late')).toHaveText('25 min late');
  await page.locator('#alarm-minute').pressSequentially('25');
  await expect(proposed).toHaveText(['23:17', '20:50', '18:15']);
  await page.locator('#alarm-options button').first().tap();
  await expect(page.locator('#alarm-sheet .date-warning')).toContainText(
    'before arrival'
  );
  await expect(proposed).toHaveText(planned);
  await page.keyboard.press('Escape');
  await expect(page.locator('.leave')).toContainText('18:35');
  await page.keyboard.press('Escape');
  await expect(page.locator('.finish .timing')).toContainText('23:27');
});

test.each(['2027-07-20', '2027-08-20'])(
  'a waypoint on a different day warns and preserves the plan on %s',
  async (date) => {
    const page = t.page;
    await page.clock.setFixedTime(date + 'T12:00:00Z');
    await t.openRide('waypoints/cutoffs-and-stops.gpx');
    await page.locator('#ride-points').tap();
    await page
      .locator('#map-list')
      .getByRole('button', { name: 'Hotel' })
      .tap();
    await page.locator('.waypoint-alarm').tap();
    await expect(page.locator('#alarm-sheet')).toContainText('different day');
    const list = page.locator('#cutoff-list');
    await expect(list).toBeVisible();
    await expect(list.locator('.proposed')).toHaveText(
      await list.locator('.current').allTextContents()
    );
    await page.touchscreen.tap(170, 45);
    await expect(page.locator('#alarm-sheet')).toBeHidden();
    await expect(page.locator('#map-detail')).toBeVisible();
  }
);
