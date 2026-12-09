import { getCollection, render } from 'astro:content';

// The documents have no frontmatter: the title of one is its first heading, which remarkTitle
// (markdown.mjs) takes out of the text.
export async function allDocs() {
	const entries = await getCollection('docs');
	const docs = await Promise.all(
		entries.map(async (entry) => {
			const { Content, remarkPluginFrontmatter } = await render(entry);
			const title: string = remarkPluginFrontmatter.title ?? entry.id;
			return { id: entry.id, title, Content };
		}),
	);
	return docs.sort((a, b) => a.title.localeCompare(b.title));
}
