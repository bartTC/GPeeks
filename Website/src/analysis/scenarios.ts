import { footDefaults, onFoot } from '../../../Companion/src/lib/foot.ts';
import { metric } from '../../../Companion/src/lib/numbers.ts';
import { bikes, defaults } from '../../../Companion/src/lib/cycling.ts';
import type { Ride } from '../../../Companion/src/lib/types.ts';
import type { Row } from '../time-breakdown.ts';
import {
	action,
	charts,
	speedPlot,
	download,
	el,
	facts,
	fmt,
	km,
	picker,
	table,
	duration,
} from './display.ts';
import {
	bounds,
	experiment,
	solve,
	type Goal,
	type Segment,
	type Variation,
} from './model.ts';

export interface Scenario {
	ride: Ride;
	average?: number;
	rows: Row[];
	data: Segment[];
}
export function comparison(
	host: HTMLElement,
	b: Scenario,
	a: Scenario | undefined,
	save: () => void,
) {
	host.append(
		el('h2', 'Difference from a reference plan'),
		el(
			'p',
			'Keep the current plan as A, then edit the settings above for B. Both plans use the same route and breaks. Positive differences mean B takes longer.',
		),
		action(a ? 'Replace A with B' : 'Keep as A', save),
	);
	if (!a) return;
	const sport = b.ride.settings?.sport;
	const foot = onFoot(sport);
	const running = sport === 'running';
	const base = footDefaults(sport);
	const desc = (r: Scenario) => {
		const s = r.ride.settings!;
		return [
			...(foot
				? [
						metric.speedText(s.flatSpeed ?? base.flatSpeed, sport),
						(s.climbRate ?? base.climbRate) + ' m/h',
					]
				: [s.power + ' W', s.mass + ' kg', s.bike!]),
			(s.fatigue ?? defaults.fatigue) + '%/h',
			...(foot ? [] : [(s.maxSpeed ?? defaults.maxSpeed) + ' km/h']),
			(s.offset ?? 0) + ' km/h',
			(s.pauseMinutes ?? 0) + ' min/h',
			r.average == null ? 'Calculated' : metric.speedText(r.average, sport),
		];
	};
	const ga = desc(a),
		gb = desc(b);
	const settings = table(
		[
			'Plan',
			...(foot ? ['Flat', 'Ascent'] : ['Power', 'Mass', 'Bike']),
			'Fatigue',
			...(foot ? [] : ['Descent']),
			'Offset',
			'Stopped',
			'Average',
		],
		[
			['A', ...ga],
			['B', ...gb],
		],
	);
	gb.forEach((v, i) => {
		if (v !== ga[i])
			settings.querySelector('table')!.rows[2].cells[i + 1].className =
				'changed';
	});
	const records = b.data.map((s, i) => {
		const ref = a.data[i];
		const elapsedA =
			ref.moving_s * (1 + (a.ride.settings?.pauseMinutes ?? 0) / 60);
		const elapsedB =
			s.moving_s * (1 + (b.ride.settings?.pauseMinutes ?? 0) / 60);
		return {
			to_m: s.to,
			a_kmh: ref.kmh,
			b_kmh: s.kmh,
			...('watts' in ref && 'watts' in s
				? { a_w: ref.watts, b_w: s.watts }
				: {
						a_ascent_m_h: Math.max(0, ref.slope) * ref.kmh * 1000,
						b_ascent_m_h: Math.max(0, s.slope) * s.kmh * 1000,
						...(running
							? { a_s_per_km: 3600 / ref.kmh, b_s_per_km: 3600 / s.kmh }
							: {}),
					}),
			a_moving_s: ref.moving_s,
			b_moving_s: s.moving_s,
			delta_s: elapsedB - elapsedA,
		};
	});
	const lines = (a: number[], b: number[]) => [
		{ label: 'A', values: a },
		{ label: 'B', values: b },
	];
	const peak = records.reduce(
		(m, r, i) => (Math.abs(r.delta_s) > Math.abs(records[m].delta_s) ? i : m),
		0,
	);
	const plot = charts(
		records.map((r) => r.to_m / 1000),
		'km',
		[
			speedPlot(
				running,
				lines(
					records.map((r) => r.a_kmh),
					records.map((r) => r.b_kmh),
				),
			),
			{
				title: foot ? 'Ascent · m/h' : 'Power · W',
				series: lines(
					records.map((r) => ('a_w' in r ? r.a_w : r.a_ascent_m_h)),
					records.map((r) => ('b_w' in r ? r.b_w : r.b_ascent_m_h)),
				),
			},
			{
				title: 'Duration B − A',
				zero: true,
				series: [{ label: 'min', values: records.map((r) => r.delta_s / 60) }],
			},
		],
		peak,
		() => {},
	);
	host.append(
		settings,
		facts({
			'Largest gap': duration(records[peak].delta_s, true),
			At: km(records[peak].to_m) + ' km',
			'At the finish': duration(records.at(-1)!.delta_s, true),
		}),
		plot.root,
		table(
			[
				'Point',
				'km',
				'Duration A',
				'Duration B',
				'B − A',
				'Margin A',
				'Margin B',
			],
			b.rows.map((r, i) => {
				const x = a.rows[i].timing,
					y = r.timing;
				return [
					r.name,
					km(y.distance),
					duration(x.elapsed),
					duration(y.elapsed),
					duration(y.elapsed - x.elapsed, true),
					x.margin == null ? '–' : duration(x.margin, true),
					y.margin == null ? '–' : duration(y.margin, true),
				];
			}),
		),
		action('Export comparison', () => download('comparison', records)),
		el('h3', 'Why the curves can meet at the finish'),
		el(
			'p',
			'The time multiplier is the unrounded model average divided by the entered average. Entering the displayed model average keeps the original unrounded plan. With a fixed average, higher fatigue shifts moving time towards later stretches. An early checkpoint can move forward even when the finish stays fixed. The difference includes stopped time per hour. Identical waypoint breaks cancel out.',
		),
	);
}

