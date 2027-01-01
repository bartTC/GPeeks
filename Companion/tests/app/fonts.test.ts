// The font controls must stay usable while the simulator has a modal open.
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

async function openPreview() {
  await t.publish('sim');
  await t.page.setViewportSize({ width: 1100, height: 900 });
  await t.page.goto(t.origin + '/demo/fonts.html');
  return t.page.frameLocator('iframe');
}

async function resize(name: string, selector: string, pixels: number) {
  const page = t.page;
  await page.getByRole('searchbox').fill(name);
  await page.getByRole('slider', { name, exact: true }).fill(String(pixels));
  const target = page.frameLocator('iframe').locator(selector).first();
  await expect(target).toBeVisible();
  await expect(target).toHaveCSS('font-size', pixels + 'px');
}

test('the midpoint of every font slider selects 30 px', async () => {
  await openPreview();
  const page = t.page;
  await expect(page.getByRole('slider', { name: 'Time labels' })).toBeVisible();
  for (const group of await page.locator('details').all()) {
    if (!(await group.evaluate((el) => el.hasAttribute('open')))) {
      await group.locator('summary').click();
    }
  }
  const sliders = page.getByRole('slider');
  await expect(page.getByRole('slider', { name: /^--text-/ })).toHaveCount(0);
  for (const slider of await sliders.all()) {
    await slider.scrollIntoViewIfNeeded();
    await slider.click();
    await expect(slider).toHaveValue('30');
    await expect(slider).toHaveAttribute('min', '8');
    await expect(slider).toHaveAttribute('max', '52');
  }
});

test('waypoint sizes follow the active leg as the rider passes a stop', async () => {
  const app = await openPreview();
  const page = t.page;
  const slider = (name: string) =>
    page.getByRole('slider', { name, exact: true });
  await expect(slider('Active waypoint')).toHaveValue('24');
  await expect(slider('Past waypoints')).toHaveValue('18');
  await expect(slider('Upcoming waypoints')).toHaveValue('18');
  await slider('Active waypoint').fill('27');
  await slider('Past waypoints').fill('15');
  await slider('Upcoming waypoints').fill('21');
  await app.locator('#timeline').tap();
  const active = app.locator('.target strong');
  const previous = app.locator('.previous strong');
  await expect(active).toBeVisible();
  await expect(active).toHaveText('CP1 easy');
  await expect(active).toHaveCSS('font-size', '27px');
  await expect(previous).toHaveCSS('font-size', '15px');
  await expect(app.locator('.upcoming strong').last()).toHaveCSS(
    'font-size',
    '21px'
  );
  await app.locator('#sim-toggle').tap();
  await app.locator('#sim-distance').fill('40000');
  await expect(active).toHaveText('Water');
  await expect(active).toHaveCSS('font-size', '27px');
  await expect(previous).toHaveText('CP1 easy');
  await expect(previous).toHaveCSS('font-size', '15px');
  await expect(app.locator('#passed .start strong')).toHaveCSS(
    'font-size',
    '15px'
  );
  await expect(app.locator('.finish strong')).toHaveCSS('font-size', '21px');
});

test('time labels, clock values and leg distances can be sized independently', async () => {
  const app = await openPreview();
  const page = t.page;
  await app.locator('#timeline').tap();
  const label = app.locator('.target dt').first();
  const arrival = app.locator('.target dd.timing');
  const leg = app.locator('.leg.current');
  await expect(label).toBeVisible();
  await expect(label).toHaveCSS('font-size', '14px');
  await page
    .getByRole('slider', { name: 'Time labels', exact: true })
    .fill('19');
  await expect(label).toHaveCSS('font-size', '19px');
  await expect(arrival).toHaveCSS('font-size', '20px');
  await expect(leg).toHaveCSS('font-size', '14px');
  await page.getByRole('slider', { name: 'Arrival times' }).fill('23');
  await expect(arrival).toHaveCSS('font-size', '23px');
  await expect(app.locator('.target dd.deadline')).toHaveCSS(
    'font-size',
    '18px'
  );
  await expect(app.locator('.target dd.margin')).toHaveCSS('font-size', '16px');
  await expect(app.locator('html')).toHaveCSS('--text-xs', /^0?\.875rem$/);
});

