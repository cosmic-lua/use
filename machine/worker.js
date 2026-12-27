// The host of a cosmic machine in a page: `cosmic machine` runs here, and its requests and events are this worker's messages.
import {Host, PrivateFiles, loadProgram} from './host.mjs';
import {fetched} from './worker_http.mjs';

// What a browser keeps for a site lies beside whatever could open it, so the key is no secret.
const KEY = new Uint8Array(32), DISK = '/disk';
const requests = [], encoder = new TextEncoder(), decoder = new TextDecoder();
let host, rest = '', unheard = 0;
const ask = request => host.stdin.push(encoder.encode(JSON.stringify(request) + '\n'));
onmessage = ({data}) => {
  if (data.heard) { unheard -= data.heard; host.shared.changed(); } else if (host) ask(data); else requests.push(data);
};
/** What the machine says, of which the page tells when it has heard it: until then `unsent` holds the machine back. */
const page = () => ({close() {}, unsent: () => unheard, write(bytes) {
  const lines = (rest + decoder.decode(bytes, {stream: true})).split('\n');
  rest = lines.pop();
  for (const line of lines) { unheard += line.length; postMessage({event: JSON.parse(line), size: line.length}); }
}});

try {
  // All of the program, in one piece, so that each worker reads it with no question to this one.
  const {module, bytes, rest: others} = await loadProgram(new URL('cosmic', location.href).href);
  await others;
  const program = new Uint8Array(bytes.size);
  bytes.read(program, 0);
  const files = await PrivateFiles.open('machine', {key: KEY, module, wait: 5000});
  host = new Host({args: ['cosmic', '--database', '/cosmic.db', 'machine', `${DISK}/machine.db`], files: {'/cosmic.db': program}, workers: crossOriginIsolated, env: {TERM: 'dumb', COSMIC_BUILD_HOME: '/tmp/cosmic'}, schemes: {tls: fetched, page: (_, stream) => { stream.opened(); return page(); }}, out: (_, bytes) => console.error(decoder.decode(bytes))});
  host.mount(DISK, files);
  host.release(1);
  host.hold(1, host.openUrl('page:'));
  host.stdin.opened();
  requests.splice(0).forEach(ask);
  postMessage({over: `the machine ended with ${await host.run(module)}`});
} catch (error) { postMessage({over: error.message}); }
