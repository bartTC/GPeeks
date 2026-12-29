import type { Frame, TwoViewFrame } from './components/PictureSteps.astro';
import waypoints from '../../Screenshots/en/waypoints.png';
import generic from '../../Screenshots/en/export-generic.png';
import karoo from '../../Screenshots/en/export-karoo.png';
import edge from '../../Screenshots/en/export-edge.png';
import companion from '../../Screenshots/en/export-companion.png';
import cutOffs from '../../Screenshots/en/cut-offs.png';
import noStop from '../../Screenshots/en/no-stop.png';
import stop from '../../Screenshots/en/stop.png';
import profile0800 from '../../Screenshots/en/rogen/profile-0800.png';
import profile0600 from '../../Screenshots/en/rogen/profile-0600.png';
import profile0330 from '../../Screenshots/en/rogen/profile-0330.png';
import stages0800 from '../../Screenshots/en/rogen/stages-0800.png';
import stages0600 from '../../Screenshots/en/rogen/stages-0600.png';
import stages0330 from '../../Screenshots/en/rogen/stages-0330.png';
import route from '../../Screenshots/en/water-route.png';
import search from '../../Screenshots/en/water-search.png';
import filter from '../../Screenshots/en/water-filter.png';
import water from '../../Screenshots/en/water-stops.png';
import appleMaps from '../../Screenshots/en/mountain-quest/apple-maps.png';
import satellite from '../../Screenshots/en/mountain-quest/satellite.png';
import openStreetMap from '../../Screenshots/en/mountain-quest/openstreetmap.png';
import cyclOSM from '../../Screenshots/en/mountain-quest/cyclosm.png';
import profile from '../../Screenshots/en/elevation.png';
import climbs from '../../Screenshots/en/mountain-quest/climbs.png';
import surface from '../../Screenshots/en/mountain-quest/surface.png';
import gradient from '../../Screenshots/en/alps/gradient.png';
import average from '../../Screenshots/en/alps/average.png';
import section from '../../Screenshots/en/section.png';
import quickLook from '../../Screenshots/en/quicklook.png';
import cycling from '../../Screenshots/en/sport-cycling.png';
import hiking from '../../Screenshots/en/sport-hiking.png';
import running from '../../Screenshots/en/sport-running.png';

const karooExport = {
	image: karoo,
	label: 'Karoo',
	alt: 'Hammerhead Karoo export with “by Sat 09:00” after Neustrelitz and “Stop 30 min” after Röbel.',
	text: 'Open a pin on the Karoo map to see a cut-off or a planned stop, such as the 30-minute break in Röbel.',
} satisfies Frame;

export const deviceExports: Frame[] = [
	{
		image: generic,
		label: 'Generic',
		alt: 'Generic GPX export with five waypoints. Neustrelitz and Alt Schönau are checkpoints, both written as Control.',
		text: 'The generic GPX keeps the original names. Both checkpoints use the type “Control”.',
	},
	karooExport,
	{
		image: edge,
		label: 'Garmin',
		alt: 'Garmin Edge export with the GPX and FIT files ready to save.',
		text: 'Garmin Connect supports cut-offs natively but limits waypoint names to 15 characters.',
	},
	{
		image: companion,
		label: 'Companion',
		alt: 'Companion timeline beside the five stops in the Generic export.',
		text: 'The preview shows how the route will look in Companion.',
	},
];

export const pictures = {
	waypoints: {
		image: waypoints,
		label: 'Waypoints',
		alt: 'The first three rest stops on the MSR map and all seven in the waypoint list and above the elevation profile.',
		text: 'The orange markers show the seven food stops on the MSR route. GPeeks saves each stop as a waypoint in the GPX file.',
	} satisfies Frame,
	deviceExport: {
		...karooExport,
		label: 'Export for Device',
		text: 'The Karoo profile shows what each of the five stops will look like on the device, including the 30-minute break in Röbel.',
	},
	cutOffs: {
		image: cutOffs,
		alt: 'The waypoint list shows seven minutes left at Nossentiner Hütte and a missed cut-off at Alt Schönau.',
	},
};

