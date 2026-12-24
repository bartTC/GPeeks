/** Small DOM helpers for the analysis tables and linked plots. GPX text stays text. */
import { formatPace } from '../../../Companion/src/lib/numbers.ts';
export function el<K extends keyof HTMLElementTagNameMap>(
	tag: K,
	text = '',
	cls = '',
) {
	const e = document.createElement(tag);
	e.className = cls;
	e.textContent = text;
	return e;
}
export function action(label: string, run: () => void) {
	const b = el('button', label, 'command');
	b.type = 'button';
	b.onclick = run;
	return b;
}
export function picker(
	label: string,
	options: Record<string, string>,
	value?: string,
) {
	const field = el('label', label);
	const select = el('select');
	for (const [key, name] of Object.entries(options))
		select.add(new Option(name, key));
	if (value != null) select.value = value;
	field.append(select);
	return { field, select };
}
export function numeric(
	label: string,
	value: number,
	min: number,
	max: number,
	step = 1,
) {
	const field = el('label', label);
	const input = el('input');
	Object.assign(input, { type: 'number', min, max, step, value });
	field.append(input);
	return { field, input };
}
export function table(head: string[], rows: (string | HTMLElement)[][]) {
	const t = el('table');
	const header = t.createTHead().insertRow();
	for (const h of head) {
		const th = el('th', h);
		th.scope = 'col';
		header.append(th);
	}
	const body = t.createTBody();
	for (const cells of rows) {
		const row = body.insertRow();
		cells.forEach((v, i) => {
			const cell = i ? row.insertCell() : el('th');
			if (!i) {
				(cell as HTMLTableCellElement).scope = 'row';
				row.append(cell);
			}
			cell.append(v);
		});
	}
	const wrapper = el('div', '', 'table-scroll');
	wrapper.append(t);
	return wrapper;
}
export function facts(values: Record<string, string>) {
	const list = el('dl', '', 'facts');
	for (const [label, value] of Object.entries(values)) {
		const group = el('div');
		group.append(el('dt', label), el('dd', value));
		list.append(group);
	}
	return list;
}
export function duration(seconds: number, signed = false) {
	if (!Number.isFinite(seconds)) return '–';
	const n = Math.abs(Math.round(seconds));
	const pad = (v: number) => String(v).padStart(2, '0');
	return (
		(n ? (seconds < 0 ? '−' : signed ? '+' : '') : '') +
		Math.floor(n / 3600) +
		':' +
		pad(Math.floor(n / 60) % 60) +
		':' +
		pad(n % 60)
	);
}
export const km = (m: number) => (m / 1000).toFixed(3);
export const fmt = (n: number, d = 2) =>
	Number.isFinite(n) ? n.toFixed(d) : '–';

