/** Local activity import and forward matching for the validation view. */
import { minimumFootSpeed, onFoot } from '../../../Companion/src/lib/foot.ts';
import type { Ride } from '../../../Companion/src/lib/types.ts';
import { lowerBound } from '../../../Companion/src/lib/track.ts';
import type { Segment } from './model.ts';

export interface Sample {
	lat: number;
	lon: number;
	time: number;
	watts?: number;
	speed?: number;
	distance?: number;
	accuracy?: number;
	part?: number;
}
export async function readActivity(file: File): Promise<Sample[]> {
	if (/\.fit$/i.test(file.name)) {
		const { default: FitParser } = await import('fit-file-parser');
		const fit = await new FitParser({ force: false, strict: true }).parseAsync(
			await file.arrayBuffer(),
		);
		return (fit.records ?? []).map((r) => ({
			lat: r.position_lat ?? NaN,
			lon: r.position_long ?? NaN,
			time: (r.timestamp?.getTime() ?? NaN) / 1000,
			watts: r.power,
			speed: r.enhanced_speed ?? r.speed,
			distance: r.distance,
			accuracy: r.gps_accuracy,
		}));
	}
	const doc = new DOMParser().parseFromString(
		await file.text(),
		'application/xml',
	);
	if (doc.querySelector('parsererror')) throw Error('Unreadable GPX.');
	return Array.from(doc.getElementsByTagNameNS('*', 'trkseg')).flatMap(
		(segment, part) =>
			Array.from(segment.getElementsByTagNameNS('*', 'trkpt')).map((p) => {
				const value = (key: string) =>
					p.getElementsByTagNameNS('*', key)[0]?.textContent?.trim();
				const power = value('power') ?? value('PowerInWatts');
				return {
					lat: Number(p.getAttribute('lat') || NaN),
					lon: Number(p.getAttribute('lon') || NaN),
					time: Date.parse(value('time') ?? '') / 1000,
					part,
					watts: power ? Number(power) : undefined,
				};
			}),
	);
}

// Reject whole runs of edges at once when a recording is far from the route.
function blocks({ points }: Ride) {
	const runs = [];
	for (let i = 1; i < points.length; i += 64) {
		const group = points.slice(i - 1, i + 64);
		const lat = group.map((p) => p.lat),
			lon = group.map((p) => p.lon);
		runs.push({
			south: Math.min(...lat),
			north: Math.max(...lat),
			west: Math.min(...lon),
			east: Math.max(...lon),
		});
	}
	return runs;
}

// Only inspect edges within reach of the last fix. Zero-length edges include GPX gaps.
function match(
	ride: Ride,
	runs: ReturnType<typeof blocks>,
	fix: Sample,
	previous?: number,
	seconds = 0,
) {
	const { points } = ride;
	const x = 111195 * Math.cos((fix.lat * Math.PI) / 180);
	const wrap = (v: number) => ((v + 540) % 360) - 180;
	const low = previous == null ? 0 : Math.max(0, previous - 50);
	const high = previous == null ? Infinity : previous + 50 + 40 * seconds;
	let best = 100,
		distance;
	for (let i = Math.max(1, lowerBound(points, low)); i < points.length; i++) {
		if (previous == null && (i - 1) % 64 === 0) {
			const { south, north, west, east } = runs[(i - 1) / 64];
			const farLongitude =
				east - west < 180 &&
				Math.abs(fix.lon) < 179 &&
				(fix.lon < west - 100 / x || fix.lon > east + 100 / x);
			if (fix.lat < south - 0.001 || fix.lat > north + 0.001 || farLongitude) {
				i += 63;
				continue;
			}
		}
		const a = points[i - 1],
			b = points[i];
		if (a.distance > high) break;
		if (a.distance === b.distance) continue;
		const dx = wrap(b.lon - a.lon) * x,
			dy = (b.lat - a.lat) * 111195;
		const u = wrap(fix.lon - a.lon) * x,
			v = (fix.lat - a.lat) * 111195;
		const fraction = Math.min(
			1,
			Math.max(0, (u * dx + v * dy) / (dx * dx + dy * dy)),
		);
		const at = a.distance + fraction * (b.distance - a.distance);
		if (at < low || at > high) continue;
		const offset = Math.hypot(u - dx * fraction, v - dy * fraction);
		if (offset < best) {
			best = offset;
			distance = at;
		}
	}
	return distance;
}

