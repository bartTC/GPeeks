import { test, expect, box } from '../support/browser.ts';

for (const [path, target] of [
	['features', 'waypoints'],
	['mcp', 'connect'],
	['companion', 'limits'],
]) {
	test('chapter links and return to top on /' + path, async ({ page }) => {
		const nav = page.locator('.chapter-nav');
		const back = nav.locator('a[href="#top"]');
		const header = page.locator('header#top');
		const url = '/' + path + '/';
		for (const width of [1920, 1440, 1280, 810, 390]) {
			await page.setViewportSize({ width, height: 750 });
			await page.goto(url);
			await page.evaluate(async () => {
				await document.fonts.ready;
			});
			await expect(back).toBeHidden();
			const link = nav.locator('a[href="#' + target + '"]');
			const { x } = await box(link);
			await link.click();
			const offset = width >= 810 ? 64 : 0;
			await page.waitForFunction(
				({ target, offset }) =>
					Math.abs(
						document.getElementById(target)!.getBoundingClientRect().top -
							offset,
					) < 1,
				{ target, offset },
			);
			await expect(link).toHaveAttribute('aria-current', 'location');
			if (width < 810) {
				await expect(nav).not.toBeInViewport();
				await expect(back).toBeHidden();
				continue;
			}
			await expect(back).toBeVisible();
			expect((await box(nav)).y).toBe(0);
			const arrow = await box(back);
			const first = await box(nav.locator('[data-chapters] a').first());
			expect(arrow.x).toBe(8);
			expect(arrow.x + arrow.width + 24).toBeLessThanOrEqual(first.x);
			expect((await box(link)).x).toBe(x);
			await back.press('Enter');
			await expect(header).toBeFocused();
			await expect(back).toBeHidden();
			expect(await page.evaluate(() => scrollY)).toBe(0);
		}
		await page.setViewportSize({ width: 1280, height: 750 });
		await page.goto(url + '#' + target);
		await expect(back).toBeVisible();
		await back.click();
		await expect(header).toBeInViewport();
	});
}

test('feature panels follow their text and pictures at each breakpoint', async ({
	page,
}) => {
	await page.goto('/features/');
	const panels = page.locator('.feature-chapter > .feature-panel');
	await expect(panels).toHaveCount(8);
	await expect(page.locator('#mcp .on-dark')).toBeVisible();
	await expect(page.locator('#files article')).toHaveCount(6);
	await expect(
		page.locator('#mcp .feature-panel, #files .feature-panel'),
	).toHaveCount(0);
	for (const width of [1440, 810, 390]) {
		await page.setViewportSize({ width, height: 850 });
		for (const [i, panel] of (await panels.all()).entries()) {
			const { clip, left, size } = await panel.evaluate((node) => {
				const style = getComputedStyle(node, '::before');
				return {
					clip: style.clipPath,
					left: parseFloat(style.left),
					size: parseFloat(style.width),
				};
			});
			expect(clip).toMatch(/^polygon\(/);
			const text = await box(panel.locator(i === 0 ? '#map' : '.feature-copy'));
			const picture = await box(
				panel.locator(i === 0 ? '#map-picture' : '.feature-copy + div'),
			);
			if (width >= 1200 || (i === 0 && width >= 810)) {
				const right = i === 3 || i === 6;
				expect(text.x > picture.x).toBe(right);
				expect(left > 0).toBe(right);
				expect(Math.abs(size - (await box(panel)).width * 0.6)).toBeLessThan(1);
			} else expect(text.y).toBeLessThan(picture.y);
		}
	}
});
