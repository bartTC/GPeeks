// What is done to the documentation on its way to a page: plugins for Sätteri,
// the Markdown processor of Astro. A plugin is a name and what to do at an element.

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

// The opening sentence supplies plain text for articles without a README summary.
const sentences = new Intl.Segmenter('en', { granularity: 'sentence' });

/** @type {import('satteri').HastPluginEntry} */
export const description = {
	name: 'description',
	element: {
		filter: ['p'],
		visit(node, ctx) {
			const frontmatter = ctx.data.astro.frontmatter;
			if (frontmatter.description) return;
			const paragraph = ctx.textContent(node).replace(/\s+/g, ' ').trim();
			frontmatter.description = sentences
				.segment(paragraph)
				.containing(0)
				?.segment.trim();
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
