// Splits Companion's forecast into its parts for /docs/time-breakdown/. Every time comes from
// Companion's own code. Nothing here knows how long a stretch takes or how much pause it adds.
import { cyclingEstimate } from '../../Companion/src/lib/cycling.ts';
import type {
	Forecast,
	RideSession,
	Timing,
} from '../../Companion/src/lib/forecast.ts';
import { routeRows, timingById } from '../../Companion/src/lib/route-rows.ts';
import type { PointID } from '../../Companion/src/lib/types.ts';

/**
 * Seconds of riding without fatigue, of the riding that fatigue adds, of
 * stopped time per hour and of planned breaks.
 */
export interface Parts {
	riding: number;
	fatigue: number;
	stopped: number;
	breaks: number;
}

/** A point of the plan with the parts since the start and since the point before it. */
export interface Row {
	timing: Timing;
	name: string;
	/** The break planned here. It delays every later point, never the arrival here. */
	stop: number;
	total: Parts;
	leg: Parts;
}

/** What a simulated rider does, apart from riding. */
export interface Habits {
	stopped: boolean;
	breaks: boolean;
}

export const sum = (p: Parts) => p.riding + p.fatigue + p.stopped + p.breaks;

const minus = (a: Parts, b: Parts): Parts => ({
	riding: a.riding - b.riding,
	fatigue: a.fatigue - b.fatigue,
	stopped: a.stopped - b.stopped,
	breaks: a.breaks - b.breaks,
});

/** Companion's estimate for the same ride if the rider did not tire. */
export function restedEstimate({ ride }: RideSession) {
	return cyclingEstimate({
		...ride,
		settings: { ...ride.settings, fatigue: 0 },
	});
}
type Estimate = ReturnType<typeof restedEstimate>;

/**
 * The parts of a forecast from `from` in whole seconds, so that they add up on the page.
 *
 * A forecast has the whole time, the riding and the breaks. The rest is the
 * stopped time per hour, as long as no break is in progress. Fatigue takes
 * its share of the riding between the two points, which stays the same at
 * another average. At a constant speed there is none.
 */
function parts(
	session: RideSession,
	rested: Estimate,
	{ distance, moving, stops, elapsed }: Timing,
	from = 0,
): Parts {
	const time = (estimate: Estimate) =>
		estimate ? estimate.movingAt(distance) - estimate.movingAt(from) : 0;
	const tired = time(session.estimate);
	const fatigue =
		rested && tired ? Math.round(moving * (1 - time(rested) / tired)) : 0;
	const breaks = Math.round(stops);
	return {
		riding: Math.round(moving) - fatigue,
		fatigue,
		breaks,
		stopped: Math.round(elapsed) - Math.round(moving) - breaks,
	};
}

/**
 * Every waypoint on the route in order, hidden ones included, then the finish.
 *
 * As in Companion's timeline, a visible waypoint at the end of the track is the
 * finish and gives its cut-off unless the route has its own.
 */
export function planRows(
	session: RideSession,
	plan: Forecast,
	rested: Estimate,
): Row[] {
	const { ride } = session;
	const { point: end, destination } = routeRows(ride).at(-1)!;
	const finish =
		destination && !ride.settings?.cutoff
			? timingById(plan).get(destination.id)!
			: plan.finish;
	const points = new Map(ride.waypoints.map((p) => [p.id, p]));
	let before: Parts = { riding: 0, fatigue: 0, stopped: 0, breaks: 0 };
	return [
		...plan.waypoints.filter((row) => row.id !== destination?.id),
		finish,
	].map((timing) => {
		const point = timing === finish ? undefined : points.get(timing.id);
		const total = parts(session, rested, timing);
		const leg = minus(total, before);
		before = total;
		return {
			timing,
			name: point?.name ?? end.name,
			stop: point?.stop ?? 0,
			total,
			leg,
		};
	});
}

/**
 * What Companion shows for one point when the rider is at `distance`.
 *
 * The parts behind the rider are those of the plan without the ones ahead.
 * The clock has counted the riding and whatever else the rider did. The
 * forecast from there is the one the app would make. Without a start time
 * the clock counts from zero.
 */
export function during(
	session: RideSession,
	plan: Forecast,
	rested: Estimate,
	target: PointID,
	distance: number,
	start: number,
	habits: Habits,
	speed?: number,
) {
	const from = (now: number) => {
		const forecast = session.forecast({
			distance,
			now,
			speed,
			pendingTarget: target,
		});
		return timingById(forecast).get(target)!;
	};
	const ahead = parts(session, rested, from(start), distance);
	const behind = minus(
		parts(session, rested, timingById(plan).get(target)!),
		ahead,
	);
	const now =
		start +
		behind.riding +
		behind.fatigue +
		(habits.stopped ? behind.stopped : 0) +
		(habits.breaks ? behind.breaks : 0);
	const { arrival, margin } = from(now);
	return { now, ahead, behind, arrival: arrival!, margin };
}
