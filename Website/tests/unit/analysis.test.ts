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
	assert.equal(result.rows[0].measured_w, null);
});
test('a kilometre in two minutes needs at least 153 W before the drivetrain', () => {
	// At 30 km/h the road bike needs 0.192 × (30 / 3.6)³ + 90 × 9.81 × 0.005 × 30 / 3.6 W.
	const flat = { ...ride, waypoints: [] };
	assert.equal(solve(flat, undefined, 120, 'power').value, 153);
	assert.equal(solve(flat, undefined, 1000, 'fatigue').bound, true);
});
