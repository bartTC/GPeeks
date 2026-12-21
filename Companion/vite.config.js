import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig, loadEnv } from 'vite';

const here = import.meta.dirname;
const hash = data => createHash('sha256').update(data);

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
      const worker = readFileSync(source, 'utf8')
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
      __MAPKIT_TOKEN__: JSON.stringify(env.GPEEKS_MAPKIT_TOKEN?.trim() || ''),
    },
    server: {
      port: 8767,
      fs: {
        allow: [here, resolve(here, '../Website/public'), resolve(here, '../Design/AppIcon.icon/Assets')],
      },
    },
    build: {
      outDir: resolve(here, '../.build/companion'),
      emptyOutDir: true,
      assetsDir: '',
    },
  };
});
