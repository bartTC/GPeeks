/** Local map geometry for the full GPX and the recorded portion of the FIT. */
import type { Coordinates, Ride } from '../../Companion/src/lib/types.ts';

export interface Point {
	x: number;
	y: number;
}
export interface Vertex extends Point {
	start: boolean;
}

// MapKit's Mercator world has width 1. Work in metres at the route
// origin so the grid and the optional basemap share one projection.
export function projection(origin: Coordinates) {
	const northing = (lat: number) =>
		Math.asinh(
			Math.tan(
				(Math.max(-85.05112878, Math.min(85.05112878, lat)) * Math.PI) / 180,
			),
		) /
		(2 * Math.PI);
	const north = northing(origin.lat);
	const world = (360 * 111195) / Math.cosh(2 * Math.PI * north);
	const project = ({ lat, lon }: Coordinates) => ({
		x: ((((lon - origin.lon + 540) % 360) - 180) / 360) * world,
		y: (north - northing(lat)) * world,
	});
	const viewport = (centre: Point, scale: number, w: number, h: number) => {
		const width = w / scale / world,
			height = h / scale / world;
		return {
			x: 0.5 + origin.lon / 360 + centre.x / world - width / 2,
			y: 0.5 - north + centre.y / world - height / 2,
			width,
			height,
		};
	};
	return { project, viewport };
}

/** Keep the true coordinates on both lines. A new segment or a gap longer
 * than Companion's GPS freshness window leaves a break in the drawing. */
export function tracks(route: Ride, fixes: (Coordinates & { time: number })[]) {
	const { project, viewport } = projection(route.points[0]);
	const plan = route.segments.flatMap((segment) =>
		segment.map((p, i) => ({ ...project(p), start: i === 0 })),
	);
	const ride = fixes.map((p, i) => ({
		...project(p),
		start: !i || p.time - fixes[i - 1].time > 30,
	}));
	const pins = route.waypoints
		.filter((w) => !w.hidden && w.distance != null)
		.map((w) => ({ ...project(w), name: w.name }));
	let left = 0,
		right = 0,
		top = 0,
		bottom = 0;
	for (const line of [plan, ride])
		for (const { x, y } of line) {
			left = Math.min(left, x);
			right = Math.max(right, x);
			top = Math.min(top, y);
			bottom = Math.max(bottom, y);
		}

	return { plan, ride, pins, viewport, bounds: { left, right, top, bottom } };
}
