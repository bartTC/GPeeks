/**
 * The Companion tests. `build` checks the Vite builds and phone preview.
 * `unit` runs pure functions of `src/lib` in Node. `app` drives the built
 * app in WebKit through Playwright, one server and one browser per file,
 * against releases built once per run.
 */
import { fileURLToPath } from 'node:url';
import { configDefaults, defineConfig } from 'vitest/config';

// Absolute, so that the copies of src the tests build from do not count.
const app = (folder: string) =>
  fileURLToPath(new URL(`./${folder}/`, import.meta.url)) + '**';

export default defineConfig({
  test: {
    // The app tests import nothing from src, so changes there would not rerun them.
    forceRerunTriggers: [
      ...configDefaults.forceRerunTriggers,
      app('src'),
      app('public')
    ],
    projects: [
      {
        test: {
          name: 'build',
          include: ['tests/build.test.ts', 'tests/preview.test.ts'],
          environment: 'node',
          testTimeout: 60_000
        }
      },
      {
        test: {
          name: 'unit',
          include: ['tests/unit/**/*.test.ts'],
          environment: 'node'
        }
      },
      {
        test: {
          name: 'app',
          include: ['tests/app/**/*.test.ts'],
          environment: 'node',
          globalSetup: ['tests/support/releases.ts'],
          testTimeout: 60_000,
          hookTimeout: 120_000
        }
      }
    ]
  }
});
