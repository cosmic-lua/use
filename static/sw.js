// The service worker of an app on a home screen: the app starts without a network. It lies at the root of the site (cmd/site/main.tl).
//
// The files of a version lie in a folder with the name of that version and never change, so the stored copies answer. The page itself comes from the
// network first, so a new version always arrives. Its stored copy answers only without a network. The page is stored last, after all files of its
// version, so a stored version is always complete.
const KEEP = 'use-', VERSION = /^\/([0-9a-f]{10})\//, WAIT = 4000;

addEventListener('install', () => skipWaiting());
addEventListener('activate', event => event.waitUntil((async () => {
  // The caches of the earlier desktop, which would answer with that desktop.
  for (const name of await caches.keys()) if (name.startsWith('desk-')) await caches.delete(name);
  await clients.claim();
})()));

/** Stores the version of `page`, and deletes the versions that no open page uses. `used` is the version of the page that asks. */
async function keep(page, used) {
  const version = /src="\/([0-9a-f]{10})\/app\.js"/.exec(await page.clone().text())?.[1];
  if (!version) return;
  const cache = await caches.open(KEEP + version);
  if (!await cache.match('/')) await whole(cache, version, page);
  const open = new Set((await navigator.locks.query()).held.map(({name}) => name));
  for (const name of await caches.keys()) if (name.startsWith(KEEP) && name !== KEEP + version && name !== KEEP + used && !open.has('version ' + name.slice(KEEP.length))) await caches.delete(name);
}
async function whole(cache, version, page) {
  const list = await fetch(`/${version}/files.json`, {cache: 'no-cache'});
  if (!list.ok) throw new Error(`the list of the files of ${version} did not load (${list.status})`);
  const left = Object.entries(await list.json());
  await Promise.all(Array.from({length: 6}, async () => {
    for (let one; (one = left.shift());) {
      const [name, size] = one, url = `/${version}/${name}`;
      // The browser's own copy can be incomplete, so a second try skips it.
      if (!await cache.match(url) && !await stored(cache, url, size, 'default') && !await stored(cache, url, size, 'reload')) throw new Error(`${url} did not load completely`);
    }
  }));
  await cache.put('/', page);
}
async function stored(cache, url, size, mode) {
  const answer = await fetch(url, {cache: mode}).catch(() => null);
  if (!answer?.ok || (await answer.clone().blob()).size !== size) return false;
  await cache.put(url, answer);
  return true;
}
/** Returns the page of the newest version that is stored completely, or undefined. */
async function kept() {
  for (const name of (await caches.keys()).reverse()) if (name.startsWith(KEEP)) { const page = await (await caches.open(name)).match('/'); if (page) return page; }
}
async function page(request) {
  const old = await kept(), stop = new AbortController(), timer = old && setTimeout(() => stop.abort(), WAIT);
  try {
    const fresh = await fetch(request.url, {cache: 'no-cache', signal: stop.signal});
    if (fresh.ok || !old) return fresh;
  } catch (error) { if (!old) throw error; } finally { clearTimeout(timer); }
  return old;
}
addEventListener('fetch', event => {
  const {request} = event, {origin, pathname} = new URL(request.url);
  if (request.method !== 'GET' || origin !== location.origin) return;
  if (request.mode === 'navigate' && /^\/(index\.html)?$/.test(pathname)) event.respondWith(page(request));
  // The address of a part of cosmic ends with its hash as a query.
  else if (VERSION.test(pathname)) event.respondWith(caches.match(request.url, {ignoreSearch: true}).then(copy => copy ?? fetch(request)));
});
// The page asks for this after its start, so that the start does not wait for it.
addEventListener('message', event => { if (event.data.keep) event.waitUntil(fetch('/', {cache: 'no-cache'}).then(fresh => fresh.ok && keep(fresh, event.data.keep)).catch(error => console.warn(`the app is not stored: ${error.message}`))); });
