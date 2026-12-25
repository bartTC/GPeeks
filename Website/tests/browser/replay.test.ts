import { FitEncoder, FitBaseType } from 'fit-file-parser';
import {
	test,
	expect,
	box,
	violations,
	mockNextMapKit,
} from '../support/browser.ts';
import { gpx } from '../support/time-breakdown.ts';

// Ten minutes on the equator. The recording leaves the route, has a gap,
// then reaches the finish. GPS time is UTC, the plan uses UTC+2.
function recording(
	records = [
		[0, 0, 0],
		[150, 0, 0.01],
		[300, 0.002, 0.02],
		[595, 0, 0.035],
		[600, 0, 0.04],
	],
) {
	const encoder = new FitEncoder();
	const start = FitEncoder.toFitTimestamp(new Date('2027-05-29T01:00:00Z'));
	for (const [t, lat, lon] of records) {
		encoder.writeMessage(20, [
			{ number: 253, size: 4, baseType: FitBaseType.Uint32, value: start + t },
			{
				number: 0,
				size: 4,
				baseType: FitBaseType.Sint32,
				value: Math.round((lat * 2 ** 31) / 180),
			},
			{
				number: 1,
				size: 4,
				baseType: FitBaseType.Sint32,
				value: Math.round((lon * 2 ** 31) / 180),
			},
			{ number: 5, size: 4, baseType: FitBaseType.Uint32, value: t * 800 },
			{ number: 6, size: 2, baseType: FitBaseType.Uint16, value: 8000 },
			{ number: 7, size: 2, baseType: FitBaseType.Uint16, value: 125 },
		]);
	}
	return {
		name: 'ride.fit',
		mimeType: 'application/octet-stream',
		buffer: Buffer.from(encoder.close()),
	};
}
const route = gpx(
	'plan.gpx',
	`<gpx><metadata><extensions><g:settings xmlns:g="urn:gpeeks:gpx:1" start="2027-05-29T03:00:00+02:00" power="150" mass="90" bike="road"/></extensions></metadata>
<wpt lat="0" lon="0.01"><name>Water</name></wpt><trk><trkseg>
<trkpt lat="0" lon="0"><ele>0</ele></trkpt><trkpt lat="0" lon="0.01"><ele>0</ele></trkpt>
<trkpt lat="0" lon="0.04"><ele>0</ele></trkpt></trkseg></trk></gpx>`,
);

test('replay sends every fix through Companion, rewinds after finishing and resets both clocks', async ({
	page,
}) => {
	await page.goto('/docs/');
	await page
		.locator('a[href="/docs/companion-replay/"]')
		.click({ timeout: 3000 });
	const play = page.getByRole('button', { name: 'Play', exact: true });
	const forward = page.getByRole('button', { name: 'Forward 5 min' });
	const back = page.getByRole('button', { name: 'Back 5 min' });
	const phone = page.frameLocator('iframe');
	const status = page.locator('#match');
	const slider = page.getByRole('slider');
	await expect(play).toBeDisabled();
	const chooser = page.waitForEvent('filechooser');
	await page.getByRole('button', { name: 'Open FIT…' }).click();
	await (await chooser).setFiles(recording());
	await expect(play).toBeDisabled();
	await page.locator('#gpx').setInputFiles(route);
	await expect(play).toBeEnabled();
	await expect(phone.locator('#ride-timeline')).toBeVisible();
	await expect(page.locator('.phone time')).toHaveText('03:00');
	await expect(page.locator('#target')).toHaveText('Water');
	await expect(page.locator('#arrival')).toHaveText(/03:\d\d/);
	await expect(page.locator('#speed')).toHaveText('28.8 km/h');
	await expect(page.locator('#power')).toHaveText('125 W');
	await forward.click();
	await expect(status).toHaveText('Off track');
	await expect(page.locator('#offset')).toHaveText('222 m');
	await expect(page.locator('#distance')).toHaveText('2.4 km');
	await expect(page.locator('.phone time')).toHaveText('03:05');
	await slider.press('ArrowRight');
	await expect(page.locator('#elapsed')).toHaveText('00:05:01');
	await slider.evaluate((node: HTMLInputElement) => {
		node.value = '340';
		node.dispatchEvent(new Event('input'));
	});
	await expect(status).toHaveText('Outdated location');
	await expect(
		phone.getByText('Location out of date', { exact: true }),
	).toBeVisible();
	await forward.click();
	await expect(status).toHaveText('Finished');
	await expect(play).toBeDisabled();
	await back.click();
	await expect(status).toHaveText('Off track');
	// The 150 s fix reached Water. The off-track fix alone could not confirm that visit.
	await expect(page.locator('#target')).toHaveText('Finish');
	await expect(page.locator('#progress')).toHaveText('1.1 km');
	await back.click();
	await expect(status).toHaveText('On track');
	await page.getByLabel('1000×').check();
	await play.click();
	await expect(status).toHaveText('Finished');
	await page.getByRole('button', { name: 'Reset', exact: true }).click();
	await expect(page.locator('#elapsed')).toHaveText('00:00:00');
	await expect(status).toHaveText('On track');
	await expect(page.getByLabel('60×')).toBeChecked();
	await expect(page.locator('#target')).toHaveText('Water');
	await expect(phone.locator('#ride-timeline')).toBeVisible();
});

