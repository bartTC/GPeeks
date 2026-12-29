import { globSync, readFileSync } from 'node:fs';
import { test, expect, box } from '../support/browser.ts';

const names = globSync('*.astro', { cwd: 'src/components' })
	.map((file) => file.slice(0, -6))
	.sort();
const catalogue = readFileSync('DESIGN.md', 'utf8')
	.split('\n## Components\n')[1]
	.split('\n## ')[0];
const groups = Array.from(
	catalogue.matchAll(/^### (.+)$/gm),
	(match) => match[1],
);
const entries = Array.from(
	catalogue.matchAll(/^#### (.+)$/gm),
	(match) => match[1],
);

test.beforeEach(async ({ page }) => {
	await page.emulateMedia({ reducedMotion: 'reduce' });
	expect((await page.goto('/styleguide/'))?.ok()).toBe(true);
});

test('the catalogue covers every component with a live example and working references', async ({
	page,
}) => {
	expect([...entries].sort()).toEqual(names);
	expect(new Set(groups).size).toBe(groups.length);
	await expect(page.locator('html')).toHaveAttribute('lang', 'en');
	const examples = page.locator('[data-example]');
	expect(await examples.evaluateAll((nodes) => nodes.map((n) => n.id))).toEqual(
		entries,
	);
	expect(await page.locator('[data-group] h3').allTextContents()).toEqual(
		groups,
	);
	expect(await page.locator('[data-jump]').allTextContents()).toEqual(entries);
	expect(
		await page
			.locator('[data-group]')
			.evaluateAll((nodes) => nodes.every((g) => g.querySelector('a'))),
	).toBe(true);
	for (const selector of ['.purpose', '.rules']) {
		const texts = await examples.locator(selector).allTextContents();
		expect(texts).toHaveLength(names.length);
		expect(texts.every((t) => t.trim())).toBe(true);
	}
	expect(
		await examples.locator('.rules a').evaluateAll((nodes) =>
			nodes.every((node) => {
				const { hash } = node as HTMLAnchorElement;
				return !hash || document.getElementById(hash.slice(1));
			}),
		),
	).toBe(true);
	expect(
		await examples.evaluateAll((nodes) =>
			nodes.every((n) => n.querySelector('.preview')?.childElementCount),
		),
	).toBe(true);
	// IDs in the Astro dev toolbar's shadow roots belong to separate trees.
	const ids = await page.evaluate(() =>
		Array.from(document.querySelectorAll('[id]'), (node) => node.id),
	);
	expect(new Set(ids).size).toBe(ids.length);
});

test('opening the grid reflows the measurements without a resize loop', async ({
	page,
}) => {
	// At this width the label loses a line when the hidden grid becomes visible.
	await page.setViewportSize({ width: 430, height: 800 });
	await page.evaluate(async () => {
		await document.fonts.ready;
	});
	await page.locator('#show-Grid').click();
	const grid = page.locator('[data-grid]');
	await expect(grid).toBeVisible();
	const width = await grid.evaluate((node) => node.clientWidth);
	await expect(page.locator('[data-grid-size]')).toContainText(
		`1 column · ${width} px content`,
	);
});

test('colours, typography, spacing and column counts match the theme', async ({
	page,
}) => {
	const theme = readFileSync('src/styles/global.css', 'utf8');
	await page.getByRole('button', { name: 'Colour', exact: true }).click();
	const colours = Array.from(
		theme.matchAll(/--(color-[\w-]+):\s*([^;]+);/g),
		(match) => match.slice(1),
	);
	expect(colours.length).toBeGreaterThan(0);
	expect(
		await page
			.locator('[data-colour]')
			.evaluateAll((nodes) =>
				nodes.map((n) => [
					n.getAttribute('data-colour'),
					n.querySelector('code')?.textContent,
				]),
			),
	).toEqual(colours);
	await page.locator('#show-Typography').click();
	await expect(page.locator('#Colour')).toBeHidden();
	const sizes = Array.from(
		theme.matchAll(/--(text-[\w-]+)--line-height:/g),
		(match) => match[1],
	);
	expect(sizes.length).toBeGreaterThan(0);
	expect(await page.locator('.specimen code').allTextContents()).toEqual(sizes);
	const fontSize = () =>
		page
			.locator('.specimen .sample')
			.first()
			.evaluate((node) => parseFloat(getComputedStyle(node).fontSize));
	const desktop = await fontSize();
	await page.setViewportSize({ width: 390, height: 800 });
	expect(await fontSize()).toBeLessThan(desktop);
	await page.locator('#show-Spacing').click();
	await expect(page.locator('[data-length]').first()).toHaveText('4 px');
	await page.locator('#show-Grid').click();
	for (const [width, count] of [
		[320, 1],
		[810, 2],
		[1280, 12],
	]) {
		await page.setViewportSize({ width, height: 800 });
		await expect(page.locator('[data-grid] > div:visible')).toHaveCount(count);
		await expect(page.locator('[data-grid-size]')).toContainText(
			count + ' column',
		);
		expect(
			await page
				.locator('[data-grid]')
				.evaluate((node) => node.scrollWidth <= node.clientWidth),
		).toBe(true);
	}
	await page.locator('#show-Grid').click();
});

test('search and cross-references open interactive examples and clear filters', async ({
	page,
}) => {
	const showcase = page.locator('#FeatureShowcase .preview');
	await showcase.locator('#sample-climbs h3 button').click();
	await expect(
		showcase.locator('#sample-climbs-picture img').first(),
	).toBeVisible();
	await expect(showcase.locator('img:visible')).toHaveCount(1);
	const search = page.getByRole('searchbox', { name: 'Search components' });
	await search.fill('picturesteps');
	await expect(page.getByRole('status')).toHaveText('1 result');
	await expect(page.locator('[data-example]:visible')).toHaveCount(1);
	await page.locator('[data-jump="PictureSteps"]').click();
	const steps = page.locator('#PictureSteps');
	await steps.getByRole('button', { name: '06:00' }).click();
	await steps.getByRole('button', { name: 'Stages' }).click();
	const active = steps.locator('img:not([inert])');
	await expect(active).toHaveAttribute('src', /stages-0600/);
	await active.click();
	await expect(page.getByRole('dialog')).toBeVisible();
	await page.keyboard.press('Escape');
	for (const content of ['.rules', 'pre']) {
		const section = steps.locator(content);
		await expect(section).toBeHidden();
		await steps.locator('details:has(' + content + ') > summary').click();
		await expect(section).toBeVisible();
		await expect(section).not.toBeEmpty();
	}
	await steps.getByRole('link', { name: 'Pagination', exact: true }).click();
	await expect(page.locator('#Pagination')).toBeInViewport();
	await expect(search).toHaveValue('');
});

test('page filters show matching examples and leave room for side headings', async ({
	page,
}) => {
	const select = page.getByRole('combobox', { name: 'Filter by page' });
	await select.selectOption('MCP');
	await expect(page.locator('#MCPTools')).toBeVisible();
	await expect(page.locator('#Gallery')).toBeHidden();
	await select.selectOption('Companion');
	await expect(page.locator('#ReferenceList')).toBeVisible();
	const sample = page.locator('#sample-side-headings');
	for (const width of [390, 810, 1200, 1440]) {
		await page.setViewportSize({ width, height: 800 });
		const heading = await box(sample.locator('h2'));
		const entry = sample.locator('article').first();
		const label = await box(entry.locator('h3'));
		const description = await box(entry.locator('p'));
		expect(description.y).toBeGreaterThanOrEqual(label.y + label.height);
		expect(Math.abs(description.x - label.x)).toBeLessThan(1);
		expect(description.width).toBeGreaterThanOrEqual(
			0.9 * (await box(entry)).width,
		);
		if (width >= 810)
			expect(heading.x + heading.width).toBeLessThanOrEqual(label.x);
		else expect(heading.y + heading.height).toBeLessThanOrEqual(label.y);
	}
	await expect(page.locator('#DemoSection')).toBeVisible();
	await expect(page.locator('#MCPTools')).toBeHidden();
	await select.selectOption('unused');
	await expect(page.locator('#DividerBand')).toBeVisible();
	await expect(page.locator('#Header')).toBeHidden();
	await select.selectOption('');
	await expect(page.getByRole('status')).toHaveText(names.length + ' results');
	await expect(page.locator('[data-example]:visible')).toHaveCount(
		names.length,
	);
	for (const width of [390, 1280]) {
		await page.setViewportSize({ width, height: 800 });
		expect(
			await page.evaluate(
				() => document.documentElement.scrollWidth <= innerWidth,
			),
		).toBe(true);
	}
});
