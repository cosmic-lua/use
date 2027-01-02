// The machine behind the page, in a worker, and the writes of the page to it.

import {parts} from './layout.js';
import {Measures, named, watch} from '../measure.js';
/** The time at which this script started. */
export const scripted = performance.now();
export const query = new URLSearchParams(location.search);
/** Whether the machine is a new one that ends with the page (worker.js). Such a page uses nothing that the browser stores for the normal one. */
export const NEW = query.has('new');
/**
 * The environment that the address names, as `/~work` does, or nothing at `/`. It has its own disk, keys and lock (lock.js). Any other sign than those of a
 * name becomes `-`, and a capital a small letter, because the storage of a browser can ignore the difference.
 */
export const NAMED = /^\/(?:~|%7e)([^/]+)/i.exec(location.pathname)?.[1].replace(/(%[\da-f]{2})+/gi, '-').toLowerCase().replace(/[^\w.-]/g, '-');
if (NAMED) history.replaceState(history.state, '', `/~${NAMED}${location.search}`);
if (NAMED) document.title = `${NAMED} - cosmic`;
export const THEME = NAMED ? `theme~${NAMED}` : 'theme';
const begin = () => new Worker(new URL('../worker.js', import.meta.url), {type: 'module', name: location.pathname + location.search});
export let machine = begin();
export const measures = new Measures(records => machine.postMessage({path: 'page/measure', data: JSON.stringify(records)}), ['draw', 'size']);
watch(measures);
/** The writes that are not confirmed yet, by path. An update that arrives for such a path is outdated. */
export const writing = new Map();
/** The number of the last write that the program has processed. */
export let seen = 0;
export let writes = 0;
/** The name and the time of each write that the program has not processed yet, by number. */
export const sent = new Map();
export function write(path, data, lines, at) {
  // A line of `ctl` does not change a text here, so it needs no confirmation.
  if (!path.endsWith('/ctl')) writing.set(path, ++writes); else ++writes;
  // The number of the last update of the text that this change was made in, or that has the selection of this line.
  const [, id] = /^(.+)\/(?:body|ctl)$/.exec(path) ?? [], on = parts.get(id)?.on;
  sent.set(writes, {name: named(path, data), at: performance.now()});
  machine.postMessage({n: writes, path, data, on, lines, at}); return writes;
}
/** The program has processed the writes up to the number `n`. */
export function processed(n) { seen = n; for (const [path, last] of writing) if (last <= n) writing.delete(path); }
/** Starts a new machine in the place of this one, with the same listeners. `others` hears its messages too. */
export function renew(others) {
  const next = begin(); next.onmessage = machine.onmessage; next.onerror = machine.onerror; next.addEventListener('message', others);
  machine.terminate(); machine = next;
}
/** Forgets the writes to a machine that has ended. */
export function forget() { writing.clear(); sent.clear(); seen = 0; }
