import { expect, test } from 'vitest';
import { exampleProfile } from '../../src/analysis/example-profile.ts';

test('preview heights follow distance along the track, excluding gaps between segments', () => {
	const point = (lon: number, ele: number) =>
		`<trkpt lat="0" lon="${lon}"><ele>${ele}</ele></trkpt>`;
	const xml = `<gpx><trk><trkseg>${point(0, 20)}${point(0.001, 40)}</trkseg><trkseg>${point(1, 40)}${point(1.003, 30)}</trkseg></trk></gpx>`;
	const preview = exampleProfile(xml);
	expect(preview.distance).toBe('445 m');
	expect(preview.points).toBe('0,60 125,4 125,4 500,32');
});

test('a level track has a horizontal profile', () => {
	const preview = exampleProfile(
		'<gpx><trk><trkseg><trkpt lat="0" lon="0"><ele>4</ele></trkpt><trkpt lat="0" lon="0.018"><ele>4</ele></trkpt></trkseg></trk></gpx>',
	);
	expect(preview.distance).toBe('2 km');
	expect(preview.points).toBe('0,32 500,32');
});
