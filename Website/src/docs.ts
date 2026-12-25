import { posix } from 'node:path';
import { getCollection, render } from 'astro:content';
import changelog from '../../CHANGELOG.md?raw';
import readme from '../../README.md?raw';
import { parseChangelog } from './changelog';
import { docTarget } from './doc-target';

// Join wrapped list items once so the index and each article use the same summary.
const section = readme.split(/^## Documentation$/m)[1]?.split(/^## /m)[0];
if (!section) throw new Error('README.md has no section "## Documentation"');
const lines: string[] = [];
for (const raw of section.split('\n')) {
	if (/^\s+\S/.test(raw) && lines.at(-1)?.startsWith('- '))
		lines[lines.length - 1] += ' ' + raw.trim();
	else lines.push(raw.trim());
}
const summaries = new Map<string, string>();
for (const line of lines) {
	const match = line.match(/^- \[[^\]]+\]\(([^)]+)\):\s+(.+)$/);
	if (match)
		summaries.set(match[1], match[2][0].toUpperCase() + match[2].slice(1));
}

// Resolve links against the live collection, including when Astro reuses cached
// Markdown. A path is relative to the source file, not to the website's /docs/.
// Replace only the path in a Markdown-generated anchor, leaving queries and
// fragments intact. GitHub and local editors still use the original file links.
function resolveLinks(
	html: string,
	source: string,
	targets: Map<string, string>,
) {
	const directory = posix.dirname(source);
	return html.replace(
		/<a href="(?!\/)([^"?#:]+)(?=["?#])/g,
		(match, file: string) => {
			const href = targets.get(posix.join(directory, file));
			return href ? `<a href="${href}` : match;
		},
	);
}

// The articles always include the published entries from CHANGELOG.md.
// In development, an article with a single version or month gets fictional
// entries as well, so we can see how the table of contents works.
async function changelogDocs() {
	const { mac, companion, skill } = parseChangelog(changelog);
	const previewEntries =
		import.meta.env.DEV &&
		[mac, companion, skill].some((sections) => sections.length === 1)
			? parseChangelog(
					(await import('./data/changelog-preview.md?raw')).default,
				)
			: undefined;
	function history<T>(published: T[], extra?: T[]) {
		const preview = published.length === 1 ? (extra ?? []) : [];
		return [
			...preview.map((section) => ({ ...section, sample: true })),
			...published.map((section) => ({ ...section, sample: false })),
		];
	}
	return [
		{
			id: 'mac-changelog',
			source: 'CHANGELOG.md',
			title: 'Mac Changelog',
			description: 'What’s new in the Mac app, by version.',
			contents: history(mac, previewEntries?.mac),
		},
		{
			id: 'companion-changelog',
			source: 'CHANGELOG.md#companion',
			title: 'Companion Changelog',
			description: 'What’s new in the phone app, by month.',
			contents: history(companion, previewEntries?.companion),
		},
		{
			id: 'skill-changelog',
			source: 'CHANGELOG.md#skill',
			title: 'Skill Changelog',
			description: 'What’s new in the skill for assistants, by month.',
			contents: history(skill, previewEntries?.skill),
		},
	];
}

// The first heading becomes the title. Keep the source path relative to the README
// so its links can be matched to the collection even when a file lives at the root.
export async function allDocs() {
	const entries = await getCollection('docs');
	// The skill folder has its own instructions and download on the MCP page.
	const targets = new Map([['../Contrib/Skills', '../../mcp/#skill']]);
	for (const { filePath, id } of entries) {
		if (filePath) targets.set(filePath, `../${id}/`);
	}
	const docs = await Promise.all(
		entries.map(async (entry) => {
			const { filePath, rendered } = entry;
			const page =
				rendered && filePath
					? {
							...rendered,
							html: resolveLinks(rendered.html, filePath, targets),
						}
					: rendered;
			const { Content, headings, remarkPluginFrontmatter } = await render({
				...entry,
				rendered: page,
			});
			const title: string = remarkPluginFrontmatter.title ?? entry.id;
			// The headings of the text for its contents: `##` and `###`, with the ids Astro gave them.
			const contents = headings.filter(
				(heading) => heading.depth === 2 || heading.depth === 3,
			);
			const source = filePath?.replace(/^\.\.\//, '');
			const description: string =
				summaries.get(source ?? '') ?? remarkPluginFrontmatter.description;
			return { id: entry.id, source, title, description, Content, contents };
		}),
	);
	return [
		...(await changelogDocs()),
		...docs.sort((a, b) => a.title.localeCompare(b.title)),
	];
}

export interface DocLink {
	title: string;
	href: string;
	// What the README says about it after its link, if anything.
	about?: string;
	// A file of the repository or a page of another site.
	external: boolean;
}

export interface DocGroup {
	title: string;
	links: DocLink[];
}

// The documents in the groups and the order of the README: its section "Documentation" is the
// one list of them, and the site reads it instead of keeping a second one. A line that is no
// item of a list is the title of a group; an item names one document or two, with a link to
// each, and may continue on indented lines. A full address is taken as it is. A document the
// README does not list stops the build, so that none is forgotten there.
export async function docGroups(
	base: string,
	website: string,
	repository: string,
): Promise<DocGroup[]> {
	const docs = await allDocs();
	const groups: DocGroup[] = [];
	const listed = new Set<string>();
	for (const line of lines) {
		if (!line) continue;
		if (!line.startsWith('- ')) {
			groups.push({ title: line.replace(/:$/, ''), links: [] });
			continue;
		}
		const group = groups.at(-1);
		if (!group)
			throw new Error(
				`README.md lists a document before the first group: ${line}`,
			);
		const links = [...line.matchAll(/\[([^\]]+)\]\(([^)]+)\)/g)];
		for (const [, text, target] of links) {
			const about = summaries.get(target);
			const doc = docs.find((doc) => doc.source === target);
			if (!doc) {
				if (target.startsWith('Documentation/') || target === 'CONTRIBUTING.md')
					throw new Error(`README.md links to ${target}, which is not there`);
				group.links.push({
					title: text,
					about,
					...docTarget(target, { base, website, repository }),
				});
				continue;
			}
			listed.add(doc.id);
			group.links.push({
				title: 'Content' in doc ? doc.title : text,
				href: `${base}/docs/${doc.id}/`,
				about,
				external: false,
			});
		}
	}

	const missing = docs
		.filter((doc) => !listed.has(doc.id))
		.map((doc) => doc.source ?? doc.id);
	if (missing.length)
		throw new Error(
			`Not listed under "## Documentation" in README.md: ${missing.join(', ')}`,
		);
	return groups;
}
