// Exercise the built preview on loopback. A local child stands in for ngrok.
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import {
  mkdirSync,
  mkdtempSync,
  rmSync,
  writeFileSync,
  symlinkSync
} from 'node:fs';
import { type Server } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, expect, test, vi } from 'vitest';
import { phoneUrl, renderQR, terminalQR } from '../tools/phone.ts';
import {
  Preview,
  listen,
  localUrls,
  monitorTunnel,
  options,
  previewServer,
  sources,
  tunnelUrl
} from '../tools/preview.ts';

const servers: Server[] = [];
const folders: string[] = [];
const host = '127.0.0.1';

afterEach(async () => {
  vi.restoreAllMocks();
  for (const server of servers.splice(0)) {
    server.closeAllConnections();
    await new Promise<void>((resolve) => server.close(() => resolve()));
  }
  for (const dir of folders.splice(0))
    rmSync(dir, { recursive: true, force: true });
});

function fixture() {
  const base = mkdtempSync(join(tmpdir(), 'companion-preview-'));
  folders.push(base);
  const app = join(base, 'Companion');
  for (const folder of ['src', 'public', 'tools'])
    mkdirSync(join(app, folder), { recursive: true });
  writeFileSync(join(app, 'src/index.html'), 'first');
  writeFileSync(join(app, '.env.local'), 'private');
  writeFileSync(
    join(base, 'Justfile'),
    [
      '_companion_build mode="":',
      '    mkdir -p Companion/dist',
      '    cp Companion/src/* Companion/dist/',
      '    test ! -f Companion/src/broken',
      '    if [ "{{mode}}" = sim ]; then mv Companion/dist Companion/dist-demo; fi',
      ''
    ].join('\n')
  );
  return { base, app };
}

async function serve(server: Server, preferred = 0) {
  servers.push(server);
  const port = await listen(server, host, preferred);
  return { port, origin: 'http://' + host + ':' + port };
}

test('local and tunnel modes accept preview options in either order and reject duplicates', () => {
  expect(options(['run'])).toEqual({ mode: 'device', tunnel: false });
  expect(options(['run', 'ngrok'])).toEqual({ mode: 'device', tunnel: true });
  expect(() => options(['run', 'sim'])).toThrow('run');
  expect(() => options(['fonts', 'run'])).toThrow('run');
  expect(options(['ngrok'])).toEqual({ mode: 'device', tunnel: true });
  for (const mode of ['sim', 'fonts']) {
    expect(options([mode])).toEqual({ mode, tunnel: false });
    expect(options(['ngrok', mode])).toEqual({ mode, tunnel: true });
    expect(options([mode, 'ngrok'])).toEqual({ mode, tunnel: true });
    expect(() => options([mode, mode])).toThrow('Usage');
  }
  expect(options(['sim', 'fonts'])).toEqual({ mode: 'fonts', tunnel: false });
  expect(() => options(['run', 'unknown'])).toThrow(
    'Unknown preview option "unknown"'
  );
  for (const args of [
    ['sim', 'sim'],
    ['ngrok', 'ngrok']
  ])
    expect(() => options(args)).toThrow('at most once');
});

test('a failed rebuild keeps the entire previous release until the next success', async () => {
  const { base, app } = fixture();
  const preview = new Preview('device', base);
  const { signal } = new AbortController();
  await preview.build(signal);
  const first = preview.files;
  writeFileSync(join(app, 'src/index.html'), 'second');
  writeFileSync(join(app, 'src/broken'), '');
  await expect(preview.build(signal)).rejects.toThrow();
  expect(preview.files).toBe(first);
  expect(preview.files.get('/')?.toString()).toBe('first');
  rmSync(join(app, 'src/broken'));
  await preview.build(signal);
  expect(preview.files.get('/')?.toString()).toBe('second');
});

test('simulator inputs and public paths stay separate from the installed app', async () => {
  const { base, app } = fixture();
  mkdirSync(join(base, 'Fixtures/waypoints'), { recursive: true });
  writeFileSync(join(base, 'Fixtures/waypoints/evening-ride.gpx'), 'route');
  symlinkSync(join(app, 'src/index.html'), join(app, 'public/icon.svg'));
  const preview = new Preview('sim', base);
  await preview.build(new AbortController().signal);
  expect([...preview.files.keys()].sort()).toEqual([
    '/sim/',
    '/sim/index.html'
  ]);
  const inputs = sources(base, false);
  for (const file of ['src/index.html', 'public/icon.svg', '.env.local'])
    expect(inputs.has(file)).toBe(true);
  for (const file of [
    'dist/index.html',
    'dist-demo/index.html',
    '../Fixtures/waypoints/evening-ride.gpx'
  ])
    expect(inputs.has(file)).toBe(false);
  expect(
    sources(base, true).has('../Fixtures/waypoints/evening-ride.gpx')
  ).toBe(true);
});

