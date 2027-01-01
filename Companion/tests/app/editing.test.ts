// Property edits belong to one import. The original GPX remains available offline.
import path from 'node:path';
import { FIXTURES } from '../support/paths.ts';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';

const t = useCompanion();
const hike = 'timing/hiking-midnight.gpx';
const route = 'waypoints/cutoffs-and-stops.gpx';

async function edit(first = false) {
  const page = t.page;
  await page.locator('dialog[open] > header .edit-properties').tap();
  const notice = page.locator('#edit-notice');
  if (first) {
    await expect(notice).toBeVisible();
    await expect(notice).toContainText('on this device');
    await notice.getByRole('button', { name: 'Continue' }).tap();
  }
  await expect(notice).toBeHidden();
  await expect(page.locator('.property-editor')).toBeVisible();
}

async function apply() {
  const editor = t.page.locator('.property-editor');
  await editor.getByRole('button', { name: 'Apply' }).tap();
  await expect(editor).toBeHidden();
}

test('turnaround and shelter edits survive a reload', async () => {
  const { page } = t;
  await t.openRide(route);
  for (const kind of ['turnaround', 'shelter']) {
    await page.locator('#ride-points').tap();
    await page
      .locator('#map-list')
      .getByRole('button', { name: 'CP1 easy' })
      .tap();
    await edit(kind === 'turnaround');
    const type = page.getByRole('combobox', { name: 'Type', exact: true });
    await type.selectOption(kind);
    await apply();
    await page.reload();
    await t.expectRide(page, 'cutoffs-and-stops.gpx');
    await page.locator('#ride-points').tap();
    await page
      .locator('#map-list')
      .getByRole('button', { name: 'CP1 easy' })
      .tap();
    const label = page.locator('#point-kind');
    await expect(label).toBeVisible();
    await expect(label).toContainText(
      kind === 'turnaround' ? 'Turnaround' : 'Shelter'
    );
    await page.keyboard.press('Escape');
    await page.keyboard.press('Escape');
  }
});

test('a waypoint edit updates the timeline, list and map but not the GPX', async () => {
  const { page } = t;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await t.openRide(route);
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  const detail = page.locator('#map-detail');
  await expect(detail.locator('input')).toHaveCount(0);
  await detail.locator('.edit-properties').tap();
  await page.locator('#edit-notice').getByText('Cancel').tap();
  await expect(detail.locator('#point-title')).toHaveText('CP1 easy');
  await edit(true);
  const editor = detail.locator('.property-editor');
  await editor.locator('input[type=time]').scrollIntoViewIfNeeded();
  expect(await editor.evaluate((el) => el.scrollWidth <= el.clientWidth)).toBe(
    true
  );
  await expect(editor.getByRole('button', { name: 'Apply' })).toBeInViewport();
  await detail.getByLabel('Name', { exact: true }).fill('Cancelled');
  await detail.getByText('Cancel').tap();
  await expect(detail.locator('#point-title')).toHaveText('CP1 easy');
  await edit();
  await detail.getByLabel('Name', { exact: true }).fill('The well');
  await detail
    .getByRole('combobox', { name: 'Type', exact: true })
    .selectOption('water');
  await detail
    .getByLabel('Note', { exact: true })
    .fill('**Refill** both bottles');
  await detail.getByLabel('Cut-off time', { exact: true }).fill('10:20');
  await apply();
  await expect(detail.locator('#point-title')).toBeVisible();
  await expect(detail.locator('#point-title')).toHaveText('The well');
  await expect(detail.locator('#point-kind')).toContainText('Water');
  await expect(detail.locator('#point-note strong')).toHaveText('Refill');
  await page.keyboard.press('Escape');
  await expect(page.locator('.target strong')).toHaveText('The well');
  await expect(page.locator('.target .deadline')).toContainText('10:20');
  await t.showMapDialog(page);
  const marker = page
    .locator('#route-preview')
    .getByRole('button', { name: 'The well' });
  await expect(marker).toBeVisible();
  await expect(marker).toContainText('10:20');
  await expect(marker.locator('.map-stage-number')).toHaveCount(0);
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  await page.locator('#ride-points').tap();
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'The well' })
    .tap();
  await edit();
  await detail.getByRole('button', { name: 'Remove cut-off' }).tap();
  await apply();
  await expect(detail.locator('#point-data')).not.toContainText('Cut-off');
  await page.keyboard.press('Escape');
  await expect(page.locator('#map-list')).not.toContainText('10:20');
  const xml = await page.evaluate(async () =>
    new TextDecoder().decode((await rideTest.storage.loadRide()).file.bytes)
  );
  expect(xml).toContain('CP1 easy');
  expect(xml).not.toContain('The well');
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  await page.setInputFiles(
    '#file',
    path.join(FIXTURES, 'broken/truncated.gpx')
  );
  await expect(
    page.getByRole('dialog', { name: 'Cannot open GPX' })
  ).toBeVisible();
  await page.keyboard.press('Escape');
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(
    await page.evaluate(() => rideTest.app.currentRide.waypoints[0].name)
  ).toBe('The well');
  await t.openRide(route);
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  await expect(detail.locator('#point-title')).toHaveText('CP1 easy');
  await edit(true);
});

