// The font controls must stay usable while the simulator has a modal open.
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';

const t = useCompanion();

test('the midpoint of every font slider selects 30 px', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const sliders = page.getByRole('slider');
  await expect(sliders).toHaveCount(7);
  for (const slider of await sliders.all()) {
    await slider.click();
    await expect(slider).toHaveValue('30');
    await expect(slider).toHaveAttribute('min', '8');
    await expect(slider).toHaveAttribute('max', '52');
  }
});

test('a warning marks each size that is equal to or smaller than any earlier size', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const xs = page.getByRole('slider', { name: '--text-xs' });
  const sm = page.getByRole('slider', { name: '--text-sm' });
  const base = page.getByRole('slider', { name: '--text-base' });
  const warnings = page.getByRole('img');
  await expect(xs).toBeVisible();
  await expect(warnings).toHaveCount(0);

  await xs.fill('16');
  const warning = page.getByRole('img', {
    name: 'Use a size larger than --text-xs (16 px).'
  });
  await expect(warning).toBeVisible();
  await expect(warning).toHaveText('⚠︎');
  await expect(sm).toHaveAccessibleDescription(
    'Use a size larger than --text-xs (16 px).'
  );
  await xs.fill('19');
  await expect(sm).toHaveAccessibleDescription(
    'Use a size larger than --text-xs (19 px).'
  );
  await base.fill('15');
  await expect(warnings).toHaveCount(2);
  await base.fill('17');
  await expect(warnings).toHaveCount(2);
  await xs.fill('15');
  await expect(warnings).toHaveCount(0);
  await expect(sm).toHaveAccessibleDescription('');
  await sm.fill('17');
  await expect(warnings).toHaveCount(1);
  await page.getByRole('button', { name: 'Reset all' }).click();
  await expect(warnings).toHaveCount(0);
});

test('all later sizes must exceed the largest earlier font size', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const slider = (role: string) =>
    page.getByRole('slider', { name: '--text-' + role, exact: true });
  await slider('lg').fill('43');
  await slider('2xl').fill('29');
  await slider('3xl').fill('30');
  const warnings = page.getByRole('img');
  await expect(warnings).toHaveCount(3);
  for (const role of ['xl', '2xl', '3xl']) {
    await expect(slider(role)).toHaveAccessibleDescription(
      'Use a size larger than --text-lg (43 px).'
    );
  }
  await slider('3xl').fill('43');
  await expect(warnings).toHaveCount(3);
  await slider('3xl').fill('44');
  await expect(warnings).toHaveCount(2);
  await slider('xl').fill('45');
  await expect(slider('3xl')).toHaveAccessibleDescription(
    'Use a size larger than --text-xl (45 px).'
  );
  await slider('xl').fill('24');
  await slider('lg').fill('20');
  await expect(warnings).toHaveCount(0);
});

test('font sliders use the shared scale and update the live ride and open sheets', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const app = page.frameLocator('iframe');
  const title = app.locator('#ride-title');
  await expect(title).toBeVisible();
  await expect(title).toHaveText('Evening ride');
  const defaults = {
    xs: 14,
    sm: 16,
    base: 18,
    lg: 20,
    xl: 24,
    '2xl': 28,
    '3xl': 38
  };
  for (const [size, pixels] of Object.entries(defaults)) {
    const slider = page.getByRole('slider', {
      name: '--text-' + size,
      exact: true
    });
    await expect(slider).toHaveValue(String(pixels));
    await slider.press('ArrowRight');
    await expect(app.locator('html')).toHaveCSS(
      '--text-' + size,
      (pixels + 1) / 16 + 'rem'
    );
  }
  await expect(title).toHaveCSS('font-size', '39px');
  await app.locator('#settings').tap();
  const heading = app.locator('#settings-title');
  await expect(heading).toBeVisible();
  await expect(heading).toHaveText('Settings');
  const xl = page.getByRole('slider', { name: '--text-xl', exact: true });
  await xl.fill('28');
  await expect(heading).toHaveCSS('font-size', '28px');
  const compare = page.getByRole('button', { name: 'Show defaults' });
  await compare.click();
  await expect(heading).toHaveCSS('font-size', '24px');
  await compare.click();
  await expect(heading).toHaveCSS('font-size', '28px');
  await page.getByRole('button', { name: 'Reset all' }).click();
  await expect(heading).toBeVisible();
  await expect(heading).toHaveCSS('font-size', '24px');
  await expect(xl).toHaveValue('24');
  await expect(title).toHaveCSS('font-size', '38px');
});

test('dashboard numbers grow back after a large size forced them to shrink', async () => {
  await t.publish('sim');
  const page = t.page;
  await page.setViewportSize({ width: 1100, height: 900 });
  await page.goto(t.origin + '/demo/?fonts');
  const number = page.frameLocator('iframe').locator('.ride-stats b').first();
  const slider = page.getByRole('slider', { name: '--text-2xl' });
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
  const slider = page.getByRole('slider', { name: '--text-base' });
  await slider.fill('19');
  await page.getByRole('button', { name: 'Copy CSS' }).tap();
  await expect(page.locator('body')).toHaveAttribute(
    'data-copied',
    /--text-base: 1\.1875rem;/
  );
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
  await page.getByRole('slider', { name: '--text-3xl' }).fill('40');
  await page.getByRole('button', { name: 'Copy CSS' }).tap();
  const css = page.getByRole('textbox', { name: 'CSS to copy' });
  await expect(css).toBeVisible();
  await expect(css).toBeInViewport({ ratio: 0.9 });
  await expect(css).toHaveValue(/--text-3xl: 2\.5rem;/);
  const selection = () =>
    css.evaluate(
      (el: HTMLTextAreaElement) => el.selectionEnd - el.selectionStart
    );
  const length = (await css.inputValue()).length;
  await expect.poll(selection).toBe(length);
  await css.tap();
  await expect.poll(selection).toBe(length);
});
