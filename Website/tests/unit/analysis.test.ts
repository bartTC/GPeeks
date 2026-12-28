import { surfaceImpact } from '../../src/analysis/surface.ts';
import { test } from 'vitest';
import assert from 'node:assert/strict';
import {
	profile,
	groups,
	solve,
	experiment,
	summary,
} from '../../src/analysis/model.ts';
import { compareRecording } from '../../src/analysis/activity.ts';
import { planRows } from '../../src/time-breakdown.ts';
import { RideSession } from '../../../Companion/src/lib/forecast.ts';

import type { Ride } from '../../../Companion/src/lib/types.ts';
const points = [
	{ lat: 0, lon: 0, distance: 0, elevation: 0 },
	{ lat: 0, lon: 0.009, distance: 1000, elevation: 0 },
];
const ride: Ride = {
	points,
	segments: [points],
	totalDistance: 1000,
	filename: 'flat.gpx',
	kind: 'track',
	name: 'Flat',
	notes: '',
	hasElevation: true,
	hasLine: true,
	minElevation: 0,
	maxElevation: 0,
	ascent: 0,
	descent: 0,
	legs: [],
	waypoints: [
		{
			id: 1,
			lat: 0,
			lon: 0.0045,
			offset: 0,
			elevation: 0,
			kind: 'stop',
			name: 'Lunch',
			hidden: false,
			distance: 500,
			stop: 600,
			cutoff: '2025-01-01T10:05:00Z',
		},
	],
	settings: {
		start: '2025-01-01T10:00:00Z',
		power: 150,
		bike: 'road',
		mass: 90,
		fatigue: 0,
		pauseMinutes: 0,
	},
};

test('a fixed average distributes time and the profile totals agree with the plan', () => {
	const rows = profile(ride, 10);
	assert.equal(rows.length, 10);
	assert.ok(Math.abs(rows[9].moving_s - 360) < 1e-8);
	assert.equal(rows[9].loss_s, 0);
	assert.equal(groups(rows, 'quarter').length, 4);
	assert.equal(groups(rows, 'gradient')[0].indices.length, 10);
	assert.equal(summary(rows).capped, 0);
	const tired = profile(
		{ ...ride, settings: { ...ride.settings, fatigue: 5 } },
		10,
	);
	assert.ok(tired[4].moving_s < 180);
	assert.ok(Math.abs(tired[9].moving_s - 360) < 1e-8);
});
test('stopped time counts once and planned breaks are fixed', () => {
	const result = experiment(ride, { pauseMinutes: 6 }, 10);
	assert.ok(Math.abs(result.duration - 996) < 1e-7);
	assert.equal(result.fatigue, 0);
});
test('the first deadline binds, a stop there delays only the finish', () => {
	const pause = solve(ride, 10, 1600, 'pauseMinutes');
	assert.equal(pause.value, 40);
	assert.equal(pause.name, 'Lunch');
	assert.equal(solve(ride, 10, 1200, 'stop', 1).value, 14);
	assert.equal(solve(ride, 10, 359, 'stop', 1).value, null);
	assert.equal(solve(ride, 10, 2000, 'power').value, null);
});
test('a 100 s ride with a 10 s stop has zero moving residual at 36 km/h', () => {
	const samples = [
		[0, 0],
		[50, 0.0045],
		[60, 0.0045],
		[110, 0.009],
	].map(([time, lon]) => ({ lat: 0, lon, time, watts: 100 }));
	const result = compareRecording(ride, profile(ride, 36), samples);
	assert.equal(result.stopped, 10);
	assert.equal(result.moving, 100);
	assert.ok(Math.abs(result.rows.at(-1)!.residual_s!) < 1e-6);
	assert.ok('measured_w' in result.rows[0]);
	assert.equal(result.rows[0].measured_w, 100);
	assert.throws(() =>
		compareRecording(
			ride,
			profile(ride),
			samples.map((s) => ({ ...s, lat: 50 })),
		),
	);
});

