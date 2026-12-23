// The same break editor from the list, the timeline and a reached waypoint.
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';

const t = useCompanion();
const fixture = 'waypoints/cutoffs-and-stops.gpx';

test('a break changes later times and survives a reload until the file is replaced', async () => {
  const page = t.page;
  await t.openRide(fixture);
  const plan = () =>
    page.evaluate(() => {
      const p = rideTest.app.currentSession.plan;
      return [p.waypoints[0].arrival, p.waypoints[1].arrival, p.finish.arrival];
    });
  const [arrival, lunch, finish] = await plan();
  await page.locator('#timeline').tap();
  const eta = page.locator('.finish .timing');
  const before = await eta.innerText();
  const sheet = page.locator('#map-detail');
  const field = sheet.locator('.break-field');
  const editor = page.locator('#break-editor');
  const input = editor.getByRole('textbox');
  await page.locator('.target .waypoint-pin').tap();
  const checkCapsule = async (label: string, inset: number) => {
    await expect(field).toHaveAccessibleName('Planned break ' + label);
    const action = field.getByText(label, { exact: true });
    await expect(action).toHaveCSS('border-top-left-radius', '999px');
    await expect(action).toHaveCSS('color', 'rgb(255, 255, 255)');
    const capsule = (await action.boundingBox())!;
    const column = (await sheet.locator('#point-data').boundingBox())!;
    expect(capsule.height).toBeGreaterThanOrEqual(44);
    const alarm = sheet.locator('.waypoint-alarm');
    let end = capsule;
    if (inset) {
      end = (await alarm.boundingBox())!;
      expect(end.width).toBeGreaterThanOrEqual(44);
      expect(end.height).toBe(capsule.height);
      expect(end.x).toBeCloseTo(capsule.x + capsule.width, 0);
      expect(end.y).toBe(capsule.y);
    } else await expect(alarm).toHaveCount(0);
    expect(end.x + end.width).toBeCloseTo(column.x + column.width - inset, 0);
  };
  await checkCapsule('Add break', 0);
  await field.tap();
  await expect(input).toHaveValue('');
  await expect(input).toHaveAttribute('placeholder', '120 or 8:00');
  await expect(editor.getByRole('status')).toBeHidden();
  await expect(editor.locator('.choice')).toHaveText([
    '10 min',
    '20 min',
    '30 min',
    '1 h'
  ]);
  await editor.getByRole('button', { name: '20 min' }).tap();
  await checkCapsule('20 min', 5);
  await expect(sheet.locator('.leave')).toBeVisible();
  await expect(eta).not.toHaveText(before);
  expect(await plan()).toEqual([arrival, lunch + 1200, finish + 1200]);
  await field.tap();
  await expect(input).toHaveValue('');
  await expect(editor.getByRole('button', { name: '20 min' })).toHaveAttribute(
    'aria-pressed',
    'true'
  );
  await input.fill('1:90');
  await input.press('Enter');
  await expect(input).toHaveAttribute('aria-invalid', 'true');
  await expect(editor.getByRole('status')).toBeVisible();
  expect(await plan()).toEqual([arrival, lunch + 1200, finish + 1200]);
  await input.fill('120');
  await editor.getByRole('button', { name: 'Save break' }).tap();
  await expect(field).toContainText('2 h');
  await field.tap();
  await expect(input).toHaveValue('');
  await input.fill('8:00');
  await input.press('Enter');
  await expect(page.locator('.target .break-plan')).toContainText('8 h break');
  expect(await plan()).toEqual([arrival, lunch + 28800, finish + 28800]);
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(await plan()).toEqual([arrival, lunch + 28800, finish + 28800]);
  await page.locator('#ride-points').tap();
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'CP1 easy' })
    .tap();
  await field.tap();
  await editor.getByText('Remove break').tap();
  await checkCapsule('Add break', 0);
  await expect(sheet.locator('.leave')).toHaveCount(0);
  expect(await plan()).toEqual([arrival, lunch, finish]);
  await sheet.getByText('Undo').tap();
  expect(await plan()).toEqual([arrival, lunch + 28800, finish + 28800]);
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  await t.openRide(fixture);
  await expect(field).toHaveCount(0);
  expect(await plan()).toEqual([arrival, lunch, finish]);
});