test('notes and planned breaks keep their sizes when their groups close', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await page.goto(t.origin + '/demo/fonts.html');
  const app = page.frameLocator('iframe');
  await expect(app.locator('#ride-title')).toHaveText('Evening ride');
  await app
    .locator('#file')
    .setInputFiles(path.join(FIXTURES, 'waypoints/side-panel.gpx'));
  await expect(app.locator('#ride-title')).toHaveText('Side panel');
  await app.locator('#timeline').tap();
  const note = app.locator('.target .note');
  const duration = app.locator('.target .break-plan .duration');
  await expect(note).toBeVisible();
  await expect(note).toHaveText('Tap behind the chapel');
  await expect(duration).toBeVisible();
  await expect(duration).toHaveText('10 min break');
  await page.getByRole('slider', { name: 'Active note' }).fill('20');
  await page.getByText('Waypoints', { exact: true }).click();
  await page.getByText('Planned breaks', { exact: true }).click();
  await page.getByRole('slider', { name: 'Active break' }).fill('17');
  await page.getByText('Planned breaks', { exact: true }).click();
  await expect(note).toHaveCSS('font-size', '20px');
  await expect(duration).toHaveCSS('font-size', '17px');
  await expect(app.locator('.target strong')).toHaveCSS('font-size', '24px');
  await expect(app.locator('#pace .duration')).toHaveCSS('font-size', '16px');
  await page.getByRole('button', { name: 'Reset all' }).click();
  await expect(note).toHaveCSS('font-size', '24px');
  await expect(duration).toHaveCSS('font-size', '18px');
});

test('waypoint details size the margin, planned break label and action separately', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await page.goto(t.origin + '/demo/fonts.html');
  const app = page.frameLocator('iframe');
  await app.locator('#timeline').tap();
  await app.locator('.target .waypoint-pin').tap();
  const sheet = app.locator('#map-detail');
  const margin = sheet.locator('.gap b');
  const label = sheet.getByText('Planned break', { exact: true });
  const action = sheet.getByText('Add break', { exact: true });
  await expect(margin).toBeVisible();
  await expect(margin).toHaveText(/1 h 45 min/);
  await expect(label).toBeVisible();
  await expect(action).toBeVisible();
  await page.getByText('Waypoint details', { exact: true }).click();
  const slider = (name: string) =>
    page.getByRole('slider', { name, exact: true });
  await slider('Margin value').fill('20');
  await slider('Planned break label').fill('15');
  await slider('Add break button').fill('21');
  await expect(margin).toHaveCSS('font-size', '20px');
  await expect(label).toHaveCSS('font-size', '15px');
  await expect(action).toHaveCSS('font-size', '21px');
  await expect(sheet.locator('.interval b').first()).toHaveCSS(
    'font-size',
    '24px'
  );
  await expect(app.locator('.target dd.margin')).toHaveCSS('font-size', '16px');
  await page.getByRole('button', { name: 'Reset all' }).click();
  await expect(margin).toHaveCSS('font-size', '16px');
  await expect(label).toHaveCSS('font-size', '18px');
  await expect(action).toHaveCSS('font-size', '18px');
});

test('the More menu, position menu and map links have independent sizes', async () => {
  const app = await openPreview();
  const page = t.page;
  await app.locator('#timeline').tap();
  const more = app.getByRole('button', { name: 'More', exact: true });
  await more.tap();
  const map = app.getByRole('button', { name: 'Map', exact: true });
  await expect(map).toBeVisible();
  await page.getByText('Menus and pop-ups', { exact: true }).click();
  const slider = (name: string) =>
    page.getByRole('slider', { name, exact: true });
  await slider('More menu').fill('21');
  await expect(map).toHaveCSS('font-size', '21px');
  await expect(app.getByText('Back to dashboard', { exact: true })).toHaveCSS(
    'font-size',
    '21px'
  );
  await map.press('Escape');
  await app.locator('#rider').tap();
  const position = app.getByRole('dialog', { name: 'Position options' });
  await expect(position).toBeVisible();
  const subtitle = position.getByText('Waypoint details', { exact: true });
  await expect(subtitle).toHaveCSS('font-size', '14px');
  await slider('Position menu titles').fill('19');
  await slider('Position menu subtitles').fill('15');
  await expect(subtitle).toHaveCSS('font-size', '15px');
  await expect(position.locator('button span').first()).toHaveCSS(
    'font-size',
    '19px'
  );
  await position.press('Escape');
  await app.locator('.target .waypoint-pin').tap();
  await app.getByRole('button', { name: 'Open in Maps' }).tap();
  const link = app.getByRole('link', { name: 'Google Maps' });
  await expect(link).toBeVisible();
  await expect(link).toHaveCSS('font-size', '18px');
  await slider('Open in Maps links').fill('20');
  await expect(link).toHaveCSS('font-size', '20px');
});

