import type { Page, Locator } from 'playwright';
import { test, expect, box } from '../support/browser.ts';

declare global {
	interface Window {
		releasePicture: () => void;
		holdBasics?: boolean;
		waitingFor?: string;
	}
}

const topics = ['map', 'profile', 'climbs', 'surface', 'quicklook'];

// Hold the second picture even on a warm cache so the third can finish first.
async function holdPictures(page: Page) {
	await page.addInitScript(() => {
		const decode = HTMLImageElement.prototype.decode;
		const waiting = new Promise<void>((resolve) => {
			window.releasePicture = resolve;
		});
		HTMLImageElement.prototype.decode = async function () {
			await decode.call(this);
			if (
				window.holdBasics &&
				this.matches('#map-picture img:nth-child(2), #profile-picture img')
			) {
				window.waitingFor = this.parentElement!.id;
				await waiting;
			}
			if (
				this.matches(
					':is([data-conversation], #stops, #supply) img:nth-child(2)',
				)
			)
				await waiting;
		};
	});
}
async function releasePictures(page: Page) {
	await page.evaluate(() => {
		window.releasePicture();
	});
	await page.evaluate(
		() =>
			new Promise<void>((done) =>
				requestAnimationFrame(() => requestAnimationFrame(() => done())),
			),
	);
}

test('a late conversation picture cannot replace a newer selection', async ({
	page,
}) => {
	await holdPictures(page);
	await page.goto('/mcp/');
	const demo = page.locator('[data-conversation]').first();
	const images = demo.locator('img');
	const buttons = demo.locator('button[aria-pressed]');
	expect(
		await images.evaluateAll((nodes) =>
			nodes.every((image) => (image as HTMLImageElement).loading === 'eager'),
		),
	).toBe(true);
	// The first ResizeObserver callback restores the reading position after layout.
	await page.evaluate(async () => {
		await document.fonts.ready;
	});
	await expect(demo.locator('.transcript')).toHaveAttribute(
		'style',
		/padding-bottom/,
	);
	await demo
		.locator('.transcript')
		.evaluate(
			(chat) => (chat.scrollTop = chat.querySelectorAll('h3')[1].offsetTop),
		);
	await expect(buttons.nth(1)).toHaveAttribute('aria-pressed', 'true');
	await expect(images.first()).toHaveCSS('opacity', '1');
	await buttons.nth(2).click();
	await expect(images.nth(2)).toHaveCSS('opacity', '1');
	await releasePictures(page);
	await expect(images.nth(2)).toHaveCSS('opacity', '1');
	await buttons.nth(1).click();
	await expect(images.nth(1)).toHaveCSS('opacity', '1');
});

test('stop and supply captions stay with their pictures during decoding', async ({
	page,
}) => {
	await holdPictures(page);
	await page.goto('/features/');
	const stops = page.locator('#stops');
	await stops.getByRole('button', { name: '1 h stop', exact: true }).click();
	await expect(stops.locator('img').first()).toHaveCSS('opacity', '1');
	const supply = page.locator('#supply');
	const pictures = supply.locator('img');
	const captions = supply.locator('.grid.text-center > p');
	await supply.getByRole('button', { name: 'Water', exact: true }).click();
	await expect(pictures.first()).toHaveCSS('opacity', '1');
	await expect(captions.first()).toBeVisible();
	await supply.getByRole('button', { name: 'Filter', exact: true }).click();
	await expect(pictures.nth(2)).toHaveCSS('opacity', '1');
	await expect(captions.nth(2)).toBeVisible();
	await releasePictures(page);
	await expect(stops.locator('img').nth(1)).toHaveCSS('opacity', '1');
	await expect(pictures.nth(2)).toHaveCSS('opacity', '1');
	await supply.getByRole('button', { name: 'Add', exact: true }).click();
	await expect(pictures.nth(3)).toHaveCSS('opacity', '1');
	await expect(captions.nth(3)).toBeVisible();
});

