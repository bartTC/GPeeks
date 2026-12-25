/// <reference types="vite/client" />
import { readFileSync } from 'node:fs';
import { basename, relative } from 'node:path';
import { exampleProfile } from './example-profile.ts';

// Keep even small examples as separate assets. Only opening a route fetches its GPX.
const files = import.meta.glob<string>(
	[
		'../assets/msr.gpx',
		'../../../Fixtures/surface/{mountains-cycling,mountains-running,mountains-cycling-plain,hiking,running}.gpx',
		'../../../Fixtures/waypoints/cutoffs-and-stops.gpx',
		'../../../Fixtures/timing/{hiking-grades,hiking-fatigue,hiking-midnight,running-grades,running-midnight}.gpx',
	],
	{ query: '?url&no-inline', eager: true, import: 'default' },
);

export const guideGroups = [
	{
		title: 'Duration',
		topics: [
			['stops', 'Stops and breaks'],
			['average', 'Moving average'],
			['surface', 'Surface and timing'],
		],
	},
	{
		title: 'Fatigue',
		topics: [
			['power', 'Cycling power'],
			['foot', 'Hiking and running'],
			['floor', 'The 60% floor'],
			['loss', 'Growing time loss'],
		],
	},
	{
		title: 'Speed offset',
		topics: [
			['offset', 'Correcting the speed'],
			['uphill', 'Uphill corrections'],
		],
	},
] as const;

interface RouteExample {
	file: string;
	title: string;
	sport: 'Cycling' | 'Running' | 'Hiking';
	view: 'Breakdown' | 'Surface' | 'Profile' | 'Comparison';
	topic: (typeof guideGroups)[number]['topics'][number][0];
	description: string;
	hint: string;
}

// Each example opens the analysis that illustrates its question.
const examples: RouteExample[] = [
	{
		file: '../Fixtures/surface/mountains-cycling.gpx',
		title: 'Mountain course',
		sport: 'Cycling',
		view: 'Surface',
		topic: 'surface',
		description: '4,320 m of climbing, five stops and six surface classes.',
		hint: 'Compare the margins at Station 1. The rider arrives 44 seconds early on asphalt and 1 minute 26 seconds late with the saved surfaces.',
	},
	{
		file: 'src/assets/msr.gpx',
		title: 'MSR 2027',
		sport: 'Cycling',
		view: 'Profile',
		topic: 'power',
		description:
			'The Companion demo route with a 2% power loss per riding hour.',
		hint: 'Compare the plan and the fresh rider near the finish. Group the profile by riding hour to see when the gap grows.',
	},
	{
		file: '../Fixtures/waypoints/cutoffs-and-stops.gpx',
		title: 'Cut-offs and an overnight stop',
		sport: 'Cycling',
		view: 'Breakdown',
		topic: 'stops',
		description:
			'A lunch break and an eight-hour hotel stop on a two-day ride.',
		hint: 'Switch to “For each leg”. The eight hours at the hotel count towards the next leg.',
	},
	{
		file: '../Fixtures/timing/hiking-grades.gpx',
		title: 'Steep climbs on foot',
		sport: 'Hiking',
		view: 'Profile',
		topic: 'foot',
		description:
			'A level start followed by two descents, two climbs and a steep descent.',
		hint: 'Inspect the climb from km 3 to km 4. At 300 m/h, the 200 m ascent takes about 40 minutes.',
	},
	{
		file: '../Fixtures/timing/running-midnight.gpx',
		title: 'Running past midnight',
		sport: 'Running',
		view: 'Breakdown',
		topic: 'stops',
		description: 'A late start, two stops and cut-offs in two time zones.',
		hint: 'Check the day change and the margin at km 2. Only the first stop affects the arrival there.',
	},
	{
		file: '../Fixtures/surface/hiking.gpx',
		title: 'Six surfaces on foot',
		sport: 'Hiking',
		view: 'Surface',
		topic: 'surface',
		description: 'Six equal stretches on a flat trail at 4.5 km/h.',
		hint: 'Compare gravel and dirt. Together they add about 13 seconds of moving time.',
	},
	{
		file: '../Fixtures/surface/running.gpx',
		title: 'Pace on mixed ground',
		sport: 'Running',
		view: 'Surface',
		topic: 'surface',
		description: 'A short level run at a flat pace of 6:00 min/km.',
		hint: 'Compare the time lost on dirt and gravel. Each covers 100 m, so the times are directly comparable.',
	},
	{
		file: '../Fixtures/timing/hiking-fatigue.gpx',
		title: 'Fatigue on a long ascent',
		sport: 'Hiking',
		view: 'Profile',
		topic: 'floor',
		description: 'Ten flat kilometres, a 1,000 m climb and a flat finish.',
		hint: 'Follow the remaining flat speed. The unusually high fatigue setting makes the 60% lower limit easy to spot.',
	},
	{
		file: '../Fixtures/surface/mountains-running.gpx',
		title: 'Mountain ultra',
		sport: 'Running',
		view: 'Surface',
		topic: 'surface',
		description: 'An evening start and five stops on a long mountain run.',
		hint: 'Group by surface and gradient. Look for climbs where the ascent limit reduces the effect of rough ground.',
	},
	{
		file: '../Fixtures/timing/running-grades.gpx',
		title: 'Pace on descents',
		sport: 'Running',
		view: 'Profile',
		topic: 'foot',
		description:
			'A level start followed by descents and climbs of different steepness.',
		hint: 'Compare the first two descents. The steeper descent is slower in the running model.',
	},
	{
		file: '../Fixtures/surface/mountains-cycling-plain.gpx',
		title: 'Adjusting a long ride',
		sport: 'Cycling',
		view: 'Comparison',
		topic: 'offset',
		description: 'The mountain course without saved surface data.',
		hint: 'Keep the plan as A, then change the average power. Compare the time difference at each station.',
	},
	{
		file: '../Fixtures/timing/hiking-midnight.gpx',
		title: 'A late walk',
		sport: 'Hiking',
		view: 'Breakdown',
		topic: 'stops',
		description:
			'A flat walk across midnight with a start at 23:40 and two planned stops.',
		hint: 'Compare the first two margins. The 15-minute stop at km 1 uses half of the 30 minutes available to reach km 2.',
	},
];

export const routes = examples.map((example) => {
	const file = basename(example.file);
	const url = files[relative('src/analysis', example.file)];
	if (!url) throw new Error('Missing example ' + file);
	return {
		...example,
		file,
		url,
		...exampleProfile(readFileSync(example.file, 'utf8')),
	};
});
