// A client of a cosmic machine, wherever it runs: `new Machine(inWorker(worker))` for one in this page (worker.js),
// `overSocket(url)` for one elsewhere (serve.tl). A way to a machine
// sends a request by `ask(request)`, calls `heard(event)`, and `over(why)` once it is gone. `cosmic docs cosmic.machine` has both.
const encoder = new TextEncoder();
const to64 = bytes => btoa(Array.from(bytes, byte => String.fromCharCode(byte)).join(''));
const from64 = text => Uint8Array.from(atob(text), one => one.charCodeAt(0));

/** The way to the machine in `worker`. */
export function inWorker(worker) {
  const way = {ask: request => worker.postMessage(request)};
  worker.onmessage = ({data: {event, size, over}}) => {
    if (over !== undefined) return way.over(over);
    way.heard(event);
    worker.postMessage({heard: size});
  };
  worker.onerror = ({message}) => way.over(message ?? 'the machine did not start');
  return way;
}

/** The way to the machine behind the WebSocket at `url`. */
export function overSocket(url) {
  const socket = new WebSocket(url), early = [];
  const way = {ask: request => { const text = JSON.stringify(request); socket.readyState === 0 ? early.push(text) : socket.send(text); }};
  socket.onopen = () => early.splice(0).forEach(text => socket.send(text));
  socket.onmessage = ({data}) => way.heard(JSON.parse(data));
  socket.onclose = ({reason}) => way.over(reason || 'the machine is gone');
  return way;
}

export class Machine {
  running = new Map();
  count = 0;
  over = null;
  constructor(way) {
    this.way = way;
    way.over = why => this.ends(why);
    way.heard = ({id, output, fd, exit, error}) => {
      const one = this.running.get(id);
      if (output !== undefined) one?.said(from64(output), fd);
      else if (error !== undefined) one ? one.refused(error) : console.error(`machine: ${error}`);
      else { this.running.delete(id); one?.ended(exit); }
    };
  }
  /** The machine is gone, and all that it ran. */
  ends(why) {
    this.over = new Error(why);
    for (const one of this.running.values()) one.failed(this.over);
    this.running.clear();
  }
  /** Starts `cosmic` with `words`. `said(bytes, fd)` has what it writes and `refused(why)` what was asked of it in vain; `done` is its
   *  exit status, and fails where the machine ends first. */
  start(words, {said = () => {}, refused = why => console.error(`machine: ${why}`), cwd, env, terminal} = {}) {
    const id = String(++this.count), ask = what => this.way.ask({id, ...what});
    const done = this.over ? Promise.reject(this.over) : new Promise((ended, failed) => this.running.set(id, {said, refused, ended, failed}));
    ask({start: {words, cwd, env, terminal}});
    return {done, input: text => ask({input: to64(encoder.encode(text))}), end: () => ask({eof: true}), signal: number => ask({signal: number})};
  }
}