test('a recording gap adds neither stopped nor riding time and partial coverage is prorated', () => {
	const samples = [
		[0, 0],
		[25, 0.00225],
		[200, 0.00675],
		[225, 0.009],
	].map(([time, lon]) => ({ lat: 0, lon, time }));
	const result = compareRecording(ride, profile(ride, 36), samples);
	assert.equal(result.stopped, 0);
	assert.equal(result.moving, 50);
	assert.equal(result.excluded, 175);
	assert.ok(Math.abs(result.planned - 50) < 1e-6);
	assert.ok('measured_w' in result.rows[0]);
	assert.equal(result.rows[0].measured_w, null);
});
test('a kilometre in two minutes needs at least 153 W before the drivetrain', () => {
	// At 30 km/h the road bike needs 0.192 × (30 / 3.6)³ + 90 × 9.81 × 0.005 × 30 / 3.6 W.
	const flat = { ...ride, waypoints: [] };
	assert.equal(solve(flat, undefined, 120, 'power').value, 153);
	assert.equal(solve(flat, undefined, 1000, 'fatigue').bound, true);
});

test.each([
	{
		reason: '120 seconds still count',
		gap: 120,
		part: 0,
		moving: 170,
		excluded: 0,
		planned: 75,
	},
	{
		reason: '121 seconds break the recording',
		gap: 121,
		part: 0,
		moving: 50,
		excluded: 121,
		planned: 50,
	},
	{
		reason: 'a new GPX segment starts a new match',
		gap: 25,
		part: 1,
		moving: 50,
		excluded: 25,
		planned: 50,
	},
	{
		reason: '250 metres in six seconds exceed 40 m/s',
		gap: 6,
		part: 0,
		moving: 50,
		excluded: 6,
		planned: 50,
	},
])(
	'recording intervals: $reason',
	({ gap, part, moving, excluded, planned }) => {
		// Two 25 s stretches surround the interval in question. Each covers
		// 250 m and takes 25 s in the plan at 36 km/h.
		const result = compareRecording(ride, profile(ride, 36), [
			{ lat: 0, lon: 0, time: 0, part: 0 },
			{ lat: 0, lon: 0.00225, time: 25, part: 0 },
			{ lat: 0, lon: 0.0045, time: 25 + gap, part },
			{ lat: 0, lon: 0.00675, time: 50 + gap, part },
		]);
		assert.equal(result.moving, moving);
		assert.equal(result.excluded, excluded);
		assert.equal(result.stopped, 0);
		assert.ok(Math.abs(result.planned - planned) < 1e-6);
	},
);

test('duplicate timestamps are skipped, but an invalid position breaks the match', () => {
	const result = compareRecording(ride, profile(ride, 36), [
		{ lat: 0, lon: 0, time: 0 },
		{ lat: 0, lon: 0.00225, time: 25 },
		{ lat: 0, lon: 0.0045, time: 25 },
		{ lat: 0, lon: 0.0045, time: 50 },
		{ lat: NaN, lon: 0.005, time: 60 },
		{ lat: 0, lon: 0.00675, time: 75 },
		{ lat: 0, lon: 0.009, time: 100 },
	]);
	assert.equal(result.skipped, 2);
	assert.equal(result.moving, 75);
	assert.equal(result.excluded, 25);
	assert.equal(result.stopped, 0);
	assert.ok(Math.abs(result.planned - 75) < 1e-6);
});

test.each([
	{ source: 'the final waypoint', cutoff: undefined, minutes: 4 },
	{
		source: 'the route in preference to the final waypoint',
		cutoff: '2025-01-01T10:12:00Z',
		minutes: 6,
	},
])(
	'the maximum lunch break respects the cut-off from $source',
	({ cutoff, minutes }) => {
		// Six minutes of riding from 10:00. The target allows 20 minutes,
		// but the GPX closes the finish at 10:10 or 10:12.
		const destination = {
			...ride.waypoints[0],
			...points[1],
			id: 2,
			name: 'Station',
			stop: 0,
			cutoff: '2025-01-01T10:10:00Z',
		};
		const route = {
			...ride,
			settings: { ...ride.settings, cutoff },
			waypoints: [ride.waypoints[0], destination],
		};
		const answer = solve(route, 10, 1200, 'stop', 1);
		assert.equal(answer.name, 'Station');
		assert.equal(answer.value, minutes);
		assert.equal(answer.margin, 0);
	},
);

