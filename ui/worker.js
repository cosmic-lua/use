// The host of the machine of the page: `cosmic machine` runs here with its disk, one SQLite database that the browser keeps, and runs boot.tl, which becomes the
// program that holds the windows (home/apps/windows/main.tl). The lines of JSON of that program are the messages of this worker. Each program has a worker of its own.
import {Host, PartedBytes, PrivateFiles, loadProgram} from './host.mjs';
import {tls} from './net.js';
import * as vault from './vault.js';

// What a browser keeps for a site lies beside whatever could open it, so the key is no secret.
const KEY = new Uint8Array(32), DISK = '/disk', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Counter/main.tl', 'apps/Demo/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/List/main.tl', 'apps/OpenRouter/main.tl', 'apps/Script/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'home.md', 'lib/app.tl', 'lib/fragment.tl', 'lib/heard.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/units.tl', 'lib/views.tl', 'settings', 'shortcuts', 'start.sh', 'style.css', 'themes/acme.css', 'themes/night.css', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl', 'words'];
// The name of this worker is the query of the page: a copy that offline.js kept has the address of its file alone.
const encoder = new TextEncoder(), early = [], PLAIN = new URLSearchParams(name).has('plain'), APP = new URLSearchParams(name).has('app');
/** The program that holds the windows, as the machine calls it. */
const WINDOWS = 'windows';
let host, faults = '';
/** Gives `take` each whole line of the bytes that come. `rest()` is the begun one, which `back` puts back. */
const lines = take => { const decoder = new TextDecoder(); let rest = ''; return Object.assign(bytes => { const all = (rest + decoder.decode(bytes, {stream: true})).split('\n'); rest = all.pop(); all.forEach(take); }, {rest: () => rest, back: text => { rest = text; }}); };
const request = what => host.stdin.push(encoder.encode(JSON.stringify({id: WINDOWS, ...what}) + '\n'));
const ask = call => request({input: encoder.encode(JSON.stringify(call) + '\n').toBase64()});
const fault = text => { faults = (faults + text + '\n').slice(-8000); console.error(text); };
const said = lines(line => { const what = JSON.parse(line); if (what.keep) vault.keep(what.keep.host, what.keep.key); else postMessage(what); }), troubled = lines(fault);
const happened = lines(line => {
  const {output, fd, exit, error} = JSON.parse(line);
  if (output !== undefined) (fd === 1 ? said : troubled)(Uint8Array.fromBase64(output));
  else if (error !== undefined) fault(error);
  else { troubled(encoder.encode('\n')); postMessage({failed: `the program of the windows ended with ${exit}`, faults}); }
}), broken = lines(fault);
/** Saves the machine as its page is left; undefined before it could be taken back. */
let leaves, left = false;
onmessage = async ({data}) => {
  if (data.leaves) {
    left = true;
    try { await leaves?.(); } catch (error) { console.error(error); }
    return Atomics.store(data.leaves, 0, 1);
  }
  // A key that the person typed stays here, and the program hears of its name.
  if (data.keep) { const {id, host: site, key} = data.keep; await vault.keep(site, key); data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
  if (host) ask(data); else early.push(data);
};

/** The files of the person from before 2026-12-28, when each was a file of the browser and not one of the machine's disk, or null. boot.tl copies them and then makes `/carried` on `disk`. */
async function before(disk, module) {
  if (disk.list().some(({path}) => path === '/carried')) return null;
  try { await (await navigator.storage.getDirectory()).getDirectoryHandle('ui'); } catch (error) { if (error.name === 'NotFoundError') return null; throw error; }
  return PrivateFiles.open('ui', {key: KEY, module, wait: 5000, spare: 0});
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
  for (const name of ['/', '/app.js', '/worker.js', '/cosmic/core.wasm', '/host.mjs', '/worker_http.mjs', '/net.js', '/vault.js', '/talk.js', '/voice.js', '/voice-worker.js', '/voice-ear.js', '/style.css', '/cosmic/program/index.json', '/boot.tl', ...HOME_FILES.map(name => `/home/${name}`), ...['Mono-Regular', 'Mono-SemiBold', 'Sans-Regular', 'Sans-SemiBold'].map(name => `/fonts/IBMPlex${name}.woff2`)]) if (!await page.match(name)) await page.add(name);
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

try {
  const [{module, bytes}, boot, ...came] = await Promise.all([cosmic(),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(async got => new Uint8Array(await got.arrayBuffer()))), vault.opened()]);
  const disk = await PrivateFiles.open('machine', {key: KEY, module, wait: 5000}), old = await before(disk, module);
  const made = new Host({args: ['cosmic', '--database', '/cosmic.db', 'machine', `${DISK}/machine.db`], workers: crossOriginIsolated,
    files: {'/cosmic.db': bytes, '/boot/main.tl': boot, '/boot/lib/own.tl': came[HOME_FILES.indexOf('lib/own.tl')], ...Object.fromEntries(HOME_FILES.map((name, n) => [`/use/${name}`, came[n]]))},
    env: {PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: `${DISK}/builds`, XDG_CACHE_HOME: `${DISK}/cache`, ...PLAIN && {PLAIN: '1'}}, schemes: {tls}, out: (fd, bytes) => (fd === 1 ? happened : broken)(bytes)});
  made.mount(DISK, disk);
  if (old) made.mount('/before', old);
  made.stdin.opened();
  // The files of a new version start the machine anew.
  const sum = new Uint8Array(await crypto.subtle.digest('SHA-256', await new Blob([String(PLAIN), boot, ...came]).arrayBuffer())).toHex(), streams = [happened, said];
  // One that is left already leaves the machine to the next.
  if (left) await new Promise(() => {});
  let began;
  const begins = new Promise(done => { began = done; });
  leaves = async () => { await begins; await made.save(disk, () => ({sum, rests: streams.map(one => one.rest())})); };
  const resumed = await made.resume(disk, module, note => note.sum === sum);
  host = made;
  if (resumed) { resumed.note.rests.forEach((rest, n) => streams[n].back(rest)); ask({n: 0, path: 'page/again', data: ''}); } else request({start: {words: ['/boot/main.tl']}});
  early.splice(0).forEach(ask);
  const ends = made.run(module);
  began();
  const code = await ends;
  if (!left) postMessage({failed: `the machine ended with ${code}`, faults});
} catch (error) { postMessage({failed: `the machine did not start: ${error.message}`}); }
