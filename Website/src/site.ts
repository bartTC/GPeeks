// What every page of the site needs to know and no page should write out itself.
import { readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { z } from 'astro/zod';
import info from '../../Info.plist?raw';
import data from '../../Product.json';
import sections from './data/metadata.json';

export { sections };
const text = z.string().trim().min(1);
export const product = z
	.object({
		name: text,
		description: text,
		website: z.httpUrl(),
		repository: z.httpUrl(),
		category: text,
		isFree: z.boolean(),
	})
	.parse(data);

// The source of GPeeks, and where its problems are reported.
export const sourceURL = product.repository;
export const issuesURL = `${sourceURL}/issues`;

export const downloadURL =
	import.meta.env.BASE_URL.replace(/\/$/, '') + '/download/';

// The pages of the site, as the header and the footer list them; a path is without the base.
export const pages = Object.entries(sections)
	.filter(([slug]) => slug !== 'download')
	.map(([slug, page]) => ({
		title: 'navigation' in page ? page.navigation : page.title,
		path: `/${slug}/`,
	}));

export const docsPath = import.meta.env.BASE_URL.replace(/\/$/, '') + '/docs/';
export function isDocumentationLink(href: string) {
	return href.startsWith(docsPath);
}

// The oldest macOS GPeeks runs on, as a page says it.
const minimum = info.match(
	/<key>LSMinimumSystemVersion<\/key>\s*<string>(\d+(?:\.\d+)*)<\/string>/,
)?.[1];
if (!minimum)
	throw new Error('Missing or invalid LSMinimumSystemVersion in Info.plist');
export const requirement = `macOS ${minimum.replace(/(?:\.0)+$/, '')} or later`;

// The languages the app speaks, a folder of translations each in Resources/ of the repository
// (read from Website/, where the site is built).
export const languages = readdirSync(resolve('..', 'Resources'))
	.filter((name) => name.endsWith('.lproj'))
	.map((name) => name.replace(/\.lproj$/, ''))
	.sort();
if (!languages.includes('en')) throw new Error('Resources/ has no en.lproj');
