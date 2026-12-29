import { readFileSync } from 'node:fs';
import sharp from 'sharp';
import { parseChangelog } from '../../src/changelog.ts';
import { test, expect, box } from '../support/browser.ts';

for (const name of [
	'GPeeks Compatibility Test.gpx',
	'GPeeks Compatibility Test.fit',
]) {
	test(
		name + ' keeps its original filename without JavaScript',
		async ({ plain }) => {
			await plain.goto('/docs/device-tests/');
			const link = plain.locator(
				`article a[download][href$="/${encodeURIComponent(name)}"]`,
			);
			const pending = plain.waitForEvent('download');
			await link.click();
			const file = await pending;
			expect(file.suggestedFilename()).toBe(name);
			expect(await file.failure()).toBeNull();
		},
	);
}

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

test('the article summary stays with the title across reader layouts', async ({
	page,
}) => {
	await page.goto('/docs/time-estimate/');
	const summary = page.locator('h1 + .article-summary');
	await expect(summary.locator('svg[aria-hidden="true"]')).toHaveCount(1);
	await expect(summary).not.toHaveText('');
	for (const width of [1440, 960, 390]) {
		await page.setViewportSize({ width, height: 820 });
		const title = await box(page.locator('h1'));
		const intro = await box(summary);
		const article = await box(page.locator('article'));
		expect(intro.x).toBe(title.x);
		expect(intro.y).toBeGreaterThan(title.y + title.height);
		expect(intro.y + intro.height).toBeLessThan(article.y);
		if (width === 960)
			expect(intro.y + intro.height).toBeLessThan(
				(await box(page.locator('[data-contents]'))).y,
			);
	}
	await page.goto('/docs/contributing/');
	await expect(page.locator('.article-summary')).toHaveCount(0);
});

test('the verification date follows the summary only for dated articles', async ({
	plain,
}) => {
	const source = readFileSync('../Documentation/garmin-edge.md', 'utf8');
	const iso = source.match(/^verified: (\d{4}-\d{2}-\d{2})$/m)![1];
	await plain.goto('/docs/garmin-edge/');
	const row = plain.locator('.article-summary + p');
	const date = row.locator('time');
	await expect(date).toHaveAttribute('datetime', iso);
	await expect(date).toHaveCSS('font-weight', '700');
	await expect(row.locator('svg[aria-hidden="true"]')).toBeVisible();
	const summary = await box(plain.locator('.article-summary'));
	expect((await box(row)).y).toBeGreaterThan(summary.y + summary.height);
	await plain.goto('/docs/time-estimate/');
	await expect(plain.locator('.article-heading time')).toHaveCount(0);
});

test('the article list opens one category at a time and follows the selected article', async ({
	page,
}) => {
	await page.goto('/docs/time-estimate/');
	const sidebar = page.getByRole('navigation', { name: 'Articles' });
	const current = sidebar.locator('a[aria-current="page"]');
	await expect(current).toHaveAttribute('href', '/docs/time-estimate/');
	await expect(current).toBeVisible();
	const groups = sidebar.locator('details[name]');
	expect(await groups.count()).toBeGreaterThan(0);
	for (const group of await groups.all()) {
		const count = await group.locator('a').count();
		await expect(group.locator('summary')).toContainText(String(count));
	}
	const companion = groups.filter({
		has: page.locator('a[href="/docs/companion-gps/"]'),
	});
	await companion.locator('summary').press('Enter');
	await expect(current).toBeHidden();
	const gps = companion.locator('a[href="/docs/companion-gps/"]');
	await page.evaluate(() => scrollTo(0, 620));
	const before = await box(gps);
	await gps.click();
	await expect(page).toHaveURL('/docs/companion-gps/#article');
	await expect(gps).toHaveAttribute('aria-current', 'page');
	await expect(gps).toBeVisible();
	await page.waitForFunction(
		() => !document.documentElement.matches(':active-view-transition'),
	);
	expect(Math.abs((await box(gps)).y - before.y)).toBeLessThan(1);
	await expect(sidebar.locator('details[name][open]')).toHaveCount(1);
	await page.goBack();
	await expect(current).toHaveAttribute('href', '/docs/time-estimate/');
});

