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
		`### Added
- Preview waypoint names as they appear on your bike computer.
- Add a planned stop directly from the elevation profile.

### Fixed
- Keep waypoint notes when reversing a route.`,
	],
	[
		'0.8',
		'2026-11-18',
		'7.9 MB',
		`### Changed
- Show the time left before each cut-off in the stages table.`,
	],
	[
		'0.7',
		'2026-10-25',
		'7.6 MB',
		`### Added
- See where you’ll ride in daylight, twilight and darkness.
- Compare sunrise and sunset times for different departure dates.`,
	],
	[
		'0.6',
		'2026-09-10',
		'7.2 MB',
		`### Fixed
- Keep the selected climb in view when switching map styles.`,
	],
].map(([version, published, size, notes]) => ({
	version,
	published,
	size,
	notes: markdown.render(notes),
	date: date.format(new Date(published)),
	href: null,
}));
