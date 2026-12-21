const version = '__VERSION__';
const assets = __ASSETS__;
const scope = self.registration.scope;
const prefix = 'gpeeks-companion:' + scope + ':';
const cacheName = prefix + version;

self.addEventListener('install', event => {
  // A partial deployment must not replace the last complete version.
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    const requests = Object.entries(assets).map(([name, integrity]) =>
      new Request(new URL(name, scope), { cache: 'reload', integrity })
    );
    await cache.addAll(requests);
  })());
});

// Stay in the waiting phase until all pages close or a rider taps Reload.
self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith(prefix) && key !== cacheName) await caches.delete(key);
    }
  })());
});

self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET' || !request.url.startsWith(scope)) return;
  const path = request.url.slice(scope.length).split(/[?#]/, 1)[0];
  const name = path || 'index.html';
  if (!Object.hasOwn(assets, name)) return;
  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    return await cache.match(new URL(name, scope)) || fetch(request);
  })());
});

// An active worker alone does not prove that the browser still has the files.
self.addEventListener('message', event => {
  if (event.data?.type === 'activate-update') {
    event.waitUntil(self.skipWaiting());
    return;
  }
  if (event.data?.type !== 'check-offline') return;
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    const urls = new Set((await cache.keys()).map(request => request.url));
    const ready = Object.keys(assets).every(name => urls.has(new URL(name, scope).href));
    event.source?.postMessage({ type: 'offline-status', id: event.data.id, ready });
  })());
});
