// Hosts the machine of the page. `cosmic machine` runs here with its disk, one SQLite database in the browser's storage. It runs boot.tl, which
// becomes the program that holds the windows (home/apps/windows/main.tl). What that program draws at /dev/draw are the messages of this worker. Each
// program runs in its own worker. Beside the messages of home/lib/host.tl, this worker sends `locked` (the machine needs the passkey `id`), `again` (it is
// locked now, and starts again) and `failed` (`text`, the output `faults`, and `whole` if nothing of the machine is broken).
import {Host, PrivateFiles, loadProgram} from './host.mjs';
import {Keys, Signer} from './keys.mjs';
import {fetching} from './worker_http.mjs';
import {Measures} from './measure.js';
import {offerServices} from './services.mjs';
// The dev server and `cmd/site make` write this list of the files of static/home (site/files.tl).
import {HOME_FILES} from './home.js';
import {NAMED, OPEN, alone, lock, own, passkey} from './lock.js';
import {Tailnet} from './tailnet.js';

const DISK = '/disk';
/** The Worker that passes a sign-in to a service on, because a page cannot read the answers of most services (cmd/sign_in/relay.tl). */
const RELAY = 'https://cosmic-sign-in.cosmic-as.workers.dev', relayed = address => address.replace('https:/', RELAY);
// The name of this worker is the path and the query of the page.
const encoder = new TextEncoder(), early = [], query = new URLSearchParams(name.replace(/^[^?]*/, '')), PLAIN = query.has('plain');
/** Whether this is a new machine that ends with the page (`?new`). Its disk and its keys are only in memory, and it opens nothing that the browser stores. */
const NEW = query.has('new');
/** The id of the window program in the machine. */
const WINDOWS = 'windows';
/**
 * The person's keys. They stay outside the machine, so that no program or agent in it can read them. A program uses `key:HOST` in place of the key
 * for HOST.
 */
