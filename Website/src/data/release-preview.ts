import MarkdownIt from 'markdown-it';

const markdown = new MarkdownIt({ html: false });
const date = new Intl.DateTimeFormat('en-GB', {
	dateStyle: 'long',
	timeZone: 'UTC',
});

export const samples = [
	[
		'0.9',
		'2026-12-06',
		'8.1 MB',
		`See your waypoints as your bike computer will show them, and plan a stop right where you spot the climb.

### All changes in detail

- Added a preview of waypoint names as they appear on a bike computer.
- Added planned stops directly from the elevation profile.
- Fixed waypoint notes getting lost when reversing a route.`,
	],
	[
		'0.8',
		'2026-11-18',
		'7.9 MB',
		`The stages table now tells you how much time you have in hand.

### All changes in detail

- Added the time left before each cut-off to the stages table.`,
	],
	[
		'0.7',
		'2026-10-25',
		'7.6 MB',
		`GPeeks knows when it gets dark. The route shows what you’ll ride by day and by night, whichever date you leave.

### All changes in detail

- Added daylight, twilight and darkness along the route.
- Added sunrise and sunset times for different departure dates.`,
	],
	[
		'0.6',
		'2026-09-10',
		'7.2 MB',
		`This version fixes switching between map styles.

### All changes in detail

- Fixed the selected climb leaving the view when switching map styles.`,
	],
].map(([version, published, size, notes]) => ({
	version,
	published,
	size,
	notes: markdown.render(notes),
	date: date.format(new Date(published)),
	href: null,
}));
