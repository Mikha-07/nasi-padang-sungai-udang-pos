'use strict';

// Offline service worker for J-POS.
// Saves the app files in the browser cache, so the app opens, loads and runs
// without internet. Sales stay in IndexedDB (sqflite_common_ffi_web), which
// does not need this worker.

const CACHE_NAME = 'jpos-shell-v1';

const CORE_FILES = [
  './',
  'index.html',
  'flutter_bootstrap.js',
  'flutter.js',
  'main.dart.js',
  'version.json',
  'manifest.json',
  'favicon.png',
  'sqflite_sw.js',
  'sqlite3.wasm',
  'assets/AssetManifest.bin',
  'assets/AssetManifest.bin.json',
  'assets/FontManifest.json',
  'assets/NOTICES',
  'assets/assets/jpos_mark.png',
  'assets/assets/jpos_ai_robot.png',
  'assets/fonts/MaterialIcons-Regular.otf',
  'assets/fonts/fallback/Roboto-Regular.ttf',
  'assets/packages/material_ui/shaders/ink_sparkle.frag',
  'assets/shaders/ink_sparkle.frag',
  'assets/shaders/stretch_effect.frag',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'icons/Icon-maskable-192.png',
  'icons/Icon-maskable-512.png',
  'canvaskit/canvaskit.js',
  'canvaskit/canvaskit.wasm',
  'canvaskit/chromium/canvaskit.js',
  'canvaskit/chromium/canvaskit.wasm',
];

// Flutter downloads these symbol fonts from Google on demand. Save them too so
// characters such as the minus sign still draw when offline.
const REMOTE_FILES = [
  'https://fonts.gstatic.com/s/notosanssymbols/v47/rP2up3q65FkAtHfwd-eIS2brbDN6gxP34F9jRRCe4W3gfQ8gb_VFRkzrbQ.woff2',
  'https://fonts.gstatic.com/s/notosanssymbols2/v25/I_uyMoGduATTei9eI8daxVHDyfisHr71-pTgfA.woff2',
  'https://fonts.gstatic.com/s/notosanssc/v40/k3kCo84MPvpLmixcA63oeAL7Iqp5IZJF9bmaG9_FrYtHbQ.woff2',
  'https://fonts.gstatic.com/s/notosanstc/v39/-nFuOG829Oofr2wohFbTp9ifNAn722rq0MXz76CyzC1Etw.woff2',
  'https://fonts.gstatic.com/s/notosanshk/v35/nKKF-GM_FYFRJvXzVXaAPe97P1KHynJFP716qHB-yoKZiA.woff2',
];

function scopeUrl(file) {
  return new URL(file, self.registration.scope).toString();
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE_NAME);
      const allFiles = [
        ...CORE_FILES.map((file) => scopeUrl(file)),
        ...REMOTE_FILES,
      ];
      await Promise.all(
        allFiles.map(async (url) => {
          try {
            const response = await fetch(
              new Request(url, { cache: 'reload' }),
            );
            if (response && response.ok) {
              await cache.put(url, response);
            }
          } catch (_) {
            // A missing optional file must not stop the install.
          }
        }),
      );
      await self.skipWaiting();
    })(),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const names = await caches.keys();
      await Promise.all(
        names
          .filter((name) => name !== CACHE_NAME)
          .map((name) => caches.delete(name)),
      );
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.protocol !== 'http:' && url.protocol !== 'https:') return;
  // Range requests (for example partial media) need a real network answer.
  if (request.headers.has('range')) return;
  event.respondWith(handleRequest(event, request));
});

async function handleRequest(event, request) {
  const cache = await caches.open(CACHE_NAME);
  const isNavigation = request.mode === 'navigate';
  let cached = await cache.match(request, { ignoreSearch: true });
  if (!cached && isNavigation) {
    cached =
      (await cache.match(scopeUrl('./'))) ||
      (await cache.match(scopeUrl('index.html')));
  }

  // Always try the network when online so a new deploy arrives. Save the fresh
  // copy for offline use. On failure (offline), fall back to the saved copy.
  const network = fetch(request)
    .then(async (response) => {
      if (
        response &&
        (response.ok || response.type === 'opaque') &&
        response.status !== 206
      ) {
        try {
          await cache.put(request, response.clone());
        } catch (_) {
          // Cache full or unsupported request: still return the response.
        }
      }
      return response;
    })
    .catch(() => null);

  if (cached) {
    // Show the fast cached copy now, refresh it in the background when online.
    event.waitUntil(network);
    return cached;
  }

  const fresh = await network;
  if (fresh) return fresh;

  if (isNavigation) {
    const fallback =
      (await cache.match(scopeUrl('index.html'))) ||
      (await cache.match(scopeUrl('./')));
    if (fallback) return fallback;
  }

  return new Response('Offline', {
    status: 503,
    statusText: 'Offline',
    headers: { 'Content-Type': 'text/plain' },
  });
}