const open_keys = key => NEW ? Object.assign(new Keys(), {all: new Map(), async changed(edit) { edit(this.all); }}) : Keys.open(own('keys.json'), {key}), keep = (site, key) => keys.keep(site, key.trim());
let host, keys, signer, tailnet, faults = '', locking = null;
/** The key of a locked machine, once the passkey in the page has given it. */
const given = Promise.withResolvers();
/** Calls `take` with each complete line of the incoming bytes. `rest()` returns the bytes of the incomplete line in base64, and `back` restores them. */
const lines = take => {
  let rest = [];
  const whole = () => { const all = new Uint8Array(rest.reduce((n, {length}) => n + length, 0)); let at = 0; for (const one of rest) { all.set(one, at); at += one.length; } return all; };
  return Object.assign(bytes => {
    const end = bytes.lastIndexOf(10);
    if (end < 0) { rest.push(bytes.slice()); return; }
    rest.push(bytes.subarray(0, end));
    const all = new TextDecoder().decode(whole()).split('\n');
    rest = [bytes.slice(end + 1)];
    all.forEach(take);
  }, {rest: () => whole().toBase64(), back: text => { rest = [Uint8Array.fromBase64(text)]; }});
};
const request = what => host.stdin.push(encoder.encode(JSON.stringify({id: WINDOWS, ...what}) + '\n'));
/** The id at /dev/draw of the program that the page shows: the first one that draws, until it is gone. */
let screen;
const ask = call => { if (host && screen) request({id: screen, act: call}); else early.push(call); };
/** The file in the machine with the compiled programs. */
const COMPILED = '/boot/compiled';
const measures = new Measures(records => { if (screen) ask({path: 'page/measure', data: JSON.stringify(records)}); }, ['commit']);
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
function hosted({kind, at, ms, args, env, code, signal, idle, calls, bytes}) {
  if (kind === 'commit') measures.add(kind, 'disk', ms, {at, ...ms >= 50 && {bytes}});
  else if (kind === 'load') measures.add(kind, called(args, env), ms, {at});
  // A program without a code became another one. One that was asked to end did not fail. One that hung (9) or crashed (6) did.
  else measures.add(kind, called(args, env), ms, {at, idle, calls, failed: code !== undefined && code !== 0 && code !== 130 && ![2, 15].includes(signal)});
}
/** What only this worker knows of the facts that the page tells (`Host.Facts` in home/lib/host.tl). A name with a space is not that of a host (tailnet.js). */
const known = () => ({keys: keys.hosts().filter(name => !name.includes(' ')), tailnet: tailnet.on});
const fault = text => { faults = (faults + text + '\n').slice(-8000); console.error(text); };
/** When this page resumed the machine, until the window program answers, and whether it resumed one. */
let waits_since = null, woken = false;
/** Takes one message of the program `id`. */
function said(what, id) {
  // boot.tl gives a key before the windows are there.
  if (what.kind === 'keep') return void keep(what.host, what.key).catch(error => fault(error.message));
  if (!screen) { screen = id; early.splice(0).forEach(ask); }
  if (id !== screen) return;
  if (waits_since !== null && what.kind === 'did' && what.n === 0) { waits_since = null; if (what.error) postMessage({kind: 'restart'}); else tailnet.wake(); }
  if (what.kind === 'ready') { tailnet.wake(); reached('ready'); measures.add('machine', woken ? 'resume' : 'start', steps.ready - passkey_ms, {at: performance.timeOrigin, passkey: passkey_ms, ...steps}); }
  postMessage(what.kind === 'info' ? {...what, ...known()} : what);
}
const troubled = lines(fault);
const happened = lines(line => {
  const {id, draw, eof, output, fd, exit, error} = JSON.parse(line);
  if (draw !== undefined) said(draw, id);
  else if (eof) { if (id === screen) screen = undefined; }
  else if (output !== undefined) {
    const bytes = Uint8Array.fromBase64(output);
    // A window program of an older version, which the person has changed, draws on its standard output. The page says so at a message without a kind.
    if (fd === 1 && !screen && new TextDecoder().decode(bytes).startsWith('{"kind":')) postMessage({});
    troubled(bytes);
  }
  else if (error !== undefined) fault(error);
  else if (locking) host.stdin.end();
  // A saved machine whose window program does not answer is of no use, so the page starts a new one. So is one whose window program was busy when the last
  // page closed: the save ended it with SIGKILL, which is status 137. An answer to the last page, still in the pipe, can end the wait before that.
  else if (waits_since !== null || (woken && exit === 137 && !left)) postMessage({kind: 'restart'});
  else { troubled(encoder.encode('\n')); postMessage({kind: 'failed', text: `the window program ended with status ${exit}`, faults}); }
}), broken = lines(fault);
/** Saves the machine when the page closes. It is undefined until the worker starts or resumes the machine. */
let leaves, left = false;
/** Whether the dev server sent newer files than those that this worker loaded. The next page then starts a new machine. */
let newer = false;
onmessage = async ({data}) => {
  if (data.leaves) {
    left = true;
    Atomics.store(data.leaves, 1, 1);
    try { await leaves?.(); } catch (error) { console.error(error); }
    return Atomics.store(data.leaves, 0, 1);
  }
  if (data.key) return given.resolve(data.key);
  if (data.path === 'page/came') newer = true;
  // The window program stores its state when its screen is gone, and then the machine ends.
  if (data.lock) { locking = data.lock; measures.flush(); return screen ? request({id: screen, eof: true}) : host.stdin.end(); }
  // The key stays here. The program receives only its name.
  if (data.keep) { const {id, host: site, key} = data.keep; try { await keep(site, key); } catch { return postMessage({kind: 'status', id, html: 'The browser could not store this key'}); } data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
  ask(data);
};

/**
 * Returns the person's files from the earlier layout, in which each was a separate file of the browser, or null if there are none. boot.tl copies
 * them and then creates `/carried` on `disk`.
 */
async function before(disk, module) {
  if (NAMED || disk.list().some(({path}) => path === '/carried')) return null;
  try { await (await navigator.storage.getDirectory()).getDirectoryHandle('ui'); } catch (error) { if (error.name === 'NotFoundError') return null; throw error; }
  return PrivateFiles.open('ui', {key: OPEN, module, wait: 5000, spare: 0});
}

/** Loads the programs that a start runs, compiled (site/builds.tl), or returns null if that fails. cosmic then compiles them in the machine. */
async function compiled() {
  try {
    const got = await fetch('builds.wasm');
    if (!got.ok) throw new Error(`they did not load (${got.status})`);
    return new Uint8Array(await got.arrayBuffer());
  } catch (error) { console.warn(`the programs are compiled here: ${error.message}`); return null; }
}

/**
 * Returns the names of the services that the computer gives this page (`cosmic machine --page --service NAME`), and its address for the variable COMPUTER.
 * Before the sign-in it names none. Any other page has no such computer.
 */
async function computer() {
  const none = {offered: []};
  if (location.hostname !== 'localhost') return none;
  try {
    const got = await fetch('/services', {cache: 'no-store', signal: AbortSignal.timeout(2000)});
    if (!got.ok && got.status !== 401) return none;
    return {offered: got.ok ? (await got.json()).services : [], address: location.origin};
  } catch { return none; }
}

/** Opens the disk of the machine and the keys. If the machine is locked, first waits for the key. A new machine has no disk to open, so this returns null. */
async function opened(module) {
  if (!NEW) await alone();
  const locked = NEW ? null : await passkey();
  if (locked) postMessage({kind: 'locked', id: locked.id});
  const asked = performance.now(), key = locked ? await given.promise : null; passkey_ms = performance.now() - asked;
  const disk = NEW ? null : await PrivateFiles.open(own(locked ? 'locked' : 'machine'), {key: key ?? OPEN, module, wait: 5000, measure: hosted});
  keys = await open_keys(key);
  return disk;
}

/**
 * Returns `fetch` for the programs, with the person's keys and the sign-ins to `services` (home/services.json). The programs know the addresses of a sign-in at
 * the relay, so the hosts of a sign-in, such as github.com, stay reachable through a tailnet. A program that uses an address of the service itself through an exit node gets a real token.
 */
function signed(services) {
  const send = signer.signed(fetch);
  return async (url, how) => {
    const {origin, pathname} = new URL(url), address = `https:/${pathname}`;
    if (origin !== RELAY) return send(url, how);
    // Another answer of the relay would have a token in it.
    return how.method === 'POST' && services.some(it => address === it.code || address === it.token) ? send(address, how) : new Response(null, {status: 404});
  };
}

try {
  const found = computer();
  const [{module, bytes}, programs, boot, ...came] = await Promise.all([loadProgram(location.origin), compiled(),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(async got => { if (!got.ok) throw new Error(`${name} did not load (${got.status})`); return new Uint8Array(await got.arrayBuffer()); }))]);
  reached('files'); const {offered, address} = await found, disk = await opened(module), old = disk && await before(disk, module);
  reached('disk');
  const services = JSON.parse(new TextDecoder().decode(came[HOME_FILES.indexOf('services.json')]));
  signer = new Signer({keys, module, cosmic: bytes, services, reach: (url, how) => fetch(relayed(new URL(url).href), how), fault});
  const listed = encoder.encode(JSON.stringify(services.map(it => ({...it, code: relayed(it.code), token: relayed(it.token)}))));
  const digest = async parts => new Uint8Array(await crypto.subtle.digest('SHA-256', await new Blob(parts).arrayBuffer())).toHex();
  // A new version of these files starts the machine again.
  const sum = await digest([String(PLAIN), boot, ...came, listed]);
  tailnet = new Tailnet({keys, own: [new URL(RELAY).host, ...services.map(it => it.host)], module, cosmic: bytes, fault});
  // `/carried` on a new disk says that there are no files to copy (static/boot.tl).
  const made = new Host({measure: hosted, args: ['cosmic', '--database', '/cosmic.db', 'machine', `${DISK}/machine.db`], workers: crossOriginIsolated,
    files: {...programs && {[COMPILED]: programs}, ...!disk && {[`${DISK}/carried`]: new Uint8Array()}, '/cosmic.db': bytes, '/boot/main.tl': boot, '/boot/lib/own.tl': came[HOME_FILES.indexOf('lib/own.tl')], ...Object.fromEntries(HOME_FILES.map((name, n) => [`/use/${name}`, came[n]])), '/use/services.json': listed},
    env: {PATH: '/bin', ...address && {COMPUTER: address}, XDG_CACHE_HOME: `${DISK}/cache`, ...programs && {COSMIC_COMPILED: COMPILED}, ...Object.fromEntries(services.map(it => [it.variable, `key:${it.host}`])), ...PLAIN && {PLAIN: '1'}}, schemes: tailnet.schemes(fetching(signed(services))), out: (fd, bytes) => (fd === 1 ? happened : broken)(bytes)});
  // A service of this machine keeps its name (home/lib/served.tl, tailnet.js), and so does a program that listens there.
  const ours = new Set(['tailnet', ...HOME_FILES.map(name => /^services\/(\w+)\.tl$/.exec(name)?.[1])]),
    taken = name => { const node = made.nodes.get(`/srv/${name}`); return ours.has(name) || (node !== undefined && !/^service:/.test(node.url ?? '')); };
  const offers = () => {
    for (const name of offered.filter(taken)) fault(`the service ${name} of the computer is not at /n: this machine has one with that name`);
    offerServices(made, offered.filter(name => !taken(name)));
  };
  offers();
  if (disk) made.mount(DISK, disk);
  if (old) made.mount('/before', old);
  made.stdin.opened();
  // If the page has closed already, the saved machine stays for the next page.
  if (left) await new Promise(() => {});
  const begun = Promise.withResolvers();
  // A machine that is not ready is not worth saving, and the next page starts anew.
  if (disk) leaves = async () => { await begun.promise; if (!locking && (woken || steps.ready)) await made.save(disk, () => ({sum: newer ? null : sum, hangs: waits_since !== null && performance.now() - waits_since > 5000, screen, rest: happened.rest()}));
    await signer.rests(); };
  // If the window program did not answer the last page in 5 seconds, it hangs, and the machine starts again.
  const resumed = await (disk && made.resume(disk, module, note => note.sum === sum && !note.hangs));
  // The saved machine has the services of its time.
  if (resumed) offers();
  host = made;
  if (resumed) { woken = true; waits_since = performance.now(); screen = resumed.note.screen; happened.back(resumed.note.rest); ask({n: 0, path: 'page/again', data: ''}); } else request({start: {words: ['/boot/main.tl', 'Draw', 'Lock', 'Tailnet']}});
  early.splice(0).forEach(ask);
  const ends = made.run(module);
  begun.resolve();
  const code = await ends;
  if (left) await new Promise(() => {});
  if (!locking) postMessage({kind: 'failed', text: `the machine ended with status ${code}`, faults});
  else {
    old?.close();
    await signer.rests();
    try { await lock(disk, locking, module, () => open_keys(locking.key)); postMessage({kind: 'again'}); } catch (error) { postMessage({kind: 'failed', text: `the machine is not locked, and its files are unchanged: ${error.message}`, whole: true}); }
  }
} catch (error) { postMessage({kind: 'failed', text: `the machine ${locking ? 'is not locked' : 'did not start'}: ${error.message}`, whole: error.whole || locking !== null}); }
