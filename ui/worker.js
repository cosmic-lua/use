// The host of the machine of the page: `cosmic machine` runs here with its disk, one SQLite database that the browser keeps, and runs boot.tl, which becomes the
// program that holds the windows (home/apps/windows/main.tl). The lines of JSON of that program are the messages of this worker. Each program has a worker of its own.
import {Host, PrivateFiles, loadProgram} from './host.mjs';
import {tls} from './net.js';
import * as vault from './vault.js';

// What a browser keeps for a site lies beside whatever could open it, so the key is no secret.
const KEY = new Uint8Array(32), DISK = '/disk', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Counter/main.tl', 'apps/Demo/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/List/main.tl', 'apps/OpenRouter/main.tl', 'apps/Script/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'home.md', 'lib/app.tl', 'lib/fragment.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/units.tl', 'lib/views.tl', 'settings', 'shortcuts', 'start.sh', 'style.css', 'themes/acme.css', 'themes/night.css', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl'];
const encoder = new TextEncoder(), early = [], PLAIN = new URLSearchParams(location.search).has('plain');
/** The program that holds the windows, as the machine calls it. */
const WINDOWS = 'windows';
let host, faults = '';
/** Gives `take` each whole line of the bytes that come. */
const lines = take => { const decoder = new TextDecoder(); let rest = ''; return bytes => { const all = (rest + decoder.decode(bytes, {stream: true})).split('\n'); rest = all.pop(); all.forEach(take); }; };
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
onmessage = async ({data}) => {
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

try {
  const [{module, bytes, rest}, boot, ...came] = await Promise.all([loadProgram(new URL('cosmic', location.href).href),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(async got => new Uint8Array(await got.arrayBuffer()))), vault.opened()]);
  const disk = await PrivateFiles.open('machine', {key: KEY, module, wait: 5000}), old = await before(disk, module);
  const made = new Host({args: ['cosmic', '--database', '/cosmic.db', 'machine', `${DISK}/machine.db`], workers: crossOriginIsolated,
    files: {'/cosmic.db': bytes, '/boot/main.tl': boot, '/boot/lib/own.tl': came[HOME_FILES.indexOf('lib/own.tl')], ...Object.fromEntries(HOME_FILES.map((name, n) => [`/use/${name}`, came[n]]))},
    env: {PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: '/tmp/cosmic', XDG_CACHE_HOME: `${DISK}/cache`, ...PLAIN && {PLAIN: '1'}}, schemes: {tls}, out: (fd, bytes) => (fd === 1 ? happened : broken)(bytes)});
  made.mount(DISK, disk);
  if (old) made.mount('/before', old);
  made.stdin.opened();
  host = made; request({start: {words: ['/boot/main.tl']}}); early.splice(0).forEach(ask);
  postMessage({failed: `the machine ended with ${await host.run(module)}`, faults});
} catch (error) { postMessage({failed: `the machine did not start: ${error.message}`}); }