test('daylight views retain the start time and show the corresponding arrival', async ({
	page,
}) => {
	await page.goto('/features/');
	const daylight = page.locator('#daylight');
	const starts = daylight.getByRole('group', { name: 'Start time' });
	const views = daylight.getByRole('group', { name: 'View', exact: true });
	const active = daylight.locator('img:not([inert])');
	const caption = daylight.locator('.grid.text-center > p:visible');
	for (const view of ['Stages', 'Profile']) {
		const previous = await starts.locator('[aria-pressed="true"]').innerText();
		const button = views.getByRole('button', { name: view });
		await button.press('Enter');
		await expect(
			starts.getByRole('button', { name: previous }),
		).toHaveAttribute('aria-pressed', 'true');
		for (const [start, arrival] of [
			['08:00', '20:15'],
			['06:00', '18:15'],
			['03:30', '18:30'],
		]) {
			await starts.getByRole('button', { name: start }).click();
			await expect(button).toHaveAttribute('aria-pressed', 'true');
			await expect(active).toHaveCount(1);
			await expect(active).toHaveAttribute(
				'src',
				new RegExp(view.toLowerCase() + '-' + start.replace(':', '')),
			);
			await expect(active).toHaveAttribute('height', '710');
			await expect(caption).toContainText(arrival);
		}
	}
	for (const width of [1280, 390]) {
		await page.setViewportSize({ width, height: 800 });
		const frame = await box(active);
		const dots = await box(views);
		const bottom = frame.y + frame.height;
		expect(frame.y).toBeLessThan(dots.y);
		expect(dots.height).toBeGreaterThan(0);
		expect(dots.y + dots.height).toBeLessThan(bottom);
		expect(bottom).toBeLessThan((await box(starts)).y);
		await views.getByRole('button', { name: 'Stages' }).click();
		await expect(page.locator('dialog')).not.toBeVisible();
		await views.getByRole('button', { name: 'Profile' }).click();
	}
});

test('delayed map and profile images leave the selected topic in view', async ({
	page,
}) => {
	await holdPictures(page);
	await page.goto('/features/');
	await page.evaluate(() => {
		window.holdBasics = true;
	});
	const basics = page.locator('#analysis');
	const current = basics.locator('img:visible');
	const apple = basics.locator('#map-picture img').first();
	await expect(apple).toHaveCSS('animation-name', 'none');
	await basics.getByRole('button', { name: 'Satellite', exact: true }).click();
	await page.waitForFunction(() => window.waitingFor === 'map-picture');
	await expect(apple).toBeVisible();
	await basics
		.getByRole('button', { name: 'OpenStreetMap', exact: true })
		.click();
	const osm = basics.locator('#map-picture img').nth(2);
	await expect(osm).toBeVisible();
	await expect(osm).toHaveCSS('animation-name', 'none');
	await basics.locator('#profile h3 button').click();
	await page.waitForFunction(() => window.waitingFor === 'profile-picture');
	await expect(osm).toBeVisible();
	await basics.locator('#climbs h3 button').click();
	await expect(basics.locator('#climbs-picture img').first()).toBeVisible();
	await releasePictures(page);
	await expect(current).toHaveCount(1);
	await expect(current).toHaveAttribute('src', /climbs/);
	await expect(current).toHaveCSS('animation-name', 'none');
});

for (const width of [1280, 810, 390, 320]) {
	test(
		'feature topics, map styles and climb views at ' + width + ' px',
		async ({ page }) => {
			await page.setViewportSize({ width, height: 800 });
			await page.goto('/features/');
			const basics = page.locator('#analysis');
			await expect(basics.getByRole('heading', { level: 3 })).toHaveCount(
				topics.length,
			);
			await expect(basics.locator('#map h3 button')).toHaveAttribute(
				'aria-expanded',
				'true',
			);
			for (const topic of topics) {
				const row = basics.locator('#' + topic);
				const button = row.locator('h3 button');
				if (topic !== 'map') await button.press('Enter');
				await expect(button).toHaveAttribute('aria-expanded', 'true');
				await expect(
					basics.locator('button[aria-expanded="true"]'),
				).toHaveCount(1);
				await expect(basics.locator('p:visible')).toHaveCount(1);
				await expect(row.locator('p')).toBeVisible();
				await expect(basics.locator('img:visible')).toHaveCount(1);
				const images = basics.locator('#' + topic + '-picture img');
				const picture = images.filter({ visible: true });
				await expect(picture).toBeVisible();
				expect(
					await basics.evaluate((node) => node.scrollWidth <= node.clientWidth),
				).toBe(true);
				const frame = await box(picture);
				const text = await box(row);
				if (width >= 810) expect(frame.x).toBeGreaterThan(text.x + text.width);
				else expect(frame.y).toBeGreaterThanOrEqual(text.y + text.height - 1);
				if (topic === 'map' || topic === 'climbs') {
					const labels =
						topic === 'map'
							? ['Apple Maps', 'Satellite', 'OpenStreetMap', 'CyclOSM']
							: ['Climbs', 'Gradient', 'Average'];
					for (const [index, name] of labels.entries()) {
						const control = row.getByRole('button', { name, exact: true });
						await control.click();
						await expect(control).toHaveAttribute('aria-pressed', 'true');
						await expect(images.nth(index)).toBeVisible();
						await expect(page.locator('dialog')).not.toBeVisible();
					}
				}
			}
			const picture = basics.locator('img:visible');
			await picture.click();
			await expect(page.getByRole('dialog').locator('img')).toHaveAttribute(
				'alt',
				(await picture.getAttribute('alt'))!,
			);
			await page.keyboard.press('Escape');
		},
	);
}

