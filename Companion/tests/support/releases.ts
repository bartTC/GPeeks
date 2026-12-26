/**
 * Builds every release the app tests publish, once per run, before any test
 * starts.
 *
 * A test build differs from a shipped one in two ways: its title starts with
 * the release name, so a test can tell which release a page runs, and it
 * exposes the app's modules as `window.rideTest`, so a test can read the
 * model and call the code it checks. A broken release has its stylesheet
 * replaced after the build, which no longer matches the integrity the
 * service worker expects. The releases are read only by the tests; each test
 * file serves them from a server of its own.
 */
import {
  cp,
  mkdtemp,
  readFile,
  readdir,
  rm,
  writeFile
} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import type { TestProject } from 'vitest/node';
import { build } from './build.ts';
import { APP } from './paths.ts';

export const releases = {
  original: {},
  demo: { demo: true },
  sim: { demo: true },
  reloaded: {},
  manual: {},
  'broken-reload': { broken: true },
  fixed: {},
  apple: { mapToken: 'test-token' },
  incomplete: { broken: true },
  updated: {}
} satisfies Record<
  string,
  { demo?: boolean; broken?: boolean; mapToken?: string }
>;

export type Release = keyof typeof releases;

declare module 'vitest' {
  export interface ProvidedContext {
    releases: string;
  }
}

const modules = ['forecast', 'gpx', 'position', 'storage', 'track'];

async function buildRelease(
  folder: string,
  version: string,
  options: { demo?: boolean; broken?: boolean; mapToken?: string }
) {
  const output = path.join(folder, version);
  // The copy has to sit in the app folder, where the config's relative paths resolve.
  const tmp = await mkdtemp(path.join(APP, '.release-'));
  try {
    const source = path.join(tmp, 'src');
    await cp(path.join(APP, 'src'), source, { recursive: true });
    const index = path.join(source, 'index.html');
    let imports = modules
      .map((name) => `import * as ${name}Module from "./lib/${name}.ts";`)
      .join('');
    imports += 'import * as locationModule from "./state/location.svelte.ts";';
    imports += 'import { ride as app } from "./state/ride.svelte.ts";';
    let exports =
      'app, location: locationModule, ' +
      modules.map((name) => `${name}: ${name}Module`).join(', ');
    if (options.demo) {
      imports += 'import { clock, demoRide } from "#ride-runtime";';
      exports += ', clock, demoRide';
    }
    const bridge = `<script type="module">${imports}window.rideTest = {${exports}}</script>`;
    const html = (await readFile(index, 'utf8')).replace(
      '<title>',
      `<title>${version} `
    );
    await writeFile(index, html.replace('</body>', bridge + '</body>'));
    await build(output, {
      source,
      mapToken: options.mapToken,
      demo: options.demo
    });
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
  if (options.broken) {
    const css = (await readdir(output)).find((name) => name.endsWith('.css'))!;
    await writeFile(path.join(output, css), '/* wrong version */');
  }
}

async function buildAll(folder: string, versions: Release[]) {
  await Promise.all(
    versions.map(async (version) => {
      await rm(path.join(folder, version), { recursive: true, force: true });
      await buildRelease(folder, version, releases[version]);
    })
  );
}

/** Builds the named releases for the tests of a project and removes them afterwards. */
export async function provideReleases(
  project: TestProject,
  versions: Release[]
) {
  const folder = await mkdtemp(path.join(os.tmpdir(), 'companion-releases-'));
  await buildAll(folder, versions);
  project.provide('releases', folder);
  // In watch mode a change to src reruns the tests (forceRerunTriggers in
  // vitest.config.ts); they must then see the changed app, not the first build.
  project.onTestsRerun(() => buildAll(folder, versions));
  return () => rm(folder, { recursive: true, force: true });
}

export default (project: TestProject) =>
  provideReleases(project, Object.keys(releases) as Release[]);
