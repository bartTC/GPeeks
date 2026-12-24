import { configDefaults, defineConfig } from 'vitest/config';
import { resolve } from 'node:path';

export default defineConfig({
	test: {
		// Limit concurrent WebKit processes on small CI runners.
		maxWorkers: 3,
		// Browser tests do not import the components they exercise.
		forceRerunTriggers: [
			...configDefaults.forceRerunTriggers,
			resolve('src/**'),
			resolve('public/**'),
			resolve('../Documentation/**'),
		],
		projects: [
			{ test: { name: 'unit', include: ['tests/unit/**/*.test.ts'] } },
			{ test: { name: 'build', include: ['tests/build/**/*.test.ts'] } },
			{
				test: {
					name: 'browser',
					include: ['tests/browser/**/*.test.ts'],
					globalSetup: ['tests/support/server.ts'],
					testTimeout: 60_000,
					hookTimeout: 30_000,
				},
			},
		],
	},
});
