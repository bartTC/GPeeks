import { expect, test } from 'vitest';
import { docTarget } from '../../src/doc-target.ts';

const site = {
	base: '',
	website: 'https://gpeeks.app',
	repository: 'https://github.com/bartTC/GPeeks',
};

test('a full address of this site becomes a link within it', () => {
	const target = 'https://gpeeks.app/docs/time-breakdown/?view=profile#losses';
	expect(docTarget(target, site)).toEqual({
		href: '/docs/time-breakdown/?view=profile#losses',
		external: false,
	});
	expect(docTarget(target, { ...site, base: '/preview' }).href).toBe(
		'/preview/docs/time-breakdown/?view=profile#losses',
	);
});

test('a full address of another site stays as it is', () => {
	for (const href of [
		'https://www.openstreetmap.org/about',
		'https://gpeeks.app.example.org/docs/',
	])
		expect(docTarget(href, site)).toEqual({ href, external: true });
});

test('any other target is a file of the repository on GitHub', () => {
	expect(docTarget('Companion/README.md', site)).toEqual({
		href: 'https://github.com/bartTC/GPeeks/blob/main/Companion/README.md',
		external: true,
	});
});
