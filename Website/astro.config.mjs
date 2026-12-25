// @ts-check
import { satteri } from '@astrojs/markdown-satteri';
import sitemap from '@astrojs/sitemap';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'astro/config';
import product from '../Product.json' with { type: 'json' };
import { description, tableBox, title } from './src/markdown.mjs';

// https://astro.build/config
export default defineConfig({
	// For addresses that must be absolute (a canonical link, a sitemap); links within the site stay relative to its root.
	site: product.website,
	// These pages are built with the site but kept out of search results.
	integrations: [
		sitemap({
			filter: (page) =>
				!page.includes('/release-notes/') &&
				!page.includes('/styleguide/') &&
				!page.includes('/legal-notice/'),
		}),
	],
	markdown: {
		processor: satteri({
			features: { definitionList: true },
			hastPlugins: [title, description, tableBox],
		}),
		shikiConfig: { theme: 'github-light-high-contrast' },
	},
	vite: {
		plugins: [tailwindcss()],
		// The pictures of the app are read where they are, in Screenshots/ of the repository.
		server: { fs: { allow: ['..'] } },
	},
});
