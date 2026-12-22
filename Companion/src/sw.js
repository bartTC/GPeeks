const version = '__VERSION__';
const assets = __ASSETS__;
const scope = self.registration.scope;
const prefix = 'gpeeks-companion:' + scope + ':';
const cacheName = prefix + version;

// The offline cache of the installed app. The build fills in every file of the
// app with its SHA-256, and a version made from them: a new deployment is a new
// cache, installed whole or not at all, and the old cache is deleted only once
// the new version is active.

// Cloudflare redirects index.html to the directory. WebKit rejects a cached
// redirect chain when opening the app, so cache the scope URL directly.
function assetURL(name) {
  return name === 'index.html' ? scope : new URL(name, scope).href;
}

self.addEventListener('install', (event) => {
  // A partial deployment must not replace the last complete version.
  event.waitUntil(
    (async () => {
      const cache = await caches.open(cacheName);
      const requests = Object.entries(assets).map(
        ([name, integrity]) =>
          new Request(assetURL(name), {
            cache: 'reload',
            integrity,
            redirect: name === 'index.html' ? 'error' : 'follow'
          })
      );
      await cache.addAll(requests);
    })()
  );
});

// Stay in the waiting phase until all pages close or a rider taps Reload.
self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      for (const key of await caches.keys()) {
        if (key.startsWith(prefix) && key !== cacheName)
          await caches.delete(key);
      }
    })()
  );
});

// Serve the app's own files from the cache, and leave every other request to
// the network.
self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET' || !request.url.startsWith(scope)) return;
  const path = request.url.slice(scope.length).split(/[?#]/, 1)[0];
  const name = path || 'index.html';
  if (!Object.hasOwn(assets, name)) return;
  event.respondWith(
    (async () => {
      const cache = await caches.open(cacheName);
      return (await cache.match(assetURL(name))) || fetch(request);
    })()
  );
});

// An active worker alone does not prove that the browser still has the files.
self.addEventListener('message', (event) => {
  if (event.data?.type === 'activate-update') {
    event.waitUntil(self.skipWaiting());
    return;
  }
  if (event.data?.type !== 'check-offline') return;
  event.waitUntil(
    (async () => {
      const cache = await caches.open(cacheName);
      const urls = new Set((await cache.keys()).map((request) => request.url));
      const ready = Object.keys(assets).every((name) =>
        urls.has(assetURL(name))
      );
      event.source?.postMessage({
        type: 'offline-status',
        id: event.data.id,
        ready
      });
    })()
  );
});
