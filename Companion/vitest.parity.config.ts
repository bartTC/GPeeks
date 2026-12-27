/**
 * The comparison with the Mac app, run by `just gpx parity`. It is apart from
 * vitest.config.ts because it needs the report of the Mac app, which the
 * Companion tests have to pass without.
 */
import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['tests/parity/*.test.ts'],
    environment: 'node',
    globalSetup: ['tests/parity/setup.ts'],
    hookTimeout: 120_000
  }
});
