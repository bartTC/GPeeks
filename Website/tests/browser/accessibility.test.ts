import { globSync } from 'node:fs';
import { test, expect, violations } from '../support/browser.ts';

const routes = globSync('**/*.html', { cwd: 'dist' })
	.sort()
	.map((path) => '/' + path.replace(/index\.html$/, ''))
	.filter((route) => route !== '/styleguide/');
if (!routes.includes('/'))
	throw Error('Build the website before running accessibility checks');

for (const route of routes) {
	test('WCAG checks on ' + route, async ({ page }) => {
		await page.emulateMedia({ reducedMotion: 'reduce' });
		await page.addInitScript({ path: 'node_modules/axe-core/axe.min.js' });
		const response = await page.goto(route);
		expect(
			response?.ok() || (route === '/404.html' && response?.status() === 404),
		).toBe(true);
		await expect(page.locator('main')).toHaveCount(1);
		expect(await violations(page)).toEqual([]);
	});
}

test('the skip link, tabs and zoom dialog move and restore keyboard focus', async ({
	page,
}) => {
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await page.goto('/');
	// Option-Tab includes links in macOS WebKit.
	await page.keyboard.press(process.platform === 'darwin' ? 'Alt+Tab' : 'Tab');
	await expect(
		page.getByRole('link', { name: 'Skip to content' }),
	).toBeFocused();
	await page.keyboard.press('Enter');
	await expect(page.locator('main')).toBeFocused();
	const tabs = page.getByRole('tab');
	await tabs.first().focus();
	for (const [key, index] of [
		['End', 3],
		['Home', 0],
		['ArrowRight', 1],
	] as const) {
		await page.keyboard.press(key);
		await expect(tabs.nth(index)).toBeFocused();
		await expect(tabs.nth(index)).toHaveAttribute('aria-selected', 'true');
	}
	await page.keyboard.press('Tab');
	const zoom = page
		.getByRole('tabpanel', { name: 'Garmin' })
		.getByRole('button');
	await expect(zoom).toBeFocused();
	await expect(zoom).toHaveAttribute('aria-haspopup', 'dialog');
	for (const key of ['Enter', 'Space']) {
		await page.keyboard.press(key);
		await expect(page.getByRole('dialog')).toBeVisible();
		await page.keyboard.press('Escape');
		await expect(zoom).toBeFocused();
	}
});

test('the supply gallery announces the selected picture', async ({ page }) => {
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await page.goto('/features/');
	const supply = page.locator('#supply');
	await supply.getByRole('button', { name: 'Water', exact: true }).click();
	await expect(supply.locator('[aria-live="polite"]')).toContainText('2 of 4');
});
