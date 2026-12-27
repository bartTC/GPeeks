import { execFileSync } from 'node:child_process';
import { globSync, readFileSync } from 'node:fs';
import FitParser from 'fit-file-parser';
import { load } from 'cheerio';
import { expect, test } from 'vitest';

test('the device matrix offers every GPX and FIT sample under its original filename', () => {
	const root = '../Fixtures/devices';
	const files = globSync('*.{gpx,fit}', { cwd: root }).sort();
	expect(files).toContain('GPeeks Compatibility Test.fit');
	const $ = load(readFileSync('dist/docs/device-tests/index.html'));
	const links = $('article a[download]').toArray();
	const paths = links.map(
		(a) =>
			new URL($(a).attr('href')!, 'https://example.org/docs/device-tests/')
				.pathname,
	);
	expect(paths.sort()).toEqual(
		files.map((name) => '/device-tests/' + encodeURIComponent(name)).sort(),
	);
	for (const name of files) {
		expect(readFileSync('dist/device-tests/' + name)).toEqual(
			readFileSync(root + '/' + name),
		);
	}
});

const fitPath = 'dist/device-tests/GPeeks Compatibility Test.fit';
const gpxPath = 'dist/device-tests/GPeeks Compatibility Test.gpx';

function convert(gpx: Buffer) {
	return execFileSync('python3', ['-B', '../Fixtures/garmin_fit.py'], {
		input: gpx,
	});
}

async function readCourse(bytes = readFileSync(fitPath)) {
	return new FitParser({
		force: false,
		includeRawMessages: [31, 32],
	}).parseAsync(bytes);
}

test('the GPX and FIT icon samples have matching names, positions and deliberate type mappings', async () => {
	const $ = load(readFileSync(gpxPath), { xml: true });
	const waypoints = $('wpt').toArray();
	const fit = await readCourse();
	const points = fit.course_points!;
	expect(waypoints).toHaveLength(22);
	const track = $('trkpt').toArray();
	expect(track).toHaveLength(301);
	expect(fit.records).toHaveLength(track.length);
	for (const [i, record] of fit.records!.entries()) {
		expect(record.position_lat).toBeCloseTo(Number($(track[i]).attr('lat')), 6);
		expect(record.position_long).toBeCloseTo(
			Number($(track[i]).attr('lon')),
			6,
		);
	}
	expect($('trkpt > ele')).toHaveLength(301);
	expect($('trkpt > time')).toHaveLength(301);
	expect(
		$('wpt > cmt')
			.map((_, node) => $(node).text())
			.get(),
	).toEqual(['Stop 3 min', 'Cut-off 2027-07-23T07:00:00+02:00']);
	expect(fit.records![0].altitude).toBe(100);
	expect(fit.records![0].timestamp).toEqual(new Date('2027-07-23T04:00:00Z'));
	expect(fit.records!.at(-1)?.timestamp).toEqual(
		new Date('2027-07-23T04:50:00Z'),
	);
	expect(points).toHaveLength(22);
	expect(points[0].name).toBe('Water 123456789-END');
	for (const [i, waypoint] of waypoints.entries()) {
		const point = points[i];
		expect(point.name).toBe($(waypoint).find('name').text());
		expect(point.position_lat).toBeCloseTo(Number($(waypoint).attr('lat')), 6);
		expect(point.position_long).toBeCloseTo(Number($(waypoint).attr('lon')), 6);
		if (i < 20)
			expect(
				Math.abs(point.distance! - (i < 17 ? 500 * (i + 1) : 10000)),
			).toBeLessThan(1);
	}
	const types = fit
		.raw_messages!.filter((m) => m.global_message_number === 32)
		.map(
			(m) =>
				m.fields.find((f) => f.field_definition_number === 5)!.raw_value[0],
		);
	expect(types.slice(0, 17)).toEqual([
		3, 0, 0, 4, 3, 48, 39, 93, 27, 35, 1, 5, 0, 51, 51, 0, 0,
	]);
	const offsets = [0, 10, 50];
	for (const [i, metres] of offsets.entries()) {
		const point = points[i + 17];
		expect(point.name).toBe('Offset ' + metres + ' m');
		expect(types[i + 17]).toBe(3);
		const record = fit.records![200];
		expect(point.timestamp).toEqual(record.timestamp);
		expect(point.position_lat).toBe(record.position_lat);
		const east =
			(point.position_long! - record.position_long!) *
			Math.cos((record.position_lat! * Math.PI) / 180) *
			111195;
		expect(east).toBeCloseTo(metres, 1);
	}
});

