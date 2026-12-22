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
  await expect(page.locator('#alarm-options button')).toHaveText([
    '3 min',
    '5 min',
    '7 min'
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
  const buttons = page.locator('#alarm-options button');
  await expect(buttons).toHaveText(['15 min', '20 min', '25 min']);
  await expect(page.locator('#alarm-interval')).toHaveText(
    'Tomorrow · in 20 min'
  );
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
  expect(await page.evaluate('requested')).toBe(prefix + '00%3A15');
  await page.locator('#alarm-open').tap();
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('15');
  await page.locator('#alarm-minute').press('ArrowUp');
  await page.locator('#set-alarm').tap();
  expect(await page.evaluate('requested')).toBe(prefix + '00%3A16');
});

test('alarm finish deadline and ride without cutoffs', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('tracks/line-10km.gpx');
  await page.evaluate('sendFix(54.2255, 13.09)');
  await page.locator('#timeline').tap();
  await page.locator('#alarm-open').tap();
  const summary = page.locator('#alarm-summary');
  await expect(summary).toHaveText('Upcoming waypoints');
  await expect(page.locator('#alarm-options .risky')).toHaveCount(0);
  await summary.tap();
  await expect(page.locator('#cutoff-list b')).toHaveText('Finish');
  await page.keyboard.press('Escape');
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
  await expect(page.locator('#alarm-options .risky')).toHaveText('25 min');
  await expect(summary).toContainText('Finish');
  await expect(summary).toContainText('3 min margin');
  await page.locator('#alarm-options .risky').tap();
  await expect(summary).toContainText('2 min late');
  await page.locator('#alarm-minute').press('End');
  await page.locator('#alarm-minute').press('ArrowUp');
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('00');
  await page.evaluate('sendFix(54.3155, 13.09)');
  await expect(summary).toBeHidden();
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
  await expect(page.locator('#alarm-options button')).toHaveText([
    '35 min',
    '45 min',
    '55 min'
  ]);
  const eta = (await page.locator('#trip-time').textContent())!;
  await expect(page.locator('#alarm-summary')).toContainText('CP3 missed');
  await expect(page.locator('#alarm-options .risky')).toHaveCount(3);
  await page.locator('#alarm-summary').tap();
  const rows = page.locator('#cutoff-list li');
  await expect(rows.locator('b')).toHaveText([
    'CP2 tight',
    'Hotel',
    'CP3 missed',
    'Finish'
  ]);
  await expect(rows.nth(1)).toContainText('Break 8 h');
  await expect(rows.nth(2)).toContainClass('critical');
  await expect(rows.filter({ has: page.locator('small') })).toHaveCount(1);
  await expect(rows.nth(2).locator('.late')).toBeVisible();
  const expected = await page.evaluate(() => {
    const result = rideTest.location.currentPosition.forecast();
    const t = result.next.arrival - result.wait + 45 * 60 + 7200;
    return new Date(Math.round(t / 60) * 60000).toISOString().slice(11, 16);
  });
  await expect(rows.first()).toContainText('ETA ' + expected);
  await page.getByRole('button', { name: 'Current ETA' }).tap();
  await expect(rows.first()).not.toContainText('ETA ' + expected);
  await page.getByRole('button', { name: 'With alarm' }).tap();
  await expect(rows.first()).toContainText('ETA ' + expected);
  await page.keyboard.press('Escape');
  await page.locator('#alarm-options button').first().tap();
  await page.locator('#alarm-summary').tap();
  await expect(rows.first()).not.toContainText('ETA ' + expected);
  await page.keyboard.press('Escape');
  await expect(page.locator('#alarm-interval')).toHaveText('In 35 min');
  await page.keyboard.press('Escape');
  await expect(page.locator('#trip-time')).toHaveText(eta);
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
  await expect(page.locator('#alarm-interval')).toHaveText('In 13 min');
  await expect(page.locator('#alarm-options button')).toHaveText([
    '15 min',
    '20 min',
    '25 min'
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
  await expect(page.locator('#alarm-interval')).toHaveText('In 13 min');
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
  await expect(page.locator('#alarm-interval')).toHaveText('In 23 min');
});

test('a later waypoint warns if Clock would ring on another day', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-20T12:00:00Z');
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.locator('#ride-points').tap();
  await page.locator('#map-list').getByRole('button', { name: 'Hotel' }).tap();
  await page.locator('.waypoint-alarm').tap();
  await expect(page.locator('#alarm-sheet')).toContainText('different day');
  await expect(page.locator('#alarm-summary')).toBeHidden();
  await page.keyboard.press('Escape');
  await expect(page.locator('#map-detail')).toBeVisible();
});
