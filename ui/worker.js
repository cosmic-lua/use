// Hosts the machine of the page. `cosmic machine` runs here with its disk, one SQLite database in the browser's storage. It runs boot.tl, which
// becomes the program that holds the windows (home/apps/windows/main.tl). The JSON lines of that program are the messages of this worker. Each
// program runs in its own worker.
import {Host, PartedBytes, PrivateFiles, loadProgram} from './host.mjs';
import {Keys} from './keys.mjs';
import {fetching} from './worker_http.mjs';
import {Measures} from './measure.js';
import {OPEN, alone, lock, passkey} from './lock.js';

const DISK = '/disk', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Counter/main.tl', 'apps/Demo/main.tl', 'apps/Docs/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/List/main.tl', 'apps/Measure/main.tl', 'apps/OpenRouter/main.tl', 'apps/Script/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'home.md', 'kinds', 'lib/app.tl', 'lib/docs.tl', 'lib/edit.tl', 'lib/fragment.tl', 'lib/heard.tl', 'lib/kinds.tl', 'lib/lines.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/speed.tl', 'lib/units.tl', 'lib/views.tl', 'settings', 'shortcuts', 'start.sh', 'style.css', 'themes/acme.css', 'themes/night.css', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl', 'words'];
// The name of this worker is the query of the page, because a copy that offline.js stored has the address of the file without a query.
const encoder = new TextEncoder(), early = [], PLAIN = new URLSearchParams(name).has('plain'), APP = new URLSearchParams(name).has('app');
/** The id of the window program in the machine. */
const WINDOWS = 'windows';
/**
 * The person's keys. They stay outside the machine, so that no program or agent in it can read them. A program uses `key:HOST` in place of the key
 * for HOST.
 */
const open_keys = key => Keys.open('keys.json', {key}), keep = (site, key) => keys.keep(site, key.trim());
let host, keys, faults = '', locking = null;
/** The key of a locked machine, once the passkey in the page has given it. */
const given = Promise.withResolvers();
/** Calls `take` with each complete line of the incoming bytes. */
const lines = take => { const decoder = new TextDecoder(); let rest = ''; return bytes => { const all = (rest + decoder.decode(bytes, {stream: true})).split('\n'); rest = all.pop(); all.forEach(take); }; };
const request = what => host.stdin.push(encoder.encode(JSON.stringify({id: WINDOWS, ...what}) + '\n'));
const ask = call => request({input: encoder.encode(JSON.stringify(call) + '\n').toBase64()});
/** The file with the measurements. It is not in the volume, where each write costs more. */
const MEASURES = `${DISK}/measures.db`;
const measures = new Measures(records => { if (host) ask({path: 'page/measure', data: JSON.stringify(records)}); }, ['commit']);
/** The time at which the start of the machine reached each step, and how long it waited for the passkey, in ms. */
let passkey_ms = 0;
const steps = {}, reached = step => { steps[step] ??= performance.now(); };
/**
 * Returns the name of a program: the path of a Teal file, or else the verb of cosmic. The first field of COSMIC_VOLUMES is the folder of a program
 * that starts in the volume.
 */
