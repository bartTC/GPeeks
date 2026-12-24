import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'vitest';
import { parseChangelog } from '../../src/changelog.ts';

const source = `# Changelog

## Mac

### [Unreleased]

- [2027-01-05] Added a draft.

### [1.1] - 2027-01-03

Reads **stages**.

- [2027-01-02] Fixed a
  wrapped climb.
- [2026-12-30] Added stages.

### [1.0] - 2026-12-20

The first release.

- A Mac feature.

## Companion

- [2027-01-04] Fixed a
  wrapped [link](https://companion.gpeeks.app/).
- [2027-01-04] Added a second change.
- [2026-12-31] Fixed the clock.
- [2026-01-04] Added a map.

## Skill

- [2027-01-04] Added the last shop to reports.

[1.0]: https://example.com/release
[unreleased]: https://example.com/draft
`;
const texts = (sections: { text: string }[]) =>
	sections.map((section) => section.text);

test('the Mac article has a summary and the dated changes of each release, without drafts', () => {
	const { mac } = parseChangelog(source);
	assert.deepEqual(texts(mac), ['Version 1.1', 'Version 1.0']);
	assert.equal(mac[0].date, '3 January 2027');
	assert.equal(
		mac[0].html,
		'<p>Reads <strong>stages</strong>.</p>\n<h3>All changes in detail</h3>\n',
	);
	assert.deepEqual(mac[0].changes, [
		{ iso: '2027-01-02', date: '2 Jan', html: 'Fixed a\nwrapped climb.' },
		{ iso: '2026-12-30', date: '30 Dec', html: 'Added stages.' },
	]);
	assert.doesNotMatch(JSON.stringify(mac), /draft|link|shop/i);
});

test('version 1.0 from before the changes had dates shows them without', () => {
	const { mac } = parseChangelog(source);
	assert.equal(
		mac[1].html,
		'<p>The first release.</p>\n<h3>All changes in detail</h3>\n<ul>\n<li>A Mac feature.</li>\n</ul>\n',
	);
	assert.deepEqual(mac[1].changes, []);
});

test('Companion and the skill group changes by calendar month and keep their order', () => {
	const { companion, skill } = parseChangelog(source.replaceAll('\n', '\r\n'));
	assert.deepEqual(texts(companion), [
		'January 2027',
		'December 2026',
		'January 2026',
	]);
	assert.deepEqual(
		companion.map((section) => section.slug),
		['2027-01', '2026-12', '2026-01'],
	);
	assert.deepEqual(companion[0].changes, [
		{
			iso: '2027-01-04',
			date: '4 Jan',
			html: 'Fixed a\nwrapped <a href="https://companion.gpeeks.app/">link</a>.',
		},
		{ iso: '2027-01-04', date: '4 Jan', html: 'Added a second change.' },
	]);
	assert.equal(companion.at(-1)!.changes[0].html, 'Added a map.');
	assert.deepEqual(texts(skill), ['January 2027']);
	assert.equal(skill[0].changes[0].html, 'Added the last shop to reports.');
});

test('what cannot be read stops the build', () => {
	const cases: [string, string, RegExp][] = [
		['## Companion', '## Other', /Other/],
		['## Skill', '', /Skill/],
		['[2026-12-31] ', '', /Fixed the clock/],
		['[2026-12-30] ', '', /Added stages/],
		['[2027-01-05] ', '', /Added a draft/],
		['[1.1] - 2027-01-03', '[1.1]', /1\.1/],
	];
	for (const [from, to, message] of cases)
		assert.throws(() => parseChangelog(source.replace(from, to)), message);
});

test('the changelog of the repository and the sample can be read', () => {
	for (const path of [
		'../../../CHANGELOG.md',
		'../../src/data/changelog-preview.md',
	]) {
		const text = readFileSync(new URL(path, import.meta.url), 'utf8');
		const { mac, companion, skill } = parseChangelog(text);
		assert.ok(mac.length && companion.length && skill.length, path);
	}
});
