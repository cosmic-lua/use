// The service worker of the app on a home screen: each file comes from the network, and from what was kept of it where there is no network.
// The parts of cosmic are kept by worker.js, which reads them itself.
addEventListener('install', () => skipWaiting());
addEventListener('activate', event => event.waitUntil(clients.claim()));
async function got(request) {
  const cache = await caches.open('page'), kept = await cache.match(request, {ignoreSearch: true});
  if (!navigator.onLine && kept) return kept;
  let answer;
  try { answer = await fetch(request); } catch (error) { if (kept) return kept; throw error; }
  const tag = answer.headers.get('etag');
  if (answer.ok && !(tag && tag === kept?.headers.get('etag'))) {
    const copy = answer.clone(), {origin, pathname} = new URL(request.url);
    // The page and the parts that it asks for by another address are one file.
    await cache.delete(request, {ignoreSearch: true}); await cache.put(origin + pathname, copy);
  }
  return answer;
}
addEventListener('fetch', event => {
  const {request} = event, {origin, pathname} = new URL(request.url);
  if (request.method === 'GET' && origin === location.origin && !/^\/(dev\/|cosmic\/program\/\d)/.test(pathname)) event.respondWith(got(request));
});