export function download(name: string, rows: object[]) {
	if (!rows.length) return;
	const keys = Object.keys(rows[0]);
	const cell = (x: unknown) => {
		if (typeof x === 'number') return Number.isFinite(x) ? String(x) : '';
		if (x == null) return '';
		const text = String(x).replace(/^[\s]*[=+@-]/, "'$&");
		return '"' + text.replaceAll('"', '""') + '"';
	};
	const csv = [
		keys.map(cell).join(','),
		...rows.map((row) =>
			keys.map((k) => cell((row as Record<string, unknown>)[k])).join(','),
		),
	].join('\r\n');
	const link = el('a');
	link.href = URL.createObjectURL(
		new Blob([csv], { type: 'text/csv;charset=utf-8' }),
	);
	link.download = name + '.csv';
	link.click();
	setTimeout(() => URL.revokeObjectURL(link.href), 30000);
}
export interface Series {
	label: string;
	values: (number | null)[];
}
export interface Plot {
	title: string;
	series: Series[];
	zero?: boolean;
	format?: (value: number) => string;
}
/** Keep the scale and cursor in the same units as the moving average. */
export function speedPlot(running: boolean, series: Series[]): Plot {
	if (!running) return { title: 'Speed · km/h', series };
	return {
		title: 'Pace · min/km',
		series: series.map(({ label, values }) => ({
			label,
			values: values.map((v) => (v == null ? null : 3600 / v)),
		})),
		format: formatPace,
	};
}
const ns = 'http://www.w3.org/2000/svg';
/** A single slider controls every plot. Missing samples interrupt a series. */
export function charts(
	x: number[],
	unit: string,
	plots: Plot[],
	initial: number,
	inspect: (i: number) => void,
) {
	const root = el('div', '', 'plots');
	const range = el('input');
	range.setAttribute('aria-label', 'Inspect ' + unit);
	Object.assign(range, {
		type: 'range',
		min: 0,
		max: x.length - 1,
		step: 1,
		value: initial,
	});
	const at = el('span');
	const controls = el('div', '', 'plot-controls');
	controls.append(
		action('−', () => move(range.valueAsNumber - 1)),
		range,
		action('+', () => move(range.valueAsNumber + 1)),
		at,
	);
	root.append(controls);
	const draw: ((i: number) => void)[] = [];
	const layers: SVGElement[] = [];
	const width = x.at(-1)! - x[0] || 1;
	const fraction = (i: number) =>
		x.length === 1 ? 0.5 : (x[i] - x[0]) / width;
	for (const plot of plots) {
		const frame = el('div', '', 'plot');
		const label = el('div', plot.title, 'plot-label');
		const box = el('div', '', 'plot-box');
		const svg = document.createElementNS(ns, 'svg');
		svg.setAttribute('viewBox', '0 0 1000 100');
		svg.setAttribute('preserveAspectRatio', 'none');
		svg.setAttribute('aria-hidden', 'true');
		const layer = document.createElementNS(ns, 'g');
		layers.push(layer);
		svg.append(layer);
		let min = plot.zero ? 0 : Infinity,
			max = plot.zero ? 0 : -Infinity;
		for (const s of plot.series)
			for (const v of s.values)
				if (v != null && Number.isFinite(v)) {
					min = Math.min(v, min);
					max = Math.max(v, max);
				}
		if (!Number.isFinite(min)) {
			min = 0;
			max = 1;
		}
		if (min === max) {
			min -= 1;
			max += 1;
		}
		const y = (v: number) => 97 - (94 * (v - min)) / (max - min);
		function path(d: string, kind: string) {
			const line = document.createElementNS(ns, 'path');
			line.setAttribute('d', d);
			line.setAttribute('class', kind);
			svg.append(line);
		}
		if (min < 0 && max > 0) path('M0 ' + y(0) + 'H1000', 'zero');
		plot.series.forEach((s, j) => {
			const read = el('span', '', 'series s' + j);
			label.append(read);
			draw.push((i) => {
				read.textContent =
					s.label + ' ' + (plot.format ?? fmt)(s.values[i] ?? NaN);
			});
			let d = '',
				pen = false;
			s.values.forEach((v, i) => {
				if (v == null || !Number.isFinite(v)) {
					pen = false;
					return;
				}
				d +=
					(pen ? 'L' : 'M') +
					(1000 * fraction(i)).toFixed(3) +
					' ' +
					y(v).toFixed(3);
				if (!pen && s.values[i + 1] == null) d += 'h1';
				pen = true;
			});
			path(d, 'curve s' + j);
		});
		const cursor = el('i', '', 'crosshair');
		draw.push((i) => {
			cursor.style.left = 100 * fraction(i) + '%';
		});
		box.append(
			svg,
			cursor,
			el('small', plot.format?.(max) ?? fmt(max, 1), 'upper'),
			el('small', plot.format?.(min) ?? fmt(min, 1), 'lower'),
		);
		const point = (e: PointerEvent) => {
			const r = box.getBoundingClientRect();
			const value = x[0] + (width * (e.clientX - r.left)) / r.width;
			let a = 0,
				b = x.length - 1;
			while (b - a > 1) {
				const mid = (a + b) >> 1;
				if (x[mid] < value) a = mid;
				else b = mid;
			}
			move(Math.abs(value - x[a]) < Math.abs(value - x[b]) ? a : b);
		};
		box.onpointerdown = (e) => {
			box.setPointerCapture(e.pointerId);
			point(e);
		};
		box.onpointermove = (e) => {
			if (e.buttons) point(e);
		};
		frame.append(label, box);
		root.append(frame);
	}
	const axis = el('div', '', 'axis');
	for (let i = 0; i < 5; i++)
		axis.append(
			el('span', fmt(x[0] + (i * (x.at(-1)! - x[0])) / 4, 2) + ' ' + unit),
		);
	root.append(axis);
	function move(i: number) {
		range.value = String(i);
		i = range.valueAsNumber;
		at.textContent = fmt(x[i], 3) + ' ' + unit;
		range.setAttribute('aria-valuetext', at.textContent);
		for (const f of draw) f(i);
		inspect(i);
	}
	range.oninput = () => move(range.valueAsNumber);
	move(initial);
	function mark(indices: number[]) {
		let d = '';
		for (let j = 0; j < indices.length; j++) {
			const first = indices[j];
			while (indices[j + 1] === indices[j] + 1) j++;
			const left = 1000 * Math.max(0, fraction(first) - 0.5 / x.length);
			const right = 1000 * Math.min(1, fraction(indices[j]) + 0.5 / x.length);
			d +=
				'M' + left + ' 0H' + Math.max(left + 1, right) + 'V100H' + left + 'Z';
		}
		for (const layer of layers) {
			const region = document.createElementNS(ns, 'path');
			region.setAttribute('d', d);
			region.setAttribute('class', 'selection');
			layer.replaceChildren(region);
		}
		if (indices.length) move(indices[0]);
	}
	return { root, move, mark };
}
