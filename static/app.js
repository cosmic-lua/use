// Draws the windows that home/apps/windows/main.tl holds, and reports the actions of the person to it. The page has a tag and columns, a column has
// a tag and windows, and a window has a tag and a body. A tag is text, and its words can be commands. The page makes no decisions. It writes its
// changes to the same paths as any program.

import {browser} from './measure.js';
import {picture as photo} from './screen.js';
import {clipboard} from './snarf.js';
import './times.js';
import {askPasskey} from './passkey.mjs';
import {ask as ask_known, create, known, remember} from './one-passkey.js';
import {picture} from './page/clipboard.js';
import {HANDLE, did_drag, dragged, forget_drag} from './page/drag.js';
import {finger, made, orbit, small} from './page/elements.js';
import './page/gestures.js';
import {take_keys} from './page/keys.js';
import {Column, column_of, columns, page, parts, room, status, windows} from './page/layout.js';
import {NAMED, NEW, forget, machine, measures, processed, query, renew, scripted, seen, sent, write, writing} from './page/machine.js';
import {map} from './page/map.js';
import {activate, active, chose, current, jump, lit, sketch, step_back} from './page/selection.js';
import {Tag, lines, lines_of} from './page/tag.js';
import {dress, wear} from './page/theme.js';
import {sees, view, visible} from './page/view.js';
import {Window} from './page/window.js';

/** Keeps the files of the page in the browser, so that a later load gets only what changed, and starts without a network too (`cosmic pack --help`). */
async function kept() {
  if (!navigator.serviceWorker) return;
  // A server can have no such worker, as cmd/dev. The files then come from the network at each load.
  try { await navigator.serviceWorker.register('/offline.js'); } catch (error) { return console.info(`the page does not start without a network: ${error.message}`); }
}
/** Runs an example of the documentation if the address names one: `/try/cosmic.csv.decode`. The address becomes that of the page. */
function tried() {
  const name = /^\/try\/(.+)/.exec(location.pathname)?.[1];
  if (!NAMED && location.pathname !== '/') history.replaceState(history.state, '', '/' + location.search);
  if (!name) return;
  if (/^[\w.]+$/.test(name)) write('page/ctl', `run Docs --try ${name}`);
}

/** Shows exactly the columns and windows that `rows` lists. `next` is the part that the layout answers for or that the next message goes to. With `tries`, it is the answer to a drag. */
function lay(rows, next, tries) {
  // A scroll waits for this layout, and goes on from the sizes that show now.
  const rises = view.rises?.windows.all.includes(parts.get(next)) ? view.rises : undefined, high = new Map(rises?.windows.all.filter(one => !one.element.classList.contains('off')).map(one => [one, one.element.getBoundingClientRect().height])), low = rises?.windows.seen;
  if (rises) rises.its.one = parts.get(next);
  if (rises || column_of(view.rises?.windows)?.id === next) view.rises = undefined; view.climb?.end?.(); map.drops?.();
  const seen = new Set(), here = current?.element.contains(document.activeElement);
  const part = ({id, size, letter}, Kind) => { if (!parts.has(id)) parts.set(id, new Kind(id)); const it = parts.get(id); it.size = size; it.letter = letter; seen.add(id); return it; }, fitted = [];
  // If only the view changed, the columns move there.
  const strip = columns.element, from = strip.scrollLeft, before = columns.all, same = before.length === rows.length && before.every(({id}, n) => id === rows[n].id), was = view.first, away = finger && !view.goal && Math.abs(from - view.start) > 2;
  columns.all = rows.map(row => {
    const column = part(row, Column), {windows} = column, {all} = windows, now = row.windows.map(one => { const it = part(one, Window); if (it.how !== one.how) { it.how = one.how; fitted.push(it); } return it; });
    if (all.length !== now.length || all.some((one, n) => one !== now[n])) windows.all = now;
    windows.rows = row.rows; windows.moves = undefined; windows.first = parts.get(row.windows.find(({seen}) => seen)?.id);
    return column;
  });
  const shown = rows.filter(({seen}) => seen);
  // The answer for a column that is gone never comes.
  if (view.mine === next || !columns.all.includes(view.first) || !columns.all.some(({id}) => id === view.mine)) view.mine = undefined;
  if (!view.mine) { view.first = parts.get(shown[0]?.id); view.places = shown.map(({size}) => size); }
  for (const column of columns.all) column.windows.lay();
  for (const one of fitted) one.fit();
  if (same && view.first !== was && !map.on && !dragged) view.lay(from); else { view.swiped = away && same && view.first === was && !map.on; columns.lay(); view.swiped = false; }
  room();
  for (const [id, one] of parts) if (!seen.has(id)) { one.element.remove(); one.uncolor?.(); one.tag.gone(); parts.delete(id); }
  // The program then sends the new active window.
  if (current && !active()) activate(undefined);
  if (map.on) map.fit();
  // An element that moves to another column loses the cursor.
  if (here && document.activeElement === document.body) current?.box.focus({preventScroll: true});
  // So does the tag of a column that is out of view now.
  const left = columns.all.find(one => one.tag.element === document.activeElement);
  if (left && !visible(left) && !map.on) { left.tag.element.blur(); if (current && visible(current)) current.box.focus({preventScroll: true}); }
  if (!tries) dragged?.again();
  if (rises && !map.on) view.rise(rises, high, low);
}

