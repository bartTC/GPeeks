import MarkdownIt from 'markdown-it';

interface GitHubRelease {
	tag_name: string;
	published_at: string;
	draft: boolean;
	prerelease: boolean;
	body: string | null;
	assets: { name: string; browser_download_url: string; size: number }[];
}

const markdown = new MarkdownIt({ html: false }).disable('image');
const date = new Intl.DateTimeFormat('en-GB', {
	dateStyle: 'long',
	timeZone: 'UTC',
});

// Published versions carry their own capabilities. Only 1.0 predates this metadata.
function updateInfo(version: string, published: string, body: string) {
	const number = /^\d+\.\d+(?:\.\d+)?$/;
	if (!number.test(version)) return null;
	const match = body.match(/^<!-- gpeeks-update (.+) -->\r?$/m);
	const date = published.slice(0, 10);
	try {
		const info = match
			? JSON.parse(match[1])
			: version === '1.0'
				? { minimumMacOS: '14.0', reader: 1, writer: 1 }
				: null;
		if (
			!info ||
			typeof info.minimumMacOS !== 'string' ||
			!number.test(info.minimumMacOS)
		)
			return null;
		const { minimumMacOS, reader, writer } = info;
		if (
			![reader, writer].every(
				(n) => Number.isInteger(n) && n >= 1 && n <= 999999999,
			)
		)
			return null;
		return { version, published: date, minimumMacOS, reader, writer };
	} catch {
		return null;
	}
}

// Plain text only. The embedded history has no links or external resources.
function firstParagraph(notes: string) {
	const tokens = markdown.parse(notes, {});
	if (tokens[0]?.type !== 'paragraph_open') return '';
	return (tokens[1].children ?? [])
		.map((token) =>
			token.type === 'softbreak' || token.type === 'hardbreak'
				? ' '
				: token.content,
		)
		.join('')
		.trim();
}

function parseRelease(release: GitHubRelease, repository: string) {
	const { tag_name: tag, published_at: published } = release;
	if (release.draft || release.prerelease || !published) return;
	const dmg = release.assets.find((asset) => asset.name === 'GPeeks.dmg');
	if (!dmg?.browser_download_url.startsWith(`${repository}/releases/download/`))
		return;

	// Tools/release.py puts GitHub-specific installation instructions before this heading.
	const notes = (release.body ?? '')
		.replace(/^[\s\S]*?^## Changelog[ \t]*\r?$/im, '')
		.trim();
	const version = tag.replace(/^v/, '');
	return {
		version,
		update: updateInfo(version, published, release.body ?? ''),
		summary: firstParagraph(notes),
		published,
		date: date.format(new Date(published)),
		href: dmg.browser_download_url,
		size: (dmg.size / 1e6).toFixed(1) + ' MB',
		notes: markdown.render(notes),
	};
}

export async function releases(repository: string) {
	const result = [];
	const path = new URL(repository).pathname;
	for (let page = 1; ; page++) {
		const response = await fetch(
			`https://api.github.com/repos${path}/releases?per_page=100&page=${page}`,
			{
				headers: { 'User-Agent': 'GPeeks-website' },
				signal: AbortSignal.timeout(10000),
			},
		);
		if (!response.ok)
			throw new Error(`GitHub releases returned ${response.status}`);
		const batch: GitHubRelease[] = await response.json();
		for (const entry of batch) {
			const release = parseRelease(entry, repository);
			if (release) result.push(release);
		}
		if (batch.length < 100) break;
	}
	return result.sort((a, b) => b.published.localeCompare(a.published));
}
