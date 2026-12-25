import {
	footDefaults,
	footSpeed,
	onFoot,
	type FootBalance,
} from '../../../Companion/src/lib/foot.ts';
import { metric } from '../../../Companion/src/lib/numbers.ts';
import {
	bikes,
	speedOnSlope,
	defaults,
	type Balance,
} from '../../../Companion/src/lib/cycling.ts';
import type { Ride, RideSettings } from '../../../Companion/src/lib/types.ts';
import {
	action,
	charts,
	speedPlot,
	download,
	el,
	facts,
	fmt,
	km,
	numeric,
	picker,
	table,
	duration,
	type Plot,
} from './display.ts';
import { groups, summary, type Segment, type Grouping } from './model.ts';

function balance(b: Balance) {
	return table(
		['Power balance', 'W'],
		[
			['At the crank', fmt(b.watts)],
			['Drivetrain loss', fmt(b.watts - b.wheel)],
			['At the wheel', fmt(b.wheel)],
			['Gravity', fmt(b.gravity)],
			['Rolling resistance', fmt(b.rolling)],
			['Air drag', fmt(b.air)],
			['Braking', fmt(b.braking)],
		],
	);
}

export function showProfile(
	host: HTMLElement,
	data: Segment[],
	index: number,
	remember: (index: number) => void,
) {
	const stats = summary(data);
	const first = data[0];
	const foot = 'sport' in first;
	const running = foot && first.sport === 'running';

	const percent = (n: number) => fmt((100 * n) / data.length, 1) + '%';
	const jump = action('Largest loss', () =>
		plot.move(
			data.reduce((best, s, i) => (s.loss_s > data[best].loss_s ? i : best), 0),
		),
	);
	const summaryLine = facts({
		Stretches: String(data.length),
		'Share of loss on costliest 10%': fmt(100 * stats.share, 1) + '%',
		[foot ? 'Ascent limit' : 'Downhill cap']: percent(stats.capped),
		'Minimum speed': percent(stats.minimum),
		[foot ? 'First at 60% speed' : 'First at 60% power']:
			stats.floor == null ? 'Never' : km(stats.floor) + ' km',
	});
	const inspector = el('div', '', 'inspector');
	const grid = el('div', '', 'split');
	const series = (label: string, read: (s: Segment) => number) => ({
		label,
		values: data.map(read),
	});
	const plots: Plot[] = [
		{ title: 'Elevation · m', series: [series('', (s) => s.height)] },
		{
			title: 'Gradient · %',
			zero: true,
			series: [series('', (s) => 100 * s.slope)],
		},
		foot
			? {
					title: 'Flat speed remaining · %',
					series: [series('', (s) => ('share' in s ? 100 * s.share : 0))],
				}
			: {
					title: 'Crank power · W',
					series: [series('', (s) => ('watts' in s ? s.watts : 0))],
				},
		speedPlot(running, [
			series('Plan', (s) => s.kmh),
			series('Fresh', (s) => s.rested_kmh),
		]),
		{
			title: 'Loss · s/km',
			zero: true,
			series: [series('', (s) => s.loss_per_km)],
		},
		{
			title: 'Total loss · min',
			zero: true,
			series: [series('', (s) => s.cumulative_s / 60)],
		},
	];
	const plot = charts(
		data.map((s) => s.from / 1000),
		'km',
		plots,
		index,
		(i) => {
			remember(i);
			const s = data[i];
			inspector.replaceChildren(
				el('h3', 'Stretch ' + (i + 1) + ' of ' + data.length),
				table(
					['At entry', km(s.from) + ' km'],
					[
						['Length', fmt(s.to - s.from, 3) + ' m'],
						['Surface', s.surface],
						['Height change', fmt((s.to - s.from) * s.slope, 3) + ' m'],
						[
							foot ? 'Model moving time' : 'Model riding time',
							duration(s.start),
						],
						[
							foot ? 'After gradient and surface' : 'Equilibrium',
							fmt(s.equilibrium * 3.6) + ' km/h',
						],
						[
							foot ? 'After ascent limit' : 'After descent cap',
							fmt(s.capped * 3.6) + ' km/h',
						],
						['After offset and floor', fmt(s.speed * 3.6) + ' km/h'],
						['Time multiplier', fmt(s.scale, 5)],
						['Without fatigue', fmt(s.rested_s, 3) + ' s'],
						['With fatigue', fmt(s.planned_s, 3) + ' s'],
						['Added time', fmt(s.loss_s, 3) + ' s'],
					],
				),
				'watts' in s
					? balance(s)
					: facts({
							'Gradient factor': fmt(s.gradientFactor, 3),
							'Ascent limit': s.capped < s.equilibrium ? 'Active' : 'Inactive',
							'Planned average': metric.speedText(s.kmh, s.sport),
						}),
				el(
					'p',
					fmt(s.to - s.from, 3) +
						' m ÷ ' +
						fmt(s.speed, 4) +
						' m/s × ' +
						fmt(s.scale, 5) +
						' = ' +
						fmt(s.planned_s, 3) +
						' s',
					'formula',
				),
			);
		},
	);
	grid.append(plot.root, inspector);
	const group = picker('Group by', {
		gradient: 'Gradient',
		surface: 'Surface',
		hour: foot ? 'Moving hour' : 'Riding hour',
		quarter: 'Route quarter',
		climb: 'Ten costliest climbs',
		limit: 'Active limits',
	});
	const result = el('div');
	const tools = el('div', '', 'tools');
	tools.append(
		group.field,
		action('Clear highlight', () => plot.mark([])),
		jump,
	);
	function aggregate() {
		plot.mark([]);
		const buckets = groups(data, group.select.value as Grouping);
		result.replaceChildren(
			buckets.length
				? table(
						[
							'Highlight in profile',
							'Distance · km',
							foot ? 'Moving' : 'Riding',
							'Added time · s',
							'Loss · s/km',
							'Share of loss',
						],
						buckets.map((b) => [
							action(b.name, () => {
								plot.mark(b.indices);
								grid.scrollIntoView({ block: 'center' });
							}),
							km(b.distance),
							duration(b.seconds),
							fmt(b.loss),
							fmt((1000 * b.loss) / b.distance),
							data.at(-1)!.cumulative_s > 0
								? fmt((100 * b.loss) / data.at(-1)!.cumulative_s, 1) + '%'
								: '–',
						]),
					)
				: el('p', 'No stretches in this group.'),
		);
	}
	group.select.onchange = aggregate;
	aggregate();
	host.append(
		el('h2', 'Time along the route'),
		summaryLine,
		grid,
		el('h3', 'Where fatigue costs time'),
		tools,
		result,
		el(
			'p',
			'Groups use the start of each stretch. A gradient band includes its lower bound. A climb here is an uninterrupted sequence of uphill stretches. Limits can overlap. The costliest 10% uses the nearest whole number of stretches, at least one.',
			'note',
		),
		el('h3', 'From GPX heights to seconds'),
		el(
			'p',
			'Companion divides the horizontal distance into equal stretches. It rounds the number of 100 m stretches down, with a minimum of one and a maximum of 20,000. It interpolates heights between points with elevation and holds the nearest height beyond them. Each stretch uses the gradient between its endpoints. Saved surface matches adjust rolling resistance on a bike and speed on foot. Unknown ground counts as asphalt on a bike and firm ground on foot.',
		),
		el(
			'p',
			foot
				? 'Time in motion reduces both flat speed and maximum ascent per hour. The second pass sets fatigue to zero. A manual average scales both passes equally.'
				: 'The model uses the accumulated riding time at entry to calculate power. The second pass sets the loss of power to zero. Subtracting these times isolates fatigue. The last two plots include the selected stretch. A manually entered average scales both passes by the same time multiplier, so the power balance still describes the original model speed.',
		),
	);
}