/** The keyboard of a phone covers the page, so set the height of the page to the visible part. */
function fit() {
  // While the keyboard is open, the page does not need the free space at the bottom of the phone.
  document.documentElement.classList.toggle('typing', visualViewport.height < innerHeight - 100);
  document.documentElement.style.setProperty('--high', small.matches ? `${visualViewport.height}px` : '100%'); if (map.on) map.fit();
  if (small.matches) scrollTo(0, 0);
}
visualViewport.addEventListener('resize', fit); small.addEventListener('change', () => { fit(); for (const {windows} of columns.all) windows.lay(); view.lay(); room(); }); fit();
// An iPhone zooms in when the cursor enters small text, so prevent that.
if (/iP(hone|ad|od)/.test(navigator.userAgent)) document.querySelector('meta[name=viewport]').content += ', maximum-scale=1';

page.tag = new Tag(page);
/** Writes `text` in the tag of the page, and shows the sign of work in the middle of the page or takes it away. */
const tell = (text, works = false) => { page.tag.set(text); document.querySelector('.page').classList.toggle('loads', works); };
tell('Loading cosmic', true);
page.status = status(page);
document.querySelector('.page').append(made('line', ...page.tag.elements, view.numbers, page.status, ...NEW ? [Object.assign(made('status'), {textContent: 'New: not saved', title: 'Each load starts a new machine, and the browser saves nothing of it'})] : []), columns.element, orbit());
lines_of.set(page.tag.element.parentElement, page.tag); lines.observe(page.tag.element.parentElement);

/** Whether the machine is locked with a passkey. */
let locked = false, locking = false;
/** The key from the passkey that has just locked the machine. The next start uses it, so that the person is not asked again. */
let fresh = null;
/** How long the page waited for the passkey, in ms. */
let waited = 0;
/** Asks for the passkey `id`, whose key opens the machine. Some browsers require a press first, and the person can cancel the question. */
async function unlock(id) {
  locked = true;
  if (fresh) { machine.postMessage({key: fresh}); fresh = null; return; }
  tell('Locked');
  const again = document.createElement('button'), why = made('why'), asked = performance.now();
  const ask = async () => {
    try { const {key} = await askPasskey({id}); waited = performance.now() - asked; columns.element.replaceChildren(); tell('Loading cosmic', true); machine.postMessage({key});
      // Without an id, the person has chosen a passkey, which can be a wrong one.
      if (id && !known()) remember(id); }
    catch (error) { why.textContent = error.message; columns.element.replaceChildren(made('body', again, why)); }
  };
  again.textContent = 'Unlock'; again.addEventListener('click', ask); await ask();
}
/** Locks the machine until the passkey is given again. If the browser knows none of this site, or with `anew`, it only creates the passkey: a password
 * manager may need a while to store it, and the next `Lock` asks for it, so that the files are never locked with a key that does not come back. */