test('the time breakdown shows one finish when several pins mark the end', () => {
	const pin = {
		...ride.waypoints[0],
		...points[1],
		id: 2,
		name: 'Gate',
		cutoff: '2025-01-01T10:12:00Z',
	};
	const session = new RideSession({
		...ride,
		waypoints: [
			ride.waypoints[0],
			pin,
			{ ...pin, id: 3, name: 'Station', cutoff: '2025-01-01T10:20:00Z' },
		],
	});
	const plan = session.previewPlan(10)!;
	const rows = planRows(session, plan, null);
	assert.deepEqual(
		rows.map(({ name }) => name),
		['Lunch', 'Station'],
	);
	// Six minutes riding and ten at lunch leave four minutes before 10:20.
	assert.equal(rows[1].timing.id, 'finish');
	assert.equal(rows[1].timing.margin, 240);
	assert.equal(rows[1].stop, 0);
});

test('a hidden stop costs time but its cut-off does not constrain the rider', () => {
	// Ten minutes available, six riding, one at the hidden stop, three at lunch.
	const hidden = {
		...ride.waypoints[0],
		id: 2,
		name: 'Water',
		distance: 750,
		lon: 0.00675,
		hidden: true,
		stop: 60,
		cutoff: '2025-01-01T10:02:00Z',
	};
	const route = { ...ride, waypoints: [ride.waypoints[0], hidden] };
	const answer = solve(route, 10, 600, 'stop', 1);
	assert.equal(answer.value, 3);
	assert.equal(answer.name, 'Finish target');
	assert.equal(answer.margin, 0);
});

test('slow hiking is movement, a pause stays separate, and cycling keeps its own threshold', () => {
	const hike = { ...ride, settings: { sport: 'hiking', fatigue: 0 } };
	// 50 m every 100 seconds with a ten-second stop.
	const samples = [
		[0, 0],
		[100, 0.00045],
		[110, 0.00045],
		[210, 0.0009],
	].map(([time, lon]) => ({ lat: 0, lon, time }));
	const result = compareRecording(hike, profile(hike), samples);
	assert.equal(result.moving, 200);
	assert.equal(result.stopped, 10);
	assert.ok(Math.abs(result.planned - 80) < 1e-6);
	assert.throws(
		() => compareRecording(ride, profile(ride), samples),
		/No matching movement/,
	);
});

test('a 200 m ascent in one kilometre requires 400 m/h for a half-hour finish', () => {
	const hike = {
		...ride,
		waypoints: [],
		settings: { sport: 'hiking', flatSpeed: 5, climbRate: 300, fatigue: 0 },
		points: [points[0], { ...points[1], elevation: 200 }],
	};
	const rows = profile(hike);
	assert.equal(rows.length, 10);
	assert.equal(groups(rows, 'limit')[0].name, 'Ascent limit');
	assert.equal(summary(rows).capped, 10);
	assert.ok(Math.abs(rows.at(-1)!.moving_s - 2400) < 1e-6);
	assert.equal(solve(hike, undefined, 1800, 'climbRate').value, 400);
	assert.equal(solve(hike, 2, 1800, 'climbRate').value, null);
	assert.ok(
		Math.abs(experiment(hike, { climbRate: 400 }).duration - 1800) < 1e-6,
	);
});

