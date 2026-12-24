import MarkdownIt from 'markdown-it';

const markdown = new MarkdownIt({ html: false }).disable('image');
const format = (options: Intl.DateTimeFormatOptions) =>
	new Intl.DateTimeFormat('en-GB', { ...options, timeZone: 'UTC' });
const fullDate = format({ dateStyle: 'long' });
const month = format({ month: 'long', year: 'numeric' });
const day = format({ day: 'numeric', month: 'short' });

interface Change {
	iso: string;
	date: string;
	html: string;
}

// A Mac release has a date, a summary and its changes, a month only changes.
interface Section {
	depth: number;
	slug: string;
	text: string;
	iso?: string;
	date?: string;
	html?: string;
	changes: Change[];
}

// Split the list at bullet markers so wrapped lines stay with their change.
function parseChanges(list: string): Change[] {
	return list
		.split(/^- /m)
		.filter((item) => item.trim())
		.map((item) => {
			const match = item.trim().match(/^\[(\d{4}-\d{2}-\d{2})\]\s+(.+)$/s);
			if (!match) throw new Error(`Invalid change: ${item}`);
			const [, iso, body] = match;
			return {
				iso,
				date: day.format(new Date(iso)),
				html: markdown.renderInline(body),
			};
		});
}

// Group by month and year to keep the table of contents short.
function byMonth(list: string): Section[] {
	const months = new Map<string, Change[]>();
	for (const change of parseChanges(list)) {
		const key = change.iso.slice(0, 7);
		months.set(key, [...(months.get(key) ?? []), change]);
	}
	return Array.from(months, ([slug, changes]) => ({
		depth: 2,
		slug,
		text: month.format(new Date(slug + '-01')),
		changes,
	}));
}

// The summary of a release ends where its list of dated changes begins. Version
// 1.0 is from before the changes had dates, so its list stays with the text.
// Tools/release.py puts the same heading above the list on GitHub.
const listHeading = '### All changes in detail\n\n';
function parseReleases(text: string): Section[] {
	const releases = [];
	for (const section of text.split(/^### /m).slice(1)) {
		const [heading, ...lines] = section.split('\n');
		const body = lines.join('\n');
		const dated = heading === '[Unreleased]' || /^- \[/m.test(body);
		const start = dated ? body.search(/^- /m) : -1;
		const changes = start < 0 ? [] : parseChanges(body.slice(start));
		// Read the drafts so that a mistake does not wait for the release.
		if (heading === '[Unreleased]') continue;
		const match = heading.match(
			/^\[(\d+\.\d+(?:\.\d+)?)\] - (\d{4}-\d{2}-\d{2})$/,
		);
		if (!match) throw new Error(`Invalid Mac release: ${heading}`);
		const [, version, iso] = match;
		releases.push({
			depth: 2,
			slug: `v${version}`,
			text: `Version ${version}`,
			iso,
			date: fullDate.format(new Date(iso)),
			html: markdown.render(
				start < 0
					? body.replace(/^- /m, `${listHeading}- `)
					: body.slice(0, start) + listHeading,
			),
			changes,
		});
	}
	return releases;
}

// Three articles share CHANGELOG.md. Only the Mac app has versions; skip what is
// [Unreleased], since nobody can download it yet. Companion and the skill are
// live once a change is listed. The file already lists the newest changes first,
// so preserve their order even when several share a date.
export function parseChangelog(source: string) {
	const parts = new Map<string, string>();
	const text = source
		.replaceAll('\r\n', '\n')
		// The link definitions at the end belong to the headings of the releases.
		.replace(/^\[[^\]]+\]: .*$/gm, '');
	for (const part of text.split(/^## /m).slice(1)) {
		const [heading, ...lines] = part.split('\n');
		parts.set(heading.trim(), lines.join('\n'));
	}
	const apps = ['Mac', 'Companion', 'Skill'].map((app) => {
		const part = parts.get(app);
		if (part === undefined)
			throw new Error(
				`Missing ## ${app} in CHANGELOG.md, found ${[...parts.keys()].join(', ')}`,
			);
		return part;
	});
	return {
		mac: parseReleases(apps[0]),
		companion: byMonth(apps[1]),
		skill: byMonth(apps[2]),
	};
}
