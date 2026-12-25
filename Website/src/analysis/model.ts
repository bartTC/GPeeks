/** Numerical views of Companion's unchanged plan. Distances are metres and times seconds. */
import {
	timeEstimate,
	type Stretch,
} from '../../../Companion/src/lib/estimate.ts';
import type { Physics } from '../../../Companion/src/lib/cycling.ts';
import { RideSession } from '../../../Companion/src/lib/forecast.ts';
import type {
	Ride,
	RideSettings,
	PointID,
} from '../../../Companion/src/lib/types.ts';
import { planRows } from '../time-breakdown.ts';

export function profile(ride: Ride, average?: number) {
	const stretches: Stretch[] = [];
	const estimate = timeEstimate(ride, { trace: (s) => stretches.push(s) });
	const rested = timeEstimate({
		...ride,
		settings: { ...ride.settings, fatigue: 0 },
	});
	if (!estimate || !rested) return [];
	// A manually set average scales both contributions by the same factor as the plan.
	const scale =
		estimate.movingAt(ride.totalDistance, average) /
		estimate.movingAt(ride.totalDistance);
	let previous = 0;
	return stretches.map((s) => {
		const moving_s = estimate.movingAt(s.to, average);
		const fresh = rested.movingAt(s.to) * scale;
		const cumulative_s = moving_s - fresh;
		const loss_s = cumulative_s - previous;
		previous = cumulative_s;
		const length = s.to - s.from;
		const seconds = s.seconds * scale;
		const rested_s = (rested.movingAt(s.to) - rested.movingAt(s.from)) * scale;
		return {
			...s,
			scale,
			moving_s,
			planned_s: seconds,
			rested_s,
			kmh: (3.6 * length) / seconds,
			rested_kmh: (3.6 * length) / rested_s,
			loss_s,
			cumulative_s,
			loss_per_km: (loss_s * 1000) / length,
		};
	});
}
export type Segment = ReturnType<typeof profile>[number];
export type Grouping =
	| 'gradient'
	| 'surface'
	| 'hour'
	| 'quarter'
	| 'climb'
	| 'limit';

export const surfaceNames = {
	asphalt: 'Asphalt',
	compacted: 'Compacted',
	gravel: 'Gravel',
	dirt: 'Dirt',
	cobbles: 'Cobbles and paving',
	unknown: 'Unknown',
};
export function summary(data: Segment[]) {
	const top = [...data]
		.sort((a, b) => b.loss_s - a.loss_s)
		.slice(0, Math.max(1, Math.round(data.length / 10)));
	const loss = data.at(-1)!.cumulative_s;
	return {
		share: loss > 0 ? top.reduce((sum, s) => sum + s.loss_s, 0) / loss : 0,
		capped: data.filter((s) => s.capped < s.equilibrium).length,
		minimum: data.filter((s) => s.atMinimum).length,
		floor: data.find((s) => s.atFloor)?.from,
	};
}
export function grade(slope: number) {
	const edges = [-8, -4, -1, 1, 4, 8];
	const i = edges.findIndex((n) => slope * 100 < n);
	return i < 0
		? '≥ 8%'
		: i === 0
			? '< −8%'
			: edges[i - 1] + ' to ' + edges[i] + '%';
}
/** A climb here is a continuous run of positive gradients, ranked by excess time. */
export function groups(data: Segment[], mode: Grouping) {
	const buckets = new Map<
		string,
		{
			name: string;
			indices: number[];
			distance: number;
			seconds: number;
			loss: number;
		}
	>();
	let start = 0;
	data.forEach((s, i) => {
		function add(name: string) {
			const b = buckets.get(name) ?? {
				name,
				indices: [] as number[],
				distance: 0,
				seconds: 0,
				loss: 0,
			};
			b.indices.push(i);
			b.distance += s.to - s.from;
			b.seconds += s.planned_s;
			b.loss += s.loss_s;
			buckets.set(name, b);
		}
		switch (mode) {
			case 'surface':
				add(surfaceNames[s.surface]);
				break;
			case 'gradient':
				add(grade(s.slope));
				break;
			case 'hour':
				add('Hour ' + (1 + Math.floor((s.start * s.scale) / 3600)));
				break;
			case 'quarter':
				add('Quarter ' + (1 + Math.floor((i * 4) / data.length)));
				break;
			case 'climb':
				if (s.slope <= 0) start = i + 1;
				else add('From ' + (data[start].from / 1000).toFixed(3) + ' km');
				break;
			case 'limit':
				if (s.capped < s.equilibrium)
					add('sport' in s ? 'Ascent limit' : 'Downhill cap');
				if (s.atMinimum) add('Minimum speed');
				if (s.atFloor) add('sport' in s ? 'Speed at 60%' : 'Power floor');
		}
	});
	const all = [...buckets.values()];
	if (mode === 'gradient')
		all.sort((a, b) => data[a.indices[0]].slope - data[b.indices[0]].slope);
	if (mode === 'climb') return all.sort((a, b) => b.loss - a.loss).slice(0, 10);
	return all;
}

