// The same break editor from the list, the timeline and a reached waypoint.
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { FIXTURES } from '../support/paths.ts';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion, rideSaved } from '../support/companion.ts';

const t = useCompanion();
const fixture = 'waypoints/cutoffs-and-stops.gpx';

test('damaged break durations leave the GPX stops intact alongside valid edits', async () => {
  const page = t.page;
  await t.openRide(fixture);
  await page.evaluate(async () => {
    const [checkpoint, lunch, , hotel] = rideTest.app.currentRide.waypoints;
    const { file } = await rideTest.storage.loadRide();
    await rideTest.storage.updateRide(file.id, {
      breaks: { [checkpoint.id]: 600, [lunch.id]: -60, [hotel.id]: 61 }
    });
  });
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(
    await page.evaluate(() => {
      const [checkpoint, lunch, , hotel] = rideTest.app.currentRide.waypoints;
      return [checkpoint.stop, lunch.stop, hotel.stop];
    })
  ).toEqual([600, 45 * 60, 480 * 60]);
});

test('a break changes later times and survives a reload until the file is replaced', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T04:00:00Z');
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
  const apply = editor.locator('.action button');
  await page.locator('.target .waypoint-pin').tap();
  await expect(sheet).toHaveCSS('transform', 'none');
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
  await expect(editor.locator('.presets button')).toHaveText([
    '10 min',
    '20 min',
    '30 min',
    '1 h'
  ]);
  await editor.getByRole('button', { name: '20 min', exact: true }).tap();
  await apply.tap();
  await checkCapsule('20 min', 5);
  await expect(sheet.locator('.leave')).toBeVisible();
  await expect(eta).not.toHaveText(before);
  expect(await plan()).toEqual([arrival, lunch + 1200, finish + 1200]);
  await field.tap();
  await expect(editor.locator('.presets [aria-pressed=true]')).toHaveText(
    '20 min'
  );
  await editor.locator('#break-hour').press('2');
  await editor.locator('#break-minute').press('Home');
  expect(await plan()).toEqual([arrival, lunch + 1200, finish + 1200]);
  await apply.tap();
  await expect(field).toContainText('2 h');
  await field.tap();
  await editor.locator('#break-hour').press('8');
  await apply.tap();
  await expect(page.locator('.target .break-plan')).toContainText('8 h break');
  expect(await plan()).toEqual([arrival, lunch + 28800, finish + 28800]);
  await rideSaved(page);
  await page.reload();
  await t.expectRide(page, 'cutoffs-and-stops.gpx');
  expect(await plan()).toEqual([arrival, lunch + 28800, finish + 28800]);
  await page.locator('#ride-points').tap();
  await page
    .locator('#map-list')
    .getByRole('button', { name: 'CP1 easy' })
    .tap();
  await field.tap();
  await editor.getByRole('button', { name: 'Remove break' }).tap();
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
  await expect(editor).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(editor).toBeVisible();
  await editor.locator('#break-hour').press('2');
  await page.touchscreen.tap(6, 5);
  await expect(editor).toBeHidden();
  await expect(field).toContainText('45 min');
  await field.tap();
  await editor.getByRole('button', { name: 'Remove break' }).tap();
  await expect(lunch.locator('.break-plan')).toHaveCount(0);
  await page.touchscreen.tap(6, 5);
  await expect(sheet).toBeHidden();
  await expect(page.locator('#ride-timeline')).toBeVisible();
  await rideSaved(page);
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
  await page
    .locator('#break-editor')
    .getByRole('button', { name: '30 min', exact: true })
    .tap();
  await expect(page.locator('.spent')).toContainText('elapsed');
  const eta = await page
    .locator('#cutoff-list .proposed')
    .first()
    .textContent();
  await page.locator('#break-editor .action button').tap();
  await expect(page.locator('.finish .timing')).toContainText(
    eta!.replace('+', ' +')
  );
  expect(await wait()).toBeCloseTo(initial - 25 * 60);
  await field.tap();
  await page.getByRole('button', { name: 'Remove break' }).tap();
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
 const preview=gps.previewBreak(cp,1200,230);
 const unchanged=cp.stop;
 gps.editBreak(cp,1200,230);
 const back=gps.forecast(230).next.departure;
 const resumed=new RidePosition(session);
 resumed.restore(gps.snapshot());
 resumed.update(fix(cp.lat,cp.lon,340),340);
 const after=resumed.forecast(340).wait;
 resumed.editBreak(cp,0,340);
 const removed=resumed.forecast(340).wait;
 resumed.update(fix(cp.lat+north(200),cp.lon,360),360);
 return {preview:preview.proposed.next.departure,unchanged,onArrival,back,after,removed,canEdit:resumed.editBreak(cp,600,360)};
 `
  );
  expect(result).toEqual({
    preview: 1300,
    unchanged: 600,
    onArrival: 480,
    back: 1300,
    after: 960,
    removed: 0,
    canEdit: false
  });
});

test('only a confirmed passage removes earlier breaks from the forecast', async () => {
  const result = await t.positionScenario(
    fixture,
    `
 const [cp,lunch,next]=ride.waypoints;
 const now=Date.parse('2027-07-23T12:00:00Z')/1000;
 const lat=lunch.lat+north(5000);
 const results={};
 for (const [name,east] of [['far off track',1000000],['passed on track',0],['detour',1000000]]) {
  const rider=new RidePosition(session);
  if(name==='detour') rider.update(fix(lat,lunch.lon,now-60),now-60);
  const lon=lunch.lon+north(east)/Math.cos(lat*Math.PI/180);
  const state=rider.update(fix(lat,lon,now),now);
  // Around the editor, which refuses a waypoint passed on the track.
  const after=(point,seconds)=>{
   const prior=point.stop??0;
   session.setBreak(point,seconds);
   const forecast=rider.forecast(now);
   session.setBreak(point,prior);
   return forecast;
  };
  results[name]={
   status:state.status,
   target:state.target.name,
   editable:rider.canEditBreak(lunch),
   before:rider.forecast(now),
   added:after(cp,3600),
   extended:after(lunch,7200),
   removed:after(lunch,0),
   ahead:after(next,3600)
  };
 }
 return results;
 `
  );
  const first = result['far off track'];
  expect(first).toMatchObject({
    status: 'off-track',
    target: 'CP1 easy',
    editable: true
  });
  expect(first.before.finish.stops).toBe(8 * 3600 + 2700);
  expect(first.added.finish.stops).toBe(9 * 3600 + 2700);
  expect(first.extended.finish.stops).toBe(10 * 3600);
  expect(first.removed.finish.stops).toBe(8 * 3600);
  expect(result['passed on track'].status).toBe('on-track');
  expect(result.detour.status).toBe('off-track');
  for (const { target, editable, before, added, extended, removed, ahead } of [
    result['passed on track'],
    result.detour
  ]) {
    expect(target).toBe('CP2 tight');
    expect(editable).toBe(false);
    // Only the eight hours at the hotel are still ahead, not lunch.
    expect(before.finish.stops).toBe(8 * 3600);
    expect(before.wait).toBe(0);
    for (const forecast of [added, extended, removed])
      expect(forecast).toEqual(before);
    // The same hour at the next waypoint does count.
    expect(ahead.finish.stops).toBe(9 * 3600);
    expect(ahead.finish.arrival).toBeCloseTo(before.finish.arrival + 3600);
  }
});

test('the break wheels use the available height above three cut-offs', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 660 });
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  await page.locator('.break-field').tap();
  const editor = page.locator('#break-editor');
  await expect(editor).toBeInViewport({ ratio: 1 });
  const hours = editor.locator('#break-hour');
  const minutes = editor.locator('#break-minute');
  for (const [height, minimum] of [
    [660, 144],
    [710, 176]
  ]) {
    await page.setViewportSize({ width: 402, height });
    const size = (await hours.boundingBox())!.height;
    expect(size).toBeGreaterThanOrEqual(minimum);
    expect((await minutes.boundingBox())!.height).toBe(size);
    expect((await editor.boundingBox())!.y).toBeGreaterThanOrEqual(44);
    await expect(editor.locator('.deadline')).toHaveCount(3);
    await expect(editor.locator('.deadline').last()).toBeInViewport({
      ratio: 1
    });
    await expect(editor.locator('.action button')).toBeInViewport({ ratio: 1 });
  }
});

test('the break wheels preview later arrivals without committing the duration', async () => {
  const page = t.page;
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
  await page.locator('.break-field').tap();
  const editor = page.locator('#break-editor');
  await expect(editor.locator('#break-minute .chosen')).toHaveText('30');
  await expect(editor.locator('.break-total')).toContainText('18:45');
  await expect(editor.locator('.break-total')).toHaveCSS(
    'background-image',
    /repeating-linear-gradient/
  );
  const list = editor.locator('#cutoff-list');
  await expect(list.locator('li:not([inert]) .name')).toHaveText([
    'Finish',
    'CP3 missed',
    'CP2 tight'
  ]);
  await expect(list.locator('.current')).toHaveText([
    '23:07',
    '22:03',
    '20:40'
  ]);
  await expect(list.locator('.proposed')).toHaveText([
    '23:37',
    '22:33',
    '21:10'
  ]);
  await expect(list.locator('.late')).toHaveText(['−48 min', '−20 min']);
  await editor.getByText('20 min', { exact: true }).tap();
  await expect(list.locator('.proposed')).toHaveText([
    '23:27',
    '22:23',
    '21:00'
  ]);
  await expect(page.locator('.finish .timing')).toContainText('23:07');
  await page.keyboard.press('Escape');
  await expect(page.locator('.break-action')).toContainText('Add break');
});

// A first stop before all three deadlines leaves two visible and a gap.
async function openBeforeCP1(transform = (source: string) => source) {
  const page = t.page;
  await page.goto(t.url);
  const source = readFileSync(
    path.join(FIXTURES, 'waypoints/evening-ride.gpx'),
    'utf8'
  ).replace(
    '<wpt ',
    '<wpt lat="53.100500" lon="13.090000"><name>Inn</name></wpt><wpt '
  );
  await page.setInputFiles('#file', {
    name: 'stages.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(transform(source))
  });
  await t.expectRide(page, 'stages.gpx');
  await page.locator('#timeline').tap();
  await page.locator('.target .waypoint-pin').tap();
}

test('the break action stays visible with Safari controls and an expanded list', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 402, height: 660 });
  await page.clock.setFixedTime('2027-07-23T15:00:00Z');
  await openBeforeCP1();
  await page.locator('.break-field').tap();
  const action = page.locator('#break-editor .action button');
  const more = page.locator('.break-more');
  await expect(action).toBeInViewport({ ratio: 1 });
  await expect(more).toBeInViewport({ ratio: 1 });
  await more.tap();
  await page.locator('#cutoff-list .extra .name').scrollIntoViewIfNeeded();
  await expect(page.locator('#cutoff-list .extra .name')).toBeInViewport();
  await page.setViewportSize({ width: 320, height: 568 });
  await expect(action).toBeInViewport({ ratio: 1 });
  await page.locator('#cutoff-list .stop').last().scrollIntoViewIfNeeded();
  await expect(page.locator('#break-heading')).toBeInViewport({ ratio: 1 });
  await expect(action).toBeInViewport({ ratio: 1 });
  await page.keyboard.press('Escape');
  await page.locator('.break-field').tap();
  await expect(page.locator('#break-hour')).toBeInViewport({ ratio: 1 });
  await expect(more).toBeVisible();
  await expect(action).toBeInViewport({ ratio: 1 });
});

test('the break editor shows the next two deadlines first and expands in route order', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await openBeforeCP1();
  await page.locator('.break-field').tap();
  const sheet = page.locator('#break-editor');
  const stops = sheet.locator('li:not([inert]) .name');
  const more = sheet.locator('.break-more');
  const gap = sheet.locator('li:first-child');
  const connector = () =>
    gap.evaluate((el) => getComputedStyle(el, '::before').backgroundImage);
  await expect(stops).toHaveText(['Finish', 'CP2 tight', 'CP1 easy']);
  await expect(sheet.locator('.name').filter({ hasText: 'Water' })).toHaveCount(
    0
  );
  await expect(more).toHaveText('1 more stop');
  await expect(sheet.locator('li:not([inert]) .name, .break-more')).toHaveText([
    'Finish',
    '1 more stop',
    'CP2 tight',
    'CP1 easy'
  ]);
  await expect(sheet.locator('.deadline sup')).toHaveText('+1');
  expect(await connector()).toContain('radial-gradient');

  await more.tap();
  await expect(stops).toHaveText([
    'Finish',
    'CP3 missed',
    'CP2 tight',
    'CP1 easy'
  ]);
  await sheet.locator('.extra .name').scrollIntoViewIfNeeded();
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
  await page.locator('.break-field').tap();
  await expect(more).toBeVisible();
  expect(await connector()).toContain('radial-gradient');
});

test('each gap opens only the stops at that point in the route', async () => {
  const page = t.page;
  await openBeforeCP1((source) =>
    source.replace('kind="water"', 'kind="water" stage="true"')
  );
  await page.locator('.break-field').tap();
  const list = page.locator('#cutoff-list');
  const rows = list.locator('li:not([inert]) .name, .break-more');
  await expect(rows).toHaveText([
    'Finish',
    '1 more stop',
    'CP2 tight',
    '1 more stop',
    'CP1 easy'
  ]);
  await list.locator('.break-more').last().tap();
  await expect(rows).toHaveText([
    'Finish',
    '1 more stop',
    'CP2 tight',
    'Water',
    'CP1 easy'
  ]);
  await list.locator('.break-more').tap();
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
  await openBeforeCP1((source) => source.replace(/ cutoff="[^"]+"/g, ''));
  await page.locator('.break-field').tap();
  const list = page.locator('#cutoff-list');
  await expect(list.locator('li:not([inert]) .name')).toHaveText([
    'Finish',
    'CP2 tight',
    'CP1 easy'
  ]);
  await expect(list.locator('.deadline')).toHaveCount(0);
});

test('dragging a sheet header dismisses only that sheet and discards edits', async () => {
  const page = t.page;
  await t.openRide(fixture);
  await page.locator('#timeline').tap();
  await page
    .locator('.waypoint')
    .filter({ hasText: 'Lunch' })
    .locator('.break-plan')
    .tap();
  const detail = page.locator('#map-detail');
  const field = detail.locator('.break-field');
  await field.tap();
  const editor = page.locator('#break-editor');
  await editor.locator('#break-hour').press('2');
  await expect(editor).toBeInViewport({ ratio: 1 });
  const header = editor.locator('header');
  await expect(header).toHaveCSS('touch-action', 'none');
  const box = (await header.boundingBox())!;
  const x = box.x + box.width / 2;
  const y = box.y + 10;
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x, y + 18, { steps: 3 });
  expect((await header.boundingBox())!.y).toBeCloseTo(box.y + 18, 0);
  await page.mouse.up();
  await expect(editor).toHaveCSS('transform', 'none');
  await expect(editor).toBeVisible();

  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x, y + 160, { steps: 6 });
  await page.mouse.up();
  await expect(editor).toBeHidden();
  await expect(field).toContainText('45 min');
  await expect(detail).toBeVisible();

  // Starting on a control must never drag the sheet, even after leaving it.
  const maps = (await detail.locator('.maps').boundingBox())!;
  await page.mouse.move(maps.x + 20, maps.y + 20);
  await page.mouse.down();
  await page.mouse.move(maps.x + 20, maps.y + 150, { steps: 5 });
  await expect(detail).toHaveCSS('transform', 'none');
  await page.mouse.up();
  await expect(page.locator('#map-options')).toBeHidden();

  await page.emulateMedia({ reducedMotion: 'reduce' });
  const title = (await detail.locator('h2').boundingBox())!;
  await page.mouse.move(title.x + 10, title.y + 5);
  await page.mouse.down();
  await page.mouse.move(title.x + 10, title.y + 160, { steps: 5 });
  await page.mouse.up();
  await expect(detail).toBeHidden();
  await expect(page.locator('#ride-timeline')).toBeVisible();
});