test('article group labels name their lists and line up with the link text', async ({
	page,
}) => {
	await page.goto('/docs/time-estimate/');
	const nav = page.locator('[data-articles]');
	for (const width of [1280, 810, 390]) {
		await page.setViewportSize({ width, height: 800 });
		if (width === 390) await nav.locator('summary').first().click();
		const groups = nav.locator('details[name][open] div:has(> p)');
		expect(await groups.count()).toBeGreaterThan(0);
		for (const group of await groups.all()) {
			const label = group.locator('p');
			const list = group.locator('ul');
			await expect(list).toHaveAccessibleName((await label.innerText()).trim());
			const left = await list
				.locator('a')
				.first()
				.evaluate((link) => {
					const text = document.createRange();
					text.selectNodeContents(link);
					return text.getBoundingClientRect().left;
				});
			expect(Math.abs(left - (await box(label)).x)).toBeLessThan(1);
		}
	}
});

test('the sidebar stays painted while the article changes', async ({
	page,
}) => {
	await page.addInitScript(() => {
		window.addEventListener('pagereveal', async (event) => {
			if (!event.viewTransition) return;
			await event.viewTransition.ready;
			for (const animation of document.getAnimations()) {
				if (
					!(animation.effect instanceof KeyframeEffect) ||
					!animation.effect.pseudoElement?.startsWith('::view-transition')
				)
					continue;
				animation.pause();
				animation.currentTime = 90;
			}
			document.documentElement.dataset.paused = 'true';
		});
	});
	await page.goto('/docs/time-estimate/');
	await page.evaluate(() => scrollTo(0, 800));
	const neighbour = page.locator(
		'[data-articles] a[href="/docs/elevation-data/"]',
	);
	const clip = await box(neighbour);
	await page.locator('[data-articles] a[href="/docs/surface/"]').click();
	await expect(page.locator('html')).toHaveAttribute('data-paused', 'true');
	// A sticky link can have the correct coordinates but be blank in WebKit's snapshot.
	const { channels } = await sharp(await page.screenshot({ clip })).stats();
	expect(channels[0].min).toBeLessThan(120);
});

test('chapters move above the text before the article list folds away', async ({
	page,
}) => {
	await page.goto('/docs/companion-gps/');
	const side = page.locator('[data-articles]');
	const current = side.locator('[aria-current="page"]');
	const contents = page.locator('[data-contents]');
	const chapters = contents.locator('a');
	const article = page.locator('article');
	for (const width of [1440, 960, 390, 1440]) {
		await page.setViewportSize({ width, height: 820 });
		const wide = width === 1440;
		const phone = width === 390;
		await expect(current).toBeVisible({ visible: !phone });
		await expect(chapters.first()).toBeVisible({ visible: wide });
		const text = await box(article);
		if (!phone) expect((await box(side)).x).toBeLessThan(text.x);
		if (wide)
			expect((await box(contents)).x).toBeGreaterThanOrEqual(
				text.x + text.width,
			);
		else expect((await box(contents)).y).toBeLessThan(text.y);
		expect(
			await page.evaluate(() => document.documentElement.scrollWidth),
		).toBe(width);
		if (phone) {
			await side.locator('summary').first().press('Enter');
			await expect(current).toBeVisible();
			await page.keyboard.press('Escape');
			await expect(current).toBeHidden();
			await contents.locator('summary').press('Enter');
			await chapters.nth(1).press('Enter');
			const target = page.locator('article h2').nth(1);
			await expect(target).toBeFocused();
			await expect(chapters.first()).toBeHidden();
			expect((await box(target)).y).toBeGreaterThanOrEqual(
				(await box(contents)).y + (await box(contents)).height,
			);
			await expect(chapters.nth(1)).toHaveAttribute('aria-current', 'location');
		}
	}
});

test('phone readers can switch between both menus without moving the article', async ({
	page,
}) => {
	await page.setViewportSize({ width: 320, height: 640 });
	await page.goto('/docs/companion-speed/');
	const articles = page.locator('[data-articles]');
	const contents = page.locator('[data-contents]');
	const topics = articles.locator('summary').first();
	const chapters = contents.locator('summary');
	const current = articles.locator('[aria-current="page"]');
	const chapter = contents.locator('[aria-current="location"]');
	await page.evaluate(() => scrollTo(0, 900));
	const left = await box(topics);
	const right = await box(chapters);
	expect(left.y).toBe(0);
	expect(right.y).toBe(left.y);
	expect(left.x + left.width).toBeLessThan(right.x);
	expect(right.x + right.width).toBeLessThanOrEqual(320);
	const before = await box(page.locator('article'));
	await topics.click();
	await expect(current).toBeInViewport();
	await chapters.click();
	await expect(current).toBeHidden();
	await expect(chapter).toBeInViewport();
	await topics.click();
	await expect(chapter).toBeHidden();
	await expect(current).toBeInViewport();
	expect(await box(page.locator('article'))).toEqual(before);
	await articles.locator('a[href="/docs/companion-gps/"]').click();
	await expect(page).toHaveURL('/docs/companion-gps/');
	await expect(current).toBeHidden();
	await expect(page.locator('h1')).toBeInViewport();
	await chapters.click();
	const next = contents.locator('a').nth(1);
	const hash = await next.getAttribute('href');
	await next.click();
	await expect(page).toHaveURL('/docs/companion-gps/' + hash);
	await expect(next).toBeHidden();
});