async function lock_up(anew) {
  if (NEW) return write('page/status', 'Nothing to lock');
  // A page that starts asks for the passkey, and no program continues.
  if (locked) return anew ? write('page/status', 'The files are locked already, and only their passkey opens them') : write('page/ctl', 'restart');
  if (locking) return;
  locking = true;
  try {
    if (anew || !known()) { await create(); locking = false; return write('page/status', 'The passkey is created. Once it is saved, type `Lock` again to lock with it'); }
    const lock = await ask_known();
    columns.element.replaceChildren(); tell('Locking', true); fresh = lock.key; measures.flush(); machine.postMessage({lock});
  } catch (error) { locking = false; write('page/status', `Not locked: ${error.message}${/[.!?]$/.test(error.message) ? '' : '.'}${known() ? ' Try again, or make another passkey with `Lock new`' : ''}`); }
}

/** Starts the machine again in the same page, which still has the key. A reload would lose it. */
function restart() {
  woke = false; renew(locks);
  // Reset what a reload would reset.
  document.activeElement?.blur?.(); if (map.on) { map.on = false; map.turn(false); }
  view.mine = view.rises = undefined;
  lay([]); forget(); forget_drag(); view.tried.clear(); page.status.textContent = ''; tell('Loading cosmic', true);
}
function locks({data: {kind, id, name}}) { if (kind === 'again') restart(); else if (kind === 'locked') unlock(id); else if (kind === 'lock') lock_up(name === 'new'); }
machine.addEventListener('message', locks);

