/** The replay page owns both files. Companion owns the clock and route progress. */
import { replayMap } from './replay-map.ts';
import { readGPX, GPXCompatibilityError } from '../../Companion/src/lib/gpx.ts';
import { offsetMinutes } from '../../Companion/src/lib/time.ts';
import type { Ride } from '../../Companion/src/lib/types.ts';
import type {
	RecordedFix,
	ReplayState,
	ReplayCommand,
} from '../../Companion/src/simulator/recording.ts';
import { readActivity } from './analysis/activity.ts';
import { duration, recording, profile } from './replay-data.ts';

const element = (id: string) => document.getElementById(id)!;
const write = (id: string, value?: string) => {
	element(id).textContent = value ?? '–';
};
const controls = document.querySelector<HTMLFieldSetElement>('#controls')!;
const play = document.querySelector<HTMLButtonElement>('#play')!;
const slider = document.querySelector<HTMLInputElement>('#seek')!;
const canvas = document.querySelector<HTMLCanvasElement>('#plot canvas')!;
const phoneTime = document.querySelector<HTMLTimeElement>('.phone time')!;
const date = document.querySelector<HTMLElement>('.phone [data-date]')!;
const error = document.querySelector<HTMLElement>('#files [role=alert]')!;
const steps = document.querySelectorAll<HTMLButtonElement>('[data-step]');
let frame = document.querySelector<HTMLIFrameElement>('iframe[data-replay]')!;
let route: Ride | undefined;
let fixes: RecordedFix[] = [];
let span = 0;
let dragging = false;

const decimal = new Intl.NumberFormat(undefined, {
	minimumFractionDigits: 1,
	maximumFractionDigits: 1,
});
const day = new Intl.DateTimeFormat('en-GB', {
	timeZone: 'UTC',
	day: 'numeric',
	month: 'short',
});
const km = (m: number) => decimal.format(m / 1000) + ' km';
const map = replayMap();
function wall(seconds: number) {
	const start = route?.settings?.start;
	const offset = start
		? offsetMinutes(start)
		: -new Date(seconds * 1000).getTimezoneOffset();
	return new Date((seconds + offset * 60) * 1000);
}
function stamp(seconds: number) {
	return wall(seconds).toISOString().slice(11, 19);
}

function draw() {
	if (!fixes.length) return;
	const width = canvas.clientWidth;
	if (!width) return;
	const bins = profile(fixes, width);
	const ceiling = Math.max(
		10,
		Math.ceil(bins.reduce<number>((max, n) => Math.max(max, n ?? 0), 0) / 10) *
			10,
	);
	const scale = devicePixelRatio;
	canvas.width = width * scale;
	canvas.height = canvas.clientHeight * scale;
	const ctx = canvas.getContext('2d')!;
	ctx.scale(scale, scale);
	const style = getComputedStyle(canvas);
	const height = canvas.clientHeight;
	const y = (n: number) => height - ((height - 8) * n) / ceiling;
	ctx.fillStyle = style.getPropertyValue('--color-line');
	bins.forEach((v, x) => {
		if (v != null) ctx.fillRect(x, y(v), 1, Math.max(1, height - y(v)));
	});
	ctx.strokeStyle = style.getPropertyValue('--color-muted');
	ctx.beginPath();
	bins.forEach((v, x) => {
		if (v == null) return;
		if (bins[x - 1] == null) ctx.moveTo(x, y(v));
		ctx.lineTo(x + 1, y(v));
	});
	ctx.stroke();
	ctx.font = '12px system-ui';
	for (const n of [ceiling, ceiling / 2]) {
		ctx.fillStyle = 'white';
		ctx.fillRect(0, y(n) - 7, ctx.measureText(String(n)).width + 3, 14);
		ctx.fillStyle = style.getPropertyValue('--color-text');
		ctx.fillText(String(n), 0, y(n) + 4);
	}
	const count = width < 420 ? 2 : 4;
	const ticks = element('ticks');
	ticks.replaceChildren();
	for (let i = 0; i <= count; i++) {
		const node = document.createElement('span');
		node.textContent = stamp(fixes[0].time + (i * span) / count).slice(
			0,
			span < 300 ? 8 : 5,
		);
		ticks.append(node);
	}
}
new ResizeObserver(draw).observe(canvas);

function cursor(seconds: number) {
	const time = stamp(fixes[0].time + seconds);
	write('elapsed', duration(seconds));
	write('clock', time);
	element('plot').style.setProperty('--position', (seconds / span) * 100 + '%');
	element('plot-label').toggleAttribute('data-right', seconds / span < 0.4);
	slider.value = String(Math.floor(seconds));
	slider.setAttribute(
		'aria-valuetext',
		duration(seconds) + ' elapsed, ' + time,
	);
}

