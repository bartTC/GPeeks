// Splits Companion's forecast into its parts for /docs/time-breakdown/. Every time comes from
// Companion's own code. Nothing here knows how long a stretch takes or how much pause it adds.
import type {
	Forecast,
	RideSession,
	Timing,
} from '../../Companion/src/lib/forecast.ts';
import { routeRows, timingById } from '../../Companion/src/lib/route-rows.ts';
import type { PointID } from '../../Companion/src/lib/types.ts';

/** Seconds of riding, of stopped time per hour and of planned breaks. */
export interface Parts {
	riding: number;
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

/**
 * The parts of a forecast in whole seconds, so that they add up on the page.
 *
 * A forecast has the whole time, the riding and the breaks. The rest is the
 * stopped time per hour, as long as no break is in progress.
 */
export function parts({ moving, stops, elapsed }: Timing): Parts {
	const riding = Math.round(moving);
	const breaks = Math.round(stops);
	return { riding, breaks, stopped: Math.round(elapsed) - riding - breaks };
}

export const sum = (p: Parts) => p.riding + p.stopped + p.breaks;

const minus = (a: Parts, b: Parts): Parts => ({
	riding: a.riding - b.riding,
	stopped: a.stopped - b.stopped,
	breaks: a.breaks - b.breaks,
});

/**
 * Every waypoint on the route in order, hidden ones included, then the finish.
 *
 * As in Companion's timeline, a visible waypoint at the end of the track is the
 * finish and gives its cut-off unless the route has its own.
 */
export function planRows(session: RideSession, plan: Forecast): Row[] {
	const { ride } = session;
	const { point: end, destination } = routeRows(ride).at(-1)!;
	const finish =
		destination && !ride.settings?.cutoff
			? timingById(plan).get(destination.id)!
			: plan.finish;
	const points = new Map(ride.waypoints.map((p) => [p.id, p]));
	let before: Parts = { riding: 0, stopped: 0, breaks: 0 };
	return [
		...plan.waypoints.filter((row) => row.id !== destination?.id),
		finish,
	].map((timing) => {
		const point = timing === finish ? undefined : points.get(timing.id);
		const total = parts(timing);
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
	const ahead = parts(from(start));
	const behind = minus(parts(timingById(plan).get(target)!), ahead);
	const now =
		start +
		behind.riding +
		(habits.stopped ? behind.stopped : 0) +
		(habits.breaks ? behind.breaks : 0);
	const { arrival, margin } = from(now);
	return { now, ahead, behind, arrival: arrival!, margin };
}