test('the documentation tools link back into their category without JavaScript', async ({
	plain,
}) => {
	for (const [tool, article] of [
		['time-breakdown', 'surface'],
		['companion-replay', 'companion-speed'],
	]) {
		await plain.goto('/docs/' + tool + '/');
		const nav = plain.locator('[data-articles]');
		await nav.locator('summary').first().click();
		await nav.locator('a[href="/docs/' + article + '/"]').click();
		await expect(plain).toHaveURL('/docs/' + article + '/');
	}
});

test('a chapter jump on a phone without scripts leaves the article unobstructed', async ({
	plain,
}) => {
	await plain.setViewportSize({ width: 390, height: 800 });
	await plain.goto('/docs/time-estimate/');
	const nav = plain.locator('[data-contents]');
	const target = plain.locator('article h2').nth(1);
	await nav
		.locator('a[href="#' + (await target.getAttribute('id')) + '"]')
		.click();
	await expect(target).toBeInViewport();
	const end = await box(nav.locator('ul'));
	expect(end.y + end.height).toBeLessThanOrEqual((await box(target)).y);
});

test('switching articles with reduced motion skips the page transition', async ({
	page,
}) => {
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await page.addInitScript(() => {
		window.addEventListener('pagereveal', (event) => {
			document.documentElement.dataset.transition = event.viewTransition
				? 'active'
				: 'none';
		});
	});
	await page.goto('/docs/surface/');
	await page.locator('[data-articles] a[href="/docs/time-estimate/"]').click();
	await expect(page).toHaveURL('/docs/time-estimate/');
	await expect(page.locator('html')).toHaveAttribute('data-transition', 'none');
	await expect(page.locator('main h1')).toBeInViewport();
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
	const changelogLinks = page.locator('main section a[href$="-changelog/"]');
	await expect(
		changelogLinks.locator(':scope > span:first-child > span + span'),
	).toHaveCount(0);
	await expect(page.locator('main a[href="/features/"]')).toHaveCount(0);
	const published = parseChangelog(
		readFileSync(new URL('../../../CHANGELOG.md', import.meta.url), 'utf8'),
	);
	const apps = ['mac', 'companion', 'skill'] as const;
	const changelogs = apps.map((app) => '/docs/' + app + '-changelog/');
	for (const [index, path] of changelogs.entries()) {
		await page.locator(`main section a[href="${path}"]`).click();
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
		const logs = page.locator('[data-articles] li a[href$="-changelog/"]');
		expect(
			await logs.evaluateAll((links) =>
				links.map((a) => (a as HTMLAnchorElement).pathname),
			),
		).toEqual(expect.arrayContaining(changelogs));
		const current = page.locator('[data-articles] a[aria-current="page"]');
		await expect(current).toHaveAttribute('href', path);
		await expect(current).toHaveText(heading);
		await expect(page.locator('main a[href="/docs/"]')).toBeVisible();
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

test('documentation tables keep words intact and scroll inside the article', async ({
	page,
}) => {
	await page.goto('/docs/companion-progress/');
	for (const width of [320, 1280]) {
		await page.setViewportSize({ width, height: 800 });
		const layout = await page.locator('article').evaluate(async (article) => {
			await document.fonts.ready;
			const probe = document.createElement('div');
			probe.className = 'table-box';
			probe.innerHTML = `<table><thead><tr><th>Stage</th><th>What counts</th><th>Evidence</th></tr></thead>
				<tbody><tr><td>Import</td><td>Named waypoints, excluding automatic start, finish and turns</td>
				<td>Course point list in the service</td></tr></tbody></table>`;
			article.append(probe);
			const range = document.createRange();
			range.selectNodeContents(probe.querySelector('td')!);
			const lines = range.getClientRects().length;
			probe.querySelector('td')!.textContent = 'W'.repeat(100);
			const scrolls = probe.scrollWidth > probe.clientWidth;
			const fits = document.documentElement.scrollWidth <= innerWidth;
			probe.remove();
			return { lines, scrolls, fits };
		});
		expect(layout).toEqual({ lines: 1, scrolls: true, fits: true });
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
