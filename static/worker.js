// Hosts the machine of the page. `cosmic machine` runs here with its disk, one SQLite database in the browser's storage. Its first program is boot.tl, which
// becomes the program that holds the windows (home/apps/windows/main.tl). What that program draws at /dev/draw are the messages of this worker. Each
// program runs in its own worker. Beside the messages of home/lib/host.tl, this worker sends `locked` (the machine needs the passkey `id`), `again` (it is
// locked now, and starts again) and `failed` (`text`, the output `faults`, and `whole` if nothing of the machine is broken).
import {Host, loadProgram} from './host.mjs';
import {Keys} from './keys.mjs';
import {fetching} from './worker_http.mjs';
import {Measures} from './measure.js';
import {offerServices} from './services.mjs';
// The dev server and `cmd/site make` write this list of the files of static/home (site/files.tl).
import {HOME_FILES} from './home.js';
import {KEYS, LOCKED_KEYS, alone, derived, lock, opened, passkey} from './lock.js';
import {Tailnet} from './tailnet.js';

/** The Worker that passes a sign-in to a service on, because a page cannot read the answers of most services (cmd/sign_in/relay.tl). */
const RELAY = 'https://cosmic-sign-in.cosmic-as.workers.dev', relayed = address => address.replace('https:/', RELAY);
// The name of this worker is the path and the query of the page.
const encoder = new TextEncoder(), early = [], query = new URLSearchParams(name.replace(/^[^?]*/, '')), PLAIN = query.has('plain');
/** Whether this is a new machine that ends with the page (`?new`). Its disk and its keys are only in memory, and it opens nothing that the browser stores. */
const NEW = query.has('new');
/** The disk of the machine. Only `cosmic machine` opens it, and serves it to the programs. That of a new machine is in memory. */
const DISK = NEW ? '/disk.db' : '/disk/disk.db';
/**
 * `keys` has the person's keys. They stay outside the machine, so that no program or agent in it can read them. A program uses `key:HOST` in place of the
 * key for HOST. It can see the names of the keys at /mnt/factotum and add one, but only the person can delete one, in the page.
 */
