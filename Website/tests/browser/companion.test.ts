import { readFileSync } from 'node:fs';
import { load } from 'cheerio';
import type { Locator, Page } from 'playwright';
import { test, expect, box, mockNextMapKit } from '../support/browser.ts';

declare global {
	interface Window {
		accesses: string[];
		rates: string[];
	}
}

const sample = readFileSync('src/assets/msr.gpx');
const start = 'Press Play to start a simulated ride.';

const ride = test.extend('demo', async ({ page }, { onCleanup }) => {
	await page.emulateMedia({ reducedMotion: 'reduce' });
	await page.addInitScript(() => {
		if (window === top) return;
		window.accesses = [];
		window.rates = [];
		addEventListener('message', ({ data }) => {
			if (data?.type === 'ride-control' && data.action === 'rate')
				window.rates.push(data.value);
		});
		for (const key of ['localStorage', 'sessionStorage', 'indexedDB']) {
			Object.defineProperty(window, key, {
				get() {
					window.accesses.push(key);
				},
			});
		}
		Object.defineProperty(navigator, 'geolocation', {
			get() {
				window.accesses.push('location');
			},
		});
	});
	expect((await page.goto('/companion/'))?.ok()).toBe(true);
	const phone = page.locator('#example iframe');
	const frame = phone.contentFrame();
	await phone.scrollIntoViewIfNeeded();
	await expect(frame.locator('#ride-title')).toHaveText('MSR 2027');
	const controls = page.getByRole('group', { name: 'Ride playback' });
	const speeds = controls.getByRole('radiogroup', { name: 'Playback speed' });
	const slider = controls.getByRole('slider', { name: 'Simulated position' });
	const clock = page.locator('.phone time');
	const date = page.locator('.phone [data-date]');
	const play = controls.getByRole('button', { name: 'Play', exact: true });
	const note = page.locator('#play-note');
	const fastest = speeds.getByRole('radio', { name: '1000×' });
	const takeBreak = controls.getByRole('button', {
		name: 'Simulate a 30-minute break',
	});
	const reset = controls.getByRole('button', { name: 'Reset' });
	const hints = controls.locator('span:visible');
	const more = frame
		.locator('#ride-timeline')
		.getByRole('button', { name: 'More', exact: true });
	const alarm = frame.getByRole('button', { name: 'Alarm', exact: true });
	const sheet = frame.locator('#alarm-sheet');
	const downloadLine = page.locator('#example p:has(a[download])');
	onCleanup(async () => {
		expect(await frame.locator('body').evaluate(() => window.accesses)).toEqual(
			[],
		);
	});
	return {
		phone,
		frame,
		controls,
		speeds,
		slider,
		clock,
		date,
		play,
		note,
		fastest,
		takeBreak,
		reset,
		hints,
		more,
		alarm,
		sheet,
		downloadLine,
	};
});

ride(
	'the example links to the same GPX file as the simulator and shows its waypoint notes',
	async ({ page, demo }) => {
		const { frame, downloadLine } = demo;
		await expect(page).toHaveTitle(await page.locator('main h1').innerText());
		await expect(
			page.locator('header nav a[href="/mcp/"] + a[href="/companion/"]'),
		).toHaveAttribute('aria-current', 'page');
		await expect(page.locator('footer a[href="/companion/"]')).toHaveCount(1);
		await expect(page.locator('.chapter-nav a[href="#example"]')).toBeVisible();
		const privacy = frame.getByRole('link', { name: 'Privacy', exact: true });
		await expect(privacy).toBeVisible();
		const policy = new URL(
			await privacy.evaluate((link: HTMLAnchorElement) => link.href),
		);
		expect(policy.href).toBe(new URL('/go/privacy', page.url()).href);
		const popup = page.waitForEvent('popup');
		await privacy.click();
		const notice = await popup;
		await expect(notice.locator('#privacy')).toBeInViewport();
		await notice.close();
		const link = downloadLine.getByRole('link');
		await expect(link).toHaveAttribute('download', 'MSR 2027.gpx');
		const saving = page.waitForEvent('download');
		await link.click();
		const saved = await saving;
		// WebKit on Linux replaces the space with an underscore.
		expect(saved.suggestedFilename()).toMatch(/^MSR[ _]2027\.gpx$/);
		expect(readFileSync(await saved.path())).toEqual(sample);
		await expect(frame.locator('#ride-points')).toContainText('7 Waypoints');
		await frame.locator('#ride-points').click();
		await frame
			.locator('#map-list')
			.getByRole('button', { name: 'Rest Stop Röbel', exact: true })
			.click();
		await expect(frame.locator('#point-note')).not.toBeEmpty();
		await expect(frame.locator('#point-title')).toHaveText('Rest Stop Röbel');
	},
);