test('fragment links and swiping a map change the active topic', async ({
	page,
}) => {
	await page.setViewportSize({ width: 320, height: 800 });
	const basics = page.locator('#analysis');
	for (const topic of ['climbs', 'surface', 'quicklook']) {
		await page.goto('/features/#' + topic);
		await expect(
			basics.locator('#' + topic + '-picture img').first(),
		).toBeVisible();
	}
	await page.goto('/features/#map');
	const photo = basics.locator('#map-picture');
	await expect(photo).toBeVisible();
	await photo.dispatchEvent('touchstart', {
		touches: [{ identifier: 0, clientX: 200, clientY: 80 }],
	});
	await photo.dispatchEvent('touchend', {
		changedTouches: [{ identifier: 0, clientX: 80, clientY: 90 }],
	});
	await expect(basics.locator('#profile-picture img')).toBeVisible();
});

test('all topic explanations and the edited route remain visible without JavaScript', async ({
	plain,
}) => {
	await plain.goto('/features/');
	await expect(plain.locator('#analysis p:visible')).toHaveCount(topics.length);
	await expect(plain.locator('#analysis img:visible')).toHaveCount(1);
	await expect(plain.locator('#mcp img').last()).toBeVisible();
});

test('the route changes when the agent starts explaining the edits', async ({
	page,
}) => {
	await page.setViewportSize({ width: 1280, height: 900 });
	// A page clock steps through the conversation: typing the question takes
	// some 160 timers, which GitHub's Linux runners stretch to about 20 s.
	await page.clock.install();
	await page.goto('/features/#mcp');
	const pair = page.locator('#mcp');
	const images = pair.locator('img');
	await expect(images).toHaveCount(2);
	const [before, after] = await images.all();
	const thinking = pair.getByText('Thinking…', { exact: true });
	// Steps shorter than the 2.4 s of thinking cannot jump over it. The retries
	// also cover the wait for the window to be seen, which no clock advances.
	await expect(async () => {
		await page.clock.runFor(1000);
		await expect(thinking).toBeVisible({ timeout: 1 });
	}).toPass({ intervals: [100], timeout: 20000 });
	await expect(before).toBeVisible();
	await expect(after).toBeHidden();
	await page.clock.runFor(2400);
	await expect(thinking).toBeHidden();
	expect(await after.isVisible()).toBe(true);
	expect(await before.isVisible()).toBe(false);
	await expect(pair.locator('[x-ref="reply"]')).toHaveText(/\S/);
	await expect(after).toBeVisible();
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await page.reload();
	await expect(after).toBeVisible();
	await expect(before).toBeHidden();
	await expect(thinking).toBeHidden();
});