test('filtering by group or text keeps edits outside the results', async () => {
  await openPreview();
  const page = t.page;
  const search = page.getByRole('searchbox');
  await expect(search).toBeVisible();
  await search.fill('popups');
  await expect(page.getByRole('slider')).toHaveCount(4);
  await search.fill('back to dashboard');
  const menu = page.getByRole('slider', { name: 'More menu' });
  await expect(menu).toBeVisible();
  await expect(page.getByRole('slider')).toHaveCount(1);
  await menu.fill('22');
  await search.fill('WAYPOINT DETAILS');
  await expect(menu).toBeHidden();
  await expect(
    page.getByRole('slider', { name: 'Add break button' })
  ).toBeVisible();
  await search.fill('nonsense');
  await expect(page.getByText('No matching labels')).toBeVisible();
  await search.fill('more menu');
  await expect(menu).toHaveValue('22');
  await search.clear();
  await page.getByRole('button', { name: 'Reset all' }).click();
  await search.fill('more menu');
  await expect(menu).toHaveValue('18');
});

test('settings, the waypoint list and the map use separate label groups', async () => {
  const app = await openPreview();
  await app.locator('#settings').tap();
  await resize('Appearance choices', '#appearance label span', 15);
  await resize('Distance choices', '#distances select', 19);
  await resize('Distance explanations', '#distances p', 16);
  await app.getByRole('button', { name: 'Close settings' }).tap();
  await app.locator('#ride-points').tap();
  await resize('Finish distance', '#map-list .first .proposed', 21);
  await resize('Stop names', '#map-list .stop:not(.first) .name', 19);
  await resize('List cut-offs', '#map-list .deadline', 17);
  await app.getByRole('button', { name: 'Close list' }).tap();
  await app.locator('#timeline').tap();
  await app.getByRole('button', { name: 'More', exact: true }).tap();
  await app.getByRole('button', { name: 'Map', exact: true }).tap();
  await resize('Pin cut-offs', '#map-stage .map-cutoff', 16);
  await resize('Start pin', '#map-stage .map-start', 15);
});

test('the ride overview separates its figures, time breakdown and settings', async () => {
  const app = await openPreview();
  await app.locator('#timeline').tap();
  await app.locator('#rider').tap();
  await app.getByRole('button', { name: 'Ride overview ETA and stops' }).tap();
  await resize('Overview numbers', '.eta', 23);
  await resize('Surface legend', '.surface-legend span', 15);
  await resize('Time remaining label', 'tfoot th', 19);
  await resize('Time breakdown values', 'tbody td:last-child', 17);
  await app.locator('dialog[open] summary').tap();
  await resize('Ride setting values', 'details dd', 15);
});

test('alarm, speed and break controls keep independent labels', async () => {
  const app = await openPreview();
  await app.locator('#timeline').tap();
  await resize('Playback clock', '#sim-clock', 17);
  await app.getByRole('button', { name: 'Alarm', exact: true }).tap();
  await resize('Alarm presets', '#alarm-options button', 16);
  await resize('Set alarm button', '#set-alarm', 19);
  await app.getByRole('button', { name: 'Close alarm' }).tap();
  await app.locator('#pace').tap();
  await resize('Speed units', '.speed-sheet[open] .speed-unit', 17);
  await resize('Forecast arrivals', '#speed-finish', 19);
  await app.getByRole('button', { name: 'Close speed' }).tap();
  await app.locator('.target .waypoint-pin').tap();
  await app.getByText('Add break', { exact: true }).tap();
  await resize('Break presets', '#break-editor .presets button', 15);
  await resize('Save break button', '#break-editor .action button', 21);
});

