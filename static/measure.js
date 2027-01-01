// Records how long things take in the page and in its worker. The program that holds the windows stores the records in the machine, in the SQLite
// file ~/.cache/measures.db, where the app Measure, any program and any agent can read them. They are not sent anywhere else.

/** The records are sent at most this often, in ms. While the page is idle, there is nothing to send. */
const EVERY = 5000;
/** The maximum number of records that wait. More of them are only counted. */
const MOST = 1000;
const short = value => typeof value === 'number' ? Math.round(value * 100) / 100 : value;

export class Measures {
  waiting = []; lost = 0; timer = null;
  /**
   * `send(records)` takes them. Records of the kinds `quiet` wait for others: an idle page makes some of them, and the write of the records itself
   * makes some.
   */
  constructor(send, quiet = []) { Object.assign(this, {send, quiet}); }
  /** Records that `name` took `ms`, or that it happened if `ms` is undefined. `more` has numbers and words to keep with it, and `failed`. */
  add(kind, name, ms, {failed, at = Date.now(), ...more} = {}) {
    if (this.waiting.length < MOST) this.waiting.push({kind, name, ms: short(ms), at: Math.round(at), failed, more: Object.keys(more).length ? Object.fromEntries(Object.entries(more).map(([key, value]) => [key, short(value)])) : undefined});
    else this.lost++;
    // Quiet records leave room for the others.
    if (this.waiting.length === MOST && this.quiet.includes(kind)) this.flush();
    else if (!this.quiet.includes(kind)) this.timer ??= setTimeout(() => this.flush(), EVERY);
  }
  flush() {
    clearTimeout(this.timer); this.timer = null;
    const {waiting, lost} = this; this.waiting = []; this.lost = 0;
    if (lost) waiting.push({kind: 'lost', name: 'records', at: Date.now(), more: {count: lost}});
    if (waiting.length) this.send(waiting);
  }
}

/** Returns the name of a write to `path`: the file of the window, or for `ctl` the command, such as `press Get`. */
export function named(path, data) {
  const file = path.split('/')[1] ?? path;
  if (file !== 'ctl') return file;
  const [how, what = ''] = data.split('\n').at(-1).split(' ');
  return how === 'press' || how === 'key' ? `${how} ${what}` : how;
}

/** Records in `measures` what the browser reports: slow answers to the person, slow frames and errors. */
export function watch(measures) {
  const from = performance.timeOrigin, on = (type, heard, how) => {
    if (PerformanceObserver.supportedEntryTypes?.includes(type)) new PerformanceObserver(list => list.getEntries().forEach(heard)).observe({type, buffered: true, ...how});
  };
  const leaf = url => /[\w.-]*$/.exec(url ?? '')[0];
  // The time from a key or a press to the next picture. The browser reports it from 16 ms.
  on('event', ({name, duration, startTime, processingStart, processingEnd, interactionId}) => {
    if (interactionId) measures.add('input', name, duration, {at: from + startTime, ...duration >= 50 && {waited: processingStart - startTime, worked: processingEnd - processingStart}});
  }, {durationThreshold: 16});
  // A frame that took more than 50 ms, by the script that took the most of it.
  on('long-animation-frame', ({duration, blockingDuration, startTime, renderStart, scripts}) => {
    const [first] = [...scripts].sort((a, b) => b.duration - a.duration);
    measures.add('frame', first ? `${leaf(first.sourceURL)} ${first.sourceFunctionName || first.invoker}`.trim() : 'layout', duration,
      {at: from + startTime, blocked: blockingDuration, script: first?.duration ?? 0, layout: first?.forcedStyleAndLayoutDuration ?? 0, render: renderStart ? startTime + duration - renderStart : 0});
  });
  addEventListener('error', ({filename, lineno, colno, message}) => measures.add('error', `${leaf(filename)}:${lineno}:${colno}`, undefined, {message: String(message).slice(0, 300)}));
  addEventListener('unhandledrejection', ({reason}) => measures.add('error', 'promise', undefined, {message: String(reason).slice(0, 300)}));
  // The page can end after it is hidden.
  addEventListener('visibilitychange', () => { if (document.hidden) measures.flush(); });
}

/** Returns the browser and the size of the page. */
export function browser() {
  const said = navigator.userAgent, [, name, version] = /(Edg|Firefox|CriOS|FxiOS)\w*\/(\d+)/.exec(said) ?? /(Chrome|Version)\/(\d+)/.exec(said) ?? [];
  // An app on the home screen of an iPhone does not name its browser.
  const known = {Edg: 'Edge', CriOS: 'Chrome', FxiOS: 'Firefox', Version: 'Safari'};
  return {browser: name ? `${known[name] ?? name} ${version}` : 'unknown', cores: navigator.hardwareConcurrency, width: innerWidth, height: innerHeight};
}