test('font controls open around the ordinary simulator on a separate port', async () => {
  const { base, app } = fixture();
  writeFileSync(join(app, 'src/fonts.html'), 'controls');
  const preview = new Preview('fonts', base);
  await preview.build(new AbortController().signal);
  expect(preview.port).toBe(8768);
  expect(preview.landing).toBe('/sim/fonts.html');
  const { origin } = await serve(previewServer(preview));
  for (const [url, text] of [
    [preview.landing, 'controls'],
    ['/sim/', 'first']
  ]) {
    const response = await fetch(origin + url);
    expect(await response.text()).toBe(text);
  }
});

test('the Vite QR uses the first LAN URL and the actual port', () => {
  const network = [
    'http://192.168.139.3:8768/',
    'http://10.0.0.36:8768/',
    'http://10.0.0.49:8768/'
  ];
  expect(
    phoneUrl({ network, networkInterfaceNames: ['bridge100', 'en0', 'en8'] })
  ).toBe(network[1]);
  expect(phoneUrl({ network: [] })).toBeUndefined();
  expect(
    phoneUrl({ network, networkInterfaceNames: ['utun3'] })
  ).toBeUndefined();
});

test('only usable Wi-Fi and Ethernet IPv4 addresses are advertised', () => {
  const network = [
    'http://127.0.0.1/',
    'http://[::1]/',
    'http://169.254.1.1/',
    'http://10.0.0.36/',
    'http://10.4.0.1/'
  ];
  const names = ['lo0', 'en0', 'en1', 'en2', 'utun3'];
  expect(phoneUrl({ network, networkInterfaceNames: names })).toBe(network[3]);
  expect(
    phoneUrl({ network: network.slice(0, 3), networkInterfaceNames: names })
  ).toBeUndefined();
});

test('a busy preview port is replaced in both simulator URLs', async () => {
  const preview = { landing: '/sim/', files: new Map<string, Buffer>() };
  const busy = await serve(previewServer(preview));
  const { port } = await serve(previewServer(preview), busy.port);
  expect(port).not.toBe(busy.port);
  const urls = localUrls(port, '/sim/', {
    en0: [
      {
        address: '10.0.0.36',
        family: 'IPv4',
        internal: false,
        netmask: '255.255.255.0',
        mac: '',
        cidr: null
      }
    ]
  });
  expect(urls).toEqual({
    local: 'http://localhost:' + port + '/sim/',
    phone: 'http://10.0.0.36:' + port + '/sim/'
  });
});

test('the QR grants access to the current tunnel only, including HEAD requests', async () => {
  const preview = {
    landing: '/',
    files: new Map([['/', Buffer.from('Preview')]])
  };
  const { origin } = await serve(previewServer(preview, 'test-ticket'));
  const get = (path: string, cookie = '', method = 'GET') =>
    fetch(origin + path, { headers: { cookie }, redirect: 'manual', method });
  expect((await get('/')).status).toBe(404);
  expect((await get('/', '', 'HEAD')).status).toBe(404);
  expect((await get('/start/wrong')).status).toBe(404);
  const response = await get('/start/test-ticket');
  expect(response.status).toBe(303);
  expect(response.headers.get('location')).toBe('/');
  expect(response.headers.get('referrer-policy')).toBe('no-referrer');
  expect(response.headers.get('cache-control')).toBe('no-store');
  const cookie = response.headers.get('set-cookie')!;
  expect(cookie).toBe(
    '__Host-companion=test-ticket; Secure; HttpOnly; SameSite=Lax; Path=/'
  );
  const session = cookie.split(';')[0];
  expect(await (await get('/', 'other=1; ' + session)).text()).toBe('Preview');
  expect((await get('/', session + '-wrong')).status).toBe(404);
  expect((await get('/.env.local', session)).status).toBe(404);
  const next = await serve(
    previewServer({ ...preview, landing: '/sim/' }, 'next-ticket')
  );
  expect(
    (await fetch(next.origin + '/', { headers: { cookie: session } })).status
  ).toBe(404);
  expect(
    (
      await fetch(next.origin + '/start/next-ticket', { redirect: 'manual' })
    ).headers.get('location')
  ).toBe('/sim/');
});

test('only HTTPS tunnel events supply a QR URL', () => {
  for (const line of [
    'not json',
    'null',
    '{"msg":"started tunnel","url":"http://localhost"}',
    '{"msg":"see docs","url":"https://ngrok.com/docs"}'
  ])
    expect(tunnelUrl(line)).toBeUndefined();
  for (const msg of ['started endpoint', 'started tunnel'])
    expect(
      tunnelUrl(JSON.stringify({ msg, url: 'https://example.ngrok.app/' }))
    ).toBe('https://example.ngrok.app');
});

function fakeAgent(script: string) {
  return spawn(process.execPath, ['-e', script], {
    stdio: ['ignore', 'pipe', 'inherit']
  });
}

