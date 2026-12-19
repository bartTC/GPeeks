// What is done to the documentation on its way to a page: plugins for Sätteri,
// the Markdown processor of Astro. A plugin is a name and what to do at an element.

import { readdirSync } from 'node:fs';

// Links between documents in Documentation/ use just the file name. Links from
// CONTRIBUTING.md include the directory, and links back go up one level.
const documents = new Map(
	readdirSync(new URL('../../Documentation', import.meta.url))
		.filter((name) => name.endsWith('.md'))
		.map((name) => [name, name.slice(0, -3).toLowerCase()]),
);
documents.set('../CONTRIBUTING.md', 'contributing');

// The first heading of a document is its title. It is taken out of the text and handed on as
// frontmatter, so that the page can set it where its design has the title.
/** @type {import('satteri').HastPluginEntry} */
export const title = {
	name: 'title',
	element: {
		filter: ['h1'],
		visit(node, ctx) {
			const frontmatter = ctx.data.astro.frontmatter;
			if (frontmatter.title) return;
			frontmatter.title = ctx.textContent(node);
			ctx.removeNode(node);
		},
	},
};

// A table gets a box around it that scrolls, so that a wide one does not widen the page.
/** @type {import('satteri').HastPluginEntry} */
export const tableBox = {
	name: 'table-box',
	element: {
		filter: ['table'],
		visit(node, ctx) {
			ctx.wrapNode(node, {
				type: 'element',
				tagName: 'div',
				properties: { className: ['table-box'], tabIndex: 0 },
				children: [],
			});
		},
	},
};

// The documents link to each other by their files (`[…](known-issues.md)`), which is what works
// on GitHub and in an editor. On the site a document is a page of its own, docs/<name>/, so
// such a link is turned into the relative one to that page, with its anchor if it has one.
// Astro leaves links in Markdown as they are written.
/** @type {import('satteri').HastPluginEntry} */
export const documentLinks = {
	name: 'repository-document-links',
	element: {
		filter: ['a'],
		visit(node, ctx) {
			const href = String(node.properties?.href ?? '');
			const [, file, anchor = ''] = href.match(/^(?:\.\/)?(?:Documentation\/)?([^#]+\.md)(#.*)?$/) ?? [];
			const id = documents.get(file);
			if (id) ctx.setProperty(node, 'href', `../${id}/${anchor}`);
		},
	},
};