test('bad replacements keep the open pair and narrow screens fit the controls', async ({
	page,
}) => {
	await page.addInitScript({ path: 'node_modules/axe-core/axe.min.js' });
	await page.goto('/docs/companion-replay/');
	const fit = page.locator('#fit');
	const plan = page.locator('#gpx');
	await plan.setInputFiles(route);
	await fit.setInputFiles(recording());
	await expect(page.locator('#match')).toHaveText('On track');
	expect(await violations(page)).toEqual([]);
	await fit.setInputFiles({ ...recording(), buffer: Buffer.from('bad') });
	await expect(page.getByRole('alert')).toContainText('FIT');
	await plan.setInputFiles(gpx('bad.gpx', '<gpx/>'));
	await expect(page.getByRole('alert')).toContainText('GPX');
	await expect(page.locator('#match')).toHaveText('On track');
	await expect(
		page.getByRole('button', { name: 'Play', exact: true }),
	).toBeEnabled();
	await plan.setInputFiles({ ...route, name: 'a'.repeat(120) + '.gpx' });
	await expect(page.locator('[role=alert]')).toBeEmpty();
	await expect(page.locator('#match')).toHaveText('On track');
	for (const width of [1440, 1024, 390, 320]) {
		await page.setViewportSize({ width, height: 900 });
		expect(
			await page.evaluate(() => document.documentElement.scrollWidth),
		).toBe(width);
		const left = await box(page.locator('#files')),
			right = await box(page.locator('.phone'));
		if (width >= 1024) expect(right.x).toBeGreaterThan(left.x + left.width);
		else expect(right.y).toBeGreaterThan(left.y + left.height);
	}
});

test('the profile seeks by pointer and an average in Companion changes only the estimate', async ({
	page,
}) => {
	await page.goto('/docs/companion-replay/');
	await page
		.locator('#gpx')
		.setInputFiles(
			gpx('plain.gpx', route.buffer.toString().replaceAll('<ele>0</ele>', '')),
		);
	await page.locator('#fit').setInputFiles(recording());
	const phone = page.frameLocator('iframe');
	await expect(phone.locator('#speed-whole')).toBeVisible();
	await expect(page.locator('#arrival')).toHaveText('–');
	await phone.locator('#speed-whole').pressSequentially('20');
	await phone.getByRole('button', { name: 'Use 20 km/h' }).click();
	// 1.112 km at 20 km/h takes just over three minutes.
	await expect(page.locator('#arrival')).toHaveText('03:03');
	await expect(page.locator('#speed')).toHaveText('28.8 km/h');
	await expect(page.locator('#plot-label')).toBeVisible();
	await page.getByRole('slider').click();
	await expect(page.locator('#match')).toHaveText('Off track');
	await expect(page.locator('.phone time')).toHaveText('03:05');
	await expect(page.locator('#plot-label')).toBeVisible();
});