// The experiment is independent of the route analysis. Keep a separate set of
// controls and a curve position for each sport until the next file opens.
export function speedModel(panel: HTMLElement) {
	const radios = panel.querySelectorAll<HTMLInputElement>('[name=model-sport]');
	const source = panel.querySelector<HTMLElement>('#model-source')!;
	const host = panel.querySelector<HTMLElement>('#experiment')!;
	const experiments = new Map<string, HTMLElement>();
	let route: Ride | undefined;
	function render() {
		const choice = panel.querySelector<HTMLInputElement>(
			'[name=model-sport]:checked',
		)!;
		const sport = choice.value;
		const seed =
			sport === (route?.settings?.sport ?? 'cycling') ? route : undefined;
		source.textContent = seed
			? 'Starting values from ' + seed.name
			: 'Starting with default values';
		let experiment = experiments.get(sport);
		if (!experiment) {
			experiment = el('div', '', 'analysis');
			showPhysics(experiment, seed?.settings ?? { sport });
			experiments.set(sport, experiment);
		}
		host.replaceChildren(experiment);
		return choice;
	}
	for (const radio of radios) radio.onchange = render;
	function update(ride?: Ride) {
		const sport = ride?.settings?.sport ?? 'cycling';
		if (!ride || !route) {
			experiments.clear();
			host.replaceChildren();
			for (const radio of radios) radio.checked = radio.value === sport;
		} else experiments.delete(sport);
		route = ride;
		if (!panel.hidden) render();
	}
	return { render, update };
}

