// What `vite build` writes for the installable app and for the simulator.
import { createHash } from 'node:crypto';
import {
  cp,
  lstat,
  mkdtemp,
  readFile,
  readdir,
  rm,
  stat,
  writeFile
} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { build } from './support/build.ts';
import { APP, ROOT } from './support/paths.ts';

let folder: string;
let output: string;

beforeEach(async () => {
  folder = await mkdtemp(path.join(os.tmpdir(), 'companion-build-'));
  output = path.join(folder, 'app');
  await build(output);
});

afterEach(() => rm(folder, { recursive: true, force: true }));

const read = (name: string) => readFile(path.join(output, name), 'utf8');
const isFile = (file: string) =>
  stat(file).then(
    (info) => info.isFile(),
    () => false
  );
/** Width and height from a PNG header. */
const pngSize = (data: Buffer) => [
  data.readUInt32BE(16),
  data.readUInt32BE(20)
];
const scripts = async (directory: string) =>
  (await readdir(directory))
    .filter((name) => name.endsWith('.js'))
    .map((name) => path.join(directory, name));

test('installable app has only its own files', async () => {
  const manifest = JSON.parse(await read('manifest.webmanifest'));
  expect(manifest.start_url).toBe('./');
  expect(manifest.scope).toBe('./');
  expect(manifest.display).toBe('standalone');
  expect(manifest.orientation).toBe('portrait');
  const sizes = new Set<number>();
  for (const icon of manifest.icons) {
    const [width, height] = pngSize(
      await readFile(path.join(output, icon.src))
    );
    expect(icon.sizes).toBe(`${width}x${height}`);
    sizes.add(width);
  }
  expect(sizes.has(192) && sizes.has(512)).toBe(true);
  const html = await read('index.html');
  expect(html).toContain('rel="manifest"');
  expect(html).toContain('rel="apple-touch-icon"');
  const bundle = (await readdir(output)).find((name) =>
    /^index-.*\.js$/.test(name)
  )!;
  expect(await read(bundle)).toContain('Open GPX');
  expect(html).not.toMatch(/\.md\b/i);
  expect(
    (await readdir(output)).filter((name) => name.endsWith('.md'))
  ).toEqual([]);
  for (const [, file] of html.matchAll(/(?:src|href)="([^"]+)"/g)) {
    expect(file.startsWith('./'), file).toBe(true);
    expect(await isFile(path.join(output, file)), file).toBe(true);
  }
});

test('bundles and home screen artwork', async () => {
  const html = await read('index.html');
  expect(html).toMatch(/src="\.\/index-[^"]+\.js"/);
  expect(html).toMatch(/href="\.\/index-[^"]+\.css"/);
  const bundle = (await scripts(output)).find(
    (file) => path.basename(file) !== 'sw.js'
  )!;
  expect(await readFile(bundle, 'utf8')).not.toContain('rideTest');
  expect(await isFile(path.join(output, 'app.js'))).toBe(false);
  for (const name of ['apple-touch-icon.png', 'favicon.svg', 'favicon.ico']) {
    expect(html).toContain(`href="./${name}"`);
  }
  for (const name of [
    'apple-touch-icon.png',
    'favicon.svg',
    'favicon.ico',
    'icon-192.png',
    'icon-512.png',
    'contours.svg'
  ]) {
    const file = path.join(output, name);
    const group = name === 'contours.svg' ? 'Artwork' : 'Icons';
    const original = path.join(ROOT, 'Shared', group, name);
    expect((await lstat(file)).isFile(), name).toBe(true);
    expect((await readFile(file)).equals(await readFile(original)), name).toBe(
      true
    );
  }
  expect(
    pngSize(await readFile(path.join(output, 'apple-touch-icon.png')))
  ).toEqual([180, 180]);
});

test('demo build keeps the device and test route separate', async () => {
  const demo = path.join(folder, 'demo');
  await build(demo, { demo: true, mapToken: 'production-token-marker' });
  expect(await isFile(path.join(demo, 'sw.js'))).toBe(false);
  expect(await readFile(path.join(demo, 'index.html'), 'utf8')).not.toContain(
    'rel="manifest"'
  );
  expect(await isFile(path.join(output, 'sw.js'))).toBe(true);
  expect(await isFile(path.join(demo, 'fonts.html'))).toBe(true);
  expect(await isFile(path.join(output, 'fonts.html'))).toBe(false);
  const script = (
    await Promise.all(
      (await scripts(demo)).map((file) => readFile(file, 'utf8'))
    )
  ).join('');
  expect(script).toContain('Evening ride');
  expect(script).toContain('sim-panel');
  expect(script).toContain('Copy CSS');
  expect(script).not.toContain('production-token-marker');
  expect(script).not.toContain('rideTest');
  for (const api of [
    'navigator.geolocation',
    'navigator.serviceWorker',
    'indexedDB.open'
  ]) {
    expect(script).not.toContain(api);
  }
  for (const file of await scripts(output)) {
    const text = await readFile(file, 'utf8');
    expect(text).not.toContain('Evening ride');
    expect(text).not.toContain('sim-panel');
    expect(text).not.toContain('Copy CSS');
  }
});

test('the simulator only loads its own MapKit token', async () => {
  const demo = path.join(folder, 'demo');
  await build(demo, {
    demo: true,
    mapToken: 'device-token-marker',
    simMapToken: 'simulator-token-marker'
  });
  const script = (
    await Promise.all(
      (await scripts(demo)).map((file) => readFile(file, 'utf8'))
    )
  ).join('');
  expect(script).toContain('simulator-token-marker');
  expect(script).not.toContain('device-token-marker');
});

test('offline list covers all app files', async () => {
  const worker = await read('sw.js');
  const assets: Record<string, string> = JSON.parse(
    worker.split('const assets = ')[1].split(';')[0]
  );
  const names = (await readdir(output)).filter((name) => name !== 'sw.js');
  expect(new Set(Object.keys(assets))).toEqual(new Set(names));
  for (const [name, integrity] of Object.entries(assets)) {
    const digest = createHash('sha256')
      .update(await readFile(path.join(output, name)))
      .digest('base64');
    expect(integrity).toBe('sha256-' + digest);
  }
});

test('cache version tracks content', async () => {
  const worker = path.join(output, 'sw.js');
  let before = await readFile(worker, 'utf8');
  await build(output);
  expect(await readFile(worker, 'utf8')).toBe(before);
  const tmp = await mkdtemp(path.join(APP, '.build-test-'));
  try {
    const source = path.join(tmp, 'src');
    await cp(path.join(APP, 'src'), source, { recursive: true });
    for (const [name, change] of [
      ['app.css', 'body { outline: 1px solid red }'],
      ['sw.js', '/* changed */']
    ]) {
      const file = path.join(source, name);
      await writeFile(
        file,
        (await readFile(file, 'utf8')) + '\n' + change + '\n'
      );
      await build(output, { source });
      const after = await readFile(worker, 'utf8');
      expect(before.split('\n')[0]).not.toBe(after.split('\n')[0]);
      before = after;
    }
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});