export function sensitivity(host: HTMLElement, { ride, average }: Scenario) {
	const s = ride.settings!;
	const foot = onFoot(s.sport);
	const baseSettings = footDefaults(s.sport);
	const [area, crr] = bikes[s.bike ?? 'road'];
	const vars = {
		flatSpeed: [
			'Flat speed · km/h',
			s.flatSpeed ?? baseSettings.flatSpeed,
			0.5,
			0.1,
		],
		climbRate: [
			'Maximum ascent · m/h',
			s.climbRate ?? baseSettings.climbRate,
			50,
			1,
		],
		power: ['Power · W', s.power!, 10, 1],
		mass: ['Mass · kg', s.mass!, 5, 1],
		fatigue: ['Fatigue · %/h', s.fatigue ?? defaults.fatigue, 0.5, 0],
		offset: ['Offset · km/h', s.offset ?? 0, foot ? 0.5 : 1, -100],
		maxSpeed: ['Descent · km/h', s.maxSpeed ?? defaults.maxSpeed, 5, 1],
		pauseMinutes: ['Stopped · min/h', s.pauseMinutes ?? 0, 1, 0],
		area: ['CdA · m²', area, 0.05, 0.01],
		crr: ['Crr', crr, 0.001, 0],
	} as const;
	type Key = keyof typeof vars;
	const keys = (Object.keys(vars) as Key[]).filter((k) =>
		foot
			? [
					'flatSpeed',
					'climbRate',
					'fatigue',
					'offset',
					'pauseMinutes',
				].includes(k)
			: k !== 'flatSpeed' && k !== 'climbRate',
	);
	const names = Object.fromEntries(keys.map((k) => [k, vars[k][0]]));
	const base = experiment(ride, {}, average);
	const changes = keys.map((key) => {
		const [name, value, step, min] = vars[key];
		const change = (x: number) =>
			x < min
				? NaN
				: experiment(ride, { [key]: x }, average).duration - base.duration;
		return {
			name,
			value,
			step,
			minus: change(value - step),
			plus: change(value + step),
		};
	});
	const extent = Math.max(
		1,
		...changes
			.flatMap((c) => [c.minus, c.plus])
			.filter(Number.isFinite)
			.map(Math.abs),
	);
	const bar = (n: number) => {
		const axis = el('div', '', 'impact');
		if (Number.isFinite(n)) {
			const fill = el('i');
			fill.style.width = (50 * Math.abs(n)) / extent + '%';
			fill.style.left = 50 + (50 * Math.min(0, n)) / extent + '%';
			if (n < 0) fill.className = 'faster';
			axis.append(fill);
		}
		return axis;
	};
	host.append(
		el('h2', 'Sensitivity of the plan'),
		el(
			'p',
			'Each row changes one input. Bars share a scale centred on the current duration of ' +
				duration(base.duration) +
				'. Earlier arrivals extend left. A dash marks an input outside the range.' +
				(average != null
					? ' The entered average holds total moving time fixed. Calculate the average to release it.'
					: ''),
		),
		table(
			[
				'Input',
				'Current',
				'Step',
				'− step',
				'Earlier / later',
				'+ step',
				'Earlier / later',
			],
			changes.map((c) => [
				c.name,
				String(c.value),
				String(c.step),
				duration(c.minus, true),
				bar(c.minus),
				duration(c.plus, true),
				bar(c.plus),
			]),
		),
		el('h3', 'Two inputs at a time'),
	);
	const x = picker('Columns', names, 'offset'),
		y = picker('Rows', names, 'fatigue');
	const metric = picker('Cell value', {
		fatigue: 'Time lost to fatigue',
		duration: 'Duration',
		delta: 'Duration change',
	});
	const tools = el('div', '', 'tools'),
		matrix = el('div');
	let records: object[] = [];
	let revision = 0;
	async function render() {
		const rev = ++revision;
		const col = x.select.value as Key,
			row = y.select.value as Key;
		records = [];
		if (col === row) {
			matrix.replaceChildren(el('p', 'Choose two different inputs.'));
			return;
		}
		const values = (key: Key) => {
			const [, base, step, min] = vars[key];
			const start =
				!foot && key === 'offset' ? base - 8 : Math.max(min, base - 4 * step);
			return Array.from({ length: 9 }, (_, i) =>
				Number((start + i * (!foot && key === 'offset' ? 2 : step)).toFixed(5)),
			);
		};
		const xs = values(col),
			ys = values(row);
		const out: object[] = [],
			grid: number[][] = [];
		const message = el('p', 'Calculating…');
		matrix.replaceChildren(message);
		for (const a of ys) {
			await new Promise((resolve) => setTimeout(resolve, 0));
			if (rev !== revision || !host.isConnected || !matrix.isConnected) return;
			grid.push(
				xs.map((b) => {
					const params: Variation = { [row]: a, [col]: b };
					const result = experiment(ride, params, average);
					const delta = result.duration - base.duration;
					out.push({
						...params,
						duration_s: result.duration,
						fatigue_s: result.fatigue,
						change_s: delta,
					});
					return metric.select.value === 'delta'
						? delta
						: metric.select.value === 'duration'
							? result.duration
							: result.fatigue;
				}),
			);
		}
		records = out;
		const vals = grid.flat().filter(Number.isFinite);
		const low = Math.min(...vals),
			high = Math.max(...vals);
		const t = table(
			[names[row], ...xs.map(String)],
			grid.map((r, i) => [
				String(ys[i]),
				...r.map((v) => duration(v, metric.select.value === 'delta')),
			]),
		);
		grid.forEach((r, i) =>
			r.forEach((v, j) => {
				const cell = t.querySelector('table')!.rows[i + 1].cells[j + 1];
				if (Number.isFinite(v))
					cell.style.backgroundColor =
						'color-mix(in srgb, var(--color-action) ' +
						(4 + (45 * (v - low)) / (high - low || 1)) +
						'%, white)';
				cell.title =
					names[row] +
					' ' +
					ys[i] +
					' · ' +
					names[col] +
					' ' +
					xs[j] +
					' · ' +
					fmt(v, 3) +
					' s';
			}),
		);
		matrix.replaceChildren(t);
	}
	for (const field of [x, y, metric]) {
		tools.append(field.field);
		field.select.onchange = render;
	}
	tools.append(action('Export grid', () => download('sensitivity', records)));
	host.append(
		tools,
		matrix,
		el(
			'p',
			'Darker cells take more time. Each cell runs the whole route again, including the feedback from slower movement to fatigue. The fatigue column in the export is the difference from a second run with zero fatigue and the same time multiplier. Stopped time applies to all moving time, including this difference.',
			'note',
		),
	);
	void render();
}

