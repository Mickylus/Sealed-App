// Generato da tool/build_web.dart: non modificare la copia in build/web.
//
// Conserva tutti i file dell'app in una cache per versione. I dati dell'utente
// sono in IndexedDB e qui non vengono mai toccati.
'use strict';

const FILES = __FILES__; // percorso → SHA-256
const PREFIX = 'sealed-app-';
const CACHE = PREFIX + '__VERSION__';
const MANIFEST = '__manifest';

const url = (path) => new URL(path, self.registration.scope).href;

const sha256 = async (buffer) =>
  [...new Uint8Array(await crypto.subtle.digest('SHA-256', buffer))]
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');

// File invariati già presenti nelle versioni precedenti: non si riscaricano.
const reusableFiles = async () => {
  const found = new Map();
  for (const name of await caches.keys()) {
    if (!name.startsWith(PREFIX) || name === CACHE) continue;
    const cache = await caches.open(name);
    const manifest = await (await cache.match(url(MANIFEST)))?.json();
    for (const [path, hash] of Object.entries(manifest ?? {})) {
      if (FILES[path] === hash) found.set(path, cache);
    }
  }
  return found;
};

const install = async () => {
  const cache = await caches.open(CACHE);
  const reusable = await reusableFiles();
  const queue = Object.entries(FILES);
  const worker = async () => {
    for (let item = queue.shift(); item; item = queue.shift()) {
      const [path, hash] = item;
      const old = await reusable.get(path)?.match(url(path));
      if (old) {
        await cache.put(url(path), old);
        continue;
      }
      const response = await fetch(url(path), { cache: 'no-cache' });
      if (!response.ok) throw new Error(`${path}: ${response.status}`);
      // Durante una pubblicazione il sito può servire file di versioni diverse:
      // in quel caso l'installazione fallisce e verrà ritentata.
      const copy = response.clone();
      if ((await sha256(await response.arrayBuffer())) !== hash) throw new Error(`${path}: wrong version`);
      await cache.put(url(path), copy);
    }
  };
  try {
    await Promise.all(Array.from({ length: 6 }, worker));
    await cache.put(url(MANIFEST), new Response(JSON.stringify(FILES)));
  } catch (error) {
    await caches.delete(CACHE);
    throw error;
  }
};

const activate = async () => {
  for (const name of await caches.keys()) {
    if (name.startsWith(PREFIX) && name !== CACHE) await caches.delete(name);
  }
  await self.clients.claim();
};

const respond = async (request) => {
  const cache = await caches.open(CACHE);
  const key = request.mode === 'navigate' ? url('index.html') : request.url;
  return (await cache.match(key, { ignoreSearch: true })) ?? fetch(request);
};

self.addEventListener('install', (event) => event.waitUntil(install()));
self.addEventListener('activate', (event) => event.waitUntil(activate()));
self.addEventListener('message', (event) => {
  if (event.data === 'activate') self.skipWaiting();
});
self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method === 'GET' && request.url.startsWith(self.registration.scope)) {
    event.respondWith(respond(request));
  }
});
