/** The page keeps the file and settings. Only the visible analysis is built. */
import { footDefaults, onFoot } from '../../../Companion/src/lib/foot.ts';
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
	table,
	duration,
} from './display.ts';
import { grade, profile } from './model.ts';
import {
	movementThreshold,
	compareRecording,
	readActivity,
	type Sample,
} from './activity.ts';
import { showPhysics, showProfile } from './profile.ts';
import {
	comparison,
	sensitivity,
	constraints,
	type Scenario,
} from './scenarios.ts';

function validation(
	host: HTMLElement,
	scenario: Scenario,
	activity: { name: string; samples: Sample[] } | undefined,
	save: (a?: { name: string; samples: Sample[] }) => void,
) {
	const { ride, data } = scenario;
	const foot = onFoot(ride.settings?.sport);
	const running = ride.settings?.sport === 'running';
	const label = el('label', 'Recorded activity · GPX or FIT');
	const input = el('input');
	input.type = 'file';
	input.accept = '.gpx,.fit';
	label.append(input);
	const result = el('div', '', 'analysis');
	const status = el('p');
	status.setAttribute('role', 'status');
	host.append(
		el('h2', 'Recorded and expected movement'),
		el(
			'p',
			'Both files stay in this tab. Choose a timestamped recording of the same route, in the same direction. Changing the plan recalculates the comparison.',
		),
		label,
		status,
		result,
		el('h3', 'Matching the recorded positions'),
		el(
			'p',
			'GPS positions are projected onto the nearest track edge within 100 m. After a match the search allows 50 m back and 50 m plus 40 m/s of forward travel. Progress only moves forward within a continuous run. Crossings, repeated roads and GPS drift can give the wrong match.',
		),
		el(
			'p',
			'Intervals below ' +
				movementThreshold(ride) +
				' m/s count as stopped. Gaps over 120 s, segment breaks, unmatched intervals and speeds over 40 m/s are excluded. GPS drift can turn a stop into movement. A recording paused by the device can hide a stop. A time gap alone is insufficient to identify a break.',
		),
		el(
			'p',
			'Each moving interval is split in proportion to the distance covered on each stretch. Only that distance enters the comparison. Positive residuals mean the recording took longer.' +
				(foot
					? ''
					: ' Power is the time-weighted mean of available readings at interval ends. The model uses crank power before any manual speed correction. No power is inferred from GPS.'),
		),
	);
	function show(name: string, samples: Sample[]) {
		const { rows, planned, moving, stopped, excluded, skipped } =
			compareRecording(ride, data, samples);
		const byStart = new Map(rows.map((r) => [r.from, r]));
		const series = (key: keyof (typeof rows)[number]) =>
			data.map((s) => byStart.get(s.from)?.[key] ?? null);
		const hasPower = rows.some(
			(r) => 'measured_w' in r && r.measured_w != null,
		);
		const plots = [
			speedPlot(running, [
				{ label: 'Plan', values: series('model_kmh') },
				{ label: foot ? 'Recorded' : 'Ride', values: series('measured_kmh') },
			]),
			{
				title: 'Residual · s',
				zero: true,
				series: [{ label: 'Total', values: series('residual_s') }],
			},
		];
		if (hasPower)
			plots.push({
				title: 'Power · W',
				series: [
					{
						label: 'Plan',
						values: data.map((s) => {
							const row = byStart.get(s.from);
							return row && 'model_w' in row ? row.model_w : null;
						}),
					},
					{
						label: foot ? 'Recorded' : 'Ride',
						values: data.map((s) => {
							const row = byStart.get(s.from);
							return row && 'measured_w' in row ? row.measured_w : null;
						}),
					},
				],
			});
		const plot = charts(
			data.map((s) => s.from / 1000),
			'km',
			plots,
			data.findIndex((s) => byStart.has(s.from)),
			() => {},
		);
		function grouped(key: (r: (typeof rows)[number]) => string, title: string) {
			const totals = new Map<
				string,
				{ time: number; expected: number; distance: number }
			>();
			for (const r of rows) {
				const k = key(r),
					b = totals.get(k) ?? { time: 0, expected: 0, distance: 0 };
				b.time += r.measured_s;
				b.expected += r.model_s;
				b.distance += r.distance;
				totals.set(k, b);
			}
			return table(
				[title, 'km', 'Model', 'Recorded', 'Difference', 'Error · s/km'],
				Array.from(totals, ([k, b]) => [
					k,
					km(b.distance),
					duration(b.expected),
					duration(b.time),
					duration(b.time - b.expected, true),
					fmt(((b.time - b.expected) * 1000) / b.distance),
				]),
			);
		}
		status.textContent =
			name +
			' · ' +
			rows.length +
			' of ' +
			data.length +
			' stretches with movement · ' +
			skipped +
			' skipped samples' +
			(foot || hasPower ? '' : ' · No power readings');
		result.replaceChildren(
			facts({
				'Matched distance':
					km(rows.reduce((n, r) => n + r.distance, 0)) + ' km',
				[foot ? 'Model moving' : 'Model riding']: duration(planned),
				'Recorded moving': duration(moving),
				Difference: duration(moving - planned, true),
				'Stopped estimate': duration(stopped),
				Excluded: duration(excluded),
			}),
			plot.root,
			grouped((r) => grade(r.grade), 'Gradient'),
			grouped(
				(r) => String(r.model_hour),
				foot ? 'Model moving hour' : 'Model riding hour',
			),
			action('Export matched stretches', () => download('recording', rows)),
		);
	}
	if (activity) show(activity.name, activity.samples);
	let version = 0;
	input.onchange = async () => {
		const file = input.files?.[0];
		if (!file) return;
		const request = ++version;
		save();
		status.textContent = 'Reading activity…';
		result.replaceChildren();
		try {
			const samples = await readActivity(file);
			if (request !== version || !result.isConnected) return;
			show(file.name, samples);
			save({ name: file.name, samples });
		} catch {
			if (request === version)
				status.textContent =
					'No matching movement. Check the recording, GPS coordinates, timestamps and route direction.';
		}
		input.value = '';
	};
}

