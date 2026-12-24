import { readFileSync } from 'node:fs';
import type { Locator } from 'playwright';
import { test, expect, box, violations } from '../support/browser.ts';

const route = '../Fixtures/waypoints/cutoffs-and-stops.gpx';
const cells = (row: Locator) => row.locator('th, td').allInnerTexts();
const gpx = (name: string, text: string) => ({
	name,
	mimeType: 'application/gpx+xml',
	buffer: Buffer.from(text),
});

// Durations and arrivals such as 2:26:34 and 07:37:55 +1, with a dash for zero.
function seconds(text: string) {
	if (text === '–') return 0;
	const [time, days = '0'] = text.split(' +');
	const [h, m, s] = time.split(':').map(Number);
	return Number(days) * 86400 + h * 3600 + m * 60 + s;
}

const breakdown = test.extend('sheet', async ({ page }, { onCleanup }) => {
	expect((await page.goto('/docs/time-breakdown/'))?.ok()).toBe(true);
	onCleanup(async () => {
		expect(
			await page.evaluate(() => localStorage.length + sessionStorage.length),
		).toBe(0);
	});
	const file = page.locator('#file');
	const result = page.locator('#result');
	const rows = page.locator('#waypoints tbody tr');
	const analysis = page.locator('#analysis');
	const position = page.getByRole('slider', { name: 'Position on the route' });
	const average = page.locator('#value-speed');
	const calculate = page.getByRole('button', { name: 'Calculate the average' });
	const reset = page.getByRole('button', { name: 'Reset to the file' });
	const forecast = page.getByRole('button', { name: 'Forecast', exact: true });
	const legs = page.getByLabel('For each leg');
	const finish = () => cells(rows.last());
	const duration = async () => seconds((await finish())[6]);

	async function change(
		key: string,
		value: string,
		end: string | null = 'Enter',
	) {
		const button = page.locator('#value-' + key);
		await button.click();
		const entry = page.locator('#settings [name="' + key + '"]');
		await expect(entry).toBeFocused();
		if (key === 'bike') await entry.selectOption(value);
		else await entry.fill(value);
		if (end) {
			await entry.press(end);
			await expect(entry).toBeHidden();
			await expect(button).toBeFocused();
		}
	}
	async function now() {
		const entries = await Promise.all(
			(await page.locator('#now tr').all()).map(cells),
		);
		return Object.fromEntries(entries) as Record<string, string>;
	}
	async function losses() {
		const terms = await page.locator('#losses dt').allInnerTexts();
		const values = await page.locator('#losses dd').allInnerTexts();
		return Object.fromEntries(terms.map((key, i) => [key, values[i]]));
	}
	async function demo() {
		await page
			.getByRole('button', { name: 'Use the Companion demo route' })
			.click();
		await expect(page.locator('#name')).toHaveText('MSR 2027');
	}
	async function view(name: string) {
		await page.getByRole('button', { name, exact: true }).click();
		await expect(analysis).toBeVisible();
		await page.setViewportSize({ width: 768, height: 800 });
		expect(
			await page.evaluate(
				() => document.documentElement.scrollWidth <= innerWidth,
			),
			name,
		).toBe(true);
		await page.setViewportSize({ width: 1280, height: 800 });
	}
	return {
		file,
		result,
		rows,
		analysis,
		position,
		average,
		calculate,
		reset,
		forecast,
		legs,
		finish,
		duration,
		change,
		now,
		losses,
		demo,
		view,
	};
});

const plan = breakdown.extend('plan', async ({ page, sheet }) => {
	await sheet.file.setInputFiles(route);
	await expect(page.locator('#name')).toHaveText('Cutoffs and stops');
	await expect(page.getByLabel('From the start')).toBeChecked();
	await expect(sheet.rows.last().locator('td').nth(5)).toHaveText('18:12:14');
	return sheet;
});

breakdown(
	'the physics plot also works before opening a file',
	async ({ page, sheet }) => {
		await expect(sheet.result).toBeHidden();
		await page.locator('#physics-only').click();
		await expect(sheet.analysis.locator('.plot')).toBeVisible();
		await sheet.file.setInputFiles(route);
		await expect(sheet.result).toBeVisible();
		await expect(sheet.rows.last().locator('td').nth(5)).toHaveText('18:12:14');
	},
);

