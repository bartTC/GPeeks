import { readFileSync } from 'node:fs';
import { parseChangelog } from '../../src/changelog.ts';
import { test, expect, box } from '../support/browser.ts';

test('decorative documentation marks preserve accessible names and link destinations', async ({
	page,
}) => {
	await page.goto('/features/');
	const link = page.locator('#heights a');
	await expect(link.locator('svg[aria-hidden="true"]')).toHaveCount(1);
	await expect(link).toHaveAccessibleName((await link.innerText()).trim());
	await expect(
		page.locator('main a.text-link:not([href^="/docs/"]) svg'),
	).toHaveCount(0);
	await expect(
		page.locator('header a[href^="/docs/"] svg, footer a[href^="/docs/"] svg'),
	).toHaveCount(0);
	const credits = page.locator('footer p a');
	expect(await credits.count()).toBeGreaterThan(0);
	for (const credit of await credits.all()) {
		expect(
			await credit.evaluate((a) =>
				a.previousSibling?.textContent?.endsWith(' '),
			),
		).toBe(true);
	}
	await link.locator('svg').click();
	await expect(page).toHaveURL('/docs/elevation-data/');
	await expect(page.locator('article a svg')).toHaveCount(0);
});

test('MCP links follow the card text and line up on desktop', async ({
	page,
}) => {
	await page.goto('/mcp/#control');
	const cards = page.locator('#control');
	await expect(cards.locator('a h3, a p, h3 a')).toHaveCount(0);
	const links = cards.getByRole('link');
	await expect(links.first()).toBeVisible();
	const headings = await cards.locator('h3').all();
	await expect(links).toHaveCount(headings.length);
	for (const width of [1280, 390]) {
		await page.setViewportSize({ width, height: 800 });
		const positions = [];
		for (const [index, heading] of headings.entries()) {
			const copy = await box(heading.locator('+ div'));
			const { y } = await box(links.nth(index));
			expect(y).toBeGreaterThan(copy.y + copy.height);
			positions.push(y);
		}
		if (width === 1280)
			expect(Math.max(...positions) - Math.min(...positions)).toBeLessThan(1);
	}
});

test('the header download icon opens the download page without JavaScript', async ({
	plain,
}) => {
	await plain.setViewportSize({ width: 320, height: 640 });
	await plain.goto('/features/');
	const link = plain.getByRole('banner').getByRole('link', {
		name: 'Download',
		exact: true,
	});
	const icon = link.locator('svg');
	await expect(icon).toBeInViewport();
	await icon.click();
	await expect(plain).toHaveURL('/download/');
});

test('every previous version links to a downloadable disk image', async ({
	plain,
}) => {
	const response = await plain.goto('/download/');
	expect(response?.ok()).toBe(true);
	for (const version of await plain.locator('#previous details').all()) {
		await expect(version.locator('a[href$="/GPeeks.dmg"]')).toHaveCount(1);
	}
});

