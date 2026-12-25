import assert from 'node:assert/strict';
import { afterEach, test, vi } from 'vitest';
import { releases } from '../../src/releases.ts';

const repository = 'https://github.com/bartTC/GPeeks';
const asset = (version: number) =>
	`${repository}/releases/download/v${version}/GPeeks.dmg`;
const release = (version: number) => ({
	tag_name: 'v' + version,
	published_at: `2026-12-0${version}T23:59:00Z`,
	assets: [
		{
			name: 'GPeeks.dmg',
			browser_download_url: asset(version),
			size: 8353157,
		},
	],
	body: 'See Assets.\r\n## Changelog\r\n### Added\r\n- A **route** <script>',
});
afterEach(() => {
	vi.unstubAllGlobals();
});

test('only published Mac releases, newest first, with their own assets and notes', async () => {
	vi.stubGlobal('fetch', async () =>
		Response.json([
			release(1),
			{ ...release(3), draft: true },
			{ ...release(4), prerelease: true },
			{ ...release(5), assets: [] },
			release(2),
		]),
	);
	const result = await releases(repository);
	assert.deepEqual(
		result.map((r) => r.href),
		[asset(2), asset(1)],
	);
	assert.equal(result[0].version, '2');
	assert.equal(result[0].date, '2 December 2026');
	assert.equal(result[0].size, '8.4 MB');
	assert.match(result[0].notes, /<strong>route<\/strong>/);
	assert.doesNotMatch(result[0].notes, /Assets|Changelog|<script>/);
});

test('a DMG from another repository is excluded even when its filename matches', async () => {
	const other = release(2);
	other.assets[0].browser_download_url =
		'https://github.com/other/GPeeks/releases/download/v2/GPeeks.dmg';
	vi.stubGlobal('fetch', async () => Response.json([other, release(1)]));
	assert.deepEqual(
		(await releases(repository)).map((r) => r.href),
		[asset(1)],
	);
});

test('a full page of drafts still leads to the next page of published downloads', async () => {
	const fetch = vi
		.fn()
		.mockResolvedValueOnce(
			Response.json(Array(100).fill({ ...release(1), draft: true })),
		)
		.mockResolvedValueOnce(Response.json([{ ...release(2), body: null }]));
	vi.stubGlobal('fetch', fetch);
	const result = await releases(repository);
	assert.deepEqual(
		result.map((r) => r.href),
		[asset(2)],
	);
	assert.equal(result[0].notes, '');
	assert.deepEqual(
		fetch.mock.calls.map(([url]) => new URL(url).searchParams.get('page')),
		['1', '2'],
	);
});

test('a failed second page rejects the incomplete release list', async () => {
	const first = Array(100).fill(release(1));
	const fetch = vi
		.fn()
		.mockResolvedValueOnce(Response.json(first))
		.mockResolvedValueOnce(Response.json([], { status: 503 }));
	vi.stubGlobal('fetch', fetch);
	await assert.rejects(releases(repository), /503/);
});

test('the update feed and first paragraph describe the published DMG', async () => {
	const current = {
		...release(3),
		tag_name: 'v1.10.2',
		body: 'Install it.\n\n<!-- gpeeks-update {"minimumMacOS":"15.2","reader":2,"writer":3} -->\n\n## Changelog\n\nA **new** route with [links](https://example.org)\nand <script>.\n\nExtra details.\n\n### All changes in detail\n- Item',
	};
	vi.stubGlobal('fetch', async () =>
		Response.json([
			current,
			{ ...release(4), prerelease: true },
			{ ...release(2), tag_name: 'v1.0' },
		]),
	);
	const [latest, original] = await releases(repository);
	assert.deepEqual(latest.update, {
		version: '1.10.2',
		published: '2026-12-03',
		minimumMacOS: '15.2',
		reader: 2,
		writer: 3,
	});
	assert.equal(latest.summary, 'A new route with links and <script>.');
	assert.equal(original.update?.reader, 1);
	assert.equal(original.update?.minimumMacOS, '14.0');
});

test('missing or broken release metadata cannot advertise an update', async () => {
	vi.stubGlobal('fetch', async () =>
		Response.json([
			{
				...release(3),
				tag_name: 'v1.3',
				body: '<!-- gpeeks-update {invalid} -->',
			},
			{ ...release(2), tag_name: 'v1.2' },
			{
				...release(1),
				tag_name: 'v1.1',
				body: '<!-- gpeeks-update {"minimumMacOS":"14.0","reader":0,"writer":1} -->',
			},
		]),
	);
	for (const item of await releases(repository))
		assert.equal(item.update, null);
});