test('the map follows the recorded ride through a detour, a rewind and a reset', async ({
	page,
}) => {
	await page.addInitScript({ path: 'node_modules/axe-core/axe.min.js' });
	await page.goto('/docs/companion-replay/');
	await page.locator('#gpx').setInputFiles(route);
	await page.locator('#fit').setInputFiles(recording());
	const map = page.getByRole('tab', { name: 'Map' });
	await map.click({ timeout: 3000 });
	const canvas = page.getByRole('img', { name: 'GPX route and FIT ride' });
	await expect(canvas).toBeVisible();
	await expect(page.locator('#map-route')).toHaveText('4.4 km');
	await expect(page.locator('#map-fit')).toHaveText('0.0 km');
	await expect(page.locator('#map-progress')).toHaveText('0.0 km');
	await page.getByRole('button', { name: 'Forward 5 min' }).click();
	await expect(page.locator('#map-fit')).toHaveText('2.4 km');
	await expect(page.locator('#map-route')).toHaveText('4.4 km');
	await expect(page.locator('#map-offset')).toHaveText('222 m');
	await expect(page.locator('#map-match')).toHaveText('Off track');
	const follow = page.getByRole('button', { name: 'Follow' });
	await page.getByRole('button', { name: 'Fit all' }).click();
	await expect(follow).toHaveAttribute('aria-pressed', 'false');
	const scale = page.locator('#map-scale');
	const before = await scale.innerText();
	await page.getByRole('button', { name: 'Zoom in' }).click();
	await expect(scale).not.toHaveText(before);
	await follow.click();
	await expect(follow).toHaveAttribute('aria-pressed', 'true');
	await canvas.press('ArrowLeft');
	await expect(follow).toHaveAttribute('aria-pressed', 'false');
	await page.getByRole('button', { name: 'Back 5 min' }).click();
	await expect(page.locator('#map-fit')).toHaveText('0.0 km');
	await page.getByRole('button', { name: 'Reset', exact: true }).click();
	await expect(follow).toHaveAttribute('aria-pressed', 'true');
	await expect(page.locator('#map-match')).toHaveText('On track');
	await page.setViewportSize({ width: 320, height: 900 });
	await expect
		.poll(() =>
			scale.evaluate((label) => {
				const range = document.createRange();
				range.selectNodeContents(label);
				return range.getClientRects().length;
			}),
		)
		.toBe(1);
	expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(
		320,
	);
	await page.setViewportSize({ width: 1440, height: 1000 });
	expect(await violations(page)).toEqual([]);
	await map.press('ArrowLeft');
	await expect(page.locator('#match')).toBeVisible();
	await expect(canvas).toBeHidden();
});

test('dropping a pair in either order replaces both files together or neither', async ({
	page,
}) => {
	await page.goto('/docs/companion-replay/');
	const files = page.locator('#files');
	const alert = files.locator('[role=alert]');
	const fit = { ...recording(), name: 'Activity.FIT' };
	const plan = { ...route, name: 'Route.GpX' };
	async function drop(...items: (typeof fit)[]) {
		const transfer = await page.evaluateHandle(
			(entries) => {
				const data = new DataTransfer();
				for (const entry of entries)
					data.items.add(new File([new Uint8Array(entry.bytes)], entry.name));
				return data;
			},
			items.map(({ name, buffer }) => ({ name, bytes: [...buffer] })),
		);
		const area = files.getByRole('heading');
		await area.dispatchEvent('dragenter', { dataTransfer: transfer });
		await area.dispatchEvent('dragover', { dataTransfer: transfer });
		await expect(files).toHaveAttribute('data-drag', '');
		await area.dispatchEvent('drop', { dataTransfer: transfer });
		await transfer.dispose();
		await expect(files).not.toHaveAttribute('data-drag', '');
	}
	await drop(plan, fit);
	await expect(page.locator('#fit-name')).toHaveText('Activity.FIT');
	await expect(page.locator('#gpx-name')).toHaveText('Route.GpX');
	await page.getByRole('button', { name: 'Forward 5 min' }).click();
	await expect(page.locator('#match')).toHaveText('Off track');
	const other = { ...fit, name: 'Other.fit' };
	const replacement = { ...plan, name: 'Other.gpx' };
	for (const invalid of [
		[fit, other],
		[plan, replacement],
		[fit],
		[fit, plan, other],
		[fit, { ...plan, name: 'notes.txt' }],
	]) {
		await drop(...invalid);
		await expect(alert).toContainText('one FIT');
	}
	await drop(other, gpx('broken.gpx', '<gpx/>'));
	await expect(alert).toContainText('GPX file with a track');
	await drop(replacement, { ...other, buffer: Buffer.from('bad') });
	await expect(alert).toContainText('FIT file');
	await expect(page.locator('#fit-name')).toHaveText('Activity.FIT');
	await expect(page.locator('#gpx-name')).toHaveText('Route.GpX');
	await expect(page.locator('#elapsed')).toHaveText('00:05:00');
	await expect(page.locator('#match')).toHaveText('Off track');
	await drop(other, replacement);
	await expect(alert).toBeEmpty();
	await expect(page.locator('#fit-name')).toHaveText('Other.fit');
	await expect(page.locator('#gpx-name')).toHaveText('Other.gpx');
	await expect(page.locator('#elapsed')).toHaveText('00:00:00');
	await expect(page.locator('#match')).toHaveText('On track');
});