test('the FIT course links each visit to its track record and keeps the finish timer separate', async () => {
	const fit = await readCourse();
	const points = fit.course_points!.slice(-2);
	expect(
		points.map(({ name, distance }) => [name, Math.round(distance! / 10) * 10]),
	).toEqual([
		['OUT', 12300],
		['BACK', 14700],
	]);
	expect(points[0].position_lat).toBe(points[1].position_lat);
	expect(points[0].position_long).toBe(points[1].position_long);
	for (const [i, record] of [246, 294].entries()) {
		const { timestamp, position_lat, position_long, distance } =
			fit.records![record];
		expect(points[i]).toMatchObject({
			timestamp,
			position_lat,
			position_long,
			distance,
		});
	}
	expect(Math.abs(fit.records!.at(-1)!.distance! - 15000)).toBeLessThan(3);
	// The parser leaves Garmin's timer fields unnamed. Each duration is in milliseconds.
	const timers = fit.raw_messages!.map((message) => [
		message.global_message_number,
		...message.fields
			.filter((field) => [9, 13, 15].includes(field.field_definition_number))
			.map((field) => [
				field.field_definition_number,
				Buffer.from(field.raw_value).readUInt32LE(),
			]),
	]);
	expect(timers.filter((row) => row.length > 1)).toEqual([
		[31, [9, 4500000]],
		[32, [15, 180000]],
		[32, [13, 3600000]],
	]);
});

test('the published FIT is reproducible from the GPX and follows changes to the plan', async () => {
	const source = readFileSync(gpxPath);
	expect(convert(source)).toEqual(readFileSync(fitPath));
	const changed = source
		.toString()
		.replace('stop="3"', 'stop="4"')
		.replace(
			'start="2027-07-23T06:00:00+02:00"',
			'start="2027-07-23T06:10:00+02:00"',
		)
		.replace('kind="shop"', 'kind="toilet"')
		.replace('<name>06 Shop</name>', '<name>Market</name>');
	const fit = await readCourse(convert(Buffer.from(changed)));
	expect(fit.course_points![5].name).toBe('Market');
	const raw = fit.raw_messages!;
	const value = (message: number, field: number) =>
		Buffer.from(
			raw[message].fields.find((f) => f.field_definition_number === field)!
				.raw_value,
		);
	expect(value(6, 5)[0]).toBe(39);
	expect(value(0, 9).readUInt32LE()).toBe(3900000);
	expect(value(21, 15).readUInt32LE()).toBe(240000);
	expect(value(22, 13).readUInt32LE()).toBe(3000000);
	expect(fit.records![0].timestamp).toEqual(new Date('2027-07-23T04:10:00Z'));
});

test('all course points precede the matching record, including points sharing a distance', async () => {
	const fit = await new FitParser({
		force: false,
		includeRawMessages: [20, 32],
	}).parseAsync(readFileSync(fitPath));
	let record = 0;
	let point = 0;
	for (const message of fit.raw_messages!) {
		if (message.global_message_number === 20) {
			record++;
			continue;
		}
		const { name, timestamp, distance } = fit.course_points![point++];
		expect(fit.records![record], name).toMatchObject({ timestamp, distance });
	}
	expect(point).toBe(22);
});
