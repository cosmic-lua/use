// The host of a cosmic machine in a page: `cosmic machine` runs here, and its requests and events are this worker's messages.
import {Host, PrivateFiles} from './host.mjs';

// What a browser keeps for a site lies beside whatever could open it, so the key is no secret.
const KEY = new Uint8Array(32), HOME = '/home';
const requests = [], encoder = new TextEncoder(), decoder = new TextDecoder();
let host, rest = '';
const ask = request => host.stdin.push(encoder.encode(JSON.stringify(request) + '\n'));
onmessage = ({data}) => { if (host) ask(data); else requests.push(data); };

const [module, program] = await Promise.all([WebAssembly.compileStreaming(fetch('core.wasm')), fetch('program.db').then(got => got.bytes?.() ?? got.arrayBuffer().then(all => new Uint8Array(all)))]);
const files = await PrivateFiles.open('machine', {key: KEY, module, wait: 5000});
host = new Host({args: ['cosmic', '--database', '/cosmic.db', 'machine'], files: {'/cosmic.db': program}, env: {HOME, PWD: HOME, PATH: '/bin', TERM: 'dumb', COSMIC_BUILD_HOME: '/tmp/cosmic'}, out: (fd, bytes) => {
  if (fd === 2) return console.error(decoder.decode(bytes));
  const lines = (rest + decoder.decode(bytes, {stream: true})).split('\n');
  rest = lines.pop();
  for (const line of lines) postMessage(JSON.parse(line));
}});
host.mount(HOME, files);
host.stdin.opened();
requests.splice(0).forEach(ask);
console.error(`the machine ended with ${await host.run(module)}`);
