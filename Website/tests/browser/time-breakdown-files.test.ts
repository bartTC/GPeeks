import { readFileSync } from 'node:fs';
import type { Page, Locator } from 'playwright';
import { expect } from '../support/browser.ts';
import { breakdown, gpx, track } from '../support/time-breakdown.ts';

// Hold only the first read. Let the browser decode both real files, then
// release the older one after the newer result has reached the screen.
async function holdFirstRead(page: Page, kind: 'route' | 'recording') {
	const gate = await page.evaluateHandle((kind) => {
		const started = Promise.withResolvers<void>();
		const resume = Promise.withResolvers<void>();
		if (kind === 'route') {
			const read = FileReader.prototype.readAsText;
			FileReader.prototype.readAsText = function (...args) {
				FileReader.prototype.readAsText = read;
				const load = this.onload!;
				this.onload = async (event) => {
					started.resolve();
					await resume.promise;
					load.call(this, event);
				};
				read.apply(this, args);
			};
		} else {
			const read = File.prototype.text;
			File.prototype.text = async function () {
				File.prototype.text = read;
				const text = await read.call(this);
				started.resolve();
				await resume.promise;
				return text;
			};
		}
		return { started: started.promise, release: resume.resolve };
	}, kind);
	return {
		ready: () => gate.evaluate((g) => g.started),
		async finish() {
			await gate.evaluate((g) => {
				g.release();
				// Give the import's promise continuations a turn before inspecting the result.
				return new Promise<void>((done) => requestAnimationFrame(() => done()));
			});
			await gate.dispose();
		},
	};
}

breakdown(
	'a late route cannot replace a newer file and its edited speed',
	async ({ page, sheet }) => {
		const first = await holdFirstRead(page, 'route');
		await sheet.file.setInputFiles(
			'../Fixtures/waypoints/cutoffs-and-stops.gpx',
		);
		await first.ready();
		await sheet.file.setInputFiles('../Fixtures/tracks/no-elevation.gpx');
		await expect(page.locator('#name')).toHaveText('No elevation');
		await sheet.change('speed', '20');
		await first.finish();
		await expect(page.locator('#name')).toHaveText('No elevation');
		await expect(sheet.average).toHaveText('20 km/h');
		expect(Math.abs((await sheet.duration()) - 1800)).toBeLessThanOrEqual(5);
	},
);

breakdown(
	'a late invalid route cannot hide a valid plan',
	async ({ page, sheet }) => {
		const first = await holdFirstRead(page, 'route');
		await sheet.file.setInputFiles('../Fixtures/broken/not-xml.gpx');
		await first.ready();
		await sheet.demo();
		await first.finish();
		await expect(page.locator('#message')).toBeEmpty();
		await expect(sheet.result).toBeVisible();
		await expect(page.locator('#clock')).toContainText('arrival 15:16');
	},
);

// The equatorial track spans 0.009 degrees, about 1,000.75 m. At 36 km/h
// this takes 100.075 s. Six stopped minutes per hour add a tenth on top.
const flat = breakdown.extend('flat', async ({ page, sheet }) => {
	await sheet.file.setInputFiles(gpx('flat.gpx', track));
	await expect(page.locator('#name')).toHaveText('flat');
	await sheet.change('mass', '90');
	await sheet.change('power', '150');
	await sheet.change('bike', 'road');
	await sheet.change('fatigue', '0');
	await sheet.change('pauseMinutes', '6');
	await sheet.change('speed', '36');
	return sheet;
});

for (const old of ['valid', 'invalid']) {
	flat(
		'a late ' + old + ' recording leaves the newer comparison in place',
		async ({ page, flat }) => {
			await flat.view('Validation');
			const input = flat.analysis.locator('input[type=file]');
			const status = flat.analysis.locator('p[role=status]');
			const first = await holdFirstRead(page, 'recording');
			await input.setInputFiles(
				gpx(
					'previous.gpx',
					old === 'valid' ? track.replace('01:50Z', '02:00Z') : '<gpx>',
				),
			);
			await first.ready();
			await input.setInputFiles(gpx('current.gpx', track));
			await expect(status).toContainText('current.gpx');
			await first.finish();
			await expect(status).toContainText('current.gpx');
			await flat.view('Profile');
			await flat.view('Validation');
			await expect(status).toContainText('current.gpx');
			await expect(flat.analysis.locator('.facts')).toContainText(
				'Recorded moving0:01:40',
			);
		},
	);
}

flat(
	'leaving validation while a recording loads discards the pending comparison',
	async ({ page, flat }) => {
		await flat.view('Validation');
		const first = await holdFirstRead(page, 'recording');
		await flat.analysis
			.locator('input[type=file]')
			.setInputFiles(gpx('previous.gpx', track));
		await first.ready();
		await flat.view('Profile');
		await first.finish();
		await flat.view('Validation');
		await expect(flat.analysis.locator('p[role=status]')).toBeEmpty();
		await expect(flat.analysis.locator('.plot')).toHaveCount(0);
	},
);

async function csv(button: Locator, name: string) {
	const downloading = button.page().waitForEvent('download');
	await button.click();
	const file = await downloading;
	expect(file.suggestedFilename()).toBe(name + '.csv');
	return readFileSync(await file.path(), 'utf8');
}