/** Records the start, once the first windows are drawn, and the size of the page then and every 5 minutes. */
function started() {
  const [loaded] = performance.getEntriesByType('navigation'), sizes = async () => {
    const {usage = 0} = await navigator.storage?.estimate?.() ?? {};
    measures.add('size', 'page', undefined, {memory: performance.memory?.usedJSHeapSize ?? 0, stored: usage, elements: document.getElementsByTagName('*').length, windows: parts.size});
  };
  measures.add('page', loaded?.type ?? 'navigate', performance.now() - waited, {at: performance.timeOrigin, html: loaded?.responseEnd ?? 0, script: scripted, passkey: waited, ...browser()});
  sizes(); setInterval(() => { if (!document.hidden) sizes(); }, 300_000);
}
/** Returns the names of the environments in the browser's storage (lock.js). */
async function environments() {
  const names = new Set(NAMED ? [NAMED] : []);
  for await (const entry of (await navigator.storage.getDirectory()).keys()) { const name = /^(?:disk|disk-locked)~(.+)$/.exec(entry)?.[1]; if (name) names.add(name); }
  return [...names];
}
/** Returns what the page knows about itself and the system (`Host.Facts` in home/lib/host.tl). `cmd/site make` writes the commit into index.html. */
async function facts() {
  const commit = document.querySelector('meta[name=commit]')?.content, {browser: its, cores, width, height} = browser();
  const [{usage, quota} = {}, names, newest] = await Promise.all([navigator.storage?.estimate?.().catch(() => {}), environments().catch(() => []),
    // Without a network, or at a site that is not published, there is none.
    commit && fetch('/commit.txt', {cache: 'no-store', signal: AbortSignal.timeout(1500)}).then(async got => got.ok ? /^[0-9a-f]{40}$/m.exec(await got.text())?.[0] : undefined).catch(() => {})]);
  return {app: NEW ? 'page with a new machine' : 'page', address: location.origin + (NAMED ? `/~${NAMED}` : ''), name: NEW ? undefined : NAMED ?? '', names, installed: matchMedia('(display-mode: standalone)').matches, commit, newest, system: navigator.userAgentData?.platform || navigator.platform, browser: its, agent: navigator.userAgent, cores,
    memory: navigator.deviceMemory && navigator.deviceMemory * 2 ** 30, width, height, scale: devicePixelRatio, used: usage, free: quota === undefined ? undefined : quota - usage, locked: NEW ? undefined : locked};
}
let ready = 0;
/** Whether the worker of now has shown its windows. */
let woke = false;
machine.onmessage = event => {
  const {data} = event, {kind} = data, start = performance.now();
  // While the machine locks, the page has no windows. What the programs wrote before they ended would show them again.
  if (fresh && kind !== 'failed') return;
  if (kind === 'ready') woke = true;
  if (kind === 'ready' && !ready) { ready = start; requestAnimationFrame(() => setTimeout(started)); tried(); kept();
    // The browser keeps the person's files until they delete them.
    if (query.has('app') || matchMedia('(display-mode: standalone)').matches) navigator.storage?.persist?.(); }
  if (kind === 'did' && sent.has(data.n)) {
    const {name, at} = sent.get(data.n); sent.delete(data.n);
    // What the page wrote before the program was ready waited for the start, which the kinds `page` and `machine` count.
    if (ready && at >= ready) measures.add('round', name, start - at);
    measures.add('act', name, data.took);
  }
  const one = parts.get(data.id), text = kind === 'cursor' && data.body ? 'body' : TEXTS[kind], waits = text === 'body' && one?.composing;
  if (waits) one.missed = true;
  // A text that the person has changed since is outdated.
  if (!waits && !(text && writing.has(`${data.id ?? 'page'}/${text}`))) heard[kind]?.(data, data.id === 'page' ? page : parts.get(data.id));
  const ms = performance.now() - start;
  // Most messages take less, and say nothing about speed.
  if (ms >= 1) measures.add('draw', kind, ms);
};
/** The messages that a write of the page can make outdated, with the file of that write. */
const TEXTS = {tag: 'tag', cursor: 'tag', body: 'body', more: 'body', draft: 'draft'};
const AWAY = 'this window is not on the page: a window opens with its first output';
/** Answers the question `n` of the program (home/lib/asks.tl) with what `does` returns, or with the error that it throws. */
async function answer({n}, does) {
  let its; try { its = await does(); } catch (error) { its = {error: error.message}; }
  write('page/answer', JSON.stringify({...its, n}));
}
/** The last layout with `tries`, until its `did`. */
let offer;
/** What the page does for each message of the program (home/lib/host.tl) and of the worker. `one` is the part with the id of the message, if there is one. */
const heard = {
  sel(its, one) { answer(its, () => { if (!one) throw new Error(AWAY); return {dot: one.dot, on: one.on}; }); },
  info(its) { answer(its, async () => ({facts: {...await facts(), tailnet: its.tailnet}})); },
  snarf(its) { answer(its, () => clipboard(its, button => page.status.before(button))); },
  screen(its, one) { answer(its, async () => { if (its.id && !one?.element.isConnected) throw new Error(AWAY); return {data: await photo(one?.element)}; }); },
  restart() { ends_first = false; location.reload(); },
  switch({name}) { if (!NEW && name === (NAMED ?? '')) write('page/status', 'This environment is open already'); else location.assign(name ? `/~${name}` : '/'); },
  failed({text, faults, whole}) {
    ends_first = false;
    fresh = null;
    // If the person has changed that program, a link starts the original one, in which they can repair it.
    const output = document.createElement('pre'), link = document.createElement('a'); output.textContent = faults ?? ''; Object.assign(link, whole || NEW ? {href: location.pathname + location.search, textContent: 'Reload the page'} : {href: '?plain', textContent: 'Start with the original files. Your files stay in ~/'});
    tell(text); columns.element.replaceChildren(made('body', link, output));
  },
  did({n, error}) {
    const its = offer, climbs = view.tried.delete(n); processed(n); offer = undefined;
    if (its && !climbs) lay(its.columns, its.id, true); else if (its && n === view.climb?.waits) view.aims(its.columns, its.id);
    did_drag(n); if (n >= map.dropped) map.drops?.(); for (const one of parts.values()) one.drawing?.did(n); if (error) console.warn(error);
  },

  // The `did` after a layout with `tries` says whether that is for a drag or a scroll.
  layout(its) { if (its.tries) { offer = its; return; } document.querySelector('.page').classList.remove('loads'); lay(its.columns, its.id); },
  strip({rows}) { if (rows) view.rows = rows; },
  signs({signs}) { view.signs = signs; view.draw(); for (const one of windows()) view.signed(one.knob, one, '', HANDLE); },
  // A line that a program wrote is not one that the person typed.
  tag({text}, one) { if (!one) return; const {line} = one.tag; one.tag.set(text); if (one.tag.line !== line) one.tag.fresh = false; one.fit?.(); },
  words({name, prints, ranges, dim}, one) { if (one) { one.name = name; one.prints = prints; one.tag.words = ranges; one.tag.dim = dim; Tag.mark(); } },
  status({html, work, says}, one) {
    if (!one) return;
    // The time of a work changes each second, with the same width.
    const kind = JSON.stringify([html.replace(/[\d\u00a0]/g, '0'), work, says]), ticks = kind === one.told && html !== one.wrote; one.told = kind; one.wrote = html; one.status.innerHTML = html; if (ticks) return;
    if (one.kind === 'window') { one.works(work ?? '', says ?? ''); one.fit(); }
    Tag.mark();
  },
  state({state}, one) { one?.state(state); },
  body({text, n, anew}, one) { if (one) { room(); one.on = n; if (anew) { one.box.scrollTop = 0; one.follows = true; } one.set(text); } },
  more({text, n}, one) { if (one) { room(); one.on = n; one.set(one.latest + text); } },
  html(change, one) { one?.draw(change); },
  drawing({marks, comments, tool}, one) { if (one === page) sketch(); else if (one) { one.drawing.set(marks, comments, tool); Tag.mark(); } },
  marks({marked, units}, one) { if (one?.latest.length === units) one.mark(marked); },
  colors({colors, units}, one) { one?.color(colors, units); },
  sections({sections, units}, one) { one?.outline(sections, units); },
  choices({choices = [], at}, one) { if (one) { Object.assign(one.tag, {choices, chosen: at}); one.tag.shows(); } },
  finds({ranges}, one) { one?.matched(ranges); },
  mode({how, jump}, one) {
    if (!one) return;
    const {tag, element} = one;
    // The person has typed `Look`.
    if (how === 'look' && tag.mode !== how) one.sought();
    tag.mode = how; if (one.kind === 'window') element.classList.toggle('asking', how === 'comment'); tag.shows();
    // After a comment, a search or a list, the cursor returns to the text.
    if (jump) { if (how) { tag.element.focus(); getSelection().collapse(tag.element.firstChild, tag.element.firstChild.length); } else tag.unbar(); }
  },
  times({times}) { for (const time of document.querySelectorAll('time')) time.dataset.short = times[time.dateTime] ?? time.dataset.short; },
  theme({theme}) { wear(dress(theme)); },
  shortcuts({shortcuts: keys, own}) { take_keys(keys, own); },

  // A window that is active already is no step in the history.
  focus(_, one) {
    if (one && map.on) { map.came(one); return; } if (one === current) one?.again(); else if (one) jump(one, () => {});
    // In the window of an agent, the person writes a message next.
    if (one?.input && !finger) one.draft.focus({preventScroll: true});
  },
  // Scroll to the output of what the person started. On a phone, that window then becomes the active one.
  came(_, one) { if (map.on) { if (one && map.goes?.to === one) map.came(one); } else if (one) { if (small.matches && one.kind === 'window') jump(one, () => {}); else sees(one, 'smooth'); } },
  active(_, one) {
    if (!one || one === current || seen < chose) return;
    // A phone that loads the page again shows the first window.
    if (small.matches) sees(one);
    // After a scroll with a finger, the keyboard of the device does not come.
    const at = document.activeElement, inside = at?.closest('.window');
    if (inside) at.blur(); one.choose(true);
    if (!finger && !map.on && (inside || at === document.body)) one.box.focus({preventScroll: true});
  },
  show({from, to, jump: jumps}, one) { const go = () => one.show(from, to); if (one) (jumps ? jump(one, go) : go()); },
  select({from, to, mine}, one) { one?.chosen({start: from, end: to}, mine); },
  light({from, to}, one) { one?.light(from, to); },
  above({html}, one) { if (one) { one.above.innerHTML = html; one.above.hidden = !html; } },
  draft({text}, one) { if (one && one.draft.value !== text) one.draft.value = text; },
  latest(_, one) { if (one) { one.follows = true; one.follow_end(); } },
  top(_, one) { if (one?.box) { one.follows = false; one.box.scrollTop = 0; write(`${one.id}/where`, JSON.stringify(one.where())); } },
  cursor({to, body}, one) {
    const {tag} = one ?? {};
    if (body) { if (one?.placed && document.activeElement === one.typed) { one.held = null; one.point(to, to); lit(); } return; }
    if (to !== undefined) { if (tag) { tag.fresh = true; if (document.activeElement === tag.element) getSelection().collapse(tag.element.firstChild, Math.min(to, tag.element.textContent.length)); } return; }
    if (one?.console) { if (!finger || document.activeElement === one.typed) { one.typed.focus({preventScroll: true}); one.write(); one.follows = true; } return; }
    // The map shows no cursor.
    if (one?.input && !finger && !map.on) { one.draft.focus({preventScroll: true}); return; }
    if (tag && !finger && !map.on) { tag.element.focus({preventScroll: true}); getSelection().collapse(tag.element.firstChild, tag.element.firstChild.length); }
  },
  place({data, how}, one) { if (!one || (how === 'lost' && seen < chose)) return; const at = JSON.parse(data); if (how === 'before') one.before = at; else if (how === 'lost') one.again(); else one.back(at); },
  // Another host has a field for the answer to a comment on the text. Here, a window of its own has it.
  answer() {},
  // A command that needs the page. The words of a comment that the person types now belong to it.
  does({how}, one) { one?.tag.act(how, Boolean(one.asking) && document.activeElement === one.tag.element, true); },
  map() { map.open(); },
  back() { step_back(); },
  picture({name, data}) { picture(name, data); },
  browse({text}) { open(text, '_blank', 'noopener'); },
};
/** Whether the machine ends by itself when the page closes, and not at once. */
let ends_first = crossOriginIsolated && !NEW;
/** Ends the machine when the page closes, once its window program has stored its state. The browser lets the worker finish while this handler waits. A worker that showed
 * the page can be busy for a while. Another one that does not begin with it in 3 s did not load. */
addEventListener('pagehide', () => {
  if (ends_first) {
    const flag = new Int32Array(new SharedArrayBuffer(8)), since = performance.now();
    machine.postMessage({leaves: flag});
    while (!Atomics.load(flag, 0) && performance.now() - since < (woke || Atomics.load(flag, 1) ? 10000 : 3000));
  }
  // If the programs still run when the page goes, Chrome's process for the page can crash, and the next page then never shows.
  ends_first = false; machine.terminate();
});
// The machine has ended in a page that the browser restores from its cache.
addEventListener('pageshow', event => { if (event.persisted) location.reload(); });
machine.onerror = event => tell(`the machine did not start: ${event.message}`);