plan(
	'leg times agree with the Mac route plan, including breaks and next-day margins',
	async ({ page, plan }) => {
		const { legs, rows, now, file, result, finish } = plan;
		await legs.check();
		const table = await Promise.all((await rows.all()).map(cells));
		// From Fixtures/route-plans/cutoffs-and-stops.md.
		expect(table.map((row) => [row[0], row[8].slice(0, 5)])).toEqual([
			['Start', '06:00'],
			['CP1 easy', '07:37'],
			['Lunch', '09:31'],
			['CP2 tight', '11:10'],
			['Hotel', '13:22'],
			['CP3 missed', '22:48'],
			['Finish', '00:12'],
		]);
		for (let i = 1; i < table.length; i++) {
			const before = table[i - 1],
				row = table[i];
			const [riding, fatigue, stopped, breaks] = row.slice(2, 6).map(seconds);
			expect(riding + fatigue + stopped + breaks).toBe(seconds(row[6]));
			expect(seconds(before[8]) + seconds(row[6])).toBe(seconds(row[8]));
			expect(breaks).toBe(seconds(before[7] || '–'));
			// Five minutes per hour are a twelfth of the riding.
			expect(Math.abs(stopped - (riding + fatigue) / 12)).toBeLessThanOrEqual(
				1,
			);
		}
		expect(table[2][7]).toBe('0:45:00');
		expect(table[4][7]).toBe('8:00:00');
		expect(table[3][10]).toMatch(/^\+0:14:/);
		expect(table[5][10]).toMatch(/^−12:48:/);
		const last = table.at(-1)!;
		expect(last[9]).toBe('20:00:00 +1');
		expect(last[10]).toMatch(/^\+19:47:/);
		await expect(page.locator('#clock')).toHaveText(
			'Start 06:00, arrival 00:12 +1, cut-off 20:00 +1, margin +19 h 48 min',
		);
		expect((await now())['Margin in the plan']).toBe(last[10]);
		await expect(page.locator('#summary dt')).toHaveText(['Total']);
		await expect(page.locator('#summary dd')).toHaveText(['18 h 12 min']);
		// An edited file can be chosen again under the same name.
		await Promise.all([page.waitForEvent('filechooser'), file.click()]);
		await expect(file).toHaveValue('');
		await expect(result).toBeVisible();
		await page.getByLabel('From the start').check();
		const total = await finish();
		expect(total[5]).toBe('8:45:00');
		expect(
			total
				.slice(2, 6)
				.map(seconds)
				.reduce((a, b) => a + b),
		).toBe(seconds(total[6]));
		expect(seconds('06:00:00') + seconds(total[6])).toBe(seconds(total[8]));
	},
);

plan(
	'the forecast accounts for breaks and stopped time already taken',
	async ({ page, plan }) => {
		const { finish, forecast, now, position } = plan;
		const total = await finish();
		const planned = seconds(total[6]);
		const [riding, fatigue, stopped, breaks] = total.slice(2, 6).map(seconds);
		await forecast.click();
		expect(seconds((await now())['= Duration'])).toBe(planned);
		await position.press('End');
		expect(seconds((await now())['= Duration'])).toBe(riding + fatigue);
		expect(seconds((await now())['Left out so far'])).toBe(stopped + breaks);
		await page.getByLabel('Takes the breaks').check();
		expect(seconds((await now())['= Duration'])).toBe(planned - stopped);
		await page.getByLabel('Takes the stopped time').check();
		for (const key of ['End', 'Home', 'PageUp']) {
			await position.press(key);
			expect(
				Math.abs(seconds((await now())['= Duration']) - planned),
				key,
			).toBeLessThanOrEqual(1);
		}
		await page.getByRole('button', { name: 'Breakdown', exact: true }).click();
		await expect(plan.average).toBeVisible();
	},
);