ride(
	'playback controls, tooltips and phone status fit at each breakpoint',
	async ({ page, demo }) => {
		const {
			phone,
			frame,
			controls,
			speeds,
			slider,
			clock,
			date,
			play,
			note,
			fastest,
			takeBreak,
			reset,
			hints,
			downloadLine,
		} = demo;
		await expect(clock).toHaveText('03:00');
		await expect(date).toHaveText('29 May');
		await expect(date).toHaveCSS('font-size', '12px');
		await expect(clock).toHaveCSS('font-size', '16px');
		await expect(slider).toBeEnabled();
		await expect(note).toBeVisible();
		await expect(note).toHaveText(start);
		await expect(play).toHaveAccessibleDescription(start);
		await expect(speeds.getByRole('radio')).toHaveCount(3);
		await expect(fastest).toBeChecked();
		await expect(frame.locator('#sim-rate')).toHaveValue('1000');
		expect(
			await frame.locator('body').evaluate(() => window.rates.at(-1)),
		).toBe('1000');
		await expect(controls.getByRole('button')).toHaveCount(3);
		await expect(clock).toBeVisible();
		for (const width of [320, 390, 810, 1200, 1440]) {
			await page.setViewportSize({ width, height: 850 });
			await page.evaluate(async () => {
				await document.fonts.ready;
			});
			expect(
				await page.evaluate(
					() => document.documentElement.scrollWidth <= innerWidth,
				),
			).toBe(true);
			expect(
				await page
					.locator('header nav a')
					.evaluateAll(
						(links) =>
							new Set(links.map((a) => (a as HTMLElement).offsetTop)).size,
					),
			).toBe(1);
			expect(
				await frame
					.locator('body')
					.evaluate((el) => el.scrollWidth <= innerWidth),
			).toBe(true);
			const panel = await box(controls);
			const boxes = await Promise.all(
				[play, slider, speeds, takeBreak, reset].map(box),
			);
			for (const [index, b] of boxes.entries()) {
				expect(
					Math.abs(b.y + b.height / 2 - panel.y - panel.height / 2),
				).toBeLessThan(1);
				if (index)
					expect(
						boxes[index - 1].x + boxes[index - 1].width,
					).toBeLessThanOrEqual(b.x);
			}
			expect(boxes[1].width).toBeGreaterThanOrEqual(64);
			const arrow = await box(note.locator('svg'));
			expect(
				Math.abs(arrow.x + 6 - boxes[0].x - boxes[0].width / 2),
			).toBeLessThan(1);
			for (const control of [
				...(await speeds.getByRole('radio').all()),
				takeBreak,
				reset,
			]) {
				await control.hover();
				await expect(hints).toHaveText([
					(await control.getAttribute('aria-label'))!,
				]);
				const icon = await box(control);
				const hint = await box(hints);
				expect(
					Math.abs(hint.x + hint.width / 2 - icon.x - icon.width / 2),
				).toBeLessThan(1);
				expect(hint.y + hint.height).toBeLessThanOrEqual(icon.y);
				expect(hint.x).toBeGreaterThanOrEqual(0);
				expect(hint.x + hint.width).toBeLessThanOrEqual(width);
			}
			await page.mouse.move(0, 0);
			await expect(hints).toHaveCount(0);
			// Hovering can scroll the controls into view. Measure again after that scroll.
			const row = await box(controls);
			const screen = await box(phone);
			const status = await box(clock);
			const stamp = await box(date);
			const island = await box(page.locator('.phone .bg-black'));
			expect(status.x + status.width).toBeLessThan(stamp.x);
			expect(stamp.x + stamp.width + 4).toBeLessThanOrEqual(island.x);
			expect(
				Math.abs(stamp.y + stamp.height / 2 - status.y - status.height / 2),
			).toBeLessThan(1);
			expect(status.y + status.height).toBeLessThanOrEqual(screen.y);
			expect(status.x).toBeGreaterThanOrEqual(screen.x);
			expect(status.x).toBeLessThan(screen.x + screen.width / 2);
			const link = await box(downloadLine);
			expect(Math.abs(row.y - link.y - link.height - 40)).toBeLessThan(1);
			expect(Math.abs(link.x - row.x)).toBeLessThan(1);
			if (width < 810) expect(row.y + row.height).toBeLessThanOrEqual(status.y);
			else expect(row.x + row.width).toBeLessThanOrEqual(screen.x);
		}
	},
);