test('the whole GPX stays black under the orange recording up to the selected fix', async ({
	page,
}) => {
	await page.goto('/docs/companion-replay/');
	await page
		.locator('#gpx')
		.setInputFiles(
			gpx('plain.gpx', route.buffer.toString().replaceAll('<ele>0</ele>', '')),
		);
	// The rider travels halfway down the eastbound route over five minutes.
	await page
		.locator('#fit')
		.setInputFiles(
			recording(Array.from({ length: 21 }, (_, i) => [i * 15, 0, i / 1000])),
		);
	await page.getByRole('tab', { name: 'Map' }).click();
	await page.getByRole('button', { name: 'Fit all' }).click();
	// Sample the centre of the route before and after the halfway mark,
	// and the black edge of the shared stretch. No forecast is available.
	const colours = () =>
		page.locator('#replay-map canvas').evaluate((node: HTMLCanvasElement) => {
			const { width: w, height: h } = node;
			const ctx = node.getContext('2d')!;
			return [
				[0.2, 0],
				[0.8, 0],
				[0.2, 2.5],
			].map(([x, y]) => {
				const [r, g, b, a] = ctx.getImageData(
					Math.floor(w * x),
					Math.floor(h / 2 + y * devicePixelRatio),
					1,
					1,
				).data;
				if (a < 200) return 'empty';
				if (r > 200 && g < 150 && b < 60) return 'orange';
				return r < 60 && g < 60 && b < 60 ? 'black' : 'other';
			});
		});
	await expect.poll(colours).toEqual(['black', 'black', 'black']);
	await page.getByRole('slider').press('End');
	await expect(page.locator('#map-fit')).toHaveText('2.4 km');
	await expect(page.locator('#map-progress')).toHaveText('2.2 km');
	await expect.poll(colours).toEqual(['orange', 'black', 'black']);
	await page.getByRole('slider').press('Home');
	await expect.poll(colours).toEqual(['black', 'black', 'black']);
});

test('opening FIT and GPX files and seeking only fetch local app resources', async ({
	page,
}) => {
	await page.goto('/docs/companion-replay/');
	await page.getByRole('button', { name: 'Open FIT…' }).waitFor();
	const origin = new URL(page.url()).origin;
	const unexpected: string[] = [];
	// The FIT parser is lazy-loaded and the simulator starts in a fresh frame.
	page.on('request', (request) => {
		const url = new URL(request.url());
		if (!/^https?:$/.test(url.protocol)) return;
		const asset =
			['script', 'stylesheet', 'font', 'image'].includes(
				request.resourceType(),
			) && /^\/(?:ride-demo|_astro|node_modules|@fs)\//.test(url.pathname);
		const frame =
			request.resourceType() === 'document' &&
			url.pathname === '/ride-demo/index.html';
		if (
			url.origin !== origin ||
			request.method() !== 'GET' ||
			request.postDataBuffer() !== null ||
			!/^(?:\?v=[a-f0-9]+)?$/.test(url.search) ||
			!(asset || frame)
		) {
			unexpected.push(
				request.method() + ' ' + request.resourceType() + ' ' + url.pathname,
			);
		}
	});
	await page.locator('#gpx').setInputFiles(route);
	await page.locator('#fit').setInputFiles(recording());
	await page.getByRole('tab', { name: 'Map' }).click();
	await page.getByRole('button', { name: 'Forward 5 min' }).click();
	await expect(page.locator('#map-fit')).toHaveText('2.4 km');
	await expect(
		page.frameLocator('iframe').locator('#ride-timeline'),
	).toBeVisible();
	expect(unexpected).toEqual([]);
});

