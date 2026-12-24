import { expect, webkit, type Locator, type Page } from '@playwright/test';
import { inject, test as base } from 'vitest';

export { expect };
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
		const errors: string[] = [];
		page.on('pageerror', (error) => errors.push(String(error)));
		page.on('request', (request) => {
			const url = new URL(request.url());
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
