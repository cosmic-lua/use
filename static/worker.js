// Hosts the machine of the page. `cosmic machine` runs here with its disk, one SQLite database in the browser's storage. It runs boot.tl, which
// becomes the program that holds the windows (home/apps/windows/main.tl). The JSON lines of that program are the messages of this worker. Each
// program runs in its own worker. Beside the messages of home/lib/host.tl, this worker sends `locked` (the machine needs the passkey `id`), `again` (it is
// locked now, and starts again) and `failed` (`text`, the output `faults`, and `whole` if nothing of the machine is broken).
import {Host, PrivateFiles, loadProgram} from './host.mjs';
import {Keys} from './keys.mjs';
import {fetching} from './worker_http.mjs';
import {Measures} from './measure.js';
import {bridged, leave} from './bridge.js';
import {Github} from './github.js';
import {OPEN, alone, lock, passkey} from './lock.js';
import {Tailnet} from './tailnet.js';

<<<<<<< HEAD
const DISK = '/disk', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/Antigravity/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Counter/main.tl', 'apps/Demo/main.tl', 'apps/Docs/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/GitHub/main.tl', 'apps/Guide/main.tl', 'apps/List/main.tl', 'apps/Measure/main.tl', 'apps/OpenRouter/main.tl', 'apps/Script/main.tl', 'apps/Shell/main.tl', 'apps/Tailnet/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'guide/01-windows.md', 'guide/02-commands.md', 'guide/03-files.md', 'guide/04-selecting.md', 'guide/05-columns.md', 'guide/06-notes.md', 'guide/07-agents.md', 'guide/08-several-agents.md', 'guide/09-programs.md', 'guide/10-apps.md', 'guide/11-your-page.md', 'guide/12-connections.md', 'guide/commands.md', 'guide/win.md', 'home.md', 'kinds.tl', 'lib/antigravity.tl', 'lib/app.tl', 'lib/bridge.tl', 'lib/claude_code.tl', 'lib/complete.tl', 'lib/data.tl', 'lib/docs.tl', 'lib/drawing.tl', 'lib/edit.tl', 'lib/folder.tl', 'lib/fragment.tl', 'lib/heard.tl', 'lib/host.tl', 'lib/kinds.tl', 'lib/lines.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/past.tl', 'lib/session.tl', 'lib/settings.tl', 'lib/sheet.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/speed.tl', 'lib/state.tl', 'lib/theme.tl', 'lib/todo.tl', 'lib/tour.tl', 'lib/tour_commands.tl', 'lib/tour_windows.tl', 'lib/units.tl', 'lib/updates.tl', 'lib/views.tl', 'practice/form.md', 'practice/plan.md', 'settings.tl', 'shortcuts.tl', 'start.sh', 'theme.tl', 'themes/acme.tl', 'themes/day-night.tl', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl', 'views/todo.tl', 'words.tl'];
=======
const DISK = '/disk', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/All/main.tl', 'apps/Antigravity/main.tl', 'apps/Back/main.tl', 'apps/Bar/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Column/main.tl', 'apps/Columns/main.tl', 'apps/Comment/main.tl', 'apps/Counter/main.tl', 'apps/Del/main.tl', 'apps/Delcol/main.tl', 'apps/Demo/main.tl', 'apps/Docs/main.tl', 'apps/Draw/main.tl', 'apps/Edit/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/Get/main.tl', 'apps/GitHub/main.tl', 'apps/Guide/main.tl', 'apps/Left/main.tl', 'apps/Less/main.tl', 'apps/List/main.tl', 'apps/Lock/main.tl', 'apps/Look/main.tl', 'apps/Map/main.tl', 'apps/Measure/main.tl', 'apps/More/main.tl', 'apps/Move/main.tl', 'apps/New/main.tl', 'apps/Newcol/main.tl', 'apps/Next/main.tl', 'apps/Note/main.tl', 'apps/Now/main.tl', 'apps/OpenRouter/main.tl', 'apps/Previous/main.tl', 'apps/Put/main.tl', 'apps/Redo/main.tl', 'apps/Restart/main.tl', 'apps/Right/main.tl', 'apps/Run/main.tl', 'apps/Script/main.tl', 'apps/Send/main.tl', 'apps/Shell/main.tl', 'apps/Sort/main.tl', 'apps/Stop/main.tl', 'apps/Tailnet/main.tl', 'apps/Talk/main.tl', 'apps/Tidy/main.tl', 'apps/Undo/main.tl', 'apps/View/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'guide/01-windows.md', 'guide/02-commands.md', 'guide/03-files.md', 'guide/04-selecting.md', 'guide/05-columns.md', 'guide/06-notes.md', 'guide/07-agents.md', 'guide/08-several-agents.md', 'guide/09-programs.md', 'guide/10-apps.md', 'guide/11-your-page.md', 'guide/12-connections.md', 'guide/commands.md', 'guide/win.md', 'home.md', 'kinds.tl', 'lib/antigravity.tl', 'lib/app.tl', 'lib/bridge.tl', 'lib/claude_code.tl', 'lib/complete.tl', 'lib/data.tl', 'lib/docs.tl', 'lib/drawing.tl', 'lib/edit.tl', 'lib/folder.tl', 'lib/fragment.tl', 'lib/heard.tl', 'lib/host.tl', 'lib/kinds.tl', 'lib/lines.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/past.tl', 'lib/settings.tl', 'lib/sheet.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/speed.tl', 'lib/state.tl', 'lib/theme.tl', 'lib/todo.tl', 'lib/tour.tl', 'lib/tour_commands.tl', 'lib/tour_windows.tl', 'lib/units.tl', 'lib/updates.tl', 'lib/views.tl', 'lib/words.tl', 'practice/form.md', 'practice/plan.md', 'settings.tl', 'shortcuts.tl', 'start.sh', 'theme.tl', 'themes/acme.tl', 'themes/day-night.tl', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl', 'views/todo.tl', 'words.tl'];
>>>>>>> origin/main
// The name of this worker is the query of the page.
const encoder = new TextEncoder(), early = [], PLAIN = new URLSearchParams(name).has('plain');
/** Whether this is a new machine that ends with the page (`?new`). Its disk and its keys are only in memory, and it opens nothing that the browser stores. */
const NEW = new URLSearchParams(name).has('new');
/** The id of the window program in the machine. */
const WINDOWS = 'windows';
/**
 * The person's keys. They stay outside the machine, so that no program or agent in it can read them. A program uses `key:HOST` in place of the key
 * for HOST.
 */
