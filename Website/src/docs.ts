import { getCollection, render } from 'astro:content';

// The documents have no frontmatter: the title of one is its first heading.
export async function allDocs() {
	const entries = await getCollection('docs');
	const docs = await Promise.all(
		entries.map(async (entry) => {
			const { Content, headings } = await render(entry);
			const title = headings.find((heading) => heading.depth === 1)?.text ?? entry.id;
			return { id: entry.id, title, Content };
		}),
	);
	return docs.sort((a, b) => a.title.localeCompare(b.title));
}
