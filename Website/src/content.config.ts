import { defineCollection } from 'astro:content';
import { glob } from 'astro/loaders';

// The documents of the repository itself, read where they are: nothing is copied into Website.
const docs = defineCollection({
	loader: glob({ pattern: '*.md', base: '../Documentation' }),
});

export const collections = { docs };
