// @ts-check
import { satteri } from '@astrojs/markdown-satteri';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'astro/config';
import { documentLinks, tableBox, title } from './src/markdown.mjs';

// https://astro.build/config
export default defineConfig({
	markdown: {
		processor: satteri({ hastPlugins: [title, tableBox, documentLinks] }),
		shikiConfig: { theme: 'github-light' },
	},
	vite: {
		plugins: [tailwindcss()],
		// The pictures of the app are read where they are, in Screenshots/ of the repository.
		server: { fs: { allow: ['..'] } },
	},
});
