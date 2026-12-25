import { expect, webkit, type Locator, type Page } from '@playwright/test';
import { inject, test as base } from 'vitest';

export { expect };
const mapKitScript = 'https://cdn.apple-mapkit.com/mk/6/mapkit.core.js';
// Permit one mocked loader request only after the test opts in. Every
// earlier external request, including in child frames, fails the test.
const expectedLoaders = new WeakSet<Page>();
export async function mockNextMapKit(page: Page, body: string) {
	await page.route(
		mapKitScript,
		(route) => route.fulfill({ contentType: 'application/javascript', body }),
		{ times: 1 },
	);
	expectedLoaders.add(page);
}
declare global {
	interface Window {
		axe: typeof import('axe-core');
	}
}

// Each test gets a new context, including its own cookies, cache and clock.
export const test = base
	.extend('browser', { scope: 'file' }, async ({}, { onCleanup }) => {
		const browser = await webkit.launch();
		onCleanup(() => browser.close());
		return browser;
	})
	.extend('page', async ({ browser }, { onCleanup }) => {
		const baseURL = inject('siteURL');
		const page = await browser.newPage({ baseURL, locale: 'en-GB' });
		page.setDefaultTimeout(10_000);
		// Block unexpected loader requests before they reach Apple.
		// The request listener below still records each attempt.
		await page.route(mapKitScript, (route) => route.abort());
		const errors: string[] = [];
		page.on('pageerror', (error) => errors.push(String(error)));
		page.on('request', (request) => {
			const url = new URL(request.url());
			if (
				request.url() === mapKitScript &&
				request.method() === 'GET' &&
				request.resourceType() === 'script' &&
				expectedLoaders.delete(page) &&
				['/ride-demo/index.html', '/docs/companion-replay/'].includes(
					new URL(request.frame().url()).pathname,
				)
			)
				return;
			if (/^https?:$/.test(url.protocol) && url.origin !== baseURL)
				errors.push(request.url());
		});
		onCleanup(async () => {
			await page.close();
			expect(errors).toEqual([]);
		});
		return page;
	})
	.extend('plain', async ({ browser }, { onCleanup }) => {
		const page = await browser.newPage({
			baseURL: inject('siteURL'),
			javaScriptEnabled: false,
		});
		onCleanup(() => page.close());
		return page;
	});

export async function box(locator: Locator) {
	const rect = await locator.boundingBox();
	if (!rect) throw Error('No visible box for ' + locator);
	return rect;
}

export async function violations(page: Page) {
	return page.evaluate(async () => {
		const { axe } = window;
		const result = await axe.run(document, {
			runOnly: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'],
		});
		return result.violations.map((v) => [
			v.id,
			v.nodes.map((n) => n.target.join(' ')),
		]);
	});
}
