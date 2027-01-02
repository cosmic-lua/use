// The way of the programs to a tailnet. The node of the page (tailnet.tl) runs in a machine of its own beside the machine of the page. So its keys are
// out of reach of the programs, as the keys of the person are, and all programs use one connection. The node starts when the page is on a tailnet, or
// when a program asks for it. It does not go on after a reload: the next page starts it again with the state that `keys` keeps (keys.mjs).
import {Host} from './host.mjs';

/** The name of the node's state, as JSON, beside the keys. */
const KEPT = 'tailnet';
/** The port of the node for connections, and those for each socket: that of tailscaled, that of the files at /net/tailnet, and that of those at /net/tcp (tailnet.tl, boot.tl). */
const WAYS = 1, SOCKETS = {'/var/run/tailscale/tailscaled.sock': 2, '/dev/machine/tailnet': 3, '/dev/machine/net': 4};
/** The number of bytes that wait for the node before the machine makes a program wait (`UNSENT_MOST` in host.mjs). */
const ROOM = 2 ** 20;
const LOOPBACK = /^(127\.[\d.]+|\[::1\]|localhost)$/;
const encoder = new TextEncoder(), decoder = new TextDecoder();

export class Tailnet {
  /** `own` has the hosts that only the browser reaches, beside those with a key. `cosmic` is the program with which the node runs. `fault` hears the lines that the node logs. */
  constructor({keys, own, module, cosmic, fault}) {
    Object.assign(this, {keys, own, module, cosmic, fault, kept: null, on: false, running: null, last: 0, whole: new Set()});
    // Ends when `on` is known, which says whether the page is on a tailnet, also while the node starts. A fault in the state must not stop the page.
    this.loaded = (async () => {
      try { const kept = await keys.state(KEPT); if (kept) { this.on = JSON.parse(kept)['page.on'] === 'yes'; this.kept = kept; } } catch (error) { fault(`tailnet: ${error.message}`); }
      this.known = true;
    })();
  }
  /** Starts the node if the page is on a tailnet. */
  async wake() { await this.loaded; if (this.on) this.node().catch(() => {}); }
  /** Returns the machine of the node when it listens. Starts it if it does not run. */
  node() {
    if (this.running) return this.running;
    const listens = Promise.withResolvers();
    this.runs(listens.resolve).catch(error => { this.running = null; this.fault(error.message); listens.reject(error); });
    return this.running = listens.promise;
  }
  /** Runs the node until it ends, which is a fault. Gives its machine to `listens`. */
  async runs(listens) {
    await this.loaded;
    const got = await fetch(new URL('tailnet.tl', import.meta.url));
    if (!got.ok) throw new Error(`tailnet.tl did not load (${got.status})`);
    const lines = take => { let rest = ''; const decoder = new TextDecoder(); return bytes => { const all = (rest + decoder.decode(bytes, {stream: true})).split('\n'); rest = all.pop(); all.forEach(take); }; };
    const said = lines(line => {
      const what = JSON.parse(line);
      if (what.ready) return listens(host);
      if (what.whole) return void this.whole.add(what.whole);
      this.does(what).then(value => ({value: value ?? undefined}), error => { this.fault(`tailnet: ${error.message}`); return {error: error.message}; })
        .then(said => host.stdin.push(encoder.encode(`${JSON.stringify({id: what.id, ...said})}\n`)));
    }), logged = lines(this.fault);
    const host = new Host({args: ['cosmic', '--database', '/cosmic.db', '/node/main.tl'], workers: true, env: {PATH: '/bin', TERM: 'dumb', HOME: '/node'}, out: (fd, bytes) => (fd === 1 ? said : logged)(bytes),
      files: {'/cosmic.db': this.cosmic, '/node/main.tl': new Uint8Array(await got.arrayBuffer())}});
    host.stdin.opened();
    throw new Error(`the node of the tailnet ended with status ${await host.run(this.module)}`);
  }
  /** Does what the node asks of the service of the keys: gives the auth key for a control server or the state of an earlier node, or keeps the state of the node. */
  async does({auth_key: server, state, keep, on}) {
    if (server !== undefined) return this.keys.authKey(server);
    if (state) return this.kept;
    this.on = on; this.kept = Object.keys(keep).length ? JSON.stringify(keep) : null;
    await this.keys.keep(KEPT, this.kept);
  }
  /**
   * Returns the handler of the scheme `scheme` (host.mjs), whose connections go to the port `port` of the node. `first` returns the line that names the
   * goal of a connection, without its number. The node answers such a line. If it leaves the connection to the browser, `other` takes it.
   */
  leads(port, first, other) {
    return Object.assign((url, stream, held, named) => {
      const line = first(url, named), id = ++this.last, changed = () => stream.host.shared.changed();
      let near = null, closed = false, open = false, head = new Uint8Array(), wakes = null;
      // The node takes the bytes in its own machine, which does not wake a program that waits for room in this one.
      const waits = () => { wakes ??= setInterval(() => { if (near.unsent() >= ROOM && !closed) return; clearInterval(wakes); wakes = null; changed(); }, 5); };
      const begins = () => { open = true; stream.opened(); };
      const refused = why => { closed = true; stream.fail(why); };
      // The program writes only after `begins`.
      const handler = {write: bytes => { near.write(bytes); if (near.unsent() >= ROOM) waits(); }, unsent: () => near?.unsent() ?? 0, close: () => { closed = true; near?.close(); }, taken: () => near?.taken()};
      const far = {
        get unread() { return stream.unread; },
        push: bytes => {
          if (open) return stream.push(bytes);
          head = new Uint8Array([...head, ...bytes]);
          const end = head.indexOf(10);
          if (end < 0 || closed) return;
          const answer = decoder.decode(head.subarray(0, end));
          if (answer === 'open') { begins(); if (head.length > end + 1) stream.push(head.slice(end + 1)); return; }
          near.close();
          if (answer !== 'browser') refused(answer.replace(/^failed /, ''));
          else if (other) { closed = true; stream.handler = other(url, stream, held, named); }
          else refused('a page reaches the public internet only by https, unless its tailnet has an exit node');
        },
        end: () => {
          const whole = this.whole.delete(id) || line === null;
          if (closed) return;
          if (!open) refused('the node of the tailnet ended'); else if (whole) stream.end(); else stream.fail('the connection was cut');
        },
      };
      this.node().then(host => {
        if (closed) return;
        near = host.connect(port, far);
        if (line === null) begins(); else near.write(encoder.encode(`${id} ${line}`));
      }).catch(error => { if (!closed) refused(error.message); });
      return handler;
    }, {direct: true});
  }
  /** Returns the handler of a scheme that `pick` gives for an address once `on` is known. */
  later(pick) {
    return Object.assign((url, stream, ...rest) => {
      if (this.known) return pick(url)(url, stream, ...rest);
      let closed = false;
      // The program writes only after the connection is open.
      this.loaded.then(() => { if (closed) return; try { stream.handler = pick(url)(url, stream, ...rest); } catch (error) { stream.fail(error.message); } });
      return {write() {}, unsent: () => 0, close: () => { closed = true; }};
    }, {direct: true});
  }
  /** Returns the schemes of the page's machine. `browser` takes the connections with TLS that the tailnet does not take. `more` has the handlers of other sockets, by path. */
  schemes(browser, more) {
    const goal = scheme => (url, named) => { const [, host, port] = /^\w+:(.*):(\d+)$/.exec(url); return `${scheme} ${host} ${port}${named ? '' : ' any'}\n`; };
    const tls = this.leads(WAYS, goal('tls'), browser), tcp = this.leads(WAYS, goal('tcp')), sockets = Object.fromEntries([...Object.entries(SOCKETS).map(([path, port]) => [path, this.leads(port, () => null)]), ...Object.entries(more)].map(([path, its]) => [`unix:${path}`, its]));
    // The page need not start the node to learn that it is on no tailnet.
    const net = sockets['unix:/dev/machine/net'];
    sockets['unix:/dev/machine/net'] = this.later(() => { if (!this.on) throw new Error('this page is not on a tailnet: run Tailnet'); return net; });
    return {
      // The browser has the key of a host, and signs in to the services (worker.js).
      tls: this.later(url => this.on && ![...this.own, ...this.keys.list.filter(({proto}) => proto === 'header').map(({host}) => host)].includes(url.slice(4).replace(/:443$/, '')) ? tls : browser),
      tcp: this.later(url => {
        if (LOOPBACK.test(url.replace(/^tcp:|:\d+$/g, ''))) throw new Error('no program listens there');
        if (!this.on) throw new Error('a page reaches such an address only by a tailnet: run Tailnet');
        return tcp;
      }),
      unix: (url, ...rest) => { if (!Object.hasOwn(sockets, url)) throw new Error('there is no such socket'); return sockets[url](url, ...rest); },
    };
  }
}
