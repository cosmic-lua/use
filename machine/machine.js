// A client of a cosmic machine, which runs behind anything with `postMessage` and `onmessage`: a worker of this page (worker.js),
// or what brings the same messages from elsewhere. `cosmic docs cosmic.machine` has them.
const encoder = new TextEncoder();
const to64 = bytes => btoa(Array.from(bytes, byte => String.fromCharCode(byte)).join(''));
const from64 = text => Uint8Array.from(atob(text), one => one.charCodeAt(0));

export class Machine {
  running = new Map();
  count = 0;
  constructor(port) {
    this.port = port;
    port.onmessage = ({data: {id, output, fd, exit, error}}) => {
      const one = this.running.get(id);
      if (error !== undefined) one ? one.refused(error) : console.error(`machine: ${error}`);
      else if (output !== undefined) one?.said(from64(output), fd);
      else { this.running.delete(id); one?.ended(exit); }
    };
  }
  /** Starts `cosmic` with `words`. `said(bytes, fd)` has what it writes, and `done` its exit status. */
  start(words, {said = () => {}, cwd, env, terminal} = {}) {
    const id = String(++this.count), ask = what => this.port.postMessage({id, ...what});
    const done = new Promise((ended, failed) => this.running.set(id, {said, ended, refused: why => { this.running.delete(id); failed(new Error(why)); }}));
    ask({start: {words, cwd, env, terminal}});
    return {done, input: text => ask({input: to64(encoder.encode(text))}), end: () => ask({eof: true}), signal: number => ask({signal: number})};
  }
}
