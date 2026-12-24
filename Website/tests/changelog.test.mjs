import assert from 'node:assert/strict';
import test from 'node:test';
import { parseChangelog } from '../src/changelog.ts';

const source = `# Changelog

## [Unreleased]

### Added

- Draft.

## [1.2.1] - 2027-01-03

### Skill

- Read **stages**.

## [1.2] - 2026-12-30

### Fixed

- A Mac fix.

## Companion

- [2027-01-03] Fixed a
  wrapped [link](https://companion.gpeeks.app/).
- [2027-01-03] Added a second change.
- [2027-01-02] Changed a label.
- [2026-12-31] Fixed the clock.
- [2026-01-04] Added a map.

[1.2]: https://example.com/release
[unreleased]: https://example.com/draft
`;

test('Mac releases keep categories including Skill and omit drafts and Companion', () => {
	const { mac } = parseChangelog(source);
	assert.deepEqual(
		mac.map((section) => section.text),
		['Version 1.2.1', 'Version 1.2'],
	);
	assert.equal(mac[0].date, '3 January 2027');
	assert.match(mac[0].html, /<h3>Skill<\/h3>/);
	assert.match(mac[0].html, /<strong>stages<\/strong>/);
	assert.match(mac[1].html, /A Mac fix/);
	assert.doesNotMatch(
		mac.map((s) => s.html).join(''),
		/Draft|wrapped|Companion/,
	);
});

test('Companion groups wrapped entries by calendar month and keeps each dated change in order', () => {
	const { companion } = parseChangelog(source.replaceAll('\n', '\r\n'));
	assert.deepEqual(
		companion.map((s) => s.text),
		['January 2027', 'December 2026', 'January 2026'],
	);
	assert.deepEqual(
		companion.map((s) => s.slug),
		['2027-01', '2026-12', '2026-01'],
	);
	const changes = companion[0].changes;
	assert.deepEqual(
		changes.map((change) => change.iso),
		['2027-01-03', '2027-01-03', '2027-01-02'],
	);
	assert.equal(changes[0].date, '3 Jan');
	assert.match(
		changes[0].html,
		/wrapped <a href="https:\/\/companion.gpeeks.app\/">link<\/a>/,
	);
	assert.equal(changes[1].html, 'Added a second change.');
	assert.equal(companion.at(-1).changes[0].html, 'Added a map.');
});

test('unrecognised sections and undated Companion entries stop the build', () => {
	assert.throws(
		() => parseChangelog(source.replace('## Companion', '## Other')),
		/Companion/,
	);
	assert.throws(
		() => parseChangelog(source.replace('[2027-01-02] ', '')),
		/Changed a label/,
	);
});