export type Variation = RideSettings & Physics;
export function experiment(ride: Ride, changes: Variation, average?: number) {
	const { area, crr, density, efficiency, steepLimit, minimum, ...input } =
		changes;
	const physics = { area, crr, density, efficiency, steepLimit, minimum };
	const settings = { ...ride.settings, ...input };
	const estimate = timeEstimate({ ...ride, settings }, { physics });
	const rested = timeEstimate(
		{ ...ride, settings: { ...settings, fatigue: 0 } },
		{ physics },
	);
	if (!estimate || !rested) return { duration: NaN, fatigue: NaN };
	const moving = estimate.movingAt(ride.totalDistance, average);
	const stops = ride.waypoints.reduce(
		(sum, w) =>
			sum +
			(w.distance != null && w.distance < ride.totalDistance
				? (w.stop ?? 0)
				: 0),
		0,
	);
	return {
		duration: moving * estimate.pauseFactor + stops,
		fatigue:
			moving *
			(1 -
				rested.movingAt(ride.totalDistance) /
					estimate.movingAt(ride.totalDistance)),
	};
}

export const bounds = {
	flatSpeed: { low: 0.1, high: 50, unit: 'km/h', step: 0.1 },
	climbRate: { low: 1, high: 5000, unit: 'm/h', step: 1 },
	power: { low: 1, high: 2000, unit: 'W', step: 1 },
	fatigue: { low: 0, high: 100, unit: '%/h', step: 0.01 },
	pauseMinutes: { low: 0, high: 600, unit: 'min/h', step: 0.1 },
	stop: { low: 0, high: 10080, unit: 'min', step: 1 },
};
export type Goal = keyof typeof bounds;

/** Search the feasible side of the boundary on the displayed input grid. */
export function solve(
	ride: Ride,
	average: number | undefined,
	deadline: number,
	key: Goal,
	point?: PointID,
) {
	const { low, high, step, unit } = bounds[key];
	const failure = (name: string) => ({
		name,
		value: null,
		unit,
		margin: NaN,
		bound: false,
	});
	const up = key === 'power' || key === 'flatSpeed' || key === 'climbRate';
	if (average != null && (up || key === 'fatigue'))
		return failure('Calculate the moving average first.');
	if (key === 'stop' && point == null)
		return failure('Choose a waypoint before the finish.');
	const base = new RideSession(ride);
	function trial(n: number) {
		const value = Number((n * step).toFixed(2));
		const session =
			key === 'stop'
				? base
				: new RideSession({
						...ride,
						settings: { ...ride.settings, [key]: value },
					});
		const plan = session.previewPlan(
			average,
			key === 'stop' ? { id: point!, seconds: value * 60 } : undefined,
		);
		if (!session.estimate || !plan) return null;
		let margin = deadline - plan.finish.elapsed;
		let name = 'Finish target';
		for (const row of planRows(session, plan, null)) {
			const m = row.timing.margin;
			if (!row.timing.hidden && m != null && m < margin) {
				margin = m;
				name = row.name;
			}
		}
		return { value, unit, margin, name, bound: false };
	}

	let good = Math.round((up ? high : low) / step),
		bad = Math.round((up ? low : high) / step);
	let result = trial(good);
	if (!result || result.margin < -1e-6)
		return failure('No feasible value in the search range.');
	const other = trial(bad);
	if (other && other.margin >= -1e-6) return { ...other, bound: true };
	while (Math.abs(good - bad) > 1) {
		const mid = Math.floor((good + bad) / 2);
		const check = trial(mid);
		if (check && check.margin >= -1e-6) {
			good = mid;
			result = check;
		} else bad = mid;
	}
	return result;
}