test('the documentation index and changelogs keep their navigation at narrow widths', async ({
	page,
}) => {
	await page.goto('/docs/');
	await expect(page.locator('main a[href^="/docs/"] svg')).toHaveCount(0);
	const intro = page.locator('main .max-w-doc').first();
	await expect(page.locator('main .page > svg')).toHaveCount(0);
	for (const width of [320, 810, 1280]) {
		await page.setViewportSize({ width, height: 800 });
		expect(
			Math.abs(
				(await box(intro)).x -
					(await box(page.locator('main section ul').first())).x,
			),
		).toBeLessThan(1);
		expect(
			await page.evaluate(
				() => document.documentElement.scrollWidth <= innerWidth,
			),
		).toBe(true);
	}
	const first = page.locator('main section').first();
	await expect(
		first.locator('li a > span:first-child > span + span'),
	).toHaveCount(0);
	await expect(page.locator('main a[href="/features/"]')).toHaveCount(0);
	const published = parseChangelog(
		readFileSync(new URL('../../../CHANGELOG.md', import.meta.url), 'utf8'),
	);
	const apps = ['mac', 'companion', 'skill'] as const;
	const changelogs = apps.map((app) => '/docs/' + app + '-changelog/');
	for (const [index, path] of changelogs.entries()) {
		await first.locator('a').nth(index).click();
		await expect(page).toHaveURL(path);
		const article = page.locator('article');
		await expect(article.locator('time').first()).toBeVisible();
		await expect(article).not.toContainText('Unreleased');
		const heading = (await page.locator('main h1').innerText()).trim();
		await expect(page).toHaveTitle(heading + ' · GPeeks');
		expect(
			(
				await page.locator('meta[name="description"]').getAttribute('content')
			)?.trim(),
		).toBeTruthy();
		const logs = page.locator('[data-contents] li a[href$="-changelog/"]');
		expect(
			await logs.evaluateAll((links) =>
				links.map((a) => (a as HTMLAnchorElement).pathname),
			),
		).toEqual(changelogs);
		const current = page.locator('[data-contents] a[aria-current="page"]');
		await expect(current).toHaveAttribute('href', path);
		await expect(current).toHaveText(heading);
		await expect(
			page.locator('[data-contents] > a[href="/docs/"]'),
		).toBeVisible();
		await page.mouse.wheel(0, 2000);
		await page.waitForFunction(() => scrollY > 0);
		await page.evaluate(
			() =>
				new Promise<void>((done) =>
					requestAnimationFrame(() => requestAnimationFrame(() => done())),
				),
		);
		await expect(current).toHaveAttribute('href', path);
		if (path !== '/docs/mac-changelog/') {
			await expect(article.locator('h2 + ul')).toHaveCount(
				await article.locator('h2').count(),
			);
			await expect(article.locator('li > time')).toHaveCount(
				await article.locator('li').count(),
			);
		}
		expect(
			await article
				.locator('h2')
				.evaluateAll((headings) => headings.map((h) => h.id)),
		).toEqual(published[apps[index]].map((section) => section.slug));
		for (const width of [320, 810, 1280]) {
			await page.setViewportSize({ width, height: 800 });
			expect(
				await page.evaluate(
					() => document.documentElement.scrollWidth <= innerWidth,
				),
			).toBe(true);
		}
		await page.goto('/docs/');
	}
});

test('the skill link reaches the download and its comparison opens with the keyboard', async ({
	page,
}) => {
	await page.goto('/docs/external-services/');
	const article = page.locator('article');
	await expect(article.locator('a[href="../data-on-disk/"]')).toBeVisible();
	await article.locator('a[href$="/mcp/#skill"]').click();
	await expect(page).toHaveURL('/mcp/#skill');
	// WebKit clears the focus when it jumps to #skill, which can be as late as
	// the load. A key pressed before that is lost.
	await page.waitForLoadState();
	await expect(page.locator('#skill a[download="gpeeks.zip"]')).toBeVisible();
	const comparison = page.locator('#skill details');
	const table = comparison.locator('table');
	await expect(table).toBeHidden();
	for (const width of [320, 810, 1280]) {
		await page.setViewportSize({ width, height: 800 });
		await comparison.locator('summary').press('Enter');
		await expect(table).toBeVisible();
		await expect(table.getByRole('columnheader')).toHaveCount(2);
		expect(
			await table.evaluate(
				(el) => el.scrollWidth <= el.parentElement!.clientWidth,
			),
		).toBe(true);
		expect(
			await page.evaluate(
				() => document.documentElement.scrollWidth <= innerWidth,
			),
		).toBe(true);
		await comparison.locator('summary').press('Space');
		await expect(table).toBeHidden();
	}
});

test('short table cells and definitions avoid a lone number on the last line', async ({
	page,
}) => {
	await page.goto('/docs/companion-progress/');
	const lines = await page.locator('article').evaluate(async (article) => {
		await document.fonts.ready;
		// At this width an ordinary line fits everything except the number.
		const sample = 'The recent match identifies km 1.';
		const probe = document.createElement('div');
		probe.innerHTML = `<table style="width:264px"><tbody><tr><td>${sample}</td></tr></tbody></table>
			<dl style="grid-template-columns:264px 264px"><dt>${sample}</dt><dd><p>${sample}</p></dd></dl>`;
		article.append(probe);
		return Array.from(
			probe.querySelectorAll<HTMLElement>('td, dt, dd p'),
			(cell) => {
				const range = document.createRange();
				range.selectNodeContents(cell);
				const widths = Array.from(range.getClientRects(), (rect) => rect.width);
				return { cell: cell.tagName, widths };
			},
		);
	});
	for (const { cell, widths } of lines) {
		expect(widths, cell).toHaveLength(2);
		expect(widths[1], cell).toBeGreaterThan(widths[0] / 2);
	}
});

