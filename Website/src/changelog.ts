import MarkdownIt from 'markdown-it';

const markdown = new MarkdownIt({ html: false }).disable('image');
const format = (options: Intl.DateTimeFormatOptions) =>
	new Intl.DateTimeFormat('en-GB', { ...options, timeZone: 'UTC' });
const fullDate = format({ dateStyle: 'long' });
const month = format({ month: 'long', year: 'numeric' });
const day = format({ day: 'numeric', month: 'short' });

type Change = { iso: string; date: string; html: string };

// Two articles share CHANGELOG.md. Each published Mac version gets a section
// with all its categories, including Skill. Skip [Unreleased] until it has a
// version and date. Below “## Companion”, group the dated list by month and
// year to keep the table of contents short. The file already lists the newest
// changes first, so preserve their order even when several share a date.
export function parseChangelog(source: string) {
	const [releases, log] = source
		.replaceAll('\r\n', '\n')
		.split(/^## Companion *$/m);
	if (log === undefined)
		throw new Error('Missing ## Companion in CHANGELOG.md');

	const mac = [];
	for (const section of releases.split(/^## /m).slice(1)) {
		const [heading, ...lines] = section.split('\n');
		if (heading === '[Unreleased]') continue;
		const match = heading.match(
			/^\[(\d+\.\d+(?:\.\d+)?)\] - (\d{4}-\d{2}-\d{2})$/,
		);
		if (!match) throw new Error(`Invalid Mac release: ${heading}`);
		const [, version, iso] = match;
		mac.push({
			depth: 2,
			slug: `v${version}`,
			text: `Version ${version}`,
			iso,
			date: fullDate.format(new Date(iso)),
			html: markdown.render(lines.join('\n')),
		});
	}

	const months = new Map<string, Change[]>();
	// The link definitions at the end of the file belong to the Mac headings.
	// Split the list at bullet markers so wrapped lines stay with their change.
	const entries = log.split(/^\[[^\]]+\]: /m)[0].trim();
	for (const item of entries.split(/^- /m).filter(Boolean)) {
		const match = item.trim().match(/^\[(\d{4}-\d{2}-\d{2})\]\s+(.+)$/s);
		if (!match) throw new Error(`Invalid Companion change: ${item}`);
		const [, iso, body] = match;
		const key = iso.slice(0, 7);
		const changes = months.get(key) ?? [];
		changes.push({
			iso,
			date: day.format(new Date(iso)),
			html: markdown.renderInline(body),
		});
		months.set(key, changes);
	}
	const companion = Array.from(months, ([slug, changes]) => ({
		depth: 2,
		slug,
		text: month.format(new Date(slug + '-01')),
		changes,
	}));
	return { mac, companion };
}
