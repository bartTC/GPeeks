import { test, expect, box } from '../support/browser.ts';

test('the waypoint pointer follows the loop and the menu stays open when enlarged or motion is reduced', async ({
	page,
}) => {
	await page.goto('/features/');
	const feature = page.locator('#waypoint-editor');
	const picture = feature.locator('[data-zoom]');
	const menu = feature.locator('[data-zoom-overlay]');
	const mouse = feature.locator('[data-waypoint-demo] svg');
	await expect(menu).toHaveCount(1);
	await picture.scrollIntoViewIfNeeded();
	await expect(mouse).toBeVisible();
	const frame = await box(picture);
	// Seek the animation so the test is independent of the frame rate.
	for (const [phase, opacity] of [
		[0.05, '0'],
		[0.5, '1'],
		[0.95, '0'],
		[1.5, '1'],
	] as const) {
		await feature.evaluate((node, phase) => {
			for (const animation of node.getAnimations({ subtree: true })) {
				animation.pause();
				animation.currentTime =
					phase * Number(animation.effect!.getTiming().duration);
			}
		}, phase);
		await expect(menu).toHaveCSS('opacity', opacity);
		const tip = await box(mouse);
		if (opacity === '1') {
			expect(
				Math.abs((tip.x - frame.x) / frame.width - 957 / 2160),
			).toBeLessThan(0.003);
			expect(
				Math.abs((tip.y - frame.y) / frame.height - 460 / 1620),
			).toBeLessThan(0.003);
		} else expect(tip.x).toBeLessThan(frame.x + frame.width * 0.4);
	}
	await picture.click({
		position: { x: frame.width * 0.53, y: frame.height * 0.5 },
	});
	const enlarged = page.locator('dialog [data-zoom-overlay]');
	await expect(enlarged).toHaveCSS('opacity', '1');
	expect(await enlarged.evaluate((node) => node.getAnimations().length)).toBe(
		0,
	);
	await page.keyboard.press('Escape');
	await page.locator('#cut-offs [data-zoom]').click();
	await expect(page.locator('dialog')).toBeVisible();
	await expect(enlarged).toHaveCount(0);
	await page.keyboard.press('Escape');
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await picture.scrollIntoViewIfNeeded();
	await expect(menu).toHaveCSS('opacity', '1');
	await expect(mouse).toBeHidden();
	expect(await menu.evaluate((node) => node.getAnimations().length)).toBe(0);
});
