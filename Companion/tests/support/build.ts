/**
 * Builds isolated copies of the Companion with the same Vite config as the
 * shipped app, so a test sees exactly what a rider's phone would load.
 */
import { execFile } from 'node:child_process';
import path from 'node:path';
import { promisify } from 'node:util';
import { APP } from './paths.ts';

const run = promisify(execFile);

export interface BuildOptions {
  /** A copy of `src` to build instead of the real one. */
  source?: string;
  /** The MapKit token baked into the bundle; empty by default, as in CI. */
  mapToken?: string;
  /** Override local simulator credentials even when testing the token-free build. */
  simMapToken?: string;
  /** Builds the simulator, as `just companion-build sim` does. */
  demo?: boolean;
}

export async function build(
  output: string,
  { source, mapToken = '', simMapToken = '', demo = false }: BuildOptions = {}
) {
  const args = ['build'];
  if (demo) args.push('--mode', 'demo');
  if (source) args.push(source);
  args.push('--config', path.join(APP, 'vite.config.js'), '--outDir', output);
  // Vitest sets NODE_ENV to "test", and Vite would then build without
  // import.meta.env.PROD: no service worker. Build as a release would.
  const env: Record<string, string | undefined> = {
    ...process.env,
    GPEEKS_MAPKIT_TOKEN: mapToken,
    GPEEKS_SIM_MAPKIT_TOKEN: simMapToken
  };
  for (const name of Object.keys(env))
    if (name === 'NODE_ENV' || name.startsWith('VITEST')) delete env[name];
  try {
    await run(path.join(APP, 'node_modules/.bin/vite'), args, {
      cwd: APP,
      env
    });
  } catch (error) {
    const { stdout = '', stderr = '' } = error as {
      stdout?: string;
      stderr?: string;
    };
    throw new Error(`vite build failed\n${stdout}${stderr}`);
  }
}
