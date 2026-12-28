// Runs boot.tl, by cosmic as wasm, which becomes the program that holds the windows (home/apps/windows/main.tl). Its lines of JSON are the messages of this worker. What it and its programs write below /home stays in the browser.
import {Host, PartedBytes, PrivateFiles} from './host.mjs';
import {tls} from './net.js';
import * as vault from './vault.js';

// What a browser keeps for a site lies beside whatever could open it, so the key is no secret.
const KEY = new Uint8Array(32), HOME = '/home', HOME_FILES = ['agent.md', 'apps/Agent/main.tl', 'apps/Claude/main.tl', 'apps/Clock/main.tl', 'apps/Counter/main.tl', 'apps/Demo/main.tl', 'apps/GPT/main.tl', 'apps/Gemini/main.tl', 'apps/List/main.tl', 'apps/OpenRouter/main.tl', 'apps/Script/main.tl', 'apps/plumb/main.tl', 'apps/win/main.tl', 'apps/windows/main.tl', 'home.md', 'lib/app.tl', 'lib/fragment.tl', 'lib/link.tl', 'lib/own.tl', 'lib/parts.tl', 'lib/shortcuts.tl', 'lib/shown.tl', 'lib/units.tl', 'lib/views.tl', 'settings', 'shortcuts', 'start.sh', 'style.css', 'themes/acme.css', 'themes/night.css', 'views/chart.tl', 'views/form.tl', 'views/meter.tl', 'views/steps.tl'];
const encoder = new TextEncoder(), decoder = new TextDecoder(), early = [], PLAIN = new URLSearchParams(location.search).has('plain');
let host, rest = '', faults = '';
const ask = call => host.stdin.push(encoder.encode(JSON.stringify(call) + '\n'));
onmessage = async ({data}) => {
  // A key that the person typed stays here, and the program hears of its name.
  if (data.keep) { const {id, host: site, key} = data.keep; await vault.keep(site, key); data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
  if (host) ask(data); else early.push(data);
};

try {
  const [module, index, boot, ...came] = await Promise.all([WebAssembly.compileStreaming(fetch('core.wasm')), fetch('cosmic/index.json').then(got => got.json()),
    ...['boot.tl', ...HOME_FILES.map(name => `home/${name}`)].map(name => fetch(name).then(got => got.arrayBuffer()))]);
  // The parts that a start reads come together, and each other one when it is read.
  const first = await Promise.all(Array.from({length: index.start}, (_, n) => fetch(`cosmic/${n}.wasm`).then(async got => new Uint8Array(await got.arrayBuffer()))));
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
  host = made; early.splice(0).forEach(ask);
  const code = await host.run(module);
  postMessage({failed: `the program of the windows ended with ${code}`, faults});
} catch (error) { postMessage({failed: `the machine did not start: ${error.message}`}); }
