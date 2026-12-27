// Runs windows.tl, by cosmic as wasm. Its lines of JSON are the messages of this worker. What it and its programs write below /home stays in the browser.
import {Host, PartedBytes, PrivateFiles} from './host.mjs';
import {tls} from './net.js';
import * as vault from './vault.js';

// What a browser keeps for a site lies beside whatever could open it, so the key is no secret.
const KEY = new Uint8Array(32), HOME = '/home', USE = ['windows.tl', 'win.tl', 'link.tl', 'fragment.tl', 'units.tl', 'shown.tl', 'own.tl', 'shortcuts.tl', 'agent.tl', 'script.tl', 'plumb.tl', 'demo.tl', 'home.md', 'counter.tl', 'style.css', 'commands.sh', 'settings', 'shortcuts', 'agent.md', 'themes/acme.css', 'themes/night.css'];
const encoder = new TextEncoder(), decoder = new TextDecoder(), early = [];
let host, rest = '';
const ask = call => host.stdin.push(encoder.encode(JSON.stringify(call) + '\n'));
onmessage = async ({data}) => {
  // A key that the person typed stays here, and the program hears of its name.
  if (data.keep) { const {id, host: site, key} = data.keep; await vault.keep(site, key); data = {n: 0, path: `${id}/ctl`, data: `typed key:${site}`}; }
  if (host) ask(data); else early.push(data);
};

try {
  const [module, index, ...use] = await Promise.all([WebAssembly.compileStreaming(fetch('core.wasm')), fetch('cosmic/index.json').then(got => got.json()),
    ...USE.map(name => fetch(`use/${name}`).then(got => got.arrayBuffer()))]);
  // The parts that a start reads come together, and each other one when it is read.
  const first = await Promise.all(Array.from({length: index.start}, (_, n) => fetch(`cosmic/${n}.wasm`).then(async got => new Uint8Array(await got.arrayBuffer()))));
  await vault.opened();
  const files = await PrivateFiles.open('ui', {key: KEY, module, wait: 5000});
  const made = new Host({args: ['cosmic', '--database', '/cosmic.db', '/use/windows.tl'],
    files: {'/cosmic.db': new Uint8Array(), ...Object.fromEntries(use.map((bytes, n) => [`/use/${USE[n]}`, new Uint8Array(bytes)]))},
    env: {HOME, PWD: HOME, PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: '/tmp/cosmic'}, schemes: {tls},
    out: (fd, bytes) => {
      if (fd === 2) return console.error(decoder.decode(bytes));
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
  postMessage({failed: `the windows ended with ${await host.run(module)}`});
} catch (error) { postMessage({failed: `the machine did not start: ${error.message}`}); }