test('a kilometre in six minutes on level ground requires 10 km/h', () => {
	const run = {
		...ride,
		waypoints: [],
		settings: { sport: 'running', fatigue: 0 },
	};
	assert.equal(solve(run, undefined, 360, 'flatSpeed').value, 10);
	assert.equal(solve(run, 10, 360, 'flatSpeed').value, null);
	assert.ok(Math.abs(experiment(run, { flatSpeed: 12 }).duration - 300) < 1e-6);
});

const mixed: Ride = {
	...ride,
	settings: { sport: 'hiking', flatSpeed: 3.6, fatigue: 0, pauseMinutes: 6 },
	surface: [
		'dirt',
		'dirt',
		'dirt',
		'dirt',
		'dirt',
		'unknown',
		'asphalt',
		'asphalt',
		'asphalt',
		'asphalt',
	],
};

test('a surface comparison needs matches and separates stops from ground', () => {
	assert.equal(surfaceImpact(ride, profile(ride)), null);
	const result = surfaceImpact(mixed, profile(mixed))!;
	// 500 m at 0.9 m/s, 500 m at 1 m/s. Stops add 10%, and Lunch is identical.
	const extra = 500 / 0.9 - 500;
	assert.ok(Math.abs(result.direct - extra) < 1e-8);
	assert.equal(result.fatigue, 0);
	assert.ok(Math.abs(result.elapsed - extra * 1.1) < 1e-8);
	assert.equal(result.coverage, 0.9);
	assert.equal(result.bikes.length, 0);
	assert.equal(result.runs.length, 1);
	assert.equal(result.runs[0].end, 4);
	assert.equal(result.bySurface[0].grades[1].distance, 500);
	assert.equal(result.bySurface.at(-1)!.direct, 0);
});

test('a fixed average keeps the finish, even if it equals the rounded reference speed', () => {
	const data = profile(mixed, 3.6);
	const result = surfaceImpact(mixed, data, 3.6)!;
	assert.equal(result.elapsed, 0);
	assert.ok(Math.abs(result.reference - 1000) < 1e-8);
	// The first 500 m account for 10/19 of the moving time.
	assert.ok(
		Math.abs(
			result.elapsedDifference(500, data[4].moving_s) -
				1100 * (10 / 19 - 1 / 2),
		) < 1e-8,
	);
	assert.ok(result.direct > 0);
});

test('extra fatigue on later asphalt stays out of the direct effect', () => {
	const tired = { ...mixed, settings: { ...mixed.settings, fatigue: 15 } };
	const result = surfaceImpact(tired, profile(tired))!;
	assert.ok(result.fatigue > 0);
	assert.ok(
		Math.abs((result.direct + result.fatigue) * 1.1 - result.elapsed) < 1e-8,
	);
	assert.equal(result.bySurface.find((b) => b.name === 'Asphalt')!.direct, 0);
	assert.equal(result.runs.length, 1);
});

test('a speed limit can mask all direct surface effects', () => {
	const uphill = {
		...mixed,
		points: [points[0], { ...points[1], elevation: 200 }],
		settings: { ...mixed.settings, climbRate: 300 },
	};
	const result = surfaceImpact(uphill, profile(uphill))!;
	assert.equal(result.runs.length, 0);
	assert.equal(result.bySurface[0].grades[2].distance, 500);
	assert.equal(result.direct, 0);
	assert.equal(result.elapsed, 0);
});

test('separate dirt runs are ranked by time and limited to ten, keeping bike settings intact', () => {
	const route: Ride = {
		...ride,
		surface: Array.from({ length: 24 }, (_, i) => (i % 2 ? 'asphalt' : 'dirt')),
		totalDistance: 2400,
		points: [points[0], { ...points[1], distance: 2400 }],
	};
	const data = profile(route);
	const result = surfaceImpact(route, data)!;
	assert.equal(result.runs.length, 10);
	assert.ok(result.runs.every((r) => r.start === r.end));
	assert.equal(result.bikes.length, 4);
	assert.ok(result.bikes.every((b) => b.saved > b.plain));
	assert.equal(route.settings!.bike, 'road');
	assert.equal(groups(data, 'surface')[0].distance, 1200);
});
