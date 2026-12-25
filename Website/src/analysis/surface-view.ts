import { metric } from '../../../Companion/src/lib/numbers.ts';
import { onFoot } from '../../../Companion/src/lib/foot.ts';
import {
	action,
	charts,
	download,
	duration,
	el,
	facts,
	fmt,
	km,
	picker,
	speedPlot,
	table,
} from './display.ts';
import { surfaceNames } from './model.ts';
import type { Scenario } from './scenarios.ts';
import { surfaceImpact } from './surface.ts';

const percent = (fraction: number) => fmt(100 * fraction, 2) + '%';
const delta = (seconds: number) => duration(seconds, true);
const extraTime = (seconds: number) =>
	seconds >= 60 ? duration(seconds) : fmt(seconds) + ' s';

/** The same slider position is shared with Profile. The highlight is local to this view. */
export function showSurface(
	host: HTMLElement,
	plan: Scenario,
	index: number,
	remember: (i: number) => void,
) {
	const { ride, data, average, rows } = plan;
	const sport = ride.settings?.sport;
	const ground = onFoot(sport) ? 'Firm ground' : 'Asphalt';
	const fixed = average != null;
	host.append(el('h2', 'Surface and timing'));
	const result = surfaceImpact(ride, data, average);
	if (!result) {
		host.append(
			el(
				'p',
				ride.surface?.length
					? 'The reference route has no valid time estimate.'
					: 'This GPX file has no usable surface matches. The estimate assumes ' +
							ground.toLowerCase() +
							' throughout. The Mountain course example includes saved matches.',
			),
		);
		return;
	}
	const { stretches, elapsedDifference, bySurface, direct, elapsed, runs } =
		result;
	const finish = rows.at(-1)!.timing;
	const moving = result.moving - result.reference;
	const reference = ground + ' only';
	const speed = (seconds: number) =>
		metric.speedText((ride.totalDistance * 3.6) / seconds, sport);
	host.append(
		facts({
			'Known surface': percent(result.coverage),
			'Moving time change': delta(moving),
			'Stopped time change': delta(elapsed - moving),
			'Finish time change': delta(elapsed),
		}),
		el(
			'p',
			'Both plans use the same route, heights and breaks. Unknown stretches count as ' +
				ground.toLowerCase() +
				'.' +
				(fixed
					? ' The entered average fixes the finish time. Surface changes how that time is distributed along the route.'
					: ' The time change includes any extra fatigue and stopped time per hour.'),
		),
		table(
			[
				'Plan',
				sport === 'running' ? 'Pace' : 'Average',
				'Moving',
				'Hourly stops',
				'Breaks',
				'Duration',
			],
			[
				[
					reference,
					speed(result.reference),
					duration(result.reference),
					duration(finish.elapsed - elapsed - result.reference - finish.stops),
					duration(finish.stops),
					duration(finish.elapsed - elapsed),
				],
				[
					'Saved surface',
					speed(result.moving),
					duration(result.moving),
					duration(finish.elapsed - result.moving - finish.stops),
					duration(finish.stops),
					duration(finish.elapsed),
				],
			],
		),
	);

	const checkpoints = rows.map(({ name, timing }) => {
		const change = elapsedDifference(timing.distance, timing.moving);
		const margin = timing.margin;
		return {
			name,
			km: km(timing.distance),
			change,
			elapsed: timing.elapsed,
			margin,
			baseline: margin == null ? null : margin + change,
		};
	});
	const points = table(
		[
			'Point',
			'km',
			'Duration',
			'Arrival change',
			'Margin · ' + reference.toLowerCase(),
			'Margin · saved',
		],
		checkpoints.map((p) => [
			p.name,
			p.km,
			duration(p.elapsed),
			delta(p.change),
			p.baseline == null ? '–' : delta(p.baseline),
			p.margin == null ? '–' : delta(p.margin),
		]),
	);
	let crossings = 0;
	checkpoints.forEach(({ baseline, margin }, i) => {
		if (baseline != null && margin != null && baseline < 0 !== margin < 0) {
			points.querySelector('tbody')!.rows[i].cells[5].className = 'changed';
			crossings++;
		}
	});
	host.append(
		el('h3', 'Arrival times and cut-offs'),
		points,
		el(
			'p',
			'A positive arrival change means a later arrival with the saved surface. A negative margin means the cut-off is missed.' +
				(crossings ? ' Highlighted margins cross the cut-off.' : ''),
			'note',
		),
	);

	const inspector = el('p');
	const plot = charts(
		data.map((s) => s.from / 1000),
		'km',
		[
			{
				title: 'Elevation · m',
				series: [{ label: '', values: data.map((s) => s.height) }],
			},
			speedPlot(sport === 'running', [
				{ label: 'Saved', values: data.map((s) => s.kmh) },
				{ label: ground, values: stretches.map((s) => s.referenceKmh) },
			]),
			{
				title: 'Arrival change · min',
				zero: true,
				series: [{ label: '', values: stretches.map((s) => s.elapsed / 60) }],
			},
		],
		index,
		(i) => {
			remember(i);
			const s = data[i];
			inspector.textContent =
				surfaceNames[s.surface] +
				' · ' +
				km(s.from) +
				'–' +
				km(s.to) +
				' km · ' +
				fmt(100 * s.slope, 1) +
				'% gradient · ' +
				delta(stretches[i].elapsed) +
				' at the end of the stretch';
		},
	);
	const highlight = (name: string, indices: number[]) =>
		action(name, () => {
			plot.mark(indices);
			plot.root.scrollIntoView({ block: 'center' });
		});
	host.append(
		el('h3', 'Surface along the route'),
		plot.root,
		inspector,
		el('h3', 'Where surface adds time'),
		facts({
			'Direct effect': delta(direct),
			'Additional fatigue': delta(result.fatigue),
			'Model moving time change': delta(direct + result.fatigue),
		}),
		el(
			'p',
			'The direct effect compares moving times with fatigue set to zero in both plans. Additional fatigue is the remaining difference when fatigue is restored. These model differences exclude stops and any entered average.',
		),
	);
	const mode = picker('Group by', {
		surface: 'Surface',
		gradient: 'Surface and gradient',
		sections: 'Ten costliest sections',
	});
	const tools = el('div', '', 'tools');
	tools.append(
		mode.field,
		action('Clear highlight', () => plot.mark([])),
		action('Export surface', () =>
			download(
				'surface',
				data.map((s, i) => ({
					from_m: s.from,
					to_m: s.to,
					surface: s.surface,
					gradient_pct: s.slope * 100,
					planned_s: s.planned_s,
					reference_kmh: stretches[i].referenceKmh,
					direct_s: stretches[i].direct,
					arrival_change_s: stretches[i].elapsed,
				})),
			),
		),
	);
	const details = el('div', '', 'analysis');
	function group() {
		plot.mark([]);
		if (mode.select.value === 'gradient') {
			details.replaceChildren(
				table(
					['Surface', 'Downhill · s/km', 'Level · s/km', 'Uphill · s/km'],
					bySurface.map((b) => [
						highlight(b.name, b.indices),
						...b.grades.map((g) =>
							g.distance ? fmt((1000 * g.direct) / g.distance) : '–',
						),
					]),
				),
				el(
					'p',
					'Direct time per kilometre. Level includes gradients from −1% up to but excluding 1%. A dash means no distance in that band.',
					'note',
				),
			);
		} else if (mode.select.value === 'sections') {
			details.replaceChildren(
				runs.length
					? table(
							[
								'Surface',
								'From · km',
								'To · km',
								'Distance · km',
								'Direct effect',
								's/km',
							],
							runs.map(({ start, end, direct }) => {
								const from = data[start].from,
									to = data[end].to;
								return [
									highlight(
										surfaceNames[data[start].surface],
										Array.from(
											{ length: end - start + 1 },
											(_, i) => start + i,
										),
									),
									km(from),
									km(to),
									km(to - from),
									extraTime(direct),
									fmt((direct * 1000) / (to - from)),
								];
							}),
						)
					: el('p', 'No section adds moving time.'),
				el(
					'p',
					'Each section is a continuous run of one surface class, ranked by direct time added.',
					'note',
				),
			);
		} else {
			details.replaceChildren(
				table(
					[
						'Surface',
						'km',
						'Distance share',
						'Moving',
						sport === 'running' ? 'Pace' : 'Average',
						'Direct effect',
						's/km',
						'Share of extra time',
					],
					bySurface.map((b) => [
						highlight(b.name, b.indices),
						km(b.distance),
						percent(b.distance / ride.totalDistance),
						duration(b.seconds),
						metric.speedText((b.distance * 3.6) / b.seconds, sport),
						extraTime(b.direct),
						fmt((b.direct * 1000) / b.distance),
						direct ? percent(b.direct / direct) : '–',
					]),
				),
				el(
					'p',
					'Moving times and averages follow the current plan. The last three columns use the direct effect only.',
					'note',
				),
			);
		}
	}
	mode.select.onchange = group;
	group();
	host.append(tools, details);
	if (result.bikes.length) {
		host.append(
			el('h3', 'Surface by bike'),
			table(
				['Bike', 'Asphalt only', 'Saved surface', 'Moving time change'],
				result.bikes.map((b) => [
					b.name,
					duration(b.plain),
					duration(b.saved),
					delta(b.saved - b.plain),
				]),
			),
			el(
				'p',
				'Each bike uses its own rolling resistance and drag area. Power, system weight and speed limits stay fixed. Moving times include fatigue and use the calculated average.',
				'note',
			),
		);
	}
}
