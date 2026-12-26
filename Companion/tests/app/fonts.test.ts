// The font controls must stay usable while the simulator has a modal open.
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';

const t = useCompanion();

test('the midpoint of every font slider selects 30 px', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  for (const group of [
    'Ride progress',
    'Planned breaks',
    'Dashboard',
    'Sheets'
  ]) {
    await page.getByText(group, { exact: true }).click();
  }
  const sliders = page.getByRole('slider');
  await expect(page.getByRole('slider', { name: 'Time labels' })).toBeVisible();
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
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const app = page.frameLocator('iframe');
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
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const app = page.frameLocator('iframe');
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
  await page.goto(t.origin + '/demo/?fonts');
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

test('font sliders update the dashboard and open sheets independently', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const app = page.frameLocator('iframe');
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
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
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
  await page.goto(t.origin + '/demo/?fonts');
  const slider = page.getByRole('slider', { name: 'Past waypoints' });
  const copy = page.getByRole('button', { name: 'Copy CSS' });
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
  await page.goto(t.origin + '/demo/?fonts');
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
