/** Normalise FIT records without snapping them to the planned route. */
import { distanceBetween } from '../../Companion/src/lib/track.ts';
import type { RecordedFix } from '../../Companion/src/simulator/recording.ts';
import type { Sample } from './analysis/activity.ts';

function bearing(previous: Sample, current: Sample) {
	const longitude = ((current.lon - previous.lon + 540) % 360) - 180;
	const east = longitude * Math.cos((current.lat * Math.PI) / 180);
	const north = current.lat - previous.lat;
	return ((Math.atan2(east, north) * 180) / Math.PI + 360) % 360;
}

export function recording(samples: Sample[]) {
	const fixes: RecordedFix[] = [];
	for (const sample of samples) {
		const { time, lat, lon, accuracy, watts } = sample;
		if (
			!Number.isFinite(time) ||
			!(Math.abs(lat) <= 90) ||
			!(Math.abs(lon) <= 180)
		)
			continue;
		const previous = fixes.at(-1);
		const seconds = previous ? time - previous.time : 0;
		if (seconds < 0) throw Error('FIT timestamps run backwards.');
		const metres = previous ? distanceBetween(previous, sample) : 0;
		const distance = sample.distance ?? (previous?.distance ?? 0) + metres;
		// Estimate motion only between recent fixes. A long silence is not a stop.
		const recent = previous && seconds > 0 && seconds <= 30;
		const speed = sample.speed ?? (recent ? metres / seconds : undefined);
		const heading =
			recent && metres > 0 ? bearing(previous, sample) : undefined;
		fixes.push({
			time,
			lat,
			lon,
			speed,
			heading,
			distance,
			watts,
			accuracy: accuracy && accuracy > 0 ? accuracy : undefined,
		});
	}
	if (!fixes.length || fixes[0].time === fixes.at(-1)!.time)
		throw Error(
			'Choose a FIT recording with GPS positions at two or more different times.',
		);
	return fixes;
}

/** Elapsed time keeps counting hours past midnight. */
export function duration(seconds: number) {
	const whole = Math.floor(seconds);
	return [Math.floor(whole / 3600), Math.floor(whole / 60) % 60, whole % 60]
		.map((n) => String(n).padStart(2, '0'))
		.join(':');
}

/** Average km/h per horizontal pixel. Leave gaps in the recording blank. */
export function profile(fixes: RecordedFix[], width: number) {
	const first = fixes[0].time;
	const span = fixes.at(-1)!.time - first;
	const bins = new Array<number | undefined>(width);
	const counts = new Uint32Array(width);
	for (const { time, speed } of fixes) {
		if (speed == null) continue;
		const x = Math.min(width - 1, Math.floor(((time - first) / span) * width));
		const mean = bins[x] ?? 0;
		bins[x] = mean + (speed * 3.6 - mean) / ++counts[x];
	}
	return bins;
}