export const stops: Frame[] = [
	{
		image: noStop,
		alt: 'The stages without a stop in Röbel, finishing at 21:18.',
		label: 'No stop',
	},
	{
		image: stop,
		alt: 'A one-hour stop in Röbel moves the finish to 22:18, after sunset.',
		label: '1 h stop',
	},
];

export const daylight: TwoViewFrame[] = [
	{
		label: '08:00',
		image: profile0800,
		alt: 'The dark blue night band on the profile begins before the tent marker and covers the rest of the hike.',
		alternate: {
			image: stages0800,
			alt: 'The stage list shows sunset before the campground and the entire last stage in darkness.',
		},
		text: 'Start at 08:00 and you’ll reach the campground around 20:15, well after dark. Keep going and you’ll finish around 23:00.',
	},
	{
		label: '06:00',
		image: profile0600,
		alt: 'The tent marker on the profile now sits just before the twilight band.',
		alternate: {
			image: stages0600,
			alt: 'The sunset line in the stage list now falls between the campground and the finish.',
		},
		text: 'Leave two hours earlier and you’ll reach the campground around 18:15. That gives you about 30 minutes to pitch your tent before sunset.',
	},
	{
		label: '03:30',
		image: profile0330,
		alt: 'The night and dawn bands now cover the start of the hike. The rest of the profile is in daylight.',
		alternate: {
			image: stages0330,
			alt: 'The stage list shows about an hour and a half of walking in darkness. The sun rises before the first hut.',
		},
		text: 'Set off at 03:30, well before sunrise. You’ll finish the whole loop around 18:30, about 15 minutes before sunset.',
	},
];

export const supply: Frame[] = [
	{
		image: route,
		label: 'Route',
		alt: 'The route across northern Iceland before adding water stops.',
		text: 'The route has no water stops yet.',
	},
	{
		image: search,
		label: 'Water',
		alt: 'Suggested water points within 500 metres of the route.',
		text: 'The map shows water points within 500 m of the track, measured in a straight line.',
	},
	{
		image: filter,
		label: 'Filter',
		alt: 'The 300 m search finds 10 water points, with the longest gap from km 417 to km 990.',
		text: 'At 300 m, the longest gap runs from km 417 to km 990.',
	},
	{
		image: water,
		label: 'Add',
		alt: 'Two water waypoints on the Ring Road.',
		text: 'With suggestions hidden, the two saved water stops remain on the map.',
	},
];

export const analysis = [
	{
		id: 'map',
		title: 'Choose your map',
		frames: [
			{
				image: appleMaps,
				label: 'Apple Maps',
				alt: 'The Mountain Quest route and kilometre markers around Amarante on Apple Maps.',
			},
			{
				image: satellite,
				label: 'Satellite',
				alt: 'Satellite imagery shows the route through the forests east of Amarante.',
			},
			{
				image: openStreetMap,
				label: 'OpenStreetMap',
				alt: 'OpenStreetMap shows the roads and villages along the Mountain Quest route.',
			},
			{
				image: cyclOSM,
				label: 'CyclOSM',
				alt: 'CyclOSM shows the hills and cycle routes around Amarante.',
			},
		] satisfies Frame[],
		text: 'Choose standard, satellite or hybrid view in Apple Maps, or switch to OpenStreetMap or CyclOSM. Add kilometre or mile markers to judge distances.',
	},
	{
		id: 'profile',
		title: 'Read the elevation profile',
		image: profile,
		alt: 'The MSR elevation profile with estimated speed in red above the hills in blue.',
		text: 'Follow a point from the profile to the map. Switch the axis from distance to elapsed time or clock time, and turn on the speed line to see where you’ll slow down.',
	},
	{
		id: 'climbs',
		title: 'Pick out the climbs',
		image: climbs,
		alt: 'Climbs 5 to 8 share the same numbers on the Mountain Quest map, elevation profile and Grades list. Climb 8 gains 631 m over 6.7 km.',
		text: 'Set how much height and gradient count as a climb or descent. See its length, the steepest 200 m and, for cycling, its category. Repeated climbs share a label on the map.',
	},
	{
		id: 'surface',
		title: 'Check the ground underfoot',
		image: surface,
		alt: 'The Mountain Quest route coloured by surface. Asphalt and gravel each account for 41% of the route.',
		text: 'See how much of a section is asphalt, gravel, dirt or cobbles. GPeeks estimates the surface from OpenStreetMap data on your Mac and factors it into the time estimate.',
	},
	{
		id: 'gradient',
		title: 'Find the steepest stretches',
		frames: [
			{
				image: gradient,
				label: 'Gradient',
				alt: 'Bands of colour on the Alpine route and profile show how the gradient changes within each climb.',
			},
			{
				image: average,
				label: 'Average',
				alt: 'Each climb has a single colour for its average gradient. The two longest climbs appear in yellow.',
			},
		] satisfies Frame[],
		text: 'Colour the track by the gradient at each point to find a steep ramp. Switch to the average to compare whole climbs at a glance.',
	},
	{
		id: 'section',
		title: 'Measure any section',
		image: section,
		alt: 'A 44 km section selected from kilometre 78 to 122 with its own profile and figures.',
		text: 'Drag across the profile to zoom both views. The figures now cover just that section, including distance, climbing, time in motion and the time you’ll get there.',
	},
	{
		id: 'quicklook',
		title: 'Quick Look in Finder',
		image: quickLook,
		alt: 'A red line traces Iceland’s Ring Road past six numbered checkpoints, shops and places to eat.',
		text: 'Select a GPX file in Finder and press the space bar. Quick Look shows the route and its waypoints on Apple Maps without opening GPeeks.',
	},
];

