/** Build the installable app or the standalone simulator and serve local previews. */
import { execFile, execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { defineConfig, loadEnv } from 'vite';

const here = import.meta.dirname;
const hash = (data) => createHash('sha256').update(data);

/**
 * The LAN address of the preview, for opening it on a phone.
 *
 * Vite resolves the port after binding. Prefer the first Mac Wi-Fi or
 * Ethernet address and skip bridges, VPNs and link-local addresses.
 */
export function phoneUrl({ network, networkInterfaceNames }) {
  return network.find(
    (url, i) =>
      /^en\d+$/.test(networkInterfaceNames?.[i]) &&
      !new URL(url).hostname.startsWith('169.254.')
  );
}

/** Prints a QR code of the LAN address when the preview starts in a terminal on a Mac. */
function phonePreview() {
  return {
    name: 'companion-phone-preview',
    apply: 'serve',
    configureServer(server) {
      if (!process.stdout.isTTY || process.platform !== 'darwin') return;
      server.httpServer?.once('listening', () => {
        const url = phoneUrl(server.resolvedUrls);
        if (!url) return;
        const script = resolve(here, '../Tools/companion-qr.swift');
        execFile('swift', [script, url], { timeout: 10000 }, (error, code) => {
          if (!error && server.httpServer?.listening)
            process.stdout.write(`\n  iPhone → ${url}\n${code}`);
        });
      });
    }
  };
}

/** The short commit of the build: Cloudflare Pages' commit, else git's, else "local". */
function revision() {
  const sha = process.env.CF_PAGES_COMMIT_SHA;
  if (/^[a-f0-9]{7,40}$/i.test(sha)) return sha.slice(0, 7);
  try {
    return execFileSync('git', ['rev-parse', '--short=7', 'HEAD'], {
      cwd: here,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore']
    }).trim();
  } catch {
    return 'local';
  }
}

/**
 * Writes the service worker with the list of every built file and its
 * SHA-256, once the bundle is written.
 *
 * Hash the final bundles and public files, including the icons and manifest.
 * The worker itself belongs to the version but cannot include its own
 * digest, so its version is a hash of the finished worker.
 */
function offlineWorker() {
  let source;
  return {
    name: 'companion-offline',
    apply: 'build',
    enforce: 'post',
    configResolved(config) {
      source = resolve(config.root, 'sw.js');
    },
    writeBundle({ dir: out }) {
      const assets = {};
      for (const name of readdirSync(out).sort()) {
        const data = readFileSync(resolve(out, name));
        assets[name] = 'sha256-' + hash(data).digest('base64');
      }
      // The LAN preview has no worker. Stamp its HTML with a content ID so
      // rebuilding uncommitted changes is visible even at the same revision.
      const template = readFileSync(source, 'utf8');
      const build = hash(template + JSON.stringify(assets))
        .digest('hex')
        .slice(0, 16);
      const index = resolve(out, 'index.html');
      const html = readFileSync(index, 'utf8').replace(
        '<html ',
        `<html data-build="${build}" `
      );
      writeFileSync(index, html);
      assets['index.html'] = 'sha256-' + hash(html).digest('base64');
      const worker = template.replace(
        '__ASSETS__',
        JSON.stringify(assets, null, 2)
      );
      const version = hash(worker).digest('hex').slice(0, 16);
      writeFileSync(
        resolve(out, 'sw.js'),
        worker.replace('__VERSION__', version)
      );
    }
  };
}

/**
 * The ordinary build is the installable app. The "demo" mode builds the
 * simulator: `#ride-runtime` is the simulator's, with no manifest, no service
 * worker and a separate, optional Maps token.
 */
export default defineConfig(({ mode }) => {
  const demo = mode === 'demo';
  const mapKey = demo ? 'GPEEKS_SIM_MAPKIT_TOKEN' : 'GPEEKS_MAPKIT_TOKEN';
  const env = loadEnv(mode, here, mapKey);
  return {
    root: resolve(here, 'src'),
    base: './',
    publicDir: resolve(here, 'public'),
    envDir: here,
    resolve: {
      alias: {
        '#ride-runtime': resolve(
          here,
          demo ? 'src/simulator/demo.ts' : 'src/lib/device.ts'
        )
      }
    },
    plugins: [
      svelte(),
      phonePreview(),
      demo
        ? {
            name: 'companion-demo',
            transformIndexHtml: (html) =>
              html.replace(/<link rel="manifest"[^>]*>/, '')
          }
        : offlineWorker()
    ],
    define: {
      __DEMO__: demo,
      __REVISION__: JSON.stringify(revision()),
      __MAPKIT_TOKEN__: JSON.stringify(env[mapKey]?.trim() || '')
    },
    server: {
      port: 8767,
      fs: {
        allow: [
          here,
          resolve(here, '../Website/public'),
          resolve(here, '../Design/AppIcon.icon/Assets')
        ]
      }
    },
    build: {
      outDir: resolve(here, demo ? 'dist-demo' : 'dist'),
      emptyOutDir: true,
      assetsDir: ''
    }
  };
});
