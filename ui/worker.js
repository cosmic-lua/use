// The host of the machine of the page: `cosmic machine` runs here with its disk, one SQLite database that the browser keeps, and runs boot.tl, which becomes the
// program that holds the windows (home/apps/windows/main.tl). The lines of JSON of that program are the messages of this worker. Each program has a worker of its own.
import {Host, PartedBytes, PrivateFiles, loadProgram} from './host.mjs';
import {Keys} from './keys.mjs';
import {fetching} from './worker_http.mjs';
import {OPEN, alone, lock, passkey} from './lock.js';

const DISK = '/disk', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Counter/main.tl', 'apps/Demo/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/List/main.tl', 'apps/OpenRouter/main.tl', 'apps/Script/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'home.md', 'lib/app.tl', 'lib/fragment.tl', 'lib/heard.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/units.tl', 'lib/views.tl', 'settings', 'shortcuts', 'start.sh', 'style.css', 'themes/acme.css', 'themes/night.css', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl', 'words'];
// The name of this worker is the query of the page: a copy that offline.js kept has the address of its file alone.
const encoder = new TextEncoder(), early = [], PLAIN = new URLSearchParams(name).has('plain'), APP = new URLSearchParams(name).has('app');
/** The program that holds the windows, as the machine calls it. */
const WINDOWS = 'windows';
/** The keys of the person, outside of the machine, so that no program or agent in it can read one. A program has `key:HOST` in place of the key for HOST. */
const open_keys = key => Keys.open('keys.json', {key}), keep = (site, key) => keys.keep(site, key.trim());
let host, keys, faults = '', locking = null;
/** The key of a locked machine, once the person has given it: a passkey is asked for in the page. */
const given = Promise.withResolvers();
/** Gives `take` each whole line of the bytes that come. */
const lines = take => { const decoder = new TextDecoder(); let rest = ''; return bytes => { const all = (rest + decoder.decode(bytes, {stream: true})).split('\n'); rest = all.pop(); all.forEach(take); }; };
const request = what => host.stdin.push(encoder.encode(JSON.stringify({id: WINDOWS, ...what}) + '\n'));
const ask = call => request({input: encoder.encode(JSON.stringify(call) + '\n').toBase64()});
const fault = text => { faults = (faults + text + '\n').slice(-8000); console.error(text); };
const said = lines(line => { const what = JSON.parse(line); if (what.keep) keep(what.keep.host, what.keep.key).catch(error => fault(error.message)); else postMessage(what); }), troubled = lines(fault);
const happened = lines(line => {
  const {output, fd, exit, error} = JSON.parse(line);
  if (output !== undefined) (fd === 1 ? said : troubled)(Uint8Array.fromBase64(output));
  else if (error !== undefined) fault(error);
  else if (locking) host.stdin.end();
  else { troubled(encoder.encode('\n')); postMessage({failed: `the program of the windows ended with ${exit}`, faults}); }
}), broken = lines(fault);
onmessage = async ({data}) => {
  if (data.key) return given.resolve(data.key);
  // The program of the windows writes down where they are as it ends, and then the machine ends.
  if (data.lock) { locking = data.lock; return request({eof: true}); }
  // A key that the person typed stays here, and the program hears of its name.
  if (data.keep) { const {id, host: site, key} = data.keep; try { await keep(site, key); } catch { return postMessage({status: id, data: 'The browser cannot keep this key'}); } data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
  if (host) ask(data); else early.push(data);
};

/** The files of the person from before 2026-12-28, when each was a file of the browser and not one of the machine's disk, or null. boot.tl copies them and then makes `/carried` on `disk`. */
async function before(disk, module) {
  if (disk.list().some(({path}) => path === '/carried')) return null;
  try { await (await navigator.storage.getDirectory()).getDirectoryHandle('ui'); } catch (error) { if (error.name === 'NotFoundError') return null; throw error; }
  return PrivateFiles.open('ui', {key: OPEN, module, wait: 5000, spare: 0});
}

/** The name of each part of cosmic. */
const names = index => Array.from({length: Math.ceil(index.size / (index.page * index.per))}, (_, n) => `/cosmic/program/${n}.wasm`);
/** All parts as an app kept them, where they are of this cosmic. */
async function kept_parts(index) {
  const cache = await caches.open('cosmic'), of = await cache.match('/cosmic/of');
  if (await of?.text() !== JSON.stringify(index)) return undefined;
  const parts = await Promise.all(names(index).map(async name => (await cache.match(name))?.blob()));
  return parts.every(Boolean) ? parts : undefined;
}
/** Keeps them, and the files of this start, so that the next one needs no network. */
async function keep_parts(index) {
  const page = await caches.open('page');
  // The first start came before offline.js was there.
  for (const name of ['/', '/app.js', '/worker.js', '/cosmic/core.wasm', '/host.mjs', '/worker_http.mjs', '/keys.mjs', '/lock.js', '/passkey.mjs', '/talk.js', '/voice.js', '/voice-worker.js', '/voice-ear.js', '/style.css', '/cosmic/program/index.json', '/boot.tl', ...HOME_FILES.map(name => `/home/${name}`), ...['Mono-Regular', 'Mono-SemiBold', 'Sans-Regular', 'Sans-SemiBold'].map(name => `/fonts/IBMPlex${name}.woff2`)]) if (!await page.match(name)) await page.add(name);
  await caches.delete('cosmic');
  const cache = await caches.open('cosmic'), coming = names(index);
  await Promise.all(Array.from({length: 6}, async () => { for (let name; (name = coming.shift());) await cache.add(name); }));
  await cache.put('/cosmic/of', new Response(JSON.stringify(index)));
}

/** Loads cosmic. What an app kept of it lies here already, and is read as it is needed. */
async function cosmic() {
  const url = new URL('cosmic', location.href).href;
  if (!APP) return loadProgram(url);
  const index = await fetch('cosmic/program/index.json').then(got => got.json()), kept = await kept_parts(index);
  if (kept) return {module: await WebAssembly.compileStreaming(fetch('cosmic/core.wasm')), bytes: new PartedBytes({...index, url: `${url}/program`}, kept)};
  const came = await loadProgram(url);
  came.rest.then(() => keep_parts(index)).catch(error => console.warn(`cosmic is not kept: ${error.message}`));
  return came;
}

/** Opens the disk of the machine and the keys, which waits for the key where it is locked. */
async function opened(module) {
  await alone();
  const locked = await passkey();
  if (locked) postMessage({locked});
  const key = locked ? await given.promise : null, disk = await PrivateFiles.open(locked ? 'locked' : 'machine', {key: key ?? OPEN, module, wait: 5000});
  keys = await open_keys(key);
  return disk;
}

try {
  const [{module, bytes}, boot, ...came] = await Promise.all([cosmic(),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(async got => new Uint8Array(await got.arrayBuffer())))]);
  const disk = await opened(module), old = await before(disk, module);
  const made = new Host({args: ['cosmic', '--database', '/cosmic.db', 'machine', `${DISK}/machine.db`], workers: crossOriginIsolated,
    files: {'/cosmic.db': bytes, '/boot/main.tl': boot, '/boot/lib/own.tl': came[HOME_FILES.indexOf('lib/own.tl')], ...Object.fromEntries(HOME_FILES.map((name, n) => [`/use/${name}`, came[n]]))},
    env: {PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: '/tmp/cosmic', XDG_CACHE_HOME: `${DISK}/cache`, ...PLAIN && {PLAIN: '1'}}, schemes: {tls: fetching(keys.signed(fetch))}, out: (fd, bytes) => (fd === 1 ? happened : broken)(bytes)});
  made.mount(DISK, disk);
  if (old) made.mount('/before', old);
  made.stdin.opened();
  host = made; request({start: {words: ['/boot/main.tl']}}); early.splice(0).forEach(ask);
  const code = await host.run(module);
  if (!locking) postMessage({failed: `the machine ended with ${code}`, faults});
  else {
    old?.close();
    try { await lock(disk, locking, module, () => open_keys(locking.key)); postMessage({again: true}); } catch (error) { postMessage({failed: `the machine is not locked, and its files are as they were: ${error.message}`, whole: true}); }
  }
} catch (error) { postMessage({failed: `the machine ${locking ? 'is not locked' : 'did not start'}: ${error.message}`, whole: error.whole || locking !== null}); }