plan(
	'an entered average fixes moving time until cleared or recalculated',
	async ({ page, plan }) => {
		const { average, calculate, change, finish, duration, reset } = plan;
		const planned = await duration();
		const idle = page.locator('#settings .idle');
		await expect(average).toHaveText('= 22.9 km/h');
		await expect(idle).toHaveCount(0);
		await expect(calculate).toBeHidden();
		await change('speed', '10');
		const slow = await finish();
		// At 10 km/h, 200.2 km take 72,072 seconds of riding.
		expect(
			Math.abs(seconds(slow[2]) + seconds(slow[3]) - 72072),
		).toBeLessThanOrEqual(60);
		await expect(average).toHaveText('10 km/h');
		const greyed = {
			power: '200',
			mass: '70',
			bike: 'road',
			maxSpeed: '60',
			fatigue: '3',
			offset: '2',
		};
		await expect(idle).toHaveCount(Object.keys(greyed).length);
		for (const [key, value] of Object.entries(greyed)) {
			await expect(page.locator('#value-' + key)).toHaveClass(/\bidle\b/);
			await change(key, value);
			await expect(average).toHaveText('10 km/h');
			expect((await finish())[6], key).toBe(slow[6]);
		}
		await change('pauseMinutes', '10');
		await expect(average).toHaveText('10 km/h');
		expect(
			Math.abs((await duration()) - seconds(slow[6]) - 72072 / 12),
		).toBeLessThanOrEqual(60);
		await calculate.click();
		await expect(average).toHaveText(/^= (?!22\.9)/);
		await expect(idle).toHaveCount(0);
		await reset.click();
		await expect(average).toHaveText('= 22.9 km/h');
		await change('speed', '10');
		await change('speed', '');
		await expect(average).toHaveText('= 22.9 km/h');
		expect(await duration()).toBe(planned);
	},
);

plan(
	'removing fatigue and stopped time in the file saves the stated losses',
	async ({ page, plan }) => {
		const { finish, losses, file } = plan;
		const total = await finish();
		const fatigue = seconds(total[3]),
			stopped = seconds(total[4]);
		const lost = await losses();
		expect(fatigue).toBeGreaterThan(0);
		expect(seconds(lost.Fatigue)).toBe(fatigue);
		expect(seconds(lost.Together)).toBe(fatigue + stopped);
		const text = readFileSync(route, 'utf8');
		expect(text.match(/ fatigue="1"/g)).toHaveLength(1);
		expect(text.match(/ pause="5"/g)).toHaveLength(1);
		const rested = text
			.replace(' fatigue="1"', ' fatigue="0"')
			.replace(' pause="5"', ' pause="0"');
		await file.setInputFiles(gpx('rested.gpx', rested));
		await expect(page.locator('#losses dd').first()).toHaveText('0:00:00');
		expect((await finish())[6]).toBe(lost['Duration without both']);
		await file.setInputFiles(route);
		await expect(page.locator('#losses dd').first()).toHaveText(lost.Fatigue);
	},
);

plan(
	'settings compare the new duration with the file and restore invalid edits',
	async ({ page, plan }) => {
		const { duration, finish, losses, change, reset, result } = plan;
		const planned = await duration();
		const lost = await losses();
		const texts = page.locator('#settings [data-setting] button');
		const unchanged = [
			'150 W',
			'90 kg',
			'Gravel bike',
			'45 km/h',
			'5 min',
			'1 %',
			'0 km/h',
			'= 22.9 km/h',
		];
		await expect(texts).toHaveText(unchanged);
		await expect(
			page.locator('#settings :is(input, select):visible'),
		).toHaveCount(0);
		await expect(
			page.getByRole('button', { name: 'Average power 150 W', exact: true }),
		).toBeVisible();
		const inFile = page.locator('#summary dt', {
			hasText: 'With the values in the file',
		});
		await expect(inFile).toHaveCount(0);
		await expect(reset).toBeHidden();
		await change('fatigue', '0');
		await change('pauseMinutes', '0');
		await expect(page.locator('#value-fatigue')).toHaveText('0 %');
		expect((await finish())[6]).toBe(lost['Duration without both']);
		await expect(inFile.locator('xpath=following-sibling::dd')).toHaveText(
			'18 h 12 min',
		);
		const difference = page.locator('#summary dt', { hasText: 'Difference' });
		const shorter = await difference
			.locator('xpath=following-sibling::dd')
			.innerText();
		expect(shorter).toMatch(/^−/);
		expect(
			Math.abs(seconds(shorter.slice(1)) - seconds(lost.Together)),
		).toBeLessThanOrEqual(1);
		await reset.click();
		await expect(texts).toHaveText(unchanged);
		await expect(inFile).toHaveCount(0);
		for (const [key, value, later] of [
			['power', '120', true],
			['mass', '80', false],
			['bike', 'road', false],
			['maxSpeed', '20', true],
			['pauseMinutes', '10', true],
			['offset', '2', false],
		] as const) {
			await change(key, value);
			if (later) expect(await duration(), key).toBeGreaterThan(planned);
			else expect(await duration(), key).toBeLessThan(planned);
			await reset.click();
			expect(await duration(), key).toBe(planned);
		}
		await change('power', '300', 'Escape');
		await expect(texts).toHaveText(unchanged);
		await change('power', '0', null);
		await expect(page.locator('[name="power"]')).toHaveAttribute(
			'aria-invalid',
			'true',
		);
		await expect(result).toBeHidden();
		await page.locator('#name').click();
		await expect(texts).toHaveText(unchanged);
		await expect(result).toBeVisible();
		expect(await duration()).toBe(planned);
		await change('maxSpeed', '');
		await expect(page.locator('#value-maxSpeed')).toHaveText(
			'45 km/h (default)',
		);
		expect(await duration()).toBe(planned);
	},
);