test('the replay switch requests Apple Maps only after opt-in and falls back on error', async ({
	page,
}) => {
	await page.route('**/docs/companion-replay/', async (request) => {
		const response = await request.fetch();
		const body = (await response.text()).replace(
			/id="apple-maps"[^>]*>/,
			(tag) =>
				tag
					.replace(/ data-token="[^"]*"| hidden(="")?/g, '')
					.replace(/\/?>$/, ' data-token="test">'),
		);
		await request.fulfill({ response, body });
	});
	async function openMap() {
		await page.goto('/docs/companion-replay/');
		await page.getByRole('button', { name: 'Open FIT…' }).waitFor();
		await page.locator('#gpx').setInputFiles(route);
		await page.locator('#fit').setInputFiles(recording());
		await page.getByRole('tab', { name: 'Map' }).click({ timeout: 3000 });
	}
	await openMap();
	const toggle = page.getByRole('switch', {
		name: 'Enable Apple Maps',
		exact: true,
	});
	await expect(toggle).toBeVisible();
	await expect(toggle).not.toBeChecked();
	const policy = page.locator('#replay-map a[href="/go/privacy"]');
	await expect(policy).toBeVisible();
	await expect(toggle).toHaveAccessibleDescription(/IP address/);
	await page.setViewportSize({ width: 320, height: 900 });
	expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(
		320,
	);
	await page.setViewportSize({ width: 1440, height: 1000 });
	await expect(page.locator('#apple-background')).toBeHidden();
	await page.getByRole('button', { name: 'Fit all' }).click();
	await page.getByRole('button', { name: 'Follow' }).click();
	await mockNextMapKit(
		page,
		`
        window.mapkit = Object.assign(new EventTarget(), {
            MapRect: class { constructor(x) { this.x = x; } },
            Map: class {
                constructor(host, options) {
                    this.host = host;
                    this.visibleMapRect = options.visibleMapRect;
                }
                set visibleMapRect(rect) { this.host.dataset.west = String(rect.x); }
                destroy() { delete this.host.dataset.west; }
            }
        });
        window.finishLoading = window[document.currentScript.dataset.callback];
        `,
	);
	await toggle.press('Space');
	const host = page.locator('#apple-background');
	// Withdrawing permission while the script loads must prevent map creation.
	await page.waitForFunction(() => Reflect.has(window, 'finishLoading'));
	await toggle.uncheck();
	await page.evaluate(() => Reflect.get(window, 'finishLoading')());
	await expect(host).toBeHidden();
	await expect(host).not.toHaveAttribute('data-west', /.+/);
	await toggle.check();
	await expect(host).toBeVisible();
	await expect(host).toHaveAttribute('data-west', /.+/);
	const initial = Number(await host.getAttribute('data-west'));
	await page.getByRole('button', { name: 'Forward 5 min' }).click();
	await expect
		.poll(async () => Number(await host.getAttribute('data-west')) - initial)
		.toBeCloseTo(0.02 / 360, 6);
	await toggle.click();
	await expect(host).toBeHidden();
	await expect(host).not.toHaveAttribute('data-west', /.+/);
	await toggle.click();
	await expect(host).toBeVisible();
	await page.evaluate(() =>
		Reflect.get(window, 'mapkit').dispatchEvent(new Event('error')),
	);
	await expect(host).toBeHidden();
	await expect(page.locator('#map-scale')).toBeVisible();
	await expect(page.locator('#map-fit')).toHaveText('2.4 km');
	await toggle.click();
	await expect(host).toBeVisible();
	await page
		.locator('#fit')
		.setInputFiles({ ...recording(), name: 'another.fit' });
	await expect(page.locator('#fit-name')).toHaveText('another.fit');
	await expect(page.locator('#map-fit')).toHaveText('0.0 km');
	await expect(host).toBeVisible();
	await expect(toggle).toBeChecked();
	await openMap();
	await expect(toggle).not.toBeChecked();
});

test('Pause freezes the clock and the FIT trail, then Play continues from the same fix', async ({
	page,
}) => {
	await page.goto('/docs/companion-replay/');
	const chooser = page.waitForEvent('filechooser');
	await page.getByRole('button', { name: 'Open FIT…' }).click();
	await (
		await chooser
	).setFiles(
		recording(Array.from({ length: 601 }, (_, i) => [i, 0, i / 15000])),
	);
	await page.locator('#gpx').setInputFiles(route);
	await page.getByRole('tab', { name: 'Map' }).click();
	const play = page.getByRole('button', { name: 'Play', exact: true });
	const pause = page.getByRole('button', { name: 'Pause', exact: true });
	const elapsed = page.locator('#elapsed');
	const trail = page.locator('#map-fit');
	await play.click();
	await expect(trail).not.toHaveText('0.0 km');
	await expect(pause).toBeEnabled({ timeout: 1500 });
	await pause.click();
	await expect(play).toBeEnabled();
	const time = await elapsed.innerText();
	const distance = await trail.innerText();
	const index = Number(await page.getByRole('slider').inputValue());
	expect(index).toBeGreaterThan(0);
	// Three refresh intervals would move the rider by over 150 m at 60×.
	await page.waitForTimeout(360);
	expect(await elapsed.innerText()).toBe(time);
	expect(await trail.innerText()).toBe(distance);
	await play.click();
	await expect(pause).toBeEnabled();
	await expect
		.poll(async () => Number(await page.getByRole('slider').inputValue()))
		.toBeGreaterThan(index);
	await expect(trail).not.toHaveText(distance);
	await page.getByRole('button', { name: 'Reset', exact: true }).click();
	await expect(play).toBeEnabled();
	await expect(elapsed).toHaveText('00:00:00');
	await expect(trail).toHaveText('0.0 km');
});