test('font sliders update the dashboard and open sheets independently', async () => {
  const app = await openPreview();
  const page = t.page;
  const title = app.locator('#ride-title');
  await expect(title).toBeVisible();
  await expect(title).toHaveText('Evening ride');
  await page.getByText('Dashboard', { exact: true }).click();
  const rideTitle = page.getByRole('slider', { name: 'Ride title' });
  await expect(rideTitle).toHaveValue('38');
  await rideTitle.press('ArrowRight');
  await expect(title).toHaveCSS('font-size', '39px');
  await app.locator('#settings').tap();
  const heading = app.locator('#settings-title');
  await expect(heading).toBeVisible();
  await expect(heading).toHaveText('Settings');
  await page.getByText('Sheets', { exact: true }).click();
  const titles = page.getByRole('slider', { name: 'Sheet titles' });
  await titles.fill('28');
  await expect(heading).toHaveCSS('font-size', '28px');
  const compare = page.getByRole('button', { name: 'Show defaults' });
  await compare.click();
  await expect(heading).toHaveCSS('font-size', '24px');
  await compare.click();
  await expect(heading).toHaveCSS('font-size', '28px');
  await page.getByRole('button', { name: 'Reset all' }).click();
  await expect(heading).toBeVisible();
  await expect(heading).toHaveCSS('font-size', '24px');
  await expect(titles).toHaveValue('24');
  await expect(title).toHaveCSS('font-size', '38px');
});

test('dashboard numbers grow back after a large size forced them to shrink', async () => {
  await openPreview();
  const page = t.page;
  const number = page.frameLocator('iframe').locator('.ride-stats b').first();
  await page.getByText('Dashboard', { exact: true }).click();
  const slider = page.getByRole('slider', { name: 'Dashboard numbers' });
  await expect(number).toHaveCSS('font-size', '28px');
  await slider.fill('42');
  await expect(number).toHaveCSS('font-size', '24px');
  // Let the resize caused by the fallback finish before moving the slider again.
  await number.evaluate(
    () =>
      new Promise<void>((resolve) =>
        requestAnimationFrame(() => requestAnimationFrame(() => resolve()))
      )
  );
  await slider.fill('26');
  await expect(number).toHaveCSS('font-size', '26px');
  await page.getByRole('button', { name: 'Reset all' }).tap();
  await expect(number).toHaveCSS('font-size', '28px');
});

test('font changes can be copied in rem and disappear on reload', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'clipboard', {
      value: {
        writeText: async (css: string) => (document.body.dataset.copied = css)
      }
    });
  });
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  // The built page names its script before its style sheets, so on a slow
  // connection the script is there first. The sliders must still start at the
  // sizes of the style sheet, with nothing to copy.
  await page.route('**/*.css', async (route) => {
    if (route.request().frame() === page.mainFrame())
      await new Promise((resolve) => setTimeout(resolve, 500));
    await route.continue();
  });
  await page.goto(t.origin + '/demo/fonts.html');
  const slider = page.getByRole('slider', { name: 'Past waypoints' });
  const copy = page.getByRole('button', { name: 'Copy CSS' });
  await expect(slider).toHaveValue('18');
  await expect(copy).toBeDisabled();
  await slider.fill('19');
  await copy.tap();
  await expect(page.locator('body')).toHaveAttribute(
    'data-copied',
    /^#timeline-track .*strong \{ font-size: 1\.1875rem; \}$/
  );
  await slider.fill('18');
  await expect(copy).toBeDisabled();
  await slider.fill('16');
  await page.reload();
  await expect(slider).toHaveValue('18');
});

test('the phone preview offers selectable CSS when clipboard access is unavailable', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'clipboard', { value: undefined });
  });
  await page.goto(t.origin + '/demo/fonts.html');
  await expect(page.frameLocator('iframe').locator('#portrait')).toBeHidden();
  await page.getByText('Dashboard', { exact: true }).tap();
  await page.getByRole('slider', { name: 'Ride title' }).fill('40');
  await page.getByRole('button', { name: 'Copy CSS' }).tap();
  const css = page.getByRole('textbox', { name: 'CSS to copy' });
  await expect(css).toBeVisible();
  await expect(css).toBeInViewport({ ratio: 0.9 });
  await expect(css).toHaveValue(/#ride-title .*font-size: 2\.5rem;/);
  const selection = () =>
    css.evaluate(
      (el: HTMLTextAreaElement) => el.selectionEnd - el.selectionStart
    );
  const length = (await css.inputValue()).length;
  await expect.poll(selection).toBe(length);
  await css.tap();
  await expect.poll(selection).toBe(length);
});