test('outside taps dismiss one layer and a removed GPX break stays removed', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await t.openRide(fixture);
  await page.locator('#timeline').tap();
  const lunch = page.locator('.waypoint').filter({ hasText: 'Lunch' });
  await lunch.locator('.break-plan').tap();
  const sheet = page.locator('#map-detail');
  const field = sheet.locator('.break-field');
  const editor = page.locator('#break-editor');
  await expect(sheet).toBeVisible();
  await sheet.getByRole('button', { name: 'Open in Maps' }).tap();
  await expect(page.locator('#map-options')).toBeVisible();
  await page.touchscreen.tap(6, 5);
  await expect(page.locator('#map-options')).toBeHidden();
  await expect(sheet).toBeVisible();
  await field.tap();
  await editor.getByRole('textbox').fill('120');
  await page.touchscreen.tap(6, 5);
  await expect(editor).toBeHidden();
  await expect(field).toContainText('45 min');
  await field.tap();
  await editor.getByText('Remove break').tap();
  await expect(lunch.locator('.break-plan')).toHaveCount(0);
  await page.touchscreen.tap(6, 5);
  await expect(sheet).toBeHidden();
  await expect(page.locator('#ride-timeline')).toBeVisible();
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  await page.locator('#timeline').tap();
  await expect(lunch).toBeVisible();
  await expect(lunch.locator('.break-plan')).toHaveCount(0);
});

test('editing a reached break counts only the remaining wait, passage locks it', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T12:00:00Z');
  await t.mockRideLocation();
  await t.openRide(fixture);
  await page.evaluate('sendFix(53.1435, 13.09)');
  await page.locator('#timeline').tap();
  await page.evaluate('sendFix(53.1455, 13.09)');
  const wait = () =>
    page.evaluate(() => rideTest.location.currentPosition.forecast().wait);
  const initial = await wait();
  await page.clock.setFixedTime('2027-07-23T12:10:00Z');
  await page.evaluate('sendFix(53.1455, 13.09)');
  await page.locator('.target .reached-name').tap();
  const field = page.locator('.break-field');
  await field.tap();
  await page.locator('#break-editor').getByText('30 min').tap();
  expect(await wait()).toBeCloseTo(initial - 25 * 60);
  await field.tap();
  await page.getByText('Remove break').tap();
  expect(await wait()).toBe(0);
  await page.getByText('Undo').tap();
  expect(await wait()).toBeCloseTo(initial - 25 * 60);
  await field.tap();
  await page.evaluate('sendFix(53.15, 13.09)');
  await expect(page.locator('#break-editor')).toBeHidden();
  await expect(field).toHaveCount(0);
  await expect(page.locator('#map-detail')).toContainText('30 min');
  expect(await wait()).toBe(0);
});

test('adding a break on arrival keeps the elapsed time after returning and reloading', async () => {
  const result = await t.positionScenario(
    fixture,
    `
 const cp=ride.waypoints[0];
 move(cp,0,100);
 move(cp,0,220);
 gps.editBreak(cp,600,220);
 const onArrival=gps.forecast(220).wait;
 move(cp,-180,230);
 gps.editBreak(cp,1200,230);
 const back=gps.forecast(230).next.departure;
 const resumed=new RidePosition(session);
 resumed.restore(gps.snapshot());
 resumed.update(fix(cp.lat,cp.lon,340),340);
 const after=resumed.forecast(340).wait;
 resumed.editBreak(cp,0,340);
 const removed=resumed.forecast(340).wait;
 resumed.update(fix(cp.lat+north(200),cp.lon,360),360);
 return {onArrival,back,after,removed,canEdit:resumed.editBreak(cp,600,360)};
 `
  );
  expect(result).toEqual({
    onArrival: 480,
    back: 1300,
    after: 960,
    removed: 0,
    canEdit: false
  });
});