ride(
	'a local replacement stays on the device and a break crosses midnight in route time',
	async ({ page, demo }) => {
		const { phone, frame, clock, date, takeBreak, reset } = demo;
		const requests: string[] = [];
		page.on('request', (request) => requests.push(request.url()));
		const choosing = page.waitForEvent('filechooser');
		await frame.locator('#replace').click();
		const name = 'cutoffs-and-stops.gpx';
		const route = readFileSync('../Fixtures/waypoints/' + name, 'utf8').replace(
			'2027-07-23T06:00:00+02:00',
			'2027-07-22T23:45:00+02:00',
		);
		await (
			await choosing
		).setFiles({
			name,
			mimeType: 'application/gpx+xml',
			buffer: Buffer.from(route),
		});
		await expect(frame.locator('#ride-title')).toHaveText('Cutoffs and stops');
		await expect(frame.locator('#sim-rate')).toHaveValue('1000');
		expect(await frame.locator('body').evaluate(() => window.accesses)).toEqual(
			[],
		);
		expect(requests).toEqual([]);
		await expect(clock).toHaveText('23:45');
		await expect(date).toHaveText('22 Jul');
		await takeBreak.click();
		await expect(clock).toHaveText('00:15');
		await expect(date).toHaveText('23 Jul');
		await reset.click();
		await expect(date).toHaveText('22 Jul');
		await expect(frame.locator('#ride-timeline')).toBeHidden();
		await expect(frame.locator('#ride-title')).toHaveText('Cutoffs and stops');
		await expect(frame.locator('#timeline')).toBeEnabled();
		await page.reload();
		await phone.scrollIntoViewIfNeeded();
		await expect(frame.locator('#ride-title')).toHaveText('MSR 2027');
	},
);

ride(
	'Play opens the timeline and Reset returns to the dashboard with the start hint',
	async ({ demo }) => {
		const { controls, play, frame, note, reset } = demo;
		const before = await box(controls);
		await play.click();
		await expect(frame.locator('#ride-timeline')).toBeVisible();
		await expect(note).toBeHidden();
		expect(await box(controls)).toEqual(before);
		await reset.click();
		await expect(frame.locator('#ride-timeline')).toBeHidden();
		await expect(play).toBeEnabled();
		await expect(note).toBeVisible();
		await expect(play).toHaveAccessibleDescription(start);
		await frame.locator('#timeline').click();
		// Midnight starts Sunday. 03:00 plus 11:16 riding and the hour in Röbel gives 15:16.
		await expect(frame.locator('.finish .deadline')).toHaveText('00:00 +1');
		await expect(frame.locator('.finish .timing')).toHaveText('15:16');
		// The first and last roads overlap. The initial heading identifies the outward leg.
		await expect(frame.locator('#gps-notice')).toBeHidden();
		await expect(frame.locator('#sim-dock')).toBeHidden();
		const notes = frame.getByRole('button', { name: 'Ride notes' });
		await expect(notes).toBeVisible();
		await notes.click();
		const rideNotes = frame.locator('#ride-notes');
		const xml = load(sample, { xml: true });
		const text = xml('metadata > extensions > gpeeks\\:notes').text();
		expect(text).toBeTruthy();
		await expect(rideNotes.locator('.ride-note')).toHaveText(text, {
			useInnerText: true,
		});
		await rideNotes.getByRole('button', { name: 'Close notes' }).click();
	},
);

ride(
	'opening and closing the alarm sheet leaves the outer page in place',
	async ({ page, demo }) => {
		const { frame, phone, more, alarm, sheet } = demo;
		await frame.locator('#timeline').click();
		await page.emulateMedia({ reducedMotion: 'no-preference' });
		for (const [width, top] of [
			[1200, 160],
			[390, 300],
		]) {
			await page.setViewportSize({ width, height: 750 });
			await phone.evaluate(
				(el, top) => scrollBy(0, el.getBoundingClientRect().top - top),
				top,
			);
			const before = await page.evaluate(() => scrollY);
			// Click in viewport coordinates so Playwright does not scroll the frame itself.
			for (const button of [more, alarm]) {
				await expect(button).toBeVisible();
				const b = await box(button);
				await page.mouse.click(b.x + b.width / 2, b.y + b.height / 2);
			}
			await expect(sheet).toBeVisible();
			await sheet.evaluate(async (el) => {
				await Promise.all(el.getAnimations().map((a) => a.finished));
			});
			expect(await page.evaluate(() => scrollY)).toBe(before);
			await page.keyboard.press('Escape');
			await expect(sheet).toBeHidden();
			expect(await page.evaluate(() => scrollY)).toBe(before);
		}
	},
);

