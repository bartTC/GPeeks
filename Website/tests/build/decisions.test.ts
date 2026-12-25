import { readFileSync } from 'node:fs';
import { load } from 'cheerio';
import { expect, test } from 'vitest';

// Documentation/decisions.md gives the rationale and known-issues.md the effect.
// Both use the same product label and hidden decision key for a linked pair.
// Review the examples and their meaning by hand when the rule changes.
const products = ['Mac', 'Companion', 'Mac & Companion'];

function sections(page: string) {
	const $ = load(readFileSync(`dist/docs/${page}/index.html`, 'utf8'));
	const markers = new Map<string, string>();
	const keys = new Set<string>();
	$('article')
		.contents()
		.each((_, node) => {
			if (node.type !== 'comment' || !/^decision\b/i.test(node.data.trim()))
				return;
			const key = /^decision: ([a-z0-9]+(?:-[a-z0-9]+)*)$/.exec(
				node.data.trim(),
			)?.[1];
			const id = $(node).prevAll('h2').first().attr('id');
			if (!key || !id || keys.has(key) || markers.has(id))
				throw new Error(
					`${page}#${id}: misplaced, invalid or duplicate marker ${node.data}`,
				);
			keys.add(key);
			markers.set(id, key);
		});

	return $('article > h2')
		.toArray()
		.map((heading) => {
			const id = $(heading).attr('id')!;
			const body = $(heading).nextUntil('h2');
			return {
				url: `../${page}/#${id}`,
				key: markers.get(id),
				scope: body.first().text().trim(),
				links: body
					.find('a')
					.toArray()
					.map((a) => $(a).attr('href')!),
			};
		});
}

const decisions = sections('decisions');
const issues = sections('known-issues');

test('decisions and known issues name the affected products', () => {
	for (const section of [...decisions, ...issues])
		expect(products, section.url).toContain(section.scope);
});

test('each limitation tied to a decision has the same scope and a link in both directions', () => {
	const pairs = (entries: typeof decisions, target: string) =>
		entries.flatMap(({ key, scope, links, url }) => {
			const references = links.filter((link) =>
				link.startsWith(`../${target}/`),
			);
			// A link without a marker also catches a renderer stripping all comments.
			expect(references, url).toHaveLength(key ? 1 : 0);
			return key ? [{ key, scope, url, target: references[0] }] : [];
		});
	const expected = pairs(decisions, 'known-issues').map(
		({ key, scope, url, target }) => ({ key, scope, url: target, target: url }),
	);
	const actual = pairs(issues, 'decisions');
	expect(expected.length).toBeGreaterThan(0);
	expect(actual).toHaveLength(expected.length);
	expect(actual).toEqual(expect.arrayContaining(expected));
});
