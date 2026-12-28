// Runs boot.tl, by cosmic as wasm, which becomes the program that holds the windows (home/apps/windows/main.tl). Its lines of JSON are the messages of this worker. What it and its programs write below /home stays in the browser.
import {Host, PartedBytes, PrivateFiles} from './host.mjs';
import {tls} from './net.js';
import * as vault from './vault.js';

// What a browser keeps for a site lies beside whatever could open it, so the key is no secret.
const KEY = new Uint8Array(32), HOME = '/home', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Counter/main.tl', 'apps/Demo/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/List/main.tl', 'apps/OpenRouter/main.tl', 'apps/Script/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'home.md', 'lib/app.tl', 'lib/fragment.tl', 'lib/heard.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/units.tl', 'lib/views.tl', 'settings', 'shortcuts', 'start.sh', 'style.css', 'themes/acme.css', 'themes/night.css', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl', 'words'];
// The name of this worker is the query of the page: a copy that offline.js kept has the address of its file alone.
const encoder = new TextEncoder(), decoder = new TextDecoder(), early = [], PLAIN = new URLSearchParams(name).has('plain'), APP = new URLSearchParams(name).has('app');
let host, rest = '', faults = '';
const ask = call => host.stdin.push(encoder.encode(JSON.stringify(call) + '\n'));
onmessage = async ({data}) => {
  // A key that the person typed stays here, and the program hears of its name.
  if (data.keep) { const {id, host: site, key} = data.keep; await vault.keep(site, key); data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
  if (host) ask(data); else early.push(data);
};

/** The name of each part of cosmic. */
const names = index => Array.from({length: Math.ceil(index.size / (index.page * index.per))}, (_, n) => `/cosmic/${n}.wasm`);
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
  for (const name of ['/', '/app.js', '/worker.js', '/core.wasm', '/host.mjs', '/worker_http.mjs', '/net.js', '/vault.js', '/talk.js', '/voice.js', '/voice-worker.js', '/voice-ear.js', '/style.css', '/cosmic/index.json', '/boot.tl', ...HOME_FILES.map(name => `/home/${name}`), ...['Mono-Regular', 'Mono-SemiBold', 'Sans-Regular', 'Sans-SemiBold'].map(name => `/fonts/IBMPlex${name}.woff2`)]) if (!await page.match(name)) await page.add(name);
  await caches.delete('cosmic');
  const cache = await caches.open('cosmic'), coming = names(index);
  await Promise.all(Array.from({length: 6}, async () => { for (let name; (name = coming.shift());) await cache.add(name); }));
  await cache.put('/cosmic/of', new Response(JSON.stringify(index)));
}

try {
  const [module, index, boot, ...came] = await Promise.all([WebAssembly.compileStreaming(fetch('core.wasm')), fetch('cosmic/index.json').then(got => got.json()),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(got => got.arrayBuffer()))]);
  // What an app kept of this cosmic lies here already, and is read as it is needed.
  const kept = APP ? await kept_parts(index) : undefined;
  // The parts that a start reads come together, and each other one when it is read.
  const first = kept ?? await Promise.all(Array.from({length: index.start}, (_, n) => fetch(`cosmic/${n}.wasm`).then(async got => new Uint8Array(await got.arrayBuffer()))));
  await vault.opened();
  // The first start makes about 90 files at once.
  const files = await PrivateFiles.open('ui', {key: KEY, module, wait: 5000, spare: 160});
  const made = new Host({args: ['cosmic', '--database', '/cosmic.db', '/boot/main.tl'],
    files: {'/cosmic.db': new Uint8Array(), '/boot/main.tl': new Uint8Array(boot), '/boot/lib/own.tl': new Uint8Array(came[HOME_FILES.indexOf('lib/own.tl')]), ...Object.fromEntries(came.map((bytes, n) => [`/use/${HOME_FILES[n]}`, new Uint8Array(bytes)]))},
    env: {HOME, PWD: HOME, PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: '/tmp/cosmic', ...PLAIN && {PLAIN: '1'}}, schemes: {tls},
    out: (fd, bytes) => {
      if (fd === 2) { const text = decoder.decode(bytes); faults = (faults + text).slice(-8000); return console.error(text); }
      const lines = (rest + decoder.decode(bytes, {stream: true})).split('\n');
      rest = lines.pop();
      for (const line of lines) {
        const said = JSON.parse(line);
        if (said.keep) vault.keep(said.keep.host, said.keep.key); else postMessage(said);
      }
    }});
  made.nodes.get('/cosmic.db').bytes = new PartedBytes({...index, url: new URL('cosmic', location.href).href}, first);
  made.mount(HOME, files);
  made.stdin.opened();
  if (APP && !kept) setTimeout(() => keep_parts(index).catch(error => console.warn(`cosmic is not kept: ${error.message}`)), 3000);
  host = made; early.splice(0).forEach(ask);
  const code = await host.run(module);
  postMessage({failed: `the program of the windows ended with ${code}`, faults});
} catch (error) { postMessage({failed: `the machine did not start: ${error.message}`}); }
