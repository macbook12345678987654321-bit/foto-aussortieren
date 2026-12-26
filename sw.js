// Offline: Alles liegt im Cache. Eine neue Version übernimmt erst, wenn du „Jetzt laden“ tippst.
const VERSION = '1.0.0';
const CACHE = `aussortieren-${VERSION}`;
const DATEIEN = [
  './', 'index.html', 'manifest.webmanifest', 'css/app.css',
  'js/app.js', 'js/seiten.js', 'js/stapel.js', 'js/kern.js', 'js/speicher.js', 'js/bilder.js', 'js/version.js',
  'icons/icon-192.png', 'icons/icon-512.png', 'icons/apple-touch-icon.png',
];
self.addEventListener('install', (e) => e.waitUntil(caches.open(CACHE).then((c) => c.addAll(DATEIEN.map((d) => new Request(d, { cache: 'reload' }))))));
self.addEventListener('activate', (e) => e.waitUntil((async () => {
  // Andere Apps unter derselben github.io-Adresse teilen sich den Cache-Speicher: nur eigene Einträge anfassen.
  for (const k of await caches.keys()) if (k.startsWith('aussortieren-') && k !== CACHE) await caches.delete(k);
  await self.clients.claim();
})()));
self.addEventListener('message', (e) => { if (e.data === 'jetzt-laden') self.skipWaiting(); });
self.addEventListener('fetch', (e) => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith((async () => {
    const c = await caches.open(CACHE);
    return (await c.match(e.request, { ignoreSearch: true })) ?? (e.request.mode === 'navigate' ? await c.match('index.html') : null) ?? fetch(e.request);
  })());
});