function called(args, env) {
  const word = args[args[1] === '--database' ? 3 : 1] ?? 'cosmic';
  if (!word.endsWith('.tl')) return word;
  const [, size, rest] = /^;(\d+):(.*)$/s.exec(env.COSMIC_VOLUMES ?? '') ?? [], folder = size ? new TextDecoder().decode(encoder.encode(rest).subarray(0, size)) : '';
  return (word.startsWith('/') ? word : `${folder}/${word}`).replace(/^\/(machine|home)\//, '');
}
/** Records what the host of the programs reports: the start and the end of each program, and each write to the storage of the browser. */
function hosted({kind, at, ms, args, env, code, idle, calls, bytes}) {
  if (kind === 'commit') measures.add(kind, 'disk', ms, {at, ...ms >= 50 && {bytes}});
  else if (kind === 'load') measures.add(kind, called(args, env), ms, {at});
  // A program without a code became another one.
  else measures.add(kind, called(args, env), ms, {at, idle, calls, failed: code !== undefined && code !== 0});
}
const fault = text => { faults = (faults + text + '\n').slice(-8000); console.error(text); };
const said = lines(line => { const what = JSON.parse(line); if (what.ready) { reached('ready'); measures.add('machine', 'start', steps.ready - passkey_ms, {at: performance.timeOrigin, passkey: passkey_ms, ...steps}); } if (what.keep) keep(what.keep.host, what.keep.key).catch(error => fault(error.message)); else postMessage(what); }), troubled = lines(fault);
const happened = lines(line => {
  const {output, fd, exit, error} = JSON.parse(line);
  if (output !== undefined) (fd === 1 ? said : troubled)(Uint8Array.fromBase64(output));
  else if (error !== undefined) fault(error);
  else if (locking) host.stdin.end();
  else { troubled(encoder.encode('\n')); postMessage({failed: `the window program ended with status ${exit}`, faults}); }
}), broken = lines(fault);
onmessage = async ({data}) => {
  if (data.key) return given.resolve(data.key);
  // The window program stores its state when its input ends, and then the machine ends.
  if (data.lock) { locking = data.lock; measures.flush(); return request({eof: true}); }
  // The key stays here. The program receives only its name.
  if (data.keep) { const {id, host: site, key} = data.keep; try { await keep(site, key); } catch { return postMessage({status: id, data: 'The browser could not store this key'}); } data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
  if (host) ask(data); else early.push(data);
};

/**
 * Returns the person's files from the earlier layout, in which each was a separate file of the browser, or null if there are none. boot.tl copies
 * them and then creates `/carried` on `disk`.
 */
async function before(disk, module) {
  if (disk.list().some(({path}) => path === '/carried')) return null;
  try { await (await navigator.storage.getDirectory()).getDirectoryHandle('ui'); } catch (error) { if (error.name === 'NotFoundError') return null; throw error; }
  return PrivateFiles.open('ui', {key: OPEN, module, wait: 5000, spare: 0});
}

/** Returns the names of the parts of cosmic. */
const names = index => Array.from({length: Math.ceil(index.size / (index.page * index.per))}, (_, n) => `/cosmic/program/${n}.wasm`);
/** Returns all parts that an app has stored, or nothing if they belong to another version of cosmic. */
async function kept_parts(index) {
  const cache = await caches.open('cosmic'), of = await cache.match('/cosmic/of');
  if (await of?.text() !== JSON.stringify(index)) return undefined;
  const parts = await Promise.all(names(index).map(async name => (await cache.match(name))?.blob()));
  return parts.every(Boolean) ? parts : undefined;
}
/** Stores the parts and the files of this start, so that the next start needs no network. */
async function keep_parts(index) {
  const page = await caches.open('page');
  // During the first start, offline.js was not active yet.
  for (const name of ['/', '/app.js', '/worker.js', '/cosmic/core.wasm', '/host.mjs', '/worker_http.mjs', '/keys.mjs', '/lock.js', '/measure.js', '/passkey.mjs', '/talk.js', '/voice.js', '/voice-worker.js', '/voice-ear.js', '/style.css', '/cosmic/program/index.json', '/boot.tl', ...HOME_FILES.map(name => `/home/${name}`), ...['Mono-Regular', 'Mono-SemiBold', 'Sans-Regular', 'Sans-SemiBold'].map(name => `/fonts/IBMPlex${name}.woff2`)]) if (!await page.match(name)) await page.add(name);
  await caches.delete('cosmic');
  const cache = await caches.open('cosmic'), coming = names(index);
  await Promise.all(Array.from({length: 6}, async () => { for (let name; (name = coming.shift());) await cache.add(name); }));
  await cache.put('/cosmic/of', new Response(JSON.stringify(index)));
}

/** Loads cosmic. An app reads the stored parts when it needs them. */
async function cosmic() {
  const url = new URL('cosmic', location.href).href;
  if (!APP) return loadProgram(url);
  const index = await fetch('cosmic/program/index.json').then(got => got.json()), kept = await kept_parts(index);
  if (kept) return {module: await WebAssembly.compileStreaming(fetch('cosmic/core.wasm')), bytes: new PartedBytes({...index, url: `${url}/program`}, kept)};
  const came = await loadProgram(url);
  came.rest.then(() => keep_parts(index)).catch(error => console.warn(`cosmic could not be stored: ${error.message}`));
  return came;
}

/** Opens the disk of the machine and the keys. If the machine is locked, first waits for the key. */
async function opened(module) {
  await alone();
  const locked = await passkey();
  if (locked) postMessage({locked});
  const asked = performance.now(), key = locked ? await given.promise : null; passkey_ms = performance.now() - asked;
  const disk = await PrivateFiles.open(locked ? 'locked' : 'machine', {key: key ?? OPEN, module, wait: 5000, measure: hosted});
  keys = await open_keys(key);
  return disk;
}

try {
  const [{module, bytes}, boot, ...came] = await Promise.all([cosmic(),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(async got => new Uint8Array(await got.arrayBuffer())))]);
  reached('files'); const disk = await opened(module), old = await before(disk, module);
  reached('disk');
  const made = new Host({measure: hosted, args: ['cosmic', '--database', '/cosmic.db', 'machine', `${DISK}/machine.db`], workers: crossOriginIsolated,
    files: {'/cosmic.db': bytes, '/boot/main.tl': boot, '/boot/lib/own.tl': came[HOME_FILES.indexOf('lib/own.tl')], ...Object.fromEntries(HOME_FILES.map((name, n) => [`/use/${name}`, came[n]]))},
    env: {PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: '/tmp/cosmic', XDG_CACHE_HOME: `${DISK}/cache`, COSMIC_MEASURE: MEASURES, ...PLAIN && {PLAIN: '1'}}, schemes: {tls: fetching(keys.signed(fetch))}, out: (fd, bytes) => (fd === 1 ? happened : broken)(bytes)});
  made.mount(DISK, disk);
  if (old) made.mount('/before', old);
  made.stdin.opened();
  host = made; request({start: {words: ['/boot/main.tl']}}); early.splice(0).forEach(ask);
  const code = await host.run(module);
  if (!locking) postMessage({failed: `the machine ended with status ${code}`, faults});
  else {
    old?.close();
    try { await lock(disk, locking, module, () => open_keys(locking.key)); postMessage({again: true}); } catch (error) { postMessage({failed: `the machine is not locked, and its files are unchanged: ${error.message}`, whole: true}); }
  }
} catch (error) { postMessage({failed: `the machine ${locking ? 'is not locked' : 'did not start'}: ${error.message}`, whole: error.whole || locking !== null}); }