plan(
	'forecast margins follow the selected checkpoint and disappear without a start time',
	async ({ page, plan }) => {
		const { forecast, position, rows, now, demo, file, legs } = plan;
		const margin = (await cells(rows.nth(3)))[10];
		await forecast.click();
		await page.getByLabel('Duration to').selectOption({ label: 'CP2 tight' });
		await position.press('End');
		expect(await now()).toMatchObject({
			Position: '100.1 km',
			'Margin in the plan': margin,
		});
		// The demo route has no stopped time. Only the hour in Röbel makes a difference.
		await demo();
		await expect(page.locator('#clock')).toContainText('arrival 15:16');
		await forecast.click();
		await page.getByLabel('Takes the breaks').uncheck();
		await position.press('End');
		expect(await now()).toMatchObject({
			'= Duration': '11:15:58',
			'Margin to the cut-off': '+9:44:02',
		});
		await file.setInputFiles('../Fixtures/waypoints/cutoffs-without-start.gpx');
		await expect(page.locator('#name')).not.toHaveText('MSR 2027');
		await expect(page.locator('#clock')).toBeEmpty();
		expect(await now()).not.toHaveProperty('Margin to the cut-off');
		await legs.check();
		for (const row of await rows.all())
			expect((await cells(row)).slice(8)).toEqual(['', '', '']);
	},
);

breakdown(
	'the data table can scroll without widening the page or the technical notes',
	async ({ page, sheet }) => {
		await sheet.file.setInputFiles(
			'../Fixtures/waypoints/cutoffs-without-start.gpx',
		);
		await sheet.legs.check();
		const notes = page.locator('#fatigue');
		await expect(notes.locator('article').first()).toBeVisible();
		for (const width of [768, 809, 810, 1024, 1280]) {
			await page.setViewportSize({ width, height: 800 });
			const rect = await box(page.locator('#breakdown'));
			expect(rect.width).toBeLessThanOrEqual(width);
			expect(
				await page.evaluate(
					() => document.documentElement.scrollWidth <= innerWidth,
				),
			).toBe(true);
			for (const section of await notes.locator('section').all()) {
				const title = await box(section.getByRole('heading', { level: 3 }));
				const content = await box(section.locator('article').first());
				expect(title.x + title.width).toBeLessThan(content.x);
				expect(content.x + content.width).toBeLessThanOrEqual(
					rect.x + rect.width,
				);
			}
		}
	},
);

breakdown(
	'fatigue examples match the demo route within half a minute',
	async ({ page, sheet }) => {
		await sheet.demo();
		const examples = page.locator('#example tbody tr');
		await expect(examples).toHaveCount(2);
		for (const [index, percent] of ['1', '2'].entries()) {
			const times = (await cells(examples.nth(index))).slice(1);
			expect(times).toHaveLength(2);
			for (const [column, offset] of ['-8', '0'].entries()) {
				await sheet.change('fatigue', percent);
				await sheet.change('offset', offset);
				const lost = seconds((await sheet.losses()).Fatigue);
				expect(
					Math.abs(lost - seconds(times[column] + ':00')),
				).toBeLessThanOrEqual(30);
			}
		}
	},
);