// Count slow climbs down to the minimum speed in FootModel.
export const movementThreshold = (ride: Ride) =>
	onFoot(ride.settings?.sport) ? minimumFootSpeed : 1;

export function compareRecording(
	ride: Ride,
	profile: Segment[],
	samples: Sample[],
) {
	const runs = blocks(ride);
	const threshold = movementThreshold(ride);
	const bins = profile.map(() => ({
		distance: 0,
		time: 0,
		energy: 0,
		powered: 0,
	}));
	const step = ride.totalDistance / profile.length;
	let moving = 0,
		stopped = 0,
		excluded = 0,
		skipped = 0;
	let last: { at: number; fix: Sample } | undefined;
	let previousTime: number | undefined;
	for (const fix of samples) {
		if (!(
			Math.abs(fix.lat) <= 90 &&
			Math.abs(fix.lon) <= 180 &&
			Number.isFinite(fix.time)
		)) {
			skipped++;
			last = undefined;
			continue;
		}
		if (previousTime != null && fix.time <= previousTime) {
			skipped++;
			continue;
		}
		const dt = previousTime == null ? 0 : fix.time - previousTime;
		previousTime = fix.time;
		if (dt > 120 || fix.part !== last?.fix.part) last = undefined;
		const at = match(ride, runs, fix, last?.at, dt);
		if (at == null) {
			skipped++;
			excluded += dt;
			last = undefined;
			continue;
		}
		if (!last) {
			last = { at, fix };
			excluded += dt;
			continue;
		}
		const start = last.at;
		const delta = at - start;
		last = { at: Math.max(start, at), fix };
		if (delta / dt < threshold) {
			stopped += dt;
			continue;
		}
		if (delta / dt > 40) {
			excluded += dt;
			continue;
		}
		moving += dt;
		for (
			let i = Math.floor(start / step);
			i < bins.length && i * step < at;
			i++
		) {
			const distance = Math.min(at, (i + 1) * step) - Math.max(start, i * step);
			const time = (distance / delta) * dt;
			const b = bins[i];
			b.distance += distance;
			b.time += time;
			if (fix.watts != null && Number.isFinite(fix.watts) && fix.watts >= 0) {
				b.powered += time;
				b.energy += time * fix.watts;
			}
		}
	}
	let planned = 0,
		recorded = 0;
	const rows = profile.flatMap((s, i) => {
		const b = bins[i];
		if (!b.distance) return [];
		const predicted = (b.distance * 3.6) / s.kmh;
		planned += predicted;
		recorded += b.time;
		return [
			{
				from: s.from,
				to: s.to,
				distance: b.distance,
				grade: s.slope,
				model_hour: Math.floor((s.start * s.scale) / 3600) + 1,
				model_kmh: s.kmh,
				measured_kmh: (3.6 * b.distance) / b.time,
				...('watts' in s
					? {
							model_w: s.watts,
							measured_w: b.powered ? b.energy / b.powered : null,
						}
					: s.sport === 'running'
						? {
								model_s_per_km: 3600 / s.kmh,
								measured_s_per_km: (1000 * b.time) / b.distance,
							}
						: {}),
				model_s: predicted,
				measured_s: b.time,
				error_s: b.time - predicted,
				residual_s: recorded - planned,
			},
		];
	});
	if (!rows.length)
		throw Error(
			'No matching movement. Check the route, GPS coordinates and timestamps.',
		);
	return { rows, planned, moving, stopped, excluded, skipped };
}
