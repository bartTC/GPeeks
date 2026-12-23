import { expect } from '@playwright/test';
import { test } from 'vitest';
import { openTimelineAlarm, useCompanion } from '../support/companion.ts';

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
  await openTimelineAlarm(page);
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
  await openTimelineAlarm(page);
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
  await openTimelineAlarm(page);
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('20');
  await page.locator('#alarm-minute').press('ArrowUp');
  await page.locator('#set-alarm').tap();
  expect(await page.evaluate('requested')).toBe(prefix + '00%3A21');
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
  await page
    .locator('#break-editor')
    .getByRole('button', { name: '20 min', exact: true })
    .tap();
  await page.locator('#break-editor .action button').tap();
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
  await page
    .locator('#break-editor')
    .getByRole('button', { name: '30 min', exact: true })
    .tap();
  await page.locator('#break-editor .action button').tap();
  await alarm.tap();
  await expect(page.locator('#alarm-interval')).toHaveText('23 min');
});

test('a future break opens at the saved departure, an earlier alarm leaves it alone', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  await page.locator('.break-field').tap();
  await page
    .locator('#break-editor')
    .getByRole('button', { name: '20 min', exact: true })
    .tap();
  await page.locator('#break-editor .action button').tap();
  await expect(page.locator('.leave')).toContainText('18:35');
  await page.locator('.waypoint-alarm').tap();
  await expect(page.locator('#alarm-interval')).toHaveText('1 h 35 min');
  await expect(page.locator('#cutoff-list')).toHaveCount(0);
  await page.locator('#alarm-options button').first().tap();
  await expect(page.locator('#alarm-sheet .date-warning')).toHaveCount(0);
  await page.locator('#alarm-minute').press('End');
  await page.locator('#alarm-minute').press('ArrowUp');
  await expect(page.locator('#alarm-minute .chosen')).toHaveText('00');
  await page.keyboard.press('Escape');
  await expect(page.locator('.leave')).toContainText('18:35');
  await page.keyboard.press('Escape');
  await expect(page.locator('.finish .timing')).toContainText('23:27');
});

test.each(['2027-07-20', '2027-08-20'])(
  'no departure shortcut for the wrong day on %s',
  async (date) => {
    const page = t.page;
    await page.clock.setFixedTime(date + 'T12:00:00Z');
    await t.openRide('waypoints/cutoffs-and-stops.gpx');
    await page.locator('#ride-points').tap();
    await page
      .locator('#map-list')
      .getByRole('button', { name: 'Hotel' })
      .tap();
    await expect(page.locator('.leave')).toBeVisible();
    await expect(page.locator('.waypoint-alarm')).toHaveCount(0);
    await expect(page.locator('.break-field')).toBeVisible();
  }
);

test('the menu alarm ignores the planned break at a reached waypoint', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(53.1455, 13.09)');
  await page.locator('#timeline').tap();
  await expect(page.locator('.target .break-plan')).toContainText('45 min');
  const eta = page.locator('.finish .timing');
  const original = await eta.innerText();
  await openTimelineAlarm(page);
  await expect(page.locator('#alarm-interval')).toHaveText('20 min');
  await expect(page.locator('#alarm-sheet #cutoff-list')).toHaveCount(0);
  await page.locator('#alarm-options button').first().tap();
  await expect(page.locator('#alarm-interval')).toHaveText('10 min');
  await page.keyboard.press('Escape');
  await expect(eta).toHaveText(original);
});

test('a departure that passes while the picker is open cannot set tomorrow’s alarm', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  await page.evaluate('sendFix(53.1455, 13.09)');
  await page.locator('#timeline').tap();
  await page.locator('.target .reached-name').tap();
  await page.locator('.break-field').tap();
  const editor = page.locator('#break-editor');
  await editor.getByRole('button', { name: '10 min' }).tap();
  await editor.getByRole('button', { name: 'Update break' }).tap();
  await page.locator('.waypoint-alarm').tap();
  await expect(page.locator('#alarm-interval')).toHaveText('10 min');
  await page.clock.setFixedTime('2027-07-23T12:10:00Z');
  await page.evaluate(() =>
    document.dispatchEvent(new Event('visibilitychange'))
  );
  await expect(page.locator('#alarm-sheet .date-warning')).toContainText(
    'passed'
  );
  await expect(page.locator('#set-alarm')).not.toHaveAttribute('href');
  await page.locator('#alarm-options button').first().tap();
  await expect(page.locator('#set-alarm')).toHaveAttribute(
    'href',
    /^shortcuts:/
  );
  await page.keyboard.press('Escape');
  await expect(page.locator('.waypoint-alarm')).toHaveCount(0);
  await expect(page.locator('.break-action')).toContainText('10 min');
});