breakdown(
	'waypoint CSV preserves quoted names and line breaks and keeps formula-like names as text',
	async ({ page, sheet }) => {
		const names = ['Café, "Röbel"\nNord', '=1+1', '+12', '-12', '@home'];
		const waypoints = names
			.map(
				(name, i) =>
					`<wpt lat="0" lon="0.00${i + 1}"><name>${name}</name></wpt>`,
			)
			.join('');
		const line = Array.from(
			{ length: 7 },
			(_, i) => `<trkpt lat="0" lon="0.00${i}"/>`,
		).join('');
		await sheet.file.setInputFiles(
			gpx(
				'names.gpx',
				`<gpx>${waypoints}<trk><trkseg>${line}</trkseg></trk></gpx>`,
			),
		);
		await expect(page.locator('#name')).toHaveText('names');
		await sheet.change('speed', '20');
		const text = await csv(
			page.getByRole('button', { name: 'Export waypoints' }),
			'waypoints',
		);
		// Inspect the encoded fields themselves, including the LF inside the first name.
		const [header, ...rows] = text.split('\r\n');
		expect(header).toMatch(/^"name",/);
		expect(rows).toHaveLength(6);
		expect(rows[0]).toMatch(/^"Café, ""Röbel""\nNord",/);
		for (const [i, name] of names.slice(1).entries())
			expect(rows[i + 1].startsWith(`"'${name}",`)).toBe(true);
		expect(rows.at(-1)).toMatch(/^"Finish",/);
	},
);

// Numeric exports have no free-text fields. Look up columns by name so
// reordering them cannot change the meaning of an assertion.
async function numbers(page: Page, label: string, name: string) {
	const text = await csv(
		page.getByRole('button', { name: label, exact: true }),
		name,
	);
	const [header, ...lines] = text.split('\r\n');
	const keys = header.split(',').map((key) => JSON.parse(key) as string);
	return lines.map((line) => {
		const cells = line.split(',');
		expect(cells).toHaveLength(keys.length);
		return Object.fromEntries(
			keys.map((key, i) => [
				key,
				cells[i] === '' ? null : JSON.parse(cells[i]),
			]),
		);
	});
}

flat(
	'stretch CSV separates cumulative riding and stopped time from individual stretches',
	async ({ page, flat }) => {
		await flat.view('Profile');
		const rows = await numbers(page, 'Export stretches', 'stretches');
		expect(rows).toHaveLength(10);
		const last = rows.at(-1)!;
		expect(last).toMatchObject({
			bike: 'road',
			mass_kg: 90,
			power_w: 150,
			average_kmh: 36,
			cumulative_s: 0,
		});
		expect(rows[0].from).toBe(0);
		expect(last.to).toBeCloseTo(1000.754, 2);
		expect(rows[0].planned_s).toBeCloseTo(10.008, 2);
		expect(last.moving_s).toBeCloseTo(100.075, 2);
		expect(last.stopped_s).toBeCloseTo(10.008, 2);
		expect(rows.reduce((sum, row) => sum + row.planned_s, 0)).toBeCloseTo(
			100.075,
			2,
		);
	},
);

flat(
	'comparison CSV includes stopped time in the difference between plans',
	async ({ page, flat }) => {
		await flat.view('Comparison');
		await flat.analysis.getByRole('button', { name: 'Keep as A' }).click();
		await flat.change('speed', '18');
		const rows = await numbers(page, 'Export comparison', 'comparison');
		const last = rows.at(-1)!;
		expect(last.a_moving_s).toBeCloseTo(100.075, 2);
		expect(last.b_moving_s).toBeCloseTo(200.151, 2);
		expect(last.delta_s).toBeCloseTo(110.083, 2);
	},
);

flat(
	'recording CSV excludes the stop and leaves unavailable power blank',
	async ({ page, flat }) => {
		await flat.change('speed', '18');
		await flat.view('Validation');
		await flat.analysis
			.locator('input[type=file]')
			.setInputFiles(gpx('ride.gpx', track));
		const rows = await numbers(page, 'Export matched stretches', 'recording');
		expect(rows).toHaveLength(10);
		expect(rows[0].measured_w).toBeNull();
		expect(rows[0].measured_s).toBeCloseTo(10, 4);
		expect(rows[0].model_s).toBeCloseTo(20.015, 2);
		expect(rows[0].error_s).toBeCloseTo(-10.015, 2);
		expect(rows.at(-1)!.residual_s).toBeCloseTo(-100.151, 2);
	},
);

flat(
	'grid CSV reflects the chosen inputs and their change from the original plan',
	async ({ page, flat }) => {
		await flat.view('Sensitivity');
		await flat.analysis
			.getByRole('combobox', { name: 'Rows' })
			.selectOption('pauseMinutes');
		const grid = flat.analysis.locator('table').nth(1);
		await expect(grid.locator('tbody tr')).toHaveCount(9);
		const rows = await numbers(page, 'Export grid', 'sensitivity');
		expect(rows).toHaveLength(81);
		// Three more minutes per hour add five percent of the riding time.
		const base = rows.find(
			(row) => row.pauseMinutes === 6 && row.offset === 0,
		)!;
		const longer = rows.find(
			(row) => row.pauseMinutes === 9 && row.offset === 0,
		)!;
		expect(base.change_s).toBeCloseTo(0, 5);
		expect(base.duration_s).toBeCloseTo(110.083, 2);
		expect(longer.change_s).toBeCloseTo(5.004, 2);
		expect(longer.fatigue_s).toBe(0);
	},
);

breakdown(
	'power curve CSV changes the descent cap only below minus eight percent',
	async ({ page, sheet }) => {
		await page.locator('#physics-only').click();
		const descent = sheet.analysis.getByLabel('Descent · km/h');
		await descent.fill('45');
		await descent.press('Tab');
		const rows = await numbers(page, 'Export curves', 'power-curves');
		// 45 km/h is 12.5 m/s. A steeper descent uses 70% of that limit.
		const speed = (grade: number) =>
			rows.find((row) => row.power === 150 && row.gradient_percent === grade)!
				.speed;
		expect(speed(-8)).toBeCloseTo(12.5, 5);
		expect(speed(-8.1)).toBeCloseTo(8.75, 5);
	},
);