test('start and finish edits keep the route offset and recalculate across midnight', async () => {
  const { page } = t;
  await page.clock.setFixedTime('2027-07-23T14:00:00Z');
  await t.openRide(hike);
  await page.locator('#timeline').tap();
  await page.locator('.start .waypoint-pin').click();
  await edit(true);
  await expect(page.locator('.property-editor .field')).toHaveCSS(
    'border-top-width',
    '0px'
  );
  await page.getByLabel('Start time', { exact: true }).fill('23:50');
  await apply();
  const data = page.locator('#point-data');
  await expect(data).toBeVisible();
  await expect(data).toContainText('00:50');
  await page.keyboard.press('Escape');
  await expect(page.locator('.finish .timing')).toContainText('00:50');
  await page.locator('.finish .waypoint-pin').click();
  await edit();
  await expect(page.locator('.property-editor input[type=time]')).toHaveCount(
    1
  );
  await page.getByLabel('Finish cut-off time').fill('00:55');
  const preview = page.locator('.property-editor .preview');
  await expect(preview).toBeVisible();
  await expect(preview).toHaveText('Arrival ~00:50+1, 5 min before cut-off.');
  await apply();
  await expect(data.locator('.gap')).toContainText('5 min');
  await page.keyboard.press('Escape');
  await expect(page.locator('.finish .margin')).toContainText('+5 min');
  await page.reload();
  await t.expectRide(page, 'hiking-midnight.gpx');
  await expect(page.locator('#ride-date')).toContainText('23:50');
  expect(
    await page.evaluate(() => rideTest.app.currentRide.settings)
  ).toMatchObject({
    start: '2027-07-23T23:50:00+02:00',
    cutoff: '2027-07-24T00:55:00+02:00'
  });
});

test('the cut-off preview names the arrival and compares it across midnight', async () => {
  const { page } = t;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.clock.setFixedTime('2027-07-20T12:00:00Z');
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  await page.locator('.finish .waypoint-pin').click();
  await edit(true);
  const preview = page.locator('.property-editor .preview');
  await preview.scrollIntoViewIfNeeded();
  await expect(preview).toBeVisible();
  await expect(preview).toHaveText(
    'Arrival ~23:07, 1 h 23 min before cut-off.'
  );
  await page.getByLabel('Finish cut-off date').fill('2027-07-23');
  const time = page.getByLabel('Finish cut-off time');
  await time.fill('23:07');
  await expect(preview).toHaveText('Arrival ~23:07, exactly at cut-off.');
  await time.fill('22:37');
  await expect(preview).toHaveText('Arrival ~23:07, 30 min after cut-off.');
  await page.getByRole('button', { name: 'Remove finish cut-off' }).tap();
  await expect(preview).toBeHidden();
});

test('empty ride notes stay reachable after clearing and share the first edit notice', async () => {
  const { page } = t;
  await t.openRide(route);
  await page.locator('#timeline').tap();
  const add = async () => {
    await page.getByRole('button', { name: 'More', exact: true }).tap();
    await page.getByRole('button', { name: 'Add ride notes' }).tap();
  };
  const notes = page.locator('#ride-notes');
  const notice = page.locator('#edit-notice');
  await add();
  await expect(notice).toBeVisible();
  await expect(notes).toBeHidden();
  await notice.getByText('Cancel').tap();
  await expect(notes).toBeHidden();
  await add();
  await notice.getByText('Continue').tap();
  await expect(notes.locator('textarea')).toBeVisible();
  await apply();
  await expect(notes).toBeHidden();
  await add();
  await expect(notes.locator('textarea')).toBeVisible();
  await expect(notes.getByText('Reset notes')).toHaveCount(0);
  await notes.locator('textarea').fill('**Lights** at dusk');
  await apply();
  await expect(notes.locator('.ride-note strong')).toBeVisible();
  await expect(notes.locator('.ride-note strong')).toHaveText('Lights');
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  await page.locator('#timeline').tap();
  await page.getByRole('button', { name: 'Ride notes', exact: true }).tap();
  await edit();
  await expect(notes.locator('textarea')).toHaveValue('**Lights** at dusk');
  await notes.locator('textarea').fill('');
  await apply();
  await expect(notes).toBeHidden();
  await add();
  await expect(notes.locator('textarea')).toBeVisible();
  await expect(notes.locator('textarea')).toHaveValue('');
  await notes.getByText('Cancel').tap();
  await expect(notes).toBeHidden();
  await page.locator('.target .waypoint-pin').tap();
  await edit();
});

