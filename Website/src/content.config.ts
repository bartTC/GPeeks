import { basename } from 'node:path';
import { defineCollection } from 'astro:content';
import { glob } from 'astro/loaders';

// The documents of the repository itself, read where they are: nothing is copied into Website.
const docs = defineCollection({
	loader: glob({
		base: '..',
		pattern: [
			'Documentation/*.md',
			'!Documentation/AGENTS.md',
			'CONTRIBUTING.md',
		],
		// Both locations share the flat /docs/<name>/ URL space.
		generateId: ({ entry }) => basename(entry, '.md').toLowerCase(),
	}),
});

export const collections = { docs };
