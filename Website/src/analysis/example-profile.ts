import { load } from 'cheerio';
import { measureTrack } from '../../../Companion/src/lib/track.ts';

// Build-time thumbnails for the example tracks. The full analysis still reads
// the original GPX with Companion, just like a file chosen on the page.
export function exampleProfile(xml: string) {
	const $ = load(xml, { xml: true });
	const segments = $('trkseg')
		.toArray()
		.map((segment) =>
			$(segment)
				.children('trkpt')
				.toArray()
				.map((node) => ({
					lat: Number($(node).attr('lat')),
					lon: Number($(node).attr('lon')),
					elevation: Number($(node).children('ele').text() || NaN),
					distance: 0,
				})),
		);
	const { points, totalDistance, minElevation, maxElevation } = measureTrack(
		segments,
		[],
		0,
	);
	if (
		!(totalDistance > 0) ||
		minElevation == null ||
		maxElevation == null ||
		points.some((p) => !Number.isFinite(p.elevation))
	)
		throw new Error('Example routes need a track with elevations.');
	const range = maxElevation - minElevation;
	const outline = points.map(({ distance, elevation }) => {
		const x = Math.round((500 * distance) / totalDistance);
		const y = range
			? Math.round(4 + (56 * (maxElevation - elevation!)) / range)
			: 32;
		return x + ',' + y;
	});
	return {
		distance:
			totalDistance < 1000
				? Math.round(totalDistance) + ' m'
				: Number((totalDistance / 1000).toFixed(1)) + ' km',
		points: outline.join(' '),
	};
}