test('a failed write keeps the draft open and reset ride keeps the retry', async () => {
  const { page } = t;
  await t.openRide(route);
  await page.locator('#ride-points').tap();
  const pin = (name: string) =>
    page.locator('#map-list').getByRole('button', { name, exact: true });
  await pin('CP1 easy').tap();
  await edit(true);
  await page.locator('.property-editor input[type=text]').fill('Bottle refill');
  await page.evaluate(() => {
    const put = IDBObjectStore.prototype.put;
    IDBObjectStore.prototype.put = function (value, key) {
      const request = put.call(this, value, key);
      if (key === 'edits') {
        IDBObjectStore.prototype.put = put;
        request.onsuccess = () => this.transaction.abort();
      }
      return request;
    };
  });
  await page.locator('.property-editor .capsule').tap();
  const warning = page.locator('.property-editor [role=alert]');
  await expect(warning).toBeVisible();
  await expect(warning).toContainText('Could not save');
  await expect(page.locator('.property-editor input[type=text]')).toHaveValue(
    'Bottle refill'
  );
  expect(
    await page.evaluate(() => rideTest.app.currentRide.waypoints[0].name)
  ).toBe('CP1 easy');
  await apply();
  await page.keyboard.press('Escape');
  await expect(pin('Bottle refill')).toBeVisible();
  await page.keyboard.press('Escape');
  await page.locator('#settings').tap();
  await page.locator('#reset-ride').tap();
  await page.locator('#ride-reset .capsule').tap();
  await expect(page.locator('#ride-reset')).toBeHidden();
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  await page.locator('#ride-points').tap();
  await pin('Bottle refill').tap();
  await edit();
  await page.getByRole('button', { name: 'Reset point' }).tap();
  await expect(page.locator('#point-title')).toHaveText('CP1 easy');
});

test('a second tab cannot overwrite a newer edit', async () => {
  const { page } = t;
  await t.openRide(route);
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  await edit(true);
  const second = await t.context.newPage();
  await second.goto(t.url);
  await t.expectRide(second, 'cutoffs-and-stops.gpx');
  await second.locator('#timeline').click();
  await second.locator('.target .waypoint-pin').click();
  await second.locator('#map-detail .edit-properties').click();
  await second.locator('.property-editor input[type=text]').fill('New name');
  await second.locator('.property-editor .capsule').click();
  await expect(second.locator('#point-title')).toHaveText('New name');
  await page.bringToFront();
  await page.locator('.property-editor input[type=text]').fill('Older name');
  await page.locator('.property-editor .capsule').tap();
  const alert = page.locator('.property-editor [role=alert]');
  await expect(alert).toBeVisible();
  await expect(alert).toContainText('another window');
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(
    await page.evaluate(() => rideTest.app.currentRide.waypoints[0].name)
  ).toBe('New name');
});

test('a live fix preserves draft text, progress and the actual arrival forecast', async () => {
  const { page } = t;
  await t.mockRideLocation();
  await page.clock.setFixedTime('2027-07-23T05:00:00Z');
  await t.openRide(route);
  await page.locator('#ride-points').tap();
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'CP1 easy' })
    .tap();
  await edit(true);
  await page.locator('.property-editor input[type=text]').fill('Spring');
  await page.evaluate('sendFix(52.6415, 13.09)');
  await expect(page.locator('#position')).toContainText('CP1 easy');
  await apply();
  await expect(page.locator('#position')).toContainText('Spring');
  await page.keyboard.press('Escape');
  const before = await page.evaluate(
    () => rideTest.location.currentPosition.forecastOrPlan().finish.arrival
  );
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'Start', exact: true })
    .click();
  await edit();
  await page.getByLabel('Start time', { exact: true }).fill('10:45');
  await apply();
  expect(
    await page.evaluate(
      () => rideTest.location.currentPosition.forecastOrPlan().finish.arrival
    )
  ).toBe(before);
  await expect(page.locator('#position')).toContainText('26.0 km');
});