export function constraints(
	host: HTMLElement,
	{ ride, rows, average }: Scenario,
) {
	const finish = rows.at(-1)!.timing;
	const stops = rows.filter((r) => r.timing.distance < ride.totalDistance);
	const timed = rows
		.filter((r) => !r.timing.hidden && r.timing.margin != null)
		.sort((a, b) => a.timing.margin! - b.timing.margin!);
	const tools = el('div', '', 'tools');
	const target = el(
		'label',
		ride.settings?.start
			? 'Finish in start time zone'
			: 'Target duration · h:mm:ss',
	);
	const field = el('input');
	field.type = 'text';
	const start = ride.settings?.start;
	const origin = start ? Date.parse(start) / 1000 : 0;
	const zone = start?.match(/(Z|[+-]\d\d:\d\d)$/)?.[0] ?? 'Z';
	const shift = -Date.parse('1970-01-01T00:00:00' + zone) / 1000;
	field.value = start
		? new Date(((finish.cutoff ?? Math.ceil(finish.arrival!)) + shift) * 1000)
				.toISOString()
				.slice(0, 19)
		: duration(Math.ceil(finish.elapsed));
	if (start) {
		field.type = 'datetime-local';
		field.step = '1';
	}
	target.append(field);
	const foot = onFoot(ride.settings?.sport);
	const which = picker(
		'Solve for',
		{
			...(foot
				? { flatSpeed: 'Minimum flat speed', climbRate: 'Minimum ascent rate' }
				: { power: 'Minimum power' }),
			fatigue: 'Maximum fatigue',
			pauseMinutes: 'Maximum stopped time',
			...(stops.length ? { stop: 'Maximum break' } : {}),
		},
		average == null ? (foot ? 'flatSpeed' : 'power') : 'pauseMinutes',
	);
	const point = picker(
		'Break at',
		Object.fromEntries(stops.map((r, i) => [i, r.name])),
	);
	const result = el('div');
	result.setAttribute('role', 'status');
	function reset() {
		point.field.hidden = which.select.value !== 'stop';
		result.replaceChildren();
	}
	function run() {
		const key = which.select.value as Goal;
		const time = field.value.split(':').map(Number);
		const deadline = start
			? Date.parse(field.value + zone) / 1000 - origin
			: /^\d+:[0-5]\d:[0-5]\d$/.test(field.value)
				? time[0] * 3600 + time[1] * 60 + time[2]
				: NaN;
		if (!(deadline > 0)) {
			result.textContent = 'Enter a finish after the start.';
			return;
		}
		const answer = solve(
			ride,
			average,
			deadline,
			key,
			stops[Number(point.select.value)]?.timing.id,
		);
		const { low, high, step, unit } = bounds[key];
		result.replaceChildren(
			answer.value == null
				? el('p', answer.name)
				: facts({
						'Feasible setting':
							answer.value +
							' ' +
							unit +
							(key === 'flatSpeed' && ride.settings?.sport === 'running'
								? ' (' + metric.speedText(answer.value, 'running') + ')'
								: ''),
						'Smallest margin at': answer.name,
						Margin: fmt(answer.margin, 2) + ' s',
					}),
			el(
				'p',
				'Search range ' +
					low +
					' to ' +
					high +
					' ' +
					unit +
					' in steps of ' +
					step +
					' ' +
					unit +
					'.' +
					(answer.bound ? ' The search reached the end of the range.' : ''),
				'note',
			),
		);
	}
	tools.append(target, which.field, point.field, action('Solve', run));
	tools.oninput = reset;
	reset();
	host.append(
		el('h2', 'Limits and cut-offs'),
		el(
			'p',
			'A feasible plan meets the finish target and all visible cut-offs. The target can tighten an existing finish cut-off. The start uses the fixed UTC offset in the file. Without a start, only duration can be constrained.',
		),
		tools,
		result,
		el('h3', 'Current plan, smallest margin first'),
		timed.length
			? table(
					['Point', 'km', 'Duration', 'Margin'],
					timed.map((r) => [
						r.name,
						km(r.timing.distance),
						duration(r.timing.elapsed),
						duration(r.timing.margin!, true),
					]),
				)
			: el('p', 'No dated cut-offs in this plan.'),
		el(
			'p',
			'Each trial recomputes the plan. Binary search keeps the feasible side and stops at one input step. Break duration replaces the full stop at the selected point. It delays only points farther down the route. An entered average fixes total moving time, so speed model inputs require a calculated average.',
		),
	);
	run();
}
