import { posix } from 'node:path';
import { getCollection, render } from 'astro:content';
import changelog from '../../CHANGELOG.md?raw';
import readme from '../../README.md?raw';
import { parseChangelog } from './changelog';
import { parseDocIndex } from './doc-index';
import { docTarget } from './doc-target';
import { docsPath, product } from './site';

const index = parseDocIndex(readme);
const descriptions = new Map<string, string>();
for (const category of index) {
	for (const group of category.groups) {
		for (const link of group.links) {
			if (link.about) descriptions.set(link.target, link.about);
		}
	}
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
			const path = posix.join(directory, file);
			// The filename is itself a test input. Serve the shared fixtures
			// under their original names, even in a browser that displays XML.
			if (/^\.\.\/Fixtures\/devices\/(?:[\w-]|%20)+\.(?:gpx|fit)$/.test(path)) {
				return `<a download href="../../device-tests/${posix.basename(path)}`;
			}
			const href = targets.get(path);
			return href ? `<a href="${href}` : match;
		},
	);
}

function changelogDocs() {
	const { mac, companion, skill } = parseChangelog(changelog);
	return [
		{
			id: 'mac-changelog',
			source: 'CHANGELOG.md',
			title: 'Mac Changelog',
			description: 'What’s new in GPeeks for Mac, by version.',
			contents: mac,
		},
		{
			id: 'companion-changelog',
			source: 'CHANGELOG.md#companion',
			title: 'Companion Changelog',
			description: 'What’s new in Companion, by month.',
			contents: companion,
		},
		{
			id: 'skill-changelog',
			source: 'CHANGELOG.md#skill',
			title: 'Skill Changelog',
			description: 'What’s new in the skill for assistants, by month.',
			contents: skill,
		},
	];
}

// The first heading becomes the title. Keep the source path relative to the README
// so its links can be matched to the collection even when a file lives at the root.
export async function allDocs() {
	const entries = await getCollection('docs');
	// The skill folder has its own instructions and download on the MCP page.
	const targets = new Map([
		['../Contrib/Skills', '../../mcp/#skill'],
		[
			'../Fixtures/devices/compatibility-prompt.txt',
			'../../device-tests/compatibility-prompt.txt',
		],
	]);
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
			const summary: string | undefined = entry.data.summary?.trim();
			const verified = entry.data.verified
				? new Date(entry.data.verified)
				: undefined;
			const description: string =
				descriptions.get(source ?? '') ?? remarkPluginFrontmatter.description;
			return {
				id: entry.id,
				source,
				title,
				summary,
				verified,
				description,
				Content,
				contents,
			};
		}),
	);
	return [
		...changelogDocs(),
		...docs.sort((a, b) => a.title.localeCompare(b.title)),
	];
}

export interface DocLink {
	articleTitle?: string;
	title: string;
	href: string;
	// What the README says about it after its link, if anything.
	about?: string;
	// A file of the repository or a page of another site.
	external: boolean;
}

export async function docCategories(
	articles?: Awaited<ReturnType<typeof allDocs>>,
) {
	const base = import.meta.env.BASE_URL.replace(/\/$/, '');
	const site = {
		base,
		website: product.website,
		repository: product.repository,
	};
	const docs = articles ?? (await allDocs());
	const listed = new Set<string>();
	const categories = index.map((category) => ({
		title: category.title,
		groups: category.groups.map((group) => ({
			title: group.title,
			links: group.links.map(({ title, target, about }): DocLink => {
				const doc = docs.find((doc) => doc.source === target);
				if (!doc) {
					if (
						target.startsWith('Documentation/') ||
						target === 'CONTRIBUTING.md'
					)
						throw new Error(`README.md links to ${target}, which is not there`);
					return { title, about, ...docTarget(target, site) };
				}
				listed.add(doc.id);
				return {
					title: 'Content' in doc ? doc.title : title,
					articleTitle: doc.title,
					href: `${docsPath}${doc.id}/`,
					about,
					external: false,
				};
			}),
		})),
	}));
	const missing = docs
		.filter((doc) => !listed.has(doc.id))
		.map((doc) => doc.source ?? doc.id);
	if (missing.length)
		throw new Error(
			`Not listed under "## Documentation" in README.md: ${missing.join(', ')}`,
		);
	return categories;
}