for (const width of [1280, 390]) {
	test(
		'export previews keep the selected picture in the lightbox at ' +
			width +
			' px',
		async ({ page }) => {
			await page.setViewportSize({ width, height: 800 });
			await page.goto('/features/#device');
			const panel = page.locator('#device');
			const buttons = panel.getByRole('group', { name: 'Export for Device' });
			const image = panel.locator('img[data-zoom]:not([inert])');
			const previews = new Set<string>();
			const size = await box(image);
			for (const name of ['Generic', 'Karoo', 'Garmin', 'Companion']) {
				const button = buttons.getByRole('button', { name });
				await button.click();
				await expect(button).toHaveAttribute('aria-pressed', 'true');
				await expect(image).toHaveAttribute('alt', new RegExp(name));
				const current = await box(image);
				expect(current.width).toBe(size.width);
				expect(current.height).toBe(size.height);
				previews.add((await image.getAttribute('src'))!);
			}
			expect(previews.size).toBe(4);
			await image.click();
			await expect(page.getByRole('dialog').getByRole('img')).toHaveAttribute(
				'alt',
				(await image.getAttribute('alt'))!,
			);
		},
	);

	test(
		'home page view and device switches preserve the layout at ' +
			width +
			' px',
		async ({ page }) => {
			await page.setViewportSize({ width, height: 800 });
			await page.goto('/');
			const views = page.getByRole('group', { name: 'GPeeks views' });
			const waypoints = views.getByRole('button', {
				name: 'Waypoints',
				exact: true,
			});
			const check = views.getByRole('button', { name: 'Export for Device' });
			const route = page.locator('main .window-stack img[data-zoom]');
			const overlay = page.locator('main [data-zoom-overlay]');
			const captions = page.locator('main .grid.text-center > p');
			const device = page.locator('#devices');
			const screens = device.getByRole('group', { name: 'Device screen' });
			const hammerhead = device
				.getByRole('tabpanel', { name: 'Hammerhead' })
				.locator('img[data-zoom]');
			const garmin = device
				.getByRole('tabpanel', { name: 'Garmin' })
				.locator('img[data-zoom]');
			const explore = page.locator('main a[href="/features/"]');
			await expect(waypoints).toHaveAttribute('aria-pressed', 'true');
			await expect(explore).toBeVisible();
			expect(
				await page.evaluate(
					() => document.documentElement.scrollWidth <= innerWidth,
				),
			).toBe(true);
			const points = screens.getByRole('button', {
				name: 'Waypoints',
				exact: true,
			});
			await expect(points).toHaveAttribute('aria-pressed', 'true');
			await expect(hammerhead.first()).toBeVisible();
			await screens.getByRole('button', { name: 'Map', exact: true }).click();
			await expect(hammerhead.nth(1)).toBeVisible();
			await device.getByRole('tab', { name: 'Garmin' }).click();
			await expect(garmin.nth(1)).toBeVisible();
			await points.click();
			await expect(garmin.first()).toBeVisible();
			await route.evaluate((img: HTMLImageElement) => img.decode());
			await page.evaluate(async () => {
				await document.fonts.ready;
			});
			await views.scrollIntoViewIfNeeded();
			await expect(captions.first()).toBeVisible();
			await expect(overlay).not.toBeVisible();
			const positions = new Map<Locator, Awaited<ReturnType<typeof box>>>();
			for (const item of [route, views, device, explore])
				positions.set(item, await box(item));
			positions.set(overlay, positions.get(route)!);
			await check.click();
			await expect(overlay).toBeVisible();
			await expect(route).toHaveCSS('opacity', '1');
			await expect(captions.last()).toBeVisible();
			await expect(captions.first()).not.toBeVisible();
			// WebKit rounds fractional pixels differently as the responsive images load.
			for (const [item, before] of positions) {
				const after = await box(item);
				for (const key of ['x', 'y', 'width', 'height'] as const)
					expect(Math.abs(after[key] - before[key])).toBeLessThan(1);
			}
			await expect(device.getByRole('tab', { name: 'Garmin' })).toHaveAttribute(
				'aria-selected',
				'true',
			);
			await expect(points).toHaveAttribute('aria-pressed', 'true');
			await route.click();
			const enlarged = page
				.getByRole('dialog')
				.locator('[data-zoom-overlay] img');
			await expect(enlarged).toBeVisible();
			await expect(enlarged).toHaveAttribute(
				'alt',
				(await overlay.locator('img').getAttribute('alt'))!,
			);
			await page.keyboard.press('Escape');
			await waypoints.click();
			await expect(overlay).not.toBeVisible();
			await route.click();
			await expect(page.getByRole('dialog').getByRole('img')).toHaveCount(1);
			await page.keyboard.press('Escape');
		},
	);
}
