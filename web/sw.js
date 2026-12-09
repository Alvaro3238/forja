// Funciona sin conexión. La página se pide primero a la red (para recibir
// mejoras) y el resto se sirve desde la caché.
const CACHE = 'forja-v5';
const FILES = ['./', 'index.html', 'styles.css?v=4', 'data.js?v=4', 'app.js?v=4', 'manifest.webmanifest',
  'fonts/bc-semibold.woff', 'fonts/bc-bold.woff', 'fonts/bc-extrabold.woff',
  'icons/apple-touch-icon.png?v=4', 'icons/icon-192.png?v=4', 'icons/icon-512.png?v=2', 'icons/icon-maskable-512.png'];
self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
    .then(() => self.clients.claim()));
});
const keep = (req, res) => {
  if (res.ok && new URL(req.url).origin === location.origin) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(req, copy)); }
  return res;
};
self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  if (req.mode === 'navigate') {
    e.respondWith(fetch(req).then((res) => keep(req, res)).catch(() => caches.match(req).then((hit) => hit || caches.match('index.html'))));
    return;
  }
  e.respondWith(caches.match(req).then((hit) => hit || fetch(req).then((res) => keep(req, res))));
});
