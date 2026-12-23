// Contour lines of a made-up landscape, as the dashboard of GPeeks draws them behind its cards
// (ContourBackground in Sources/GPeeks/Dashboard.swift): the same landscape, the same levels,
// the same two weights of line. Here they become one SVG picture that lies on the dark bands,
// and in the browser the band draws them again on a canvas, with the land raised under the
// pointer (DarkBand.astro).

/** Height of the landscape at a place, in px. */
export function landscape(x: number, y: number): number {
	return (
		Math.sin(x / 190 + 1.3) * Math.cos(y / 230 - 0.4) +
		0.6 * Math.sin((x + y) / 310 + 2.1) +
		0.5 * Math.cos((x - 1.7 * y) / 270) +
		0.3 * Math.sin(x / 97) * Math.sin(y / 113 + 1)
	);
}

export type Point = [number, number];
export type Segment = [Point, Point];
export type Height = (x: number, y: number) => number;

const cell = 8;
const interval = 0.16;

/** Marching squares: where a level crosses the edges of a cell, a short line joins the crossings. */
export function segments(
	width: number,
	height_: number,
	height: Height = landscape,
): { thin: Segment[]; thick: Segment[] } {
	const columns = Math.ceil(width / cell) + 1;
	const rows = Math.ceil(height_ / cell) + 1;
	const heights = new Float64Array(columns * rows);
	for (let row = 0; row < rows; row++) {
		for (let column = 0; column < columns; column++) {
			heights[row * columns + column] = height(column * cell, row * cell);
		}
	}
	const thin: Segment[] = [];
	const thick: Segment[] = [];
	for (let row = 0; row < rows - 1; row++) {
		for (let column = 0; column < columns - 1; column++) {
			const a = heights[row * columns + column];
			const b = heights[row * columns + column + 1];
			const c = heights[(row + 1) * columns + column + 1];
			const e = heights[(row + 1) * columns + column];
			const first = Math.ceil(Math.min(a, b, c, e) / interval);
			const last = Math.floor(Math.max(a, b, c, e) / interval);
			const x = column * cell;
			const y = row * cell;
			for (let step = first; step <= last; step++) {
				const level = step * interval;
				const crossings: Point[] = [];
				const cross = (from: number, to: number, p: Point, q: Point) => {
					if (from < level === to < level) return;
					const t = (level - from) / (to - from);
					crossings.push([p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t]);
				};
				cross(a, b, [x, y], [x + cell, y]);
				cross(b, c, [x + cell, y], [x + cell, y + cell]);
				cross(e, c, [x, y + cell], [x + cell, y + cell]);
				cross(a, e, [x, y], [x, y + cell]);
				if (crossings.length < 2) continue;
				const lines = step % 5 === 0 ? thick : thin;
				lines.push([crossings[0], crossings[1]]);
				if (crossings.length === 4) lines.push([crossings[2], crossings[3]]);
			}
		}
	}
	return { thin, thick };
}

/** The short lines joined end to end into long ones, as the `d` of a path: a much smaller file. */
function path(lines: Segment[]): string {
	const name = (p: Point) => `${p[0].toFixed(1)} ${p[1].toFixed(1)}`;
	const ends = new Map<string, number[]>();
	lines.forEach((line, index) => {
		for (const point of line) {
			const key = name(point);
			ends.set(key, [...(ends.get(key) ?? []), index]);
		}
	});
	const used = new Uint8Array(lines.length);
	// From a point, the line that goes on from it and is not drawn yet.
	const next = (key: string) =>
		(ends.get(key) ?? []).find((index) => !used[index]);
	const walk = (from: string): string[] => {
		const points: string[] = [];
		let key = from;
		for (let index = next(key); index !== undefined; index = next(key)) {
			used[index] = 1;
			const [p, q] = lines[index].map(name);
			key = p === key ? q : p;
			points.push(key);
		}
		return points;
	};
	let d = '';
	lines.forEach((line, index) => {
		if (used[index]) return;
		const start = name(line[0]);
		const forward = walk(start);
		const backward = walk(start).reverse();
		d += `M${[...backward, start, ...forward].join('L')}`;
	});
	return d;
}

export function contoursSVG(width: number, height_: number): string {
	const { thin, thick } = segments(width, height_);
	return (
		`<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height_}" viewBox="0 0 ${width} ${height_}" fill="none" stroke="#fff" stroke-linecap="round" stroke-linejoin="round">` +
		`<path stroke-width="1" stroke-opacity="0.055" d="${path(thin)}"/>` +
		`<path stroke-width="1.2" stroke-opacity="0.11" d="${path(thick)}"/>` +
		'</svg>'
	);
}
