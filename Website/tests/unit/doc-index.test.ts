import { expect, test } from 'vitest';
import { parseDocIndex } from '../../src/doc-index.ts';

test('category and group names and the order of links come from the README', () => {
	const categories = parseDocIndex(`## Documentation

### Planning

- [Speed](speed.md): riding time
  without breaks.

### Files

#### Import

- [Route](route.md) and
  [track](track.md)

#### Export

- [GPX](gpx.md)

## Licence

### Unrelated
`);
	expect(categories).toEqual([
		{
			title: 'Planning',
			groups: [
				{
					title: '',
					links: [
						{
							title: 'Speed',
							target: 'speed.md',
							about: 'Riding time without breaks.',
						},
					],
				},
			],
		},
		{
			title: 'Files',
			groups: [
				{
					title: 'Import',
					links: [
						{ title: 'Route', target: 'route.md' },
						{ title: 'track', target: 'track.md' },
					],
				},
				{ title: 'Export', links: [{ title: 'GPX', target: 'gpx.md' }] },
			],
		},
	]);
});

test('a document outside a category cannot disappear from the menu', () => {
	expect(() => parseDocIndex('## Documentation\n- [GPX](gpx.md)')).toThrow(
		/category/,
	);
	expect(() => parseDocIndex('## Documentation\n### Files\n- GPX')).toThrow(
		/GPX/,
	);
});