const open_keys = key => NEW ? Object.assign(new Keys(), {all: new Map(), async changed(edit) { edit(this.all); }}) : Keys.open('keys.json', {key}), keep = (site, key) => keys.keep(site, key.trim());
let host, keys, github, tailnet, faults = '', locking = null;
/** The key of a locked machine, once the passkey in the page has given it. */
const given = Promise.withResolvers();
/** Calls `take` with each complete line of the incoming bytes. `rest()` returns the incomplete line, and `back` restores it. */
const lines = take => { const decoder = new TextDecoder(); let rest = ''; return Object.assign(bytes => { const all = (rest + decoder.decode(bytes, {stream: true})).split('\n'); rest = all.pop(); all.forEach(take); }, {rest: () => rest, back: text => { rest = text; }}); };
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
/** When this page resumed the machine, until the window program answers, and whether it resumed one. */
let waits_since = null, woken = false;
const said = lines(line => { const what = JSON.parse(line); if (waits_since !== null && what.kind === 'did' && what.n === 0) { waits_since = null; if (what.error) postMessage({kind: 'restart'}); else tailnet.wake(); } if (what.kind === 'ready') { tailnet.wake(); reached('ready'); measures.add('machine', woken ? 'resume' : 'start', steps.ready - passkey_ms, {at: performance.timeOrigin, passkey: passkey_ms, ...steps}); } if (what.kind === 'keep') keep(what.host, what.key).catch(error => fault(error.message)); else if (what.kind === 'github') github.start(what.id); else postMessage(what); }), troubled = lines(fault);
const happened = lines(line => {
  const {output, fd, exit, error} = JSON.parse(line);
  if (output !== undefined) (fd === 1 ? said : troubled)(Uint8Array.fromBase64(output));
  else if (error !== undefined) fault(error);
  else if (locking) host.stdin.end();
  // A saved machine whose window program does not answer is of no use, so the page starts a new one.
  else if (waits_since !== null) postMessage({kind: 'restart'});
  else { troubled(encoder.encode('\n')); postMessage({kind: 'failed', text: `the window program ended with status ${exit}`, faults}); }
}), broken = lines(fault);
/** Saves the machine when the page closes. It is undefined until the worker starts or resumes the machine. */
let leaves, left = false;
/** Whether the dev server sent newer files than those that this worker loaded. The next page then starts a new machine. */
let newer = false;
onmessage = async ({data}) => {
  if (data.leaves) {
    left = true; leave();
    try { await leaves?.(); } catch (error) { console.error(error); }
    return Atomics.store(data.leaves, 0, 1);
  }
  if (data.key) return given.resolve(data.key);
  if (data.path === 'page/came') newer = true;
  // The window program stores its state when its input ends, and then the machine ends.
  if (data.lock) { locking = data.lock; measures.flush(); return request({eof: true}); }
  // The key stays here. The program receives only its name.
  if (data.keep) { const {id, host: site, key} = data.keep; try { await keep(site, key); } catch { return postMessage({kind: 'status', id, html: 'The browser could not store this key'}); } data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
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

/** Where cosmic keeps what it compiled, on the disk. */
const KEPT = '/cache/cosmic/standalone';
/** Returns the compiled programs that `loading` (`builds`) gives: the name of each file in `KEPT`, and its bytes. */
async function compiled(loading) {
  const all = await loading.all, start = all.indexOf(10) + 1, list = JSON.parse(new TextDecoder().decode(all.subarray(0, start)));
  if (list.reduce((size, one) => size + one.size, start) !== all.length) throw new Error('they did not load completely');
  let at = start;
  return list.map(({path, size}) => ({path, data: all.subarray(at, at += size)}));
}
/** Returns the first files of the disk of a new machine: the programs that a start runs, compiled. Without them, cosmic compiles the programs. */
async function first(loading) {
  // boot.tl needs the folder of the disk, and there are no files to copy.
  const files = {[`${DISK}/carried`]: new Uint8Array()};
  try { for (const {path, data} of await compiled(loading)) files[`${DISK}${KEPT}/${path}`] = data; } catch (error) { console.warn(`the programs are compiled here: ${error.message}`); }
  return files;
}

/**
 * Puts the compiled programs that a start runs on the disk, so that this start does not compile them (site/builds.tl). `loading` is what `builds`
 * returns. `sum` names the version of cosmic and of the programs. The file `/compiled` has the one for which this was done last. If they do not load,
 * cosmic compiles the programs. The next start does not try again, because a change of the disk would end the saved machine.
 * It first removes all that cosmic compiled before, so that the disk does not grow with each version. cosmic compiles a person's own programs again.
 */
async function build(disk, loading, sum) {
  const files = new Map(disk.list().map(({path, kind, bytes}) => [path, {kind, bytes}])), mark = files.get('/compiled')?.bytes, was = new Uint8Array(mark?.size ?? 0);
  mark?.read(was, 0);
  if (new TextDecoder().decode(was) === sum) return loading.stop();
  const remove = path => { const {bytes} = files.get(path); disk.remove(bytes, path); disk.release(bytes); files.delete(path); };
  const create = async (path, kind, mode, data) => {
    if (files.has(path)) { if (kind === 'dir') return; remove(path); }
    if (disk.low) await disk.refill();
    const bytes = disk.create(path, kind, mode);
    files.set(path, {kind, bytes});
    if (data) bytes.write(data, 0);
  };
  let list = [];
  try { list = await compiled(loading); } catch (error) { console.warn(`the programs are compiled here: ${error.message}`); }
  // Until 2026-12-29 these programs had build directories, of some MB for each version.
  if (files.has('/built')) { for (const [path, {kind}] of [...files]) if (kind === 'file' && path.startsWith('/builds/')) remove(path); remove('/built'); }
  const clear = () => { for (const [path, {kind}] of [...files]) if (kind === 'file' && path.startsWith(`${KEPT}/`)) remove(path); };
  clear();
  try {
    for (let at = KEPT.indexOf('/', 1); at > 0; at = KEPT.indexOf('/', at + 1)) await create(KEPT.slice(0, at), 'dir', 0o700);
    await create(KEPT, 'dir', 0o700);
    for (const {path, data} of list) await create(`${KEPT}/${path}`, 'file', 0o600, data);
    disk.commit();
  } catch (error) {
    // The browser can have no space for them. A file whose bytes are not there would run as an empty program.
    clear();
    throw error;
  } finally { await create('/compiled', 'file', 0o644, encoder.encode(sum)); disk.commit(); }
}
/** How long the compiled programs may send nothing, in ms. To compile the programs takes far more data, so a slow line has all the time that it needs. */
const SILENT = 20000;
/** Loads the compiled programs. `all` is a promise of their bytes, and `stop` ends the load. */
function builds() {
  const end = new AbortController();
  const all = (async () => {
    let timer; const parts = [], waits = () => { clearTimeout(timer); timer = setTimeout(() => end.abort(new Error(`nothing came for ${SILENT / 1000} s`)), SILENT); };
    try {
      waits();
      const got = await fetch('builds.wasm', {signal: end.signal});
      if (!got.ok) throw new Error(`they did not load (${got.status})`);
      for (const reader = got.body.getReader(); ;) { const {done, value} = await reader.read(); if (done) break; waits(); parts.push(value); }
      return new Uint8Array(await new Blob(parts).arrayBuffer());
    } finally { clearTimeout(timer); }
  })();
  // The disk is not open yet when this can fail.
  all.catch(() => {});
  return {all, stop: () => end.abort()};
}

/** Opens the disk of the machine and the keys. If the machine is locked, first waits for the key. A new machine has no disk to open, so this returns null. */
async function opened(module) {
  if (!NEW) await alone();
  const locked = NEW ? null : await passkey();
  if (locked) postMessage({kind: 'locked', id: locked.id});
  const asked = performance.now(), key = locked ? await given.promise : null; passkey_ms = performance.now() - asked;
  const disk = NEW ? null : await PrivateFiles.open(locked ? 'locked' : 'machine', {key: key ?? OPEN, module, wait: 5000, measure: hosted});
  keys = await open_keys(key);
  github = new Github(keys, (id, words) => ask({n: 0, path: `${id}/ctl`, data: `github ${words}`}));
  return disk;
}

try {
  const loading = builds();
  const [{module, bytes}, boot, ...came] = await Promise.all([loadProgram(location.origin),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(async got => { if (!got.ok) throw new Error(`${name} did not load (${got.status})`); return new Uint8Array(await got.arrayBuffer()); }))]);
  reached('files'); const disk = await opened(module), old = disk && await before(disk, module);
  reached('disk');
  const digest = async parts => new Uint8Array(await crypto.subtle.digest('SHA-256', await new Blob(parts).arrayBuffer())).toHex(), streams = [happened, said];
  const own = disk ? {} : await first(loading);
  if (disk) await build(disk, loading, await digest([bytes.sum, boot, ...came])).catch(error => console.warn(`the compiled programs are not on the disk: ${error.message}`));
  // A new version of these files starts the machine again.
  const sum = await digest([String(PLAIN), boot, ...came]);
  reached('built');
  tailnet = new Tailnet({keys, module, cosmic: bytes, fault});
  const made = new Host({measure: hosted, args: ['cosmic', '--database', '/cosmic.db', 'machine', `${DISK}/machine.db`], workers: crossOriginIsolated,
    files: {...own, '/cosmic.db': bytes, '/boot/main.tl': boot, '/boot/lib/own.tl': came[HOME_FILES.indexOf('lib/own.tl')], ...Object.fromEntries(HOME_FILES.map((name, n) => [`/use/${name}`, came[n]]))},
    env: {PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: `${DISK}/builds`, XDG_CACHE_HOME: `${DISK}/cache`, COSMIC_MEASURE: MEASURES, GITHUB_TOKEN: 'key:api.github.com', ...PLAIN && {PLAIN: '1'}}, schemes: tailnet.schemes(fetching(bridged(github.signed(fetch)))), out: (fd, bytes) => (fd === 1 ? happened : broken)(bytes)});
  if (disk) made.mount(DISK, disk);
  if (old) made.mount('/before', old);
  made.stdin.opened();
  // If the page has closed already, the saved machine stays for the next page.
  if (left) await new Promise(() => {});
  const begun = Promise.withResolvers();
  // A machine that is not ready is not worth saving, and the next page starts anew.
  if (disk) leaves = async () => { await begun.promise; if (!locking && (woken || steps.ready)) await made.save(disk, () => ({sum: newer ? null : sum, hangs: waits_since !== null && performance.now() - waits_since > 5000, rests: streams.map(one => one.rest())}));
    // A token for renewal works once, so what GitHub answers must be stored.
    await github.renewing?.catch(() => {}); };
  // If the window program did not answer the last page in 5 seconds, it hangs, and the machine starts again.
  const resumed = await (disk && made.resume(disk, module, note => note.sum === sum && !note.hangs));
  host = made;
  if (resumed) { woken = true; waits_since = performance.now(); resumed.note.rests.forEach((rest, n) => streams[n].back(rest)); ask({n: 0, path: 'page/again', data: ''}); } else request({start: {words: ['/boot/main.tl']}});
  early.splice(0).forEach(ask);
  const ends = made.run(module);
  github.resume();
  begun.resolve();
  const code = await ends;
  if (left) await new Promise(() => {});
  if (!locking) postMessage({kind: 'failed', text: `the machine ended with status ${code}`, faults});
  else {
    old?.close();
    try { await lock(disk, locking, module, () => open_keys(locking.key)); postMessage({kind: 'again'}); } catch (error) { postMessage({kind: 'failed', text: `the machine is not locked, and its files are unchanged: ${error.message}`, whole: true}); }
  }
} catch (error) { postMessage({kind: 'failed', text: `the machine ${locking ? 'is not locked' : 'did not start'}: ${error.message}`, whole: error.whole || locking !== null}); }
