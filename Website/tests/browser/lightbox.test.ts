import type { Locator, Route } from 'playwright';
import { test, expect } from '../support/browser.ts';

declare global {
	interface Window {
		releaseDecode: () => void;
		holdDecode?: boolean;
	}
}

function widest(image: Locator) {
	return image.evaluate((img: HTMLImageElement) => {
		const last = img.srcset.split(',').pop()!.trim().split(' ')[0];
		return new URL(last, location.href).href;
	});
}

test('the lightbox waits for its own picture even when the previous image finishes decoding', async ({
	page,
}) => {
	await page.setViewportSize({ width: 1050, height: 700 });
	const requests: string[] = [];
	page.on('request', (request) => requests.push(request.url()));
	// Hold the decode separately from the transfer, even on a warm cache.
	await page.addInitScript(() => {
		const decode = HTMLImageElement.prototype.decode;
		HTMLImageElement.prototype.decode = async function () {
			await decode.call(this);
			if (this.closest('#lightbox') && window.holdDecode)
				await new Promise<void>((resolve) => {
					window.releaseDecode = resolve;
				});
		};
	});
	await page.goto('/features/');
	const profile = page.locator('#daylight img').first();
	const stops = page.locator('#stops img').first();
	const dialog = page.locator('#lightbox');
	const viewer = dialog.locator('.viewer');
	const large = viewer.locator('img').first();
	const spinner = dialog.locator('[role="status"]');
	expect(requests).not.toContain(await widest(profile));
	expect(requests).not.toContain(await widest(stops));
	await page.evaluate(() => {
		window.holdDecode = true;
	});
	await profile.click();
	await expect(dialog).toBeVisible();
	await page.waitForFunction(() => typeof window.releaseDecode === 'function');
	await expect(spinner).toBeVisible();
	await expect(viewer).toBeHidden();
	await expect(dialog).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)');
	expect(
		await dialog.evaluate(
			(d) => getComputedStyle(d, '::backdrop').backgroundColor,
		),
	).toBe('rgba(0, 0, 0, 0)');
	await page.keyboard.press('Escape');
	await expect(dialog).toBeHidden();
	const pending = Promise.withResolvers<Route>();
	await page.route(await widest(stops), (route) => pending.resolve(route));
	await page.evaluate(() => {
		window.holdDecode = false;
	});
	await stops.press('Enter');
	await expect(spinner).toBeVisible();
	await page.evaluate(() => {
		window.releaseDecode();
	});
	await expect(viewer).toBeHidden();
	await expect(spinner).toBeVisible();
	await (await pending.promise).continue();
	await expect(large).toBeVisible();
	await expect(large).toHaveAttribute(
		'alt',
		(await stops.getAttribute('alt'))!,
	);
	await expect(spinner).toBeHidden();
	expect(
		await large.evaluate(
			(img: HTMLImageElement) => img.complete && img.naturalWidth === 2160,
		),
	).toBe(true);
	await large.click();
	await expect(dialog).toBeHidden();
});

test('the lightbox falls back to the small picture without animation under reduced motion', async ({
	page,
}) => {
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await page.goto('/features/');
	const other = page.locator('#supply img').first();
	const dialog = page.locator('#lightbox');
	const viewer = dialog.locator('.viewer');
	const large = viewer.locator('img').first();
	await page.route(await widest(other), (route) => route.abort());
	await other.press('Space');
	await expect(large).toBeVisible();
	await expect(large).toHaveJSProperty(
		'currentSrc',
		await other.evaluate((img: HTMLImageElement) => img.currentSrc),
	);
	await expect(viewer).toHaveCSS('animation-name', 'none');
	await expect(dialog.locator('[role="status"]')).toBeHidden();
	await dialog.getByRole('button', { name: 'Close' }).click();
	await expect(dialog).toBeHidden();
});
