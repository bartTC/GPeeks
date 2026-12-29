// Serve the built Companion on the LAN or through a private ngrok link.
import { execFile, spawn, type ChildProcessByStdio } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import { networkInterfaces } from 'node:os';
import { join, resolve } from 'node:path';
import { createInterface } from 'node:readline';
import type { Readable } from 'node:stream';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { phoneUrl, terminalQR } from './phone.ts';
import { serveFiles } from './server.ts';

const root = resolve(import.meta.dirname, '../..');
const run = promisify(execFile);
const usage =
  'Usage: just companion run|sim|fonts [ngrok]\nRun "just companion" to see all commands.';
type Mode = 'device' | 'sim' | 'fonts';

/** The font editor always previews a simulated ride. */
export function options(args: string[]) {
  const unknown = args.find(
    (a) => !['run', 'ngrok', 'sim', 'fonts'].includes(a)
  );
  if (unknown !== undefined)
    throw new Error(`Unknown preview option "${unknown}".\n${usage}`);
  if (new Set(args).size !== args.length)
    throw new Error('Use each option at most once.\n' + usage);
  if (args.includes('run') && (args.includes('sim') || args.includes('fonts')))
    throw new Error('Choose either run or a simulator mode.\n' + usage);
  const mode: Mode = args.includes('fonts')
    ? 'fonts'
    : args.includes('sim')
      ? 'sim'
      : 'device';
  return { mode, tunnel: args.includes('ngrok') };
}

/** Watch inputs only, following the public artwork links to their targets. */
export function sources(base: string, sim: boolean) {
  const app = join(base, 'Companion');
  const paths = [
    'vite.config.js',
    'package.json',
    'tools/phone.ts',
    ...readdirSync(app).filter((n) => n.startsWith('.env'))
  ];
  for (const dir of ['src', 'public']) {
    paths.push(
      ...readdirSync(join(app, dir), { recursive: true, encoding: 'utf8' }).map(
        (n) => join(dir, n)
      )
    );
  }
  if (sim) paths.push('../Fixtures/waypoints/evening-ride.gpx');
  const snapshot = new Map<string, bigint>();
  for (const name of paths) {
    // An editor may rename a file between the directory scan and stat.
    const stat = statSync(join(app, name), {
      bigint: true,
      throwIfNoEntry: false
    });
    if (stat?.isFile()) snapshot.set(name, stat.mtimeNs);
  }
  return snapshot;
}

/** One complete build, replaced only after Vite finishes writing all its files. */
export class Preview {
  base: string;
  sim: boolean;
  port: number;
  landing: string;
  files = new Map<string, Buffer>();
  private previous: Map<string, bigint>;

  constructor(mode: Mode, base = root) {
    this.base = base;
    this.sim = mode !== 'device';
    this.port = { device: 8766, sim: 8767, fonts: 8768 }[mode];
    this.landing = mode === 'fonts' ? '/sim/fonts.html' : this.path;
    this.previous = sources(base, this.sim);
  }

  private get path() {
    return this.sim ? '/sim/' : '/';
  }

  /** Keep serving the last successful snapshot while dist is empty. */
  async build(signal: AbortSignal) {
    const args = this.sim ? ['_companion_build', 'sim'] : ['_companion_build'];
    await run('just', args, { cwd: this.base, signal });
    const dir = join(this.base, 'Companion', this.sim ? 'dist-demo' : 'dist');
    const files = new Map<string, Buffer>();
    for (const file of readdirSync(dir, { withFileTypes: true })) {
      if (file.isFile())
        files.set(this.path + file.name, readFileSync(join(dir, file.name)));
    }
    const index = files.get(this.path + 'index.html');
    if (!index) throw new Error('Missing index.html in ' + dir);
    files.set(this.path, index);
    this.files = files;
  }

  /** Serialize rebuilds. Edits during a build appear in the next scan. */
  async watch(signal: AbortSignal) {
    while (!signal.aborted) {
      await sleep(600, undefined, { signal }).catch(() => {});
      if (signal.aborted) return;
      try {
        const current = sources(this.base, this.sim);
        if (
          current.size === this.previous.size &&
          [...current].every(([name, time]) => this.previous.get(name) === time)
        )
          continue;
        this.previous = current;
        await this.build(signal);
        console.log('Rebuilt. Reload the page or check for an update.');
      } catch (error) {
        if (!signal.aborted)
          console.error(error, 'Keeping the last successful build.');
      }
    }
  }
}

/** A tunnel requires the current run's QR ticket. Never log requests or cookies. */
export function previewServer(
  preview: Pick<Preview, 'landing' | 'files'>,
  ticket?: string
) {
  return createServer((request, response) => {
    if (ticket) {
      const session = '__Host-companion=' + ticket;
      if (
        (request.method === 'GET' || request.method === 'HEAD') &&
        request.url?.split('?')[0] === '/start/' + ticket
      ) {
        response
          .writeHead(303, {
            Location: preview.landing,
            'Set-Cookie': session + '; Secure; HttpOnly; SameSite=Lax; Path=/',
            'Cache-Control': 'no-store',
            'Referrer-Policy': 'no-referrer'
          })
          .end();
        return;
      }
      if (
        !request.headers.cookie
          ?.split(';')
          .some((entry) => entry.trim() === session)
      ) {
        response.writeHead(404).end();
        return;
      }
    }
    serveFiles(request, response, preview.files);
  });
}