function showPhysics(host: HTMLElement, settings?: RideSettings | null) {
	if (settings && onFoot(settings.sport))
		return showFootPhysics(host, settings);
	const s = settings ?? {};
	const [area, crr] = bikes[s.bike ?? 'road'];
	const tools = el('div', '', 'tools');
	const inputs = {
		mass: numeric('Mass · kg', s.mass ?? 90, 1, 2000, 0.1),
		power: numeric('Power · W', s.power ?? 150, 1, 5000, 1),
		area: numeric('CdA · m²', area, 0.01, 2, 0.01),
		crr: numeric('Crr', crr, 0, 0.1, 0.001),
		density: numeric('Air · kg/m³', 1.2, 0.1, 2, 0.01),
		efficiency: numeric('Efficiency · %', 97, 1, 100, 1),
		maxSpeed: numeric(
			'Descent · km/h',
			s.maxSpeed ?? defaults.maxSpeed,
			1,
			300,
			1,
		),
		steepLimit: numeric('Below −8% · %', 70, 1, 100, 1),
		offset: numeric('Offset · km/h', s.offset ?? 0, -100, 100, 0.1),
		minimum: numeric('Floor · km/h', 3.6, 0.1, 50, 0.1),
	};
	const view = el('div', '', 'split');
	let index = 200;
	let records: object[] = [];
	function render() {
		const fields = Object.entries(inputs);
		if (fields.some(([, f]) => !f.input.checkValidity())) {
			view.replaceChildren(el('p', 'Check the input ranges.'));
			records = [];
			return;
		}
		const values = Object.fromEntries(
			fields.map(([k, f]) => [k, f.input.valueAsNumber]),
		);
		const physics = {
			...values,
			efficiency: values.efficiency / 100,
			steepLimit: values.steepLimit / 100,
			minimum: values.minimum / 3.6,
		};
		const gradients = Array.from({ length: 401 }, (_, i) => (i - 200) / 10);
		const inspector = el('div', '', 'inspector');
		const powers = [...new Set([values.power, 90, 120, 150, 180])];
		records = [];
		const series = powers.map((power) => ({
			label: power + ' W',
			values: gradients.map((g) => {
				let row!: Balance;
				const speed = speedOnSlope(
					g / 100,
					0,
					{ bike: 'road', ...values, power },
					physics,
					(b) => {
						row = b;
					},
				);
				records.push({ ...values, power, gradient_percent: g, ...row, speed });
				return speed * 3.6;
			}),
		}));
		const plot = charts(
			gradients,
			'%',
			[{ title: 'Speed · km/h', series }],
			index,
			(i) => {
				index = i;
				const b = records[i] as Balance;
				inspector.replaceChildren(
					el('h3', values.power + ' W at ' + fmt(gradients[i], 1) + '%'),
					balance(b),
					facts({
						Equilibrium: fmt(b.equilibrium * 3.6) + ' km/h',
						Capped: fmt(b.capped * 3.6) + ' km/h',
						Final: fmt(series[0].values[i]) + ' km/h',
					}),
				);
			},
		);
		view.replaceChildren(plot.root, inspector);
	}
	for (const f of Object.values(inputs)) {
		f.input.required = true;
		tools.append(f.field);
		f.input.onchange = render;
	}
	tools.append(
		action('Reset experiment', () => {
			host.replaceChildren();
			showPhysics(host, settings);
		}),
		action('Export curves', () => download('power-curves', records)),
	);
	host.append(
		el('h2', 'Cycling speed by gradient'),
		el(
			'p',
			'Changes apply only to this experiment. Power is the available crank power at the start of a stretch.',
		),
		tools,
		view,
		el('h3', 'Power at the wheel'),
		el('p', 'P × η = ½ ρ CdA v³ + m g (s + Crr) v / √(1 + s²)', 'formula'),
		el(
			'p',
			'P is crank power in watts and η is drivetrain efficiency. Air density ρ and drag area CdA determine aerodynamic drag. System mass m, gravity g = 9.81 m/s², gradient s as rise over run and rolling coefficient Crr determine the remaining load. Gravity contributes power on descents.',
		),
		el(
			'p',
			'The solver bisects 0 to 40 m/s 40 times. Only downhill does the speed cap apply. At exactly −8% the full cap still applies. At −8.1% the standard cap drops from 45 to 31.5 km/h. Braking absorbs the surplus at the capped speed if the rider keeps pedalling. The model then adds the offset and applies the speed floor. These empirical corrections do not enter the power balance.',
		),
	);
	render();
}