test('a clean exit without a public URL still fails', async () => {
  const log = vi.spyOn(console, 'log').mockImplementation(() => {});
  const agent = fakeAgent(
    "console.log(JSON.stringify({msg:'started tunnel',url:'http://localhost'}))"
  );
  await expect(
    monitorTunnel(agent, 'ticket', new AbortController().signal)
  ).rejects.toThrow('could not serve');
  expect(log).not.toHaveBeenCalled();
});

test('an interrupted tunnel reaps a child that ignores termination', async () => {
  const controller = new AbortController();
  const agent = fakeAgent(
    "process.on('SIGTERM',()=>{}); setInterval(()=>{},1000); console.log('ready')"
  );
  const ready = once(agent.stdout, 'data');
  const result = monitorTunnel(agent, 'ticket', controller.signal);
  try {
    await ready;
    controller.abort();
    await result;
    expect(agent.signalCode).toBe('SIGKILL');
  } finally {
    if (!agent.signalCode) agent.kill('SIGKILL');
  }
}, 10000);

test('the Swift QR has a white margin and three finder patterns', async ({
  skip
}) => {
  skip(process.platform !== 'darwin', 'needs Swift and Core Image');
  const code = await renderQR('http://10.0.0.36:8765/', 120000);
  const pixels = code
    .trimEnd()
    .split('\n')
    .flatMap((line) => {
      const row = line.split('m')[1].split('\x1b')[0];
      return ['▀█', '▄█'].map((black) =>
        [...row].map((c) => (black.includes(c) ? '#' : '.')).join('')
      );
    });
  const border = pixels.findIndex((row) => row.includes('#'));
  expect(border).toBeGreaterThanOrEqual(4);
  expect(
    pixels.every((row) => row.startsWith('....') && row.endsWith('....'))
  ).toBe(true);
  expect(pixels.slice(-4).every((row) => !row.includes('#'))).toBe(true);
  const far = pixels[0].length - border - 7;
  for (const [y, x] of [
    [border, border],
    [border, far],
    [far, border]
  ]) {
    expect(pixels[y].slice(x, x + 7)).toBe('#######');
    expect(pixels[y + 3].slice(x, x + 7)).toBe('#.###.#');
  }
}, 125000);

test('QR errors leave the link usable', async () => {
  for (const reason of ['missing', 'timeout', 'failed']) {
    const render = vi.fn().mockRejectedValue(new Error(reason));
    expect(await terminalQR('http://localhost/', render)).toBe('');
    expect(render).toHaveBeenCalledWith('http://localhost/', 10000);
  }
});

test('the preview serves only the package, including HEAD and manifest requests', async () => {
  const { base, app } = fixture();
  writeFileSync(join(app, 'src/manifest.webmanifest'), '{"start_url":"./"}');
  writeFileSync(join(app, 'src/sw.js'), 'const version = "test";');
  writeFileSync(join(app, 'README.md'), 'private');
  writeFileSync(join(app, 'DESIGN.md'), 'private');
  const preview = new Preview('device', base);
  await preview.build(new AbortController().signal);
  const { origin } = await serve(previewServer(preview));
  const manifest = await fetch(origin + '/manifest.webmanifest?v=1');
  expect(manifest.headers.get('content-type')).toBe(
    'application/manifest+json'
  );
  expect(await manifest.json()).toEqual({ start_url: './' });
  const head = await fetch(origin + '/sw.js', { method: 'HEAD' });
  expect(head.headers.get('content-type')).toContain('javascript');
  expect(head.headers.get('cache-control')).toBe('no-store');
  expect(await head.text()).toBe('');
  expect(Number(head.headers.get('content-length'))).toBe(
    (await (await fetch(origin + '/sw.js')).arrayBuffer()).byteLength
  );
  for (const path of [
    '/DESIGN.md',
    '/README.md',
    '/.env.local',
    '/unknown.js',
    '/%zz',
    '/sim/'
  ])
    expect((await fetch(origin + path)).status).toBe(404);
  expect((await fetch(origin + '/', { method: 'POST' })).status).toBe(404);
});

test('the watcher publishes new bundles without restarting the server', async () => {
  const { base, app } = fixture();
  const preview = new Preview('device', base);
  const controller = new AbortController();
  await preview.build(controller.signal);
  const { origin } = await serve(previewServer(preview));
  const watcher = preview.watch(controller.signal);
  try {
    expect(await (await fetch(origin + '/')).text()).toBe('first');
    writeFileSync(join(app, 'src/index-new.js'), 'second');
    await vi.waitFor(
      async () =>
        expect(await (await fetch(origin + '/index-new.js')).text()).toBe(
          'second'
        ),
      { timeout: 5000, interval: 100 }
    );
    expect((await fetch(origin + '/.env.local')).status).toBe(404);
  } finally {
    controller.abort();
    await watcher;
  }
}, 10000);