test('definition lists keep each term beside its definition and fit narrow screens', async ({
	page,
}) => {
	await page.goto('/docs/contributing/');
	const list = page.locator('article dl').first();
	for (const width of [320, 810, 1280]) {
		await page.setViewportSize({ width, height: 800 });
		const term = await box(list.locator('dt').first());
		const definition = await box(list.locator('dd').first());
		expect(Math.abs(term.y - definition.y)).toBeLessThan(1);
		expect(definition.x).toBeGreaterThanOrEqual(term.x + term.width - 1);
		expect(
			await page.evaluate(
				() => document.documentElement.scrollWidth <= innerWidth,
			),
		).toBe(true);
	}
});

test('a definition list entry with a bold term and definition looks like a table head', async ({
	page,
}) => {
	await page.goto('/docs/contributing/');
	const list = page.locator('article dl').first();
	const background = (selector: string, index: number) =>
		list
			.locator(selector)
			.nth(index)
			.evaluate((node) => getComputedStyle(node).backgroundColor);
	const plain = await background('dt', 1);
	const head = await background('dt', 0);
	expect(head).not.toBe(plain);
	expect(await background('dd', 0)).toBe(head);
	expect(await background('dd', 1)).toBe(plain);
	// A bold term alone is an ordinary entry.
	await list
		.locator('dt')
		.nth(1)
		.evaluate((node) => {
			const strong = document.createElement('strong');
			strong.append(...node.childNodes);
			node.append(strong);
		});
	expect(await background('dt', 1)).toBe(plain);
	expect(await background('dd', 1)).toBe(plain);
});

test('article navigation scrolls to the heading and respects reduced motion and direct links', async ({
	page,
}) => {
	await page.goto('/docs/contributing/');
	await expect(
		page.locator('article a[href="../architecture/#the-map"]'),
	).toHaveCount(1);
	await page.clock.install({ time: '2026-01-01T12:00:00Z' });
	await page.goto('/docs/architecture/');
	await page.evaluate(async () => {
		await document.fonts.ready;
	});
	await page.clock.pauseAt('2026-01-01T12:01:00Z');
	const contents = page.locator('[data-contents]');
	const link = contents.locator('a[href="#the-map"]');
	const target = page.locator('#the-map');
	const inset = await contents.evaluate((nav) =>
		parseFloat(getComputedStyle(nav).top),
	);
	const distance = (await box(target)).y - inset;
	await link.evaluate((a) => (a as HTMLElement).click());
	await page.clock.runFor(150);
	// Halfway through a 300 ms cubic ease-out, about 7/8 of the distance is covered.
	const progress = (await page.evaluate(() => scrollY)) / distance;
	expect(progress).toBeGreaterThan(0.82);
	expect(progress).toBeLessThan(0.9);
	await expect(link).toHaveAttribute('aria-current', 'location');
	await page.clock.runFor(170);
	await expect(page).toHaveURL('/docs/architecture/#the-map');
	await expect(target).toBeFocused();
	expect(
		Math.abs((await box(target)).y - (await box(contents)).y),
	).toBeLessThan(1);
	// Reload so the motion preference takes effect even with the clock paused.
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await page.goto('/docs/architecture/');
	await contents
		.locator('li a')
		.first()
		.evaluate((a) => (a as HTMLElement).click());
	expect(
		Math.abs((await box(page.locator('article h2').first())).y - inset),
	).toBeLessThan(1);
	await page.goto('/docs/architecture/#the-map');
	expect(Math.abs((await box(target)).y - inset)).toBeLessThan(1);
});