export function analysis(root: HTMLElement) {
	const get = (id: string) => root.querySelector<HTMLElement>('#' + id)!;
	const buttons = Array.from(
		root.querySelectorAll<HTMLButtonElement>('[data-view]'),
	);
	const host = get('analysis');
	let current = 'Breakdown',
		index = 0;
	// An imported route can have a sport even when it lacks a time estimate.
	let route: Ride | undefined;
	type Plan = { average?: number; rows: Row[]; estimated: boolean };
	let plan: (Plan & { ride: Ride }) | undefined;
	let data: Scenario | undefined,
		a: Scenario | undefined,
		activity: { name: string; samples: Sample[] } | undefined;
	function scenario() {
		return (data ??= { ...plan!, data: profile(plan!.ride, plan!.average) });
	}
	function render() {
		const available = !!plan;
		get('views').hidden = !available;
		get('physics-only').hidden = available;
		for (const button of buttons) {
			button.disabled =
				!plan?.estimated &&
				!['Physics', 'Breakdown', 'Forecast'].includes(button.dataset.view!);
			button.setAttribute(
				'aria-pressed',
				String(button.dataset.view === current),
			);
		}
		get('overview').hidden = current !== 'Breakdown';
		get('forecast').hidden = current !== 'Forecast';
		host.hidden = ['Breakdown', 'Forecast'].includes(current);
		host.replaceChildren();
		if (current === 'Physics') showPhysics(host, route?.settings);
		if (!available || host.hidden || current === 'Physics') return;
		const b = scenario();
		if (!b.data.length) {
			host.textContent =
				'This analysis needs a valid estimate with and without fatigue.';
			return;
		}
		if (current === 'Profile')
			showProfile(host, b.data, index, (i) => (index = i));
		if (current === 'Comparison')
			comparison(host, b, a, () => {
				a = b;
				render();
			});
		if (current === 'Sensitivity') sensitivity(host, b);
		if (current === 'Constraints') constraints(host, b);
		if (current === 'Validation')
			validation(host, b, activity, (v) => (activity = v));
	}
	for (const button of buttons)
		button.onclick = () => {
			current = button.dataset.view!;
			render();
		};
	get('physics-only').onclick = () => {
		current = 'Physics';
		render();
	};
	get('export').onclick = () => {
		if (!plan) return;
		if (plan.estimated) {
			const rows = scenario().data;
			if (rows.length) {
				const settings = plan.ride.settings!;
				download(
					'stretches',
					rows.map((s) => ({
						...s,
						...('sport' in s
							? {
									flat_speed_kmh:
										settings.flatSpeed ?? footDefaults(s.sport).flatSpeed,
									climb_rate_m_h:
										settings.climbRate ?? footDefaults(s.sport).climbRate,
									ascent_limited: s.capped < s.equilibrium,
									...(s.sport === 'running'
										? { pace_s_per_km: 3600 / s.kmh }
										: {}),
								}
							: {
									bike: settings.bike,
									mass_kg: settings.mass,
									power_w: settings.power,
								}),
						average_kmh: plan?.average ?? null,
						stopped_s: (s.moving_s * (settings.pauseMinutes ?? 0)) / 60,
					})),
				);
				return;
			}
		}
		download(
			'waypoints',
			plan.rows.map((r) => ({ name: r.name, ...r.timing })),
		);
	};
	function update(ride?: Ride, next?: Plan) {
		route = ride;
		if (!ride) {
			index = 0;
			current = 'Breakdown';
			a = undefined;
			activity = undefined;
		}
		plan = ride && next ? { ride, ...next } : undefined;
		data = undefined;
		if (
			!next?.estimated &&
			!['Breakdown', 'Forecast', 'Physics'].includes(current)
		)
			current = 'Breakdown';
		if (!next && current === 'Forecast') current = 'Breakdown';
		get('export').textContent = next?.estimated
			? 'Export stretches'
			: 'Export waypoints';
		render();
	}
	return update;
}
