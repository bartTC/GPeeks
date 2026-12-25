import type { Locator } from 'playwright';
import { test, expect } from './browser.ts';

export const cells = (row: Locator) => row.locator('th, td').allInnerTexts();
export const gpx = (name: string, text: string) => ({
	name,
	mimeType: 'application/gpx+xml',
	buffer: Buffer.from(text),
});

// A straight kilometre with a ten-second stop halfway through.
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
export const track = '<gpx><trk><trkseg>' + points + '</trkseg></trk></gpx>';

// Durations and arrivals such as 2:26:34 and 07:37:55 +1, with a dash for zero.
export function seconds(text: string) {
	if (text === '–') return 0;
	const [time, days = '0'] = text.split(' +');
	const [h, m, s] = time.split(':').map(Number);
	return Number(days) * 86400 + h * 3600 + m * 60 + s;
}

export const breakdown = test.extend('sheet', async ({ page }, {
	onCleanup,
}) => {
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
	const experiment = page.locator('#model-panel');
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
		if (await page.locator('#examples').isHidden())
			await page.locator('#browse').click();
		await page.locator('[data-route]').filter({ hasText: 'MSR 2027' }).click();
		await page.locator('#examples [data-open]:visible').click();
		await expect(page.locator('#name')).toHaveText('MSR 2027');
		await expect(page.locator('[data-view="Profile"]')).toHaveAttribute(
			'aria-pressed',
			'true',
		);
	}
	async function view(name: string) {
		await page.getByRole('button', { name, exact: true }).click();
		await expect(name === 'Speed model' ? experiment : analysis).toBeVisible();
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
		experiment,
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