breakdown(
	'profile selection and CSV export cover all 3061 stretches',
	async ({ page, sheet }) => {
		const { demo, view, analysis, change } = sheet;
		await demo();
		await change('fatigue', '2');
		await change('offset', '0');
		await view('Profile');
		await expect(analysis.locator('.plot')).toHaveCount(6);
		await analysis.getByRole('slider').press('End');
		await expect(analysis.locator('.inspector h3')).toHaveText(
			'Stretch 3061 of 3061',
		);
		await analysis.getByLabel('Group by').selectOption('quarter');
		await analysis.getByRole('button', { name: 'Quarter 1' }).click();
		await expect(analysis.locator('.inspector h3')).toHaveText(
			'Stretch 1 of 3061',
		);
		expect(
			await analysis.locator('.selection').first().getAttribute('d'),
		).toBeTruthy();
		const download = page.waitForEvent('download');
		await page.locator('#export').click();
		const exported = readFileSync(await (await download).path(), 'utf8')
			.trimEnd()
			.split(/\r?\n/);
		expect(exported).toHaveLength(3062);
		expect(exported[0]).toContain('cumulative_s');
	},
);

breakdown(
	'comparison redistributes a fixed duration and sensitivity shows the cost of fatigue',
	async ({ sheet }) => {
		const { demo, view, change, analysis, calculate } = sheet;
		await demo();
		await view('Comparison');
		await change('speed', '25');
		await change('fatigue', '0');
		await analysis.getByRole('button', { name: 'Keep as A' }).click();
		await change('fatigue', '2');
		// 306.14 km at 25 km/h plus one hour in Röbel.
		const total = await cells(
			analysis.locator('table').last().locator('tr').last(),
		);
		expect(total.slice(2, 5)).toEqual(['13:14:44', '13:14:44', '0:00:00']);
		expect(
			(await cells(analysis.locator('tr', { hasText: 'Röbel' })))[4],
		).toContain('−');
		await calculate.click();
		await view('Sensitivity');
		const grid = analysis.locator('table').nth(1).locator('tbody tr');
		await expect(grid).toHaveCount(9);
		expect((await cells(grid.first())).slice(1)).toEqual(
			Array(9).fill('0:00:00'),
		);
		await analysis.getByLabel('Cell value').selectOption('duration');
		await expect(grid.first()).not.toContainText('0:00:00');
	},
);

breakdown('physics applies the descent limit', async ({ sheet }) => {
	const { demo, view, analysis, change } = sheet;
	await demo();
	await change('fatigue', '2');
	await change('offset', '0');
	await view('Physics');
	const descent = analysis.getByLabel('Descent · km/h');
	await descent.fill('45');
	await descent.press('Tab');
	const slider = analysis.getByRole('slider');
	await slider.fill('120');
	await expect(analysis.locator('.facts')).toContainText('45.00 km/h');
	await slider.press('ArrowLeft');
	await expect(analysis.locator('.facts')).toContainText('31.50 km/h');
});

breakdown(
	'the maximum break in Röbel uses the route time zone and rejects an impossible finish',
	async ({ sheet }) => {
		const { demo, view, analysis, change } = sheet;
		await demo();
		await change('speed', '25');
		await view('Constraints');
		const target = analysis.getByLabel('Finish in start time zone');
		await analysis.getByLabel('Solve for').selectOption('stop');
		await analysis
			.getByLabel('Break at')
			.selectOption({ label: 'Rest Stop Röbel' });
		const solve = analysis.getByRole('button', { name: 'Solve', exact: true });
		const answer = analysis.getByRole('status');
		// 306.14 km at 25 km/h takes 12:14:44. Starting at 03:00 leaves
		// 15 whole minutes for the break before 15:30 in the route's time zone.
		await target.fill('2027-05-29T15:30');
		await solve.click();
		await expect(answer.locator('dd').nth(0)).toHaveText('15 min');
		await expect(answer.locator('dd').nth(1)).toHaveText('Finish target');
		await target.fill('2027-05-29T15:14');
		await expect(answer).toBeEmpty();
		await solve.click();
		await expect(answer).toContainText('No feasible value');
		await expect(answer.locator('dd')).toHaveCount(0);
	},
);