const labels: Record<string, string> = {
	'on-track': 'On track',
	'off-track': 'Off track',
	finished: 'Finished',
	ambiguous: 'Ambiguous',
	inaccurate: 'Low accuracy',
	stale: 'Outdated location',
	waiting: 'Waiting for GPS',
	unavailable: 'Location unavailable',
};
function render(state: ReplayState) {
	const { index, elapsed, status, distance, offset, target, arrival } = state;
	controls.disabled = false;
	element('waiting').hidden = true;
	frame.hidden = false;
	play.disabled = elapsed >= span;
	if (play.hasAttribute('data-playing') !== state.playing) {
		play.toggleAttribute('data-playing', state.playing);
		write('play-label', state.playing ? 'Pause' : 'Play');
	}
	for (const button of steps)
		button.disabled =
			Number(button.dataset.step) < 0 ? elapsed <= 0 : elapsed >= span;
	if (!dragging) cursor(elapsed);
	const now = wall(fixes[0].time + elapsed);
	phoneTime.dateTime = now.toISOString().slice(0, 19);
	phoneTime.textContent = phoneTime.dateTime.slice(11, 16);
	date.textContent = day.format(now);
	const fix = fixes[index];
	const coordinate = (n: number, positive: string, negative: string) =>
		Math.abs(n).toFixed(5) + '° ' + (n < 0 ? negative : positive);
	write(
		'fix',
		(index + 1).toLocaleString() + ' / ' + fixes.length.toLocaleString(),
	);
	write(
		'coordinates',
		coordinate(fix.lat, 'N', 'S') + '  ' + coordinate(fix.lon, 'E', 'W'),
	);
	write('distance', km(fix.distance));
	write(
		'speed',
		fix.speed == null ? undefined : decimal.format(fix.speed * 3.6) + ' km/h',
	);
	write('power', fix.watts == null ? undefined : fix.watts + ' W');
	write('match', labels[status] ?? status);
	element('match').toggleAttribute('data-on', status === 'on-track');
	write('progress', distance == null ? undefined : km(distance));
	write(
		'offset',
		offset == null ? undefined : Math.round(offset).toLocaleString() + ' m',
	);
	write('target', status === 'finished' ? undefined : target);
	write('arrival', status === 'finished' ? undefined : arrival);
	write('map-fit', km(fix.distance));
	write('map-match', labels[status] ?? status);
	write('map-progress', distance == null ? undefined : km(distance));
	write(
		'map-offset',
		offset != null && ['on-track', 'off-track', 'finished'].includes(status)
			? Math.round(offset).toLocaleString() + ' m'
			: undefined,
	);
	map.update(index);
}

function send(message: ReplayCommand) {
	frame.contentWindow?.postMessage(message, location.origin);
}
window.addEventListener(
	'message',
	(event: MessageEvent<ReplayState | { type: 'replay-ready' }>) => {
		if (
			event.source !== frame.contentWindow ||
			event.origin !== location.origin ||
			!route ||
			!fixes.length
		)
			return;
		if (event.data?.type === 'replay-ready')
			send({ type: 'recording', route, fixes });
		else if (event.data?.type === 'replay-state') render(event.data);
	},
);

// A fresh document clears all visits, edits, open sheets and scheduled ticks.
// Messages queued by a replaced frame cannot overwrite the new state.
function reset() {
	if (fixes.length) {
		const start = wall(fixes[0].time);
		write(
			'fit-detail',
			'Recorded ride · ' +
				day.format(start) +
				' ' +
				start.getUTCFullYear() +
				', ' +
				stamp(fixes[0].time).slice(0, 5),
		);
	}
	if (!route || !fixes.length) {
		write(
			'hint',
			route
				? 'Open a FIT recording to replay this route.'
				: 'Open the planned GPX route to start the replay.',
		);
		return;
	}
	controls.disabled = true;
	map.reset(route, fixes);
	write('map-route', km(route.totalDistance));
	dragging = false;
	document.querySelector<HTMLInputElement>('[name=rate][value="60"]')!.checked =
		true;
	element('waiting').hidden = false;
	write('hint', 'Loading Companion…');
	for (const dd of document.querySelectorAll('#replay dd'))
		dd.textContent = '–';
	element('match').removeAttribute('data-on');
	const next = frame.cloneNode(false) as HTMLIFrameElement;
	next.hidden = true;
	next.src = frame.dataset.url!;
	frame.replaceWith(next);
	frame = next;
	element('notes').hidden = false;
	element('clock').hidden = element('cursor').hidden = false;
	slider.max = String(span);
	cursor(0);
	draw();
}

