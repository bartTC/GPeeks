import assert from 'node:assert/strict';
import { test, vi } from 'vitest';
import { releases } from '../../src/releases.ts';

test('only published Mac releases, newest first, with their own assets and notes', async ({
	onTestFinished,
}) => {
	onTestFinished(() => {
		vi.unstubAllGlobals();
	});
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