breakdown(
	'GPX and FIT validation separate a ten-second stop and discard invalid recordings',
	async ({ page, sheet }) => {
		const { demo, file, change, analysis, view } = sheet;
		await demo();
		const points = [
			[0, '00:00'],
			[0.0045, '00:50'],
			[0.0045, '01:00'],
			[0.009, '01:50'],
		]
			.map(
				([lon, t]) =>
					`<trkpt lat="0" lon="${lon}"><ele>0</ele><time>2026-01-01T10:${t}Z</time></trkpt>`,
			)
			.join('');
		const track = '<gpx><trk><trkseg>' + points + '</trkseg></trk></gpx>';
		await file.setInputFiles(gpx('flat.gpx', track));
		await expect(page.locator('#name')).not.toHaveText('MSR 2027');
		await change('mass', '90');
		await change('power', '150');
		await change('bike', 'road');
		await change('speed', '36');
		await view('Validation');
		const recording = analysis.locator('input[type=file]');
		await recording.setInputFiles(gpx('ride.gpx', track));
		await expect(analysis.locator('.facts')).toContainText(
			'Recorded moving0:01:40',
		);
		await expect(analysis.locator('.facts')).toContainText(
			'Stopped estimate0:00:10',
		);
		const fit = Buffer.from(
			'DiDEUk4AAAAuRklUuLNAAAAUAAT9BIYABIUBBIUHAoQAAMqaOwAAAAAAAAAAfQAAMsqaOwAAAAC30QAA' +
				'fQAAPMqaOwAAAAC30QAAfQAAbsqaOwAAAABuowEAfQB6TA==',
			'base64',
		);
		await recording.setInputFiles({
			name: 'ride.fit',
			mimeType: 'application/octet-stream',
			buffer: fit,
		});
		await expect(analysis.locator('.plot')).toHaveCount(3);
		await expect(analysis.locator('.plot').last()).toContainText('125.00');
		await recording.setInputFiles({
			name: 'empty.fit',
			mimeType: 'application/octet-stream',
			buffer: Buffer.from('bad'),
		});
		await expect(analysis.locator('.plot')).toHaveCount(0);
		await expect(analysis.locator('p[role=status]')).toContainText(
			'No matching movement',
		);
		await view('Profile');
		await view('Validation');
		await expect(analysis.locator('.plot')).toHaveCount(0);
	},
);

breakdown(
	'a route without elevations needs an average and rejects an invalid speed',
	async ({ page, sheet }) => {
		const { file, result, average, change, duration } = sheet;
		await file.setInputFiles('../Fixtures/tracks/no-elevation.gpx');
		await expect(page.locator('#settings [data-setting]:visible')).toHaveCount(
			1,
		);
		await expect(average).toHaveText('Not set');
		await expect(result).toBeHidden();
		await change('speed', '20');
		await expect(result).toBeVisible();
		// At a constant 20 km/h, 10 km take half an hour.
		expect(Math.abs((await duration()) - 1800)).toBeLessThanOrEqual(5);
		await expect(page.locator('#lost')).toBeHidden();
		await change('speed', '200', null);
		await expect(page.locator('#speed')).toHaveAttribute(
			'aria-invalid',
			'true',
		);
		await expect(result).toBeHidden();
		await page.locator('#speed').press('Enter');
		await expect(average).toHaveText('20 km/h');
		await expect(result).toBeVisible();
	},
);

breakdown(
	'opening a valid file clears the import error and the power editor passes axe',
	async ({ page, sheet }) => {
		const message = page.locator('#message');
		await sheet.file.setInputFiles('../Fixtures/tracks/no-elevation.gpx');
		await expect(page.locator('#opened')).toBeVisible();
		await sheet.file.setInputFiles('../Fixtures/broken/not-xml.gpx');
		await expect(message).not.toBeEmpty();
		await expect(page.locator('#opened')).toBeHidden();
		await sheet.file.setInputFiles(route);
		await expect(message).toBeEmpty();
		await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
		await page.locator('#value-power').click();
		expect(await violations(page)).toEqual([]);
	},
);