const files = element('files');
const pickers = document.querySelectorAll<HTMLButtonElement>('[data-file]');

async function readRecording(file: File) {
	if (!/\.fit$/i.test(file.name)) throw Error('Choose a FIT recording.');
	const samples = await readActivity(file).catch(() => {
		throw Error('Could not read the FIT file.');
	});
	return recording(samples);
}

async function readRoute(file: File) {
	const parsed = await readGPX(file).catch((reason) => {
		if (reason instanceof GPXCompatibilityError) throw reason;
		throw Error('Could not read the GPX file.');
	});
	if (!parsed?.hasLine) throw Error('Choose a GPX file with a track or route.');
	return parsed;
}

// Validate the whole selection before changing either file or restarting
// the simulator. Keep sequential selections in order even for a slow read.
let pending = Promise.resolve();
function open(fit?: File, gpx?: File) {
	pending = pending.then(async () => {
		error.textContent = '';
		files.setAttribute('aria-busy', 'true');
		for (const picker of pickers) picker.disabled = true;
		try {
			if (!fit && !gpx)
				throw Error('Drop exactly one FIT file and one GPX file together.');
			const [nextFixes, nextRoute] = await Promise.all([
				fit && readRecording(fit),
				gpx && readRoute(gpx),
			]);
			if (fit && nextFixes) {
				fixes = nextFixes;
				span = fixes.at(-1)!.time - fixes[0].time;
				write('fit-name', fit.name);
				write('duration', duration(span));
				write('fit-total', km(fixes.at(-1)!.distance));
				write(
					'fit-count',
					fixes.length.toLocaleString() + ' GPS fixes · ' + duration(span),
				);
			}
			if (nextRoute) {
				route = nextRoute;
				write('gpx-name', route.filename);
				write('gpx-detail', 'Planned route · ' + route.name);
				write('gpx-total', km(route.totalDistance));
				const waypoints = route.waypoints.filter((w) => !w.hidden).length;
				write(
					'gpx-count',
					route.points.length.toLocaleString() +
						' points · ' +
						waypoints +
						(waypoints === 1 ? ' waypoint' : ' waypoints'),
				);
			}
			reset();
		} catch (reason) {
			error.textContent =
				reason instanceof Error ? reason.message : 'Could not open the files.';
		} finally {
			files.removeAttribute('aria-busy');
			for (const picker of pickers) picker.disabled = false;
		}
	});
}
for (const button of pickers) {
	const input = element(button.dataset.file!) as HTMLInputElement;
	button.onclick = () => input.click();
	input.onchange = () => {
		const file = input.files?.[0];
		input.value = '';
		if (file)
			open(
				input.id === 'fit' ? file : undefined,
				input.id === 'gpx' ? file : undefined,
			);
	};
	button.disabled = false;
}

// Drag events also fire when crossing a child of the drop area.
let depth = 0;
files.ondragenter = (e) => {
	if (!e.dataTransfer?.types.includes('Files')) return;
	e.preventDefault();
	depth++;
	files.toggleAttribute('data-drag', true);
};
files.ondragover = (e) => {
	if (!e.dataTransfer?.types.includes('Files')) return;
	e.preventDefault();
	e.dataTransfer.dropEffect = 'copy';
};
files.ondragleave = () => {
	depth = Math.max(0, depth - 1);
	if (!depth) files.removeAttribute('data-drag');
};
files.ondrop = (e) => {
	e.preventDefault();
	depth = 0;
	files.removeAttribute('data-drag');
	const selected = Array.from(e.dataTransfer?.files ?? []);
	const fit = selected.find((f) => /\.fit$/i.test(f.name));
	const gpx = selected.find((f) => /\.gpx$/i.test(f.name));
	if (selected.length === 2 && fit && gpx) open(fit, gpx);
	else open();
};
play.onclick = () => send({ type: 'toggle-playback' });
element('reset').onclick = reset;
for (const button of steps)
	button.onclick = () =>
		send({
			type: 'seek',
			seconds: slider.valueAsNumber + Number(button.dataset.step),
		});
for (const radio of document.querySelectorAll<HTMLInputElement>('[name=rate]'))
	radio.onchange = () => send({ type: 'rate', rate: Number(radio.value) });
slider.onpointerdown = () => {
	dragging = true;
};
slider.oninput = () => {
	cursor(slider.valueAsNumber);
	if (!dragging) send({ type: 'seek', seconds: slider.valueAsNumber });
};
function release() {
	if (!dragging) return;
	dragging = false;
	send({ type: 'seek', seconds: slider.valueAsNumber });
}
window.addEventListener('pointerup', release);
window.addEventListener('pointercancel', release);
