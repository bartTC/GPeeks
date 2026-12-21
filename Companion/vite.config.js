import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig, loadEnv } from 'vite';

const here = import.meta.dirname;
const hash = data => createHash('sha256').update(data);

function revision() {
  const sha = process.env.CF_PAGES_COMMIT_SHA;
  if (/^[a-f0-9]{7,40}$/i.test(sha)) return sha.slice(0, 7);
  try {
    return execFileSync('git', ['rev-parse', '--short=7', 'HEAD'], {
      cwd: here, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'],
    }).trim();
  } catch { return 'local'; }
}

// Hash the final bundles and public files, including icons and HTML fragments.
// The worker itself belongs to the version but cannot include its own digest.
function offlineWorker() {
  let source;
  return {
    name: 'companion-offline',
    apply: 'build',
    enforce: 'post',
    configResolved(config) { source = resolve(config.root, 'sw.js'); },
    writeBundle({ dir: out }) {
      const assets = {};
      for (const name of readdirSync(out).sort()) {
        const data = readFileSync(resolve(out, name));
        assets[name] = 'sha256-' + hash(data).digest('base64');
      }
      // The LAN preview has no worker. Stamp its HTML with a content ID so
      // rebuilding uncommitted changes is visible even at the same revision.
      const template = readFileSync(source, 'utf8');
      const build = hash(template + JSON.stringify(assets)).digest('hex').slice(0, 16);
      const index = resolve(out, 'index.html');
      const html = readFileSync(index, 'utf8').replace('<html ', `<html data-build="${build}" `);
      writeFileSync(index, html);
      assets['index.html'] = 'sha256-' + hash(html).digest('base64');
      const worker = template
        .replace('__ASSETS__', JSON.stringify(assets, null, 2));
      const version = hash(worker).digest('hex').slice(0, 16);
      writeFileSync(resolve(out, 'sw.js'), worker.replace('__VERSION__', version));
    },
  };
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, here, 'GPEEKS_MAPKIT_TOKEN');
  return {
    root: resolve(here, 'src'),
    base: './',
    publicDir: resolve(here, 'public'),
    envDir: here,
    plugins: [tailwindcss(), offlineWorker()],
    define: {
      __REVISION__: JSON.stringify(revision()),
      __MAPKIT_TOKEN__: JSON.stringify(env.GPEEKS_MAPKIT_TOKEN?.trim() || ''),
    },
    server: {
      port: 8767,
      fs: {
        allow: [here, resolve(here, '../Website/public'), resolve(here, '../Design/AppIcon.icon/Assets')],
      },
    },
    build: {
      outDir: resolve(here, 'dist'),
      emptyOutDir: true,
      assetsDir: '',
    },
  };
});