let host, keys, tailnet, faults = '', locking = null;
/** The key of a locked machine, once the passkey in the page has given it. */
const given = Promise.withResolvers();
/** Calls `take` with each complete line of the incoming bytes. */
const lines = take => {
  let rest = [];
  return bytes => {
    const end = bytes.lastIndexOf(10);
    if (end < 0) { rest.push(bytes.slice()); return; }
    const decoder = new TextDecoder(), all = [...rest, bytes.subarray(0, end)].map(one => decoder.decode(one, {stream: true})).join('').split('\n');
    rest = [bytes.slice(end + 1)];
    all.forEach(take);
  };
};
/** The id at /dev/draw of the program that the page shows: the first one that draws, until it is gone. */
let screen;
const ask = call => { if (host && screen && !locking) host.stdin.push(encoder.encode(JSON.stringify({id: screen, act: call}) + '\n')); else early.push(call); };
/** The first program, with the names of what this page can do (home/lib/able.tl). */
const FIRST = ['/boot/main.tl', 'Draw', 'Keys', 'Lock', 'Tailnet'];
/** The file in the machine with the compiled programs. */
const COMPILED = '/boot/compiled';
const measures = new Measures(records => { if (screen) ask({path: 'page/measure', data: JSON.stringify(records)}); });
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
/** Records what the host of the programs reports: the start and the end of each program. */
function hosted({kind, at, ms, args, env, code, signal, idle, calls}) {
  if (kind === 'load') measures.add(kind, called(args, env), ms, {at});
  // A program without a code became another one. One that was asked to end did not fail. One that hung (9) or crashed (6) did.
  else measures.add(kind, called(args, env), ms, {at, idle, calls, failed: code !== undefined && code !== 0 && code !== 130 && ![2, 15].includes(signal)});
}
/** Returns what only this worker knows of the facts that the page tells (`Host.Facts` in home/lib/host.tl). */
const known = async () => { await tailnet.loaded; return {keys: await keys.hosts(), tailnet: tailnet.on}; };
const fault = text => { faults = (faults + text + '\n').slice(-8000); console.error(text); };
/** Takes one message of the program `id`. */
function said(what, id) {
  if (!screen) { screen = id; early.splice(0).forEach(ask); }
  if (id !== screen) return;
  if (what.kind === 'ready') { tailnet.wake(); reached('ready'); measures.add('machine', 'start', steps.ready - passkey_ms, {at: performance.timeOrigin, passkey: passkey_ms, ...steps}); }
  if (what.kind === 'info') known().catch(error => { fault(error.message); return {}; }).then(more => postMessage({...what, ...more}));
  else postMessage(what);
}
/** What the programs write to their outputs, and what the machine says of itself. */
const troubled = lines(line => {
  // A window program of an older version, which the person has changed, draws on its standard output. The page says so at a message without a kind.
  if (!screen && line.startsWith('{"kind":')) postMessage({});
  fault(line);
});
const happened = lines(line => {
  const {id, draw, eof} = JSON.parse(line);
  if (draw !== undefined) said(draw, id);
  else if (eof && id === screen) screen = undefined;
});
/** Ends the machine when the page closes. It is undefined until the machine runs. */
let leaves, left = false;
onmessage = async ({data}) => {
  if (data.leaves) {
    left = true;
    Atomics.store(data.leaves, 1, 1);
    try { await leaves?.(); } catch (error) { console.error(error); }
    return Atomics.store(data.leaves, 0, 1);
  }
  if (data.key) return given.resolve(data.key);
  // The screen is gone when the input ends. The window program then stores its state and ends, and so does the machine.
  if (data.lock) { measures.flush(); locking = data.lock; return host.stdin.end(); }
  // The key stays here. The program receives only its name.
  const change = data.keep ?? data.forget;
  if (change) {
    const {id, host: site, key} = change;
    try { await (data.keep ? keys.add(site, key.trim()) : keys.delete(site)); } catch (error) { return postMessage({kind: 'status', id, html: `${data.keep ? 'Not stored' : 'Not deleted'}: ${error.message.replace(/[<&]/g, one => `&#${one.charCodeAt(0)};`)}`}); }
    data = {n: 0, path: `${id}/ctl`, data: `${data.keep ? 'typed' : 'forgot'} key:${site}`};
  }
  ask(data);
};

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

/** Opens the disk of the machine and the keys, which `options` describe (keys.mjs), and returns the disk with the key that it is encrypted with. If the machine is locked,
 * first waits for the key. A new machine has no disk to open. `parts` is that of lock.js. */
async function opens(parts, options) {
  if (!NEW) await alone();
  const locked = NEW ? null : await passkey();
  if (locked) postMessage({kind: 'locked', id: locked.id});
  const asked = performance.now(), key = locked ? await given.promise : null; passkey_ms = performance.now() - asked;
  const disk = NEW ? null : await opened(key, parts);
  keys = await Keys.open(NEW ? null : locked ? LOCKED_KEYS : KEYS, {...options, module: parts.module, cosmic: parts.cosmic, key, wait: 5000});
  return {disk, sealed: key && await derived(key)};
}

/** Returns `fetch` for the programs, with the person's keys. They get no answer of the relay, because one can have a token in it: /mnt/factotum/signin signs in. */
function signed() {
  const send = keys.signed(fetch);
  return async (url, how) => new URL(url).origin === RELAY ? new Response(null, {status: 404}) : send(url, how);
}

try {
  const found = computer();
  const [{module, bytes}, programs, boot, locks, ...came] = await Promise.all([loadProgram(location.origin), compiled(),
    ...['boot.tl', 'lock.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(async got => { if (!got.ok) throw new Error(`${name} did not load (${got.status})`); return new Uint8Array(await got.arrayBuffer()); }))]);
  reached('files'); const {offered, address} = await found, services = JSON.parse(new TextDecoder().decode(came[HOME_FILES.indexOf('services.json')]));
  const parts = {module, cosmic: bytes, locks}, {disk, sealed} = await opens(parts, {services, reach: (url, how) => fetch(relayed(new URL(url).href), how), fault});
  tailnet = new Tailnet({keys, own: [new URL(RELAY).host, ...services.map(it => it.host)], module, cosmic: bytes, fault});
  reached('disk');
  const made = new Host({measure: hosted, args: ['cosmic', '--database', '/cosmic.db', 'machine', ...sealed ? ['--encrypted'] : [], DISK, ...FIRST], workers: crossOriginIsolated,
    files: {...programs && {[COMPILED]: programs}, '/cosmic.db': bytes, '/boot/main.tl': boot, '/boot/lib/own.tl': came[HOME_FILES.indexOf('lib/own.tl')], ...Object.fromEntries(HOME_FILES.map((name, n) => [`/use/${name}`, came[n]]))},
    env: {PATH: '/bin', TZ: Intl.DateTimeFormat().resolvedOptions().timeZone, ...address && {COMPUTER: address}, ...programs && {COSMIC_COMPILED: COMPILED}, ...Object.fromEntries(services.map(it => [it.variable, `key:${it.host}`])), ...PLAIN && {PLAIN: '1'}}, schemes: tailnet.schemes(fetching(signed()), {'/srv/factotum': keys.files()}), out: (fd, bytes) => (fd === 1 ? happened : troubled)(bytes)});
  // A service of this machine keeps its name (home/lib/served.tl, tailnet.js), and so does a program that listens there.
  const ours = new Set(['tailnet', 'factotum', ...HOME_FILES.map(name => /^services\/(\w+)\.tl$/.exec(name)?.[1])]),
    taken = name => { const node = made.nodes.get(`/srv/${name}`); return ours.has(name) || (node !== undefined && !/^service:/.test(node.url ?? '')); };
  const offers = () => {
    for (const name of offered.filter(taken)) fault(`the service ${name} of the computer is not at /n: this machine has one with that name`);
    offerServices(made, offered.filter(name => !taken(name)));
  };
  offers();
  if (disk) made.mount('/disk', disk);
  made.stdin.opened();
  if (sealed) made.stdin.push(sealed);
  if (left) await new Promise(() => {});
  host = made;
  early.splice(0).forEach(ask);
  const ends = made.run(module);
  // The window program stores its state when the input ends. A token for renewal works only once, so the next one must be stored.
  leaves = async () => { made.stdin.end(); await ends; disk?.close(); await keys.close(); };
  const code = await ends;
  if (left) await new Promise(() => {});
  if (locking) {
    try { await lock(disk, keys, locking, parts); postMessage({kind: 'again'}); } catch (error) { postMessage({kind: 'failed', text: `the machine is not locked, and its files are unchanged: ${error.message}`, whole: true}); }
  } else { troubled(encoder.encode('\n')); postMessage({kind: 'failed', text: `the window program ended with status ${code}`, faults}); }
} catch (error) { postMessage({kind: 'failed', text: `the machine ${locking ? 'is not locked' : 'did not start'}: ${error.message}`, whole: error.whole || locking !== null}); }