export const sports: Frame[] = [
	{
		image: cycling,
		label: 'Cycling',
		alt: 'The MSR route with the cycling settings and estimated speed line.',
		text: 'At 150 W and 90 kg including bike and luggage, this road bike plan gives 11 h 17 min of riding.',
	},
	{
		image: hiking,
		label: 'Hiking',
		alt: 'The Zugspitze hike with a walking speed of 4 km/h and a climbing limit of 300 metres per hour.',
		text: 'At 4 km/h on the flat and up to 300 m of ascent per hour, the hike takes 10 h 21 min in motion.',
	},
	{
		image: running,
		label: 'Running',
		alt: 'The same ascent with a 6 minute pace per kilometre and up to 600 metres of ascent per hour.',
		text: 'At 6 min/km on the flat and up to 600 m of ascent per hour, the same route takes 4 h 50 min in motion.',
	},
];

const base = import.meta.env.BASE_URL.replace(/\/$/, '');
export const fileFeatures = [
	{
		id: 'replace-track',
		label: 'Replace the track',
		text: 'If an organiser sends a revised GPX, keep the stops, deadlines, notes and pace you’ve already set. GPeeks checks the waypoints against the new track so you can review any that now lie off the route.',
	},
	{
		id: 'reverse',
		label: 'Go the other way',
		text: 'Reverse the track to see the climbs from the other side. The waypoints fall into their new order, and GPeeks recalculates the times for that direction.',
	},
	{
		id: 'heights',
		label: 'Fill in missing heights',
		text: 'Load terrain elevations for a track without heights, or replace unreliable data. Check bridges and tunnels, where the terrain can differ from the road.',
		link: {
			href: `${base}/docs/elevation-data/`,
			label: 'How elevation data works',
		},
	},
	{
		id: 'cue-sheet',
		label: 'Take the plan on your phone',
		text: 'Copy the route plan, share it, save it as Markdown or send it straight to Apple Notes. It includes your notes, stage distances, stops, cut-offs, sunrise and sunset, with links to the places on the map.',
	},
	{
		id: 'pictures',
		label: 'Share a map or profile',
		text: 'Zoom to a tricky descent or a meeting point. Save the map as a JPEG or the elevation profile as a PNG. The image has a fixed resolution, whatever the size of your window.',
	},
	{
		id: 'gpx',
		label: 'Keep one GPX file',
		text: 'GPeeks saves the plan in the GPX file and keeps track data such as power and heart rate from other apps. Export for Device can share a copy of the route and plan.',
		link: {
			href: `${base}/docs/reading-and-writing-gpx/`,
			label: 'How saving a GPX file works',
		},
	},
];