test('a file without settings can gain and lose a start time', async () => {
  const { page } = t;
  await t.openRide('tracks/two-points.gpx');
  await t.showMapDialog(page);
  await page.locator('#route-preview .start-pin').tap();
  await edit(true);
  await page.getByRole('button', { name: 'Set start time' }).tap();
  await page.getByLabel('Start date').fill('2027-08-01');
  await page.getByLabel('Start time', { exact: true }).fill('09:30');
  await apply();
  await expect(page.locator('#point-data')).toContainText('09:30');
  await edit();
  await page.getByRole('button', { name: 'Remove start time' }).tap();
  await apply();
  await page.reload();
  await t.expectRide(page, 'two-points.gpx');
  await expect(page.locator('#ride-date')).toHaveCount(0);
});

test('one finish cut-off covers the imported waypoint, edits, removal and reset', async () => {
  const { page } = t;
  await t.openRide(route);
  await page.locator('#ride-points').tap();
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'Finish', exact: true })
    .tap();
  await edit(true);
  await page.locator('.property-editor input[type=text]').fill('Town hall');
  const field = page.getByLabel('Finish cut-off time');
  await expect(page.locator('.property-editor .field')).toHaveCount(1);
  await expect(field).toHaveValue('20:00');
  await field.fill('19:00');
  await apply();
  await expect(page.locator('#point-title')).toHaveText('Town hall');
  await expect(page.locator('#point-data')).toContainText('19:00');
  await expect(page.locator('#point-data')).not.toContainText('20:00');
  await page.keyboard.press('Escape');
  await expect(page.locator('#map-list')).toContainText('19:00');
  await page.keyboard.press('Escape');
  await t.showMapDialog(page);
  await expect(
    page.locator('#route-preview').getByRole('button', { name: 'Town hall' })
  ).toContainText('19:00');
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  await page.locator('#timeline').tap();
  await page.locator('.finish .waypoint-pin').click();
  await edit();
  await expect(page.getByLabel('Finish cut-off time')).toHaveValue('19:00');
  await page.getByRole('button', { name: 'Remove finish cut-off' }).tap();
  await apply();
  await expect(page.locator('#point-data')).not.toContainText('Cut-off');
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(
    await page.evaluate(() => rideTest.app.currentSession.plan.finish.cutoff)
  ).toBeNull();
  await page.locator('#timeline').tap();
  await page.locator('.finish .waypoint-pin').click();
  await edit();
  await expect(
    page.getByRole('button', { name: 'Set finish cut-off' })
  ).toBeVisible();
  await page.getByRole('button', { name: 'Reset point' }).tap();
  await expect(page.locator('#point-data')).toContainText('20:00');
  expect(
    await page.evaluate(() => rideTest.app.currentSession.plan.finish.cutoff)
  ).toBe(Date.parse('2027-07-24T18:00:00Z') / 1000);
});

test('editing on the zoomed map keeps the camera and refreshes the selected pin', async () => {
  const { page } = t;
  await t.openRide(route);
  await t.showMapDialog(page);
  await page.locator('#zoom-in').click();
  const drawing = page.locator('.route-drawing');
  const before = await drawing.boundingBox();
  const map = page.locator('#route-preview');
  await map.getByRole('button', { name: 'Lunch', exact: true }).click();
  await edit(true);
  await page.locator('.property-editor input[type=text]').fill('Bakery');
  await page.getByRole('button', { name: 'Set cut-off' }).tap();
  await page.getByLabel('Cut-off time', { exact: true }).fill('12:40');
  await apply();
  await page.keyboard.press('Escape');
  const pin = map.getByRole('button', { name: 'Bakery', exact: true });
  await expect(pin).toBeVisible();
  await expect(pin).toContainText('12:40');
  expect((await drawing.boundingBox())!.height).toBeCloseTo(before!.height, 0);
});

test('dragging the editor header down discards the draft', async () => {
  const { page } = t;
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await t.openRide(route);
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  await edit(true);
  await page.locator('.property-editor input[type=text]').fill('Draft');
  const box = (await page.locator('.property-editor header').boundingBox())!;
  const x = box.x + box.width / 2;
  await page.mouse.move(x, box.y + 10);
  await page.mouse.down();
  await page.mouse.move(x, box.y + 195, { steps: 10 });
  await page.mouse.up();
  await expect(page.locator('#map-detail')).toBeHidden();
  await expect(page.locator('.target strong')).toHaveText('CP1 easy');
});