/** Inspect the same ascent limit and fatigue calculation used for the plan. */
function showFootPhysics(host: HTMLElement, settings: RideSettings) {
	const base = footDefaults(settings.sport);
	const inputs = {
		flatSpeed: numeric(
			'Flat speed · km/h',
			settings.flatSpeed ?? base.flatSpeed,
			0.1,
			100,
			0.1,
		),
		climbRate: numeric(
			'Maximum ascent · m/h',
			settings.climbRate ?? base.climbRate,
			1,
			10000,
		),
		fatigue: numeric('Speed loss · %/h', settings.fatigue ?? 1, 0, 100, 0.1),
		hours: numeric('Moving hours', 0, 0, 1000, 0.1),
		offset: numeric('Offset · km/h', settings.offset ?? 0, -100, 100, 0.1),
	};
	const tools = el('div', '', 'tools'),
		view = el('div', '', 'split');
	const grades = Array.from({ length: 601 }, (_, i) => (i - 300) / 10);
	let records: (FootBalance & {
		gradient_percent: number;
		speed_kmh: number;
	})[] = [];
	let index = 300;
	function render() {
		records = [];
		if (Object.values(inputs).some((f) => !f.input.checkValidity())) {
			view.replaceChildren(el('p', 'Check the input ranges.'));
			return;
		}
		const values = Object.fromEntries(
			Object.entries(inputs).map(([k, f]) => [k, f.input.valueAsNumber]),
		);
		const inspector = el('div', '', 'inspector');
		for (const grade of grades) {
			let row!: FootBalance;
			const speed = footSpeed(
				grade / 100,
				values.hours,
				{ ...settings, ...values },
				(b) => (row = b),
			);
			records.push({ ...row, gradient_percent: grade, speed_kmh: speed * 3.6 });
		}
		const plot = charts(
			grades,
			'%',
			[
				{
					title: 'Speed · km/h',
					series: [
						{
							label: 'Gradient',
							values: records.map((r) => r.equilibrium * 3.6),
						},
						{
							label: 'With ascent limit',
							values: records.map((r) => r.capped * 3.6),
						},
						{ label: 'Final', values: records.map((r) => r.speed_kmh) },
					],
				},
			],
			index,
			(i) => {
				index = i;
				const r = records[i];
				inspector.replaceChildren(
					el('h3', fmt(grades[i], 1) + '% gradient'),
					facts({
						'Speed remaining': fmt(r.share * 100, 1) + '%',
						'Gradient factor': fmt(r.gradientFactor, 3),
						'Before limit': fmt(r.equilibrium * 3.6) + ' km/h',
						'After limit': fmt(r.capped * 3.6) + ' km/h',
						Final: metric.speedText(r.speed_kmh, r.sport),
					}),
				);
			},
		);
		view.replaceChildren(plot.root, inspector);
	}
	for (const f of Object.values(inputs)) {
		f.input.required = true;
		f.input.step = 'any';
		tools.append(f.field);
		f.input.onchange = render;
	}
	tools.append(
		action('Reset experiment', () => {
			host.replaceChildren();
			showFootPhysics(host, settings);
		}),
		action('Export curves', () => download('foot-curves', records)),
	);
	host.append(
		el(
			'h2',
			settings.sport === 'running'
				? 'Running speed by gradient'
				: 'Hiking speed by gradient',
		),
		el(
			'p',
			'These inputs affect only this experiment. Speed peaks at a 5% descent. On a climb, the maximum ascent per hour can lower the speed further. At 300 m/h, a 20% climb allows at most 1.5 km/h before fatigue and offset.',
		),
		tools,
		view,
		el('h3', 'Gradient and ascent'),
		el(
			'p',
			'Gradient factor = exp(−3.5 × |slope + 0.05|) / exp(−3.5 × 0.05)',
			'formula',
		),
		el(
			'p',
			'Slope is rise divided by horizontal distance. Fatigue reduces flat speed and the ascent limit to a minimum of 60% of their starting values. The model applies the offset last and keeps speed at or above 0.9 km/h.',
		),
	);
	render();
}