/** Fall back to an assigned port only when the preferred port is busy. */
export async function listen(server: Server, host: string, port: number) {
  try {
    await once(server.listen(port, host), 'listening');
  } catch (error) {
    if (!port || (error as NodeJS.ErrnoException).code !== 'EADDRINUSE')
      throw error;
    await once(server.listen(0, host), 'listening');
  }
  return (server.address() as AddressInfo).port;
}

/** Use the actual listening port in both the terminal link and phone QR. */
export function localUrls(
  port: number,
  landing: string,
  interfaces = networkInterfaces()
) {
  const suffix = ':' + port + landing;
  const network: string[] = [];
  const networkInterfaceNames: string[] = [];
  for (const [name, addresses] of Object.entries(interfaces)) {
    for (const entry of addresses ?? []) {
      if (entry.family !== 'IPv4') continue;
      network.push('http://' + entry.address + suffix);
      networkInterfaceNames.push(name);
    }
  }
  return {
    local: 'http://localhost' + suffix,
    phone: phoneUrl({ network, networkInterfaceNames })
  };
}

function showPhone(url: string) {
  console.log('iPhone → ' + url);
  if (process.stdout.isTTY)
    void terminalQR(url).then((code) => process.stdout.write(code));
}

/** Read only public HTTPS endpoints from the ngrok JSON log. */
export function tunnelUrl(line: string) {
  try {
    const log = JSON.parse(line);
    if (log?.msg !== 'started tunnel' && log?.msg !== 'started endpoint')
      return;
    const url = new URL(log.url);
    if (url.protocol === 'https:') return url.href.replace(/\/+$/, '');
  } catch {
    // Ignore diagnostic lines and incomplete URLs.
  }
}

/** Stop the child on interruption, including an agent that ignores SIGTERM. */
export async function monitorTunnel(
  agent: ChildProcessByStdio<null, Readable, null>,
  ticket: string,
  signal: AbortSignal
) {
  let timer: NodeJS.Timeout | undefined;
  const stop = () => {
    agent.kill('SIGTERM');
    timer = setTimeout(() => agent.kill('SIGKILL'), 3000);
  };
  signal.addEventListener('abort', stop, { once: true });
  if (signal.aborted) stop();
  let last: string | undefined;
  const lines = createInterface({ input: agent.stdout });
  lines.on('line', (line) => {
    const url = tunnelUrl(line);
    if (url && url !== last && !signal.aborted) {
      last = url;
      showPhone(url + '/start/' + ticket);
    }
  });
  try {
    const [code] = await once(agent, 'close');
    if (!signal.aborted && (code !== 0 || !last))
      throw new Error(
        'ngrok could not serve the preview. Check ngrok config check and your endpoint.'
      );
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT')
      throw new Error(
        'Install and configure ngrok before running just companion ngrok.'
      );
    throw error;
  } finally {
    lines.close();
    signal.removeEventListener('abort', stop);
    clearTimeout(timer);
  }
}

async function main(args: string[]) {
  if (args.includes('--help') || args.includes('-h')) return console.log(usage);
  const { mode, tunnel } = options(args);
  const controller = new AbortController();
  const { signal } = controller;
  const stop = () => controller.abort();
  process.once('SIGINT', stop);
  process.once('SIGTERM', stop);
  const preview = new Preview(mode);
  const ticket = tunnel ? randomBytes(18).toString('base64url') : undefined;
  const server = previewServer(preview, ticket);
  let watcher: Promise<void> | undefined;
  try {
    console.log('Building Companion' + (preview.sim ? ' simulator' : '') + '…');
    await preview.build(signal);
    const port = ticket
      ? await listen(server, '127.0.0.1', 0)
      : await listen(server, '0.0.0.0', preview.port);
    if (signal.aborted) return;
    watcher = preview.watch(signal);
    if (ticket) {
      console.log(
        'Starting ngrok. Keep the link and QR code private. Press Ctrl+C to stop.'
      );
      const agent = spawn(
        'ngrok',
        [
          'http',
          'http://127.0.0.1:' + port,
          '--inspect=false',
          '--log=stdout',
          '--log-format=json'
        ],
        { stdio: ['ignore', 'pipe', 'inherit'] }
      );
      await monitorTunnel(agent, ticket, signal);
    } else {
      const { local, phone } = localUrls(port, preview.landing);
      console.log('Local → ' + local);
      if (!preview.sim)
        console.log(
          'For iPhone GPS and offline testing, use just companion ngrok.'
        );
      if (phone) showPhone(phone);
      else
        console.log(
          'No Wi-Fi or Ethernet IPv4 address found. Connect and restart for iPhone access.'
        );
      console.log('Press Ctrl+C to stop.');
      await once(signal, 'abort');
    }
  } catch (error) {
    if (!signal.aborted) throw error;
  } finally {
    stop();
    server.close();
    server.closeAllConnections();
    await watcher;
  }
}

if (import.meta.main) {
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
