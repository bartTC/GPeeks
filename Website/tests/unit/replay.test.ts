import { measureTrack } from '../../../Companion/src/lib/track.ts';
import { projection, tracks } from '../../src/replay-tracks.ts';
import { test, expect } from 'vitest';
import { recording, duration, profile } from '../../src/replay-data.ts';

test('only timed coordinates count and a recording must span two different seconds', () => {
	const first = { time: 1, lat: 0, lon: 0 };
	expect(() =>
		recording([
			first,
			{ ...first, time: 2, lon: 200 },
			{ ...first, time: NaN },
			first,
		]),
	).toThrow();
	expect(() =>
		recording([first, { ...first, time: 3 }, { ...first, time: 2 }]),
	).toThrow();
	const fixes = recording([
		first,
		{ ...first, time: 2, lat: NaN },
		{ ...first, time: 11, lon: 0.001 },
	]);
	expect(fixes).toHaveLength(2);
	expect(fixes[1].distance).toBeCloseTo(111.195, 2);
	expect(fixes[1].speed).toBeCloseTo(11.1195, 3);
	expect(fixes[1].heading).toBeCloseTo(90);
});

test('recorded metres and zero speed take precedence and gaps remain empty', () => {
	const fixes = recording([
		{ lat: 1, lon: 1, time: 50, speed: 5 },
		{ lat: 1, lon: 1.0001, time: 51, speed: 0, distance: 12, accuracy: 0 },
		{ lat: 1, lon: 1.001, time: 151 },
	]);
	expect(fixes[1]).toMatchObject({
		distance: 12,
		speed: 0,
		accuracy: undefined,
	});
	expect(fixes[2].speed).toBeUndefined();
	expect(duration(90001)).toBe('25:00:01');
	const plot = profile(fixes, 101);
	expect(plot[0]).toBe(18);
	expect(plot[1]).toBe(0);
	expect(plot[50]).toBeUndefined();
});

test('coordinates on either side of the date line stay close and north points up', () => {
	const { project } = projection({ lat: 60, lon: 179.999 });
	const point = project({ lat: 60.001, lon: -179.999 });
	expect(point.x).toBeCloseTo(111.195, 2);
	expect(point.y).toBeCloseTo(-111.195, 2);
});

test('GPX segment boundaries and FIT gaps over 30 seconds break only their own line', () => {
	const points = [0, 1, 2, 3].map((lon) => ({
		lat: 0,
		lon,
		distance: 0,
		elevation: null,
	}));
	const route = measureTrack([points.slice(0, 2), points.slice(2)], [], 100);
	const fixes = [0, 30, 60, 91].map((time, i) => ({ ...points[i], time }));
	const { plan, ride } = tracks(
		{
			...route,
			name: 'Route',
			filename: 'route.gpx',
			kind: 'track',
			notes: '',
			settings: null,
		},
		fixes,
	);
	expect(plan.map((p) => p.start)).toEqual([true, false, true, false]);
	expect(ride.map((p) => p.start)).toEqual([true, false, false, true]);
	expect(ride[2].x).toBe(plan[2].x);
	expect(ride[2].y).toBe(plan[2].y);
});

test('the replay grid matches Apple map units at the equator and at 45 degrees', () => {
	const { project } = projection({ lat: 0, lon: 0 });
	expect(project({ lat: 45, lon: 90 }).x).toBeCloseTo(111195 * 90, 1);
	expect(project({ lat: 45, lon: 90 }).y / (111195 * 360)).toBeCloseTo(
		-0.14027496,
		7,
	);
});