ride(
	'breaks advance only the clock and Reset closes an open sheet',
	async ({ demo }) => {
		const {
			frame,
			takeBreak,
			clock,
			note,
			slider,
			play,
			more,
			alarm,
			sheet,
			reset,
		} = demo;
		await frame.locator('#timeline').click();
		await takeBreak.click();
		await expect(clock).toHaveText('03:30');
		await expect(note).toBeHidden();
		await expect(slider).toHaveValue('0');
		await expect(play).toBeEnabled();
		await takeBreak.click();
		await expect(clock).toHaveText('04:00');
		await expect(slider).toHaveValue('0');
		await more.click();
		await alarm.click();
		await expect(sheet).toBeVisible();
		await reset.click();
		await expect(sheet).toBeHidden();
		await expect(frame.locator('#ride-timeline')).toBeHidden();
		await expect(clock).toHaveText('03:00');
	},
);

async function drag(page: Page, slider: Locator, start: number, end: number) {
	await slider.scrollIntoViewIfNeeded();
	const b = await box(slider);
	const y = b.y + b.height / 2;
	await page.mouse.move(b.x + b.width * start, y);
	await page.mouse.down();
	await page.mouse.move(b.x + b.width * end, y, { steps: 8 });
	await page.mouse.up();
	await page.waitForFunction(
		(end) =>
			Math.abs(
				document.querySelector<HTMLInputElement>('#position')!.valueAsNumber -
					end,
			) < 0.06,
		end,
	);
}

ride(
	'the slider keeps the simulated clock in sync and disables playback at the finish',
	async ({ page, demo }) => {
		const { slider, frame, note, clock, play, takeBreak, reset } = demo;
		await expect(note).toBeVisible();
		await drag(page, slider, 0.01, 0.75);
		await expect(note).toBeHidden();
		await expect(clock).not.toHaveText('03:00');
		const simClock = frame.locator('#sim-clock');
		await expect(clock).toHaveText((await simClock.textContent())!);
		const later = await clock.innerText();
		await drag(page, slider, 0.75, 0.25);
		await expect(clock).not.toHaveText(later);
		await expect(clock).toHaveText((await simClock.textContent())!);
		// At a quarter of the route, before the stop in Röbel, the arrival has not moved.
		await expect(frame.locator('.finish .timing')).toHaveText('15:16');
		await slider.press('End');
		await expect(play).toBeDisabled();
		await expect(takeBreak).toBeDisabled();
		await expect(note).toBeHidden();
		await expect(frame.locator('#leg-focus')).toContainText('Finished!');
		await slider.press('Home');
		await expect(note).toBeHidden();
		await expect(clock).toHaveText('03:00');
		await reset.click();
		await page.setViewportSize({ width: 390, height: 844 });
		await drag(page, slider, 0.01, 0.5);
		await expect(clock).not.toHaveText('03:00');
	},
);

