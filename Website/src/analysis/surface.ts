/** Compare the saved matches with Companion's default ground on the same route. */
import { timeEstimate } from '../../../Companion/src/lib/estimate.ts';
import { onFoot } from '../../../Companion/src/lib/foot.ts';
import type { Ride, RideSettings } from '../../../Companion/src/lib/types.ts';
import { groups, type Segment } from './model.ts';

const bikeNames = {
	road: 'Road bike',
	gravel: 'Gravel bike',
	loaded: 'Touring bike / bikepacking',
	mountain: 'Mountain bike',
} as const;

/** Unscaled model times isolate the effect of changing the bike at the same mass and power. */
function bikeComparison(ride: Ride) {
	if (onFoot(ride.settings?.sport)) return [];
	return (Object.keys(bikeNames) as (keyof typeof bikeNames)[]).map((bike) => {
		const settings: RideSettings = { ...ride.settings, bike };
		const moving = (route: Ride) =>
			timeEstimate(route)?.movingAt(ride.totalDistance) ?? NaN;
		const saved = moving({ ...ride, settings });
		const plain = moving({ ...ride, settings, surface: [] });
		return { bike, name: bikeNames[bike], saved, plain };
	});
}

const clean = (seconds: number) => (Math.abs(seconds) < 1e-7 ? 0 : seconds);

/**
 * Holding fatigue at zero in both runs keeps the effect of earlier delays
 * out of each surface class. The difference between the two full runs also
 * includes their effect on later fatigue. Neither changes the original plan.
 */
export function surfaceImpact(ride: Ride, data: Segment[], average?: number) {
	if (!ride.surface?.length || !data.length) return null;
	const plain = { ...ride, surface: [] };
	const baseline = timeEstimate(plain);
	const rested = timeEstimate({
		...plain,
		settings: { ...ride.settings, fatigue: 0 },
	});
	if (!baseline || !rested) return null;

	const finish = data.at(-1)!;
	const moving = finish.moving_s;
	const model = moving / finish.scale;
	const reference = baseline.movingAt(ride.totalDistance);
	// A fixed average constrains both finishes to the actual plan, including
	// when it coincides with the rounded average of just one of the two runs.
	const scale = average == null ? 1 : moving / reference;
	const referenceAt = (metres: number) => baseline.movingAt(metres) * scale;
	const elapsedDifference = (metres: number, planned: number) =>
		clean((planned - referenceAt(metres)) * baseline.pauseFactor);
	const stretches = data.map((s) => {
		const length = s.to - s.from;
		const seconds = referenceAt(s.to) - referenceAt(s.from);
		const direct = clean(
			s.rested_s / s.scale - (rested.movingAt(s.to) - rested.movingAt(s.from)),
		);
		return {
			referenceKmh: (3.6 * length) / seconds,
			direct,
			elapsed: elapsedDifference(s.to, s.moving_s),
		};
	});
	const direct = stretches.reduce((sum, s) => sum + s.direct, 0);
	const bySurface = groups(data, 'surface')
		.map(({ name, distance, seconds, indices }) => {
			const grades = [
				{ distance: 0, direct: 0 },
				{ distance: 0, direct: 0 },
				{ distance: 0, direct: 0 },
			];
			let extra = 0;
			for (const i of indices) {
				const s = data[i];
				const band = grades[s.slope < -0.01 ? 0 : s.slope < 0.01 ? 1 : 2];
				band.distance += s.to - s.from;
				band.direct += stretches[i].direct;
				extra += stretches[i].direct;
			}
			return { name, distance, seconds, indices, grades, direct: extra };
		})
		.sort((a, b) => b.distance - a.distance);

	// Runs follow the calculation grid. A class change ends a run, even
	// when a speed limit masks the direct difference on part of the run.
	const runs: { start: number; end: number; direct: number }[] = [];
	for (const [i, s] of data.entries()) {
		if (!i || s.surface !== data[i - 1].surface)
			runs.push({ start: i, end: i, direct: 0 });
		const run = runs.at(-1)!;
		run.end = i;
		run.direct += stretches[i].direct;
	}
	const unknown = data.filter((s) => s.surface === 'unknown').length;
	return {
		coverage: (data.length - unknown) / data.length,
		moving,
		reference: referenceAt(ride.totalDistance),
		direct,
		fatigue: clean(model - reference - direct),
		elapsed: elapsedDifference(ride.totalDistance, moving),
		elapsedDifference,
		stretches,
		bySurface,
		runs: runs
			.filter((r) => r.direct > 0)
			.sort((a, b) => b.direct - a.direct)
			.slice(0, 10),
		bikes: bikeComparison(ride),
	};
}