ride(
	'speed tooltips follow focus and the pointer, and Reset restores the website speed',
	async ({ page, demo }) => {
		const {
			slider,
			frame,
			clock,
			play,
			takeBreak,
			fastest,
			hints,
			speeds,
			controls,
			reset,
		} = demo;
		await fastest.focus();
		await expect(hints).toHaveText(['Set playback speed to 1000×']);
		await fastest.press('Escape');
		await expect(hints).toHaveCount(0);
		await slider.press('Home');
		await fastest.focus();
		await expect(hints).toHaveCount(1);
		for (const speed of ['60', '1000', '300']) {
			const choice = speeds.getByRole('radio', { name: speed + '×' });
			await choice.hover();
			await expect(hints).toHaveCount(1);
			await expect(hints).toHaveText('Set playback speed to ' + speed + '×');
			await choice.click();
			await expect(choice).toBeChecked();
			await expect(frame.locator('#sim-rate')).toHaveValue(speed);
		}
		await takeBreak.hover();
		await expect(hints).toHaveText(['Simulate a 30-minute break']);
		await page.mouse.move(0, 0);
		await expect(hints).toHaveCount(0);
		await play.click();
		await expect(clock).not.toHaveText('03:00');
		await takeBreak.click();
		await controls.getByRole('button', { name: 'Pause', exact: true }).click();
		await reset.click();
		await expect(fastest).toBeChecked();
		await expect(frame.locator('#sim-rate')).toHaveValue('1000');
		expect(
			await frame.locator('body').evaluate(() => window.rates.at(-1)),
		).toBe('1000');
		await expect(clock).toHaveText('03:00');
		await expect(slider).toHaveValue('0');
		await speeds.getByRole('radio', { name: '60×' }).click();
		await expect(frame.locator('#sim-rate')).toHaveValue('60');
		await reset.click();
		await expect(frame.locator('#sim-rate')).toHaveValue('1000');
	},
);

ride(
	'playback without elevations requires an average speed, including after Reset',
	async ({ page, demo }) => {
		const { frame, play, note, reset } = demo;
		await frame
			.locator('#file')
			.setInputFiles('../Fixtures/tracks/no-elevation.gpx');
		await expect(play).toBeDisabled();
		await expect(note).toBeVisible();
		const reason = 'Disabled until you set the average speed in the Companion.';
		await expect(note).toHaveText(reason);
		await expect(play).toHaveAccessibleDescription(reason);
		for (const width of [320, 390, 1200]) {
			await page.setViewportSize({ width, height: 850 });
			const button = await box(play);
			const arrow = await box(note.locator('svg'));
			expect(arrow.y).toBeGreaterThanOrEqual(button.y + button.height);
			expect(Math.abs(arrow.x + 6 - button.x - button.width / 2)).toBeLessThan(
				1,
			);
		}
		await frame.locator('#timeline').click();
		await frame.locator('#speed-whole').pressSequentially('21');
		await frame.getByRole('button', { name: 'Use 21 km/h' }).click();
		await expect(play).toBeEnabled();
		await expect(note).toBeHidden();
		await reset.click();
		await expect(play).toBeDisabled();
		await expect(note).toBeVisible();
		await expect(note).toHaveText(reason);
	},
);

test('the app and example download remain available without JavaScript', async ({
	plain,
}) => {
	await plain.goto('/companion/');
	const app = 'a[href="https://companion.gpeeks.app/"]';
	await expect(plain.locator('#example ' + app)).toBeVisible();
	await expect(plain.locator('main .on-dark ' + app)).toBeVisible();
	await expect(
		plain.locator('#example a[download="MSR 2027.gpx"]'),
	).toBeVisible();
	await expect(plain.locator('#example noscript')).toBeVisible();
});

test('the demo only loads Apple Maps after opt-in and opening the full map', async ({
	page,
}) => {
	await page.route('**/companion/', async (route) => {
		const response = await route.fetch();
		const body = (await response.text()).replace(
			/<iframe[^>]*data-ride-demo[^>]*>/,
			(tag) =>
				tag
					.replace(/ data-mapkit-token="[^"]*"/, '')
					.replace('>', ' data-mapkit-token="website-test">'),
		);
		await route.fulfill({ response, body });
	});
	await page.goto('/companion/');
	const phone = page.locator('#example iframe');
	await phone.scrollIntoViewIfNeeded();
	const frame = phone.contentFrame();
	await expect(frame.locator('#ride-title')).toHaveText('MSR 2027');
	const settings = frame.getByRole('button', { name: 'Settings' });
	await settings.click();
	const toggle = frame.getByRole('switch', { name: 'Apple Maps' });
	await expect(toggle).not.toBeChecked();
	await toggle.check();
	await frame.getByRole('button', { name: 'Close settings' }).click();
	await expect(frame.locator('#map-slot #route-preview')).toBeVisible();
	await frame.locator('#timeline').click();
	await frame.getByRole('button', { name: 'More', exact: true }).click();
	await mockNextMapKit(page, '/* MapKit test */');
	await frame.getByRole('button', { name: 'Map', exact: true }).click();
	await expect(frame.locator('script[data-token="website-test"]')).toHaveCount(
		1,
	);
	await page.reload();
	await phone.scrollIntoViewIfNeeded();
	await settings.click();
	await expect(toggle).not.toBeChecked();
});
