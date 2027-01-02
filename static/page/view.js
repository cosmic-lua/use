// Which columns and windows the page shows, and the moves from one to the next.

import {finger, glide, made, mapped, small, still} from './elements.js';
import {columns, framed, parts, room} from './layout.js';
import {write} from './machine.js';
import {map} from './map.js';
import {current} from './selection.js';

/** Returns the remainder of `n / of`, which is never negative. */
const mod = (n, of) => (n % of + of) % of;
/** A scroll moves the view after this many pixels. Before that, the page follows by this share of the way. */
export const ENOUGH = 80; const RESIST = .35;
/**
 * Returns whether the step `x` of a scroll at the time `now` belongs to one that has moved the view: what the fingers still do, and what a trackpad
 * sends after they have left. A scroll that became much slower and then faster is a new one. One
 * uneven step does not count, so the last two steps are compared.
 */
function spent(pull, x, now) {
  if (!pull?.turned || now - pull.at >= 120 || (Math.sign(x) !== pull.way && Math.abs(x) >= 4) || (pull.slows && Math.abs(x) >= Math.max(Math.abs(pull.last), pull.before ?? 0) * 1.5 + 20)) return false;
  pull.most = Math.max(pull.most, Math.abs(x)); pull.slows ||= Math.abs(x) < pull.most / 2; pull.at = now; pull.before = Math.abs(pull.last); pull.last = x;
  return true;
}
/**
 * The columns that the page shows. The program says which ones, and how wide each place is (home/lib/view.tl). The number of a column is its place in
 * `columns.all`. The style property `order` puts a column in its place, because an element that moves in the document loses the cursor.
 */
export const view = {
  /** The first column in view, and the share of each place on the page. */
  first: undefined, places: [],
  /** The number of windows that each column shows. */
  rows: 3,
  /** Where the view moves now, if a command moves it, and the time at which that must be over. */
  goal: undefined,
  numbers: made('numbers'),
  get at() { return Math.max(0, Math.min(columns.all.indexOf(this.first), this.more)); },
  /** Returns how many columns the page shows. */
  get fits() { return Math.min(columns.all.length, this.shares.length); },
  /** Returns how many columns are out of view. */
  get more() { return columns.all.length - this.fits; },
  get seen() { return columns.all.slice(this.at, this.at + this.fits); },
  /** The share of each place. A phone shows one column, also before the program knows its width. */
  get shares() { return small.matches ? [1] : this.places; },
  /** Returns the width of each place, in pixels. */
  widths() { const room = columns.element.clientWidth; return this.shares.map(share => share * room); },
  /** Places all columns, after a change of the columns, their sizes or the width of the page. With `from`, the row moves from there to its place. */
  lay(from) {
    const {all} = columns, strip = columns.element;
    this.first = all[this.at];
    if (all.length) {
      if (from !== undefined) strip.style.scrollSnapType = 'none';
      this.place();
      if (from !== undefined) { strip.scrollLeft = from; this.slide(); }
    }
    this.draw();
  },
  /** Returns the distance in pixels of the column in view from the start of the row. */
  get start() { return sum(this.widths(), -this.at, 0); },
  /** A layout came while a finger scrolls the row, and changed neither the columns nor the view. The row then stays where the finger has it. */
  swiped: false,
  /** Puts the columns in a row, and the view at its place. */
  place() {
    const {at} = this, wide = this.widths(), map = mapped();
    columns.all.forEach((column, n) => {
      const {style, classList} = column.element;
      style.order = n; style.flex = `0 0 ${wide[mod(n - at, wide.length)]}px`; classList.toggle('leads', n === (map ? 0 : at));
      column.element.dataset.n = column.box.textContent = n + 1;
    });
    if (!this.swiped) columns.element.scrollLeft = map ? 0 : this.start;
  },
  /** Ends a move: the view stands still at its place. */
  rest() { this.goal = undefined; columns.element.style.scrollSnapType = ''; this.place(); },
  /** Goes to the column with the number `n`: to the window in it where the person was last. */
  go(n) { if (map.on) map.close(); if (columns.all[n - 1]) write('page/ctl', `column ${columns.all[n - 1].id}`); },
  /** After a scroll by the person, the column at the left side of the page is the first one. */
  settle() {
    const {all} = columns, wide = this.widths(), strip = columns.element;
    if (mapped() || !all.length || !this.more || (this.pull && !this.pull.done)) return;
    // The browser is still on the way to a column that the page chose. On a slow computer it can stop there for a moment.
    if (this.goal && Math.abs(strip.scrollLeft - this.goal.to) > 2) { if (performance.now() < this.goal.until) settles(); else this.rest(); return; }
    for (let n = 0, at = 0; n <= this.more; at += wide[mod(n++ - this.at, wide.length)]) {
      if (Math.abs(at - strip.scrollLeft) > 2) continue;
      const by = n - this.at;
      // The columns are there already, so the page does not wait for the program.
      if (by) { const {shares} = this; this.first = all[n]; if (!small.matches) this.places = shares.map((_, at) => shares[mod(at + by, shares.length)]); this.mine = all[n].id; write(`${this.mine}/ctl`, 'first'); }
      this.rest(); if (by) this.draw();
      return;
    }
  },
  /** The scroll of a mouse or a trackpad that goes on now: its distance, its last step, and whether it has moved the view. */
  pull: undefined,
  /**
   * Moves the view with a scroll by `x` pixels, by at most one column. The columns follow with resistance. After `ENOUGH` pixels, the view goes on by
   * itself. A scroll that ends before that goes back.
   */
  drag(x) {
    const now = performance.now(), {at, more, pull} = this, strip = columns.element;
    if (spent(pull, x, now)) return;
    if (!pull || pull.done || now - pull.at > 120) { if (this.goal) this.rest(); clearTimeout(pull?.timer); this.pull = {off: 0, most: 0}; }
    // Nothing is at the left of the first column and at the right of the last one.
    const its = this.pull; its.at = now; its.last = x; its.most = Math.max(its.most, Math.abs(x)); its.off = Math.max(at ? -ENOUGH : 0, Math.min(its.off + x, at < more ? ENOUGH : 0)); its.way = Math.sign(its.off);
    clearTimeout(its.timer);
    if (Math.abs(its.off) >= ENOUGH) { its.done = its.turned = true; write('page/ctl', `turn ${its.way}`); return; }
    if (!still.matches) { strip.style.scrollSnapType = 'none'; strip.scrollLeft = this.start + its.off * RESIST; }
    its.timer = setTimeout(() => { its.done = true; this.slide(); }, 120);
  },
  /** A scroll up or down with Cmd, as `pull` is for one to a side. `rises` is the one that waits for the sizes of the program. */
  climb: undefined, rises: undefined,
  /** The numbers of the calls that ask what a scroll would do. The program has not answered them yet, and only the last one counts. */
  tried: new Set(),
  /** The id of the first column in view after a move with a finger, until the program answers it. The layouts that come before have an older view. */
  mine: undefined,
  /**
   * Goes to the next window of `column` below or above, after a scroll by `y` pixels: one window for each scroll. The window grows with resistance, as
   * the columns follow in `drag`, and then quickly to its new size. With `touch`, a finger is `y` pixels from its start, and `falls` ends its scroll.
   * Returns whether the scroll has moved the view.
   */
  step(column, y, touch = false) {
    const now = performance.now(), {windows} = column, {all} = windows;
    if (!touch && spent(this.climb, y, now)) return true;
    if (!this.climb || this.climb.done || this.climb.all !== all || (!touch && now - this.climb.at > 120)) { this.climb?.end?.(); this.climb = {windows, all, touch, off: 0, most: 0, way: 0}; }
    const its = this.climb, {way} = its; its.at = now; its.last = y; its.most = Math.max(its.most, Math.abs(y)); its.off = Math.max(-ENOUGH, Math.min(touch ? y : its.off + y, ENOUGH)); its.way = Math.sign(its.off);
    clearTimeout(its.timer);
    const act = its.way > 0 ? 'next' : 'previous';
    if (Math.abs(its.off) < ENOUGH) {
      if (its.way !== way) { its.end?.(); its.done = false; its.sizes = its.none = undefined; its.part = 0; if (its.way && !small.matches && !still.matches) { its.goes = its.way; this.tried.add(its.waits = write(`${column.id}/ctl`, `try ${act}`)); } }
      this.follows(its);
      if (!touch) its.timer = setTimeout(() => this.falls(column), 120);
      // Something else that changes the windows ends the scroll at once.
      its.end = () => { clearTimeout(its.timer); its.end = undefined; its.done = true; if (its.part && windows.all === all) windows.blend(its.sizes, its.part = 0); };
      return false;
    }
    // There is no window on that side. A finger can still go the other way.
    if (its.none === its.way) { if (!touch) { its.end?.(); its.turned = true; } return false; }
    its.done = its.turned = true; its.end = undefined;
    if (small.matches) {
      const one = all[all.indexOf(current?.within === windows ? current : shown()) + its.way]; if (!one) return false;
      sees(one, 'smooth'); one.box.focus({preventScroll: true}); one.choose(); write(`${one.id}/where`, JSON.stringify(one.where())); return true;
    }
    this.rises = {its, windows}; write(`${column.id}/ctl`, act);
    return true;
  },
  /** Moves the windows a part of the way to the heights that the program has answered, by the distance of the scroll. */
  follows(its) { if (its.sizes && its.off) { its.part = Math.abs(its.off) / ENOUGH * RESIST; its.windows.blend(its.sizes, its.part); } },
  /** The program has answered what the scroll would do: the columns `rows`, and the id of the window to which it goes, or that of the column if there is none. */
  aims(rows, id) {
    const its = this.climb; its.waits = undefined; if (its.done || its.windows.all !== its.all) return;
    const row = rows.find(({windows}) => windows.some(one => one.id === id)); if (row) { its.sizes = its.windows.toward(row.windows); this.follows(its); } else its.none = its.goes;
  },
  /** Ends a scroll in `column` that did not go far enough: the windows go back to their sizes. */
  falls({windows}) { const its = this.climb; if (!its || its.done || its.all !== windows.all) return; if (its.sizes) { its.done = true; this.glide(its, windows, 0); } else its.end?.(); },
  /** Moves the sizes of a scroll to `part` of the way. If another scroll or change comes before the end, it calls `its.end`. */
  glide(its, windows, part) {
    const {sizes, part: from} = its, {all} = windows; let over = false;
    its.end = () => { if (over) return; over = true; its.end = undefined; if (windows.all === all) { windows.blend(sizes, part); room(); } };
    if (still.matches) its.end(); else glide(() => !over, done => { if (windows.all === all) windows.blend(sizes, from + (part - from) * done); else its.end(); }, its.end);
  },
  /** Moves the windows from the sizes `from`, by window, to those that the program has sent after a scroll. */
  rise({its, windows}, from, seen) {
    if (!parts.has(its.one.id) || its.one.within !== windows) return;
    windows.measure();
    const {all, seen: next} = windows, was = all.map(({size}) => size);
    its.sizes = {seen, next, from: all.map(one => from.get(one) ?? 0), to: all.map((one, n) => next.includes(one) ? was[n] : 0), was}; its.part = 0;
    this.climb = its; this.glide(its, windows, 1);
  },
  /** Moves the row until the view is at its place, fast at first and then slower. */
  slide() {
    const strip = columns.element, from = strip.scrollLeft, to = this.start;
    if (Math.abs(to - from) < 1 || still.matches) return this.rest();
    const goal = this.goal = {to, until: performance.now() + 1000}; strip.style.scrollSnapType = 'none'; settles();
    // After a swipe with a finger, only a scroll of the browser itself ends the one that still goes on.
    if (finger) { strip.scrollTo({left: to, behavior: 'smooth'}); return; }
    glide(() => this.goal === goal, done => { strip.scrollLeft = from + (to - from) * done; }, () => this.rest());
  },
  /** A drag of the number `n` onto another one exchanges the two columns. */
  swap(n, down) {
    if (down.button !== 0) return;
    const {numbers} = this, drag = new AbortController(), {signal} = drag; let onto;
    const end = () => { drag.abort(); onto?.classList.remove('onto'); };
    addEventListener('pointermove', event => {
      onto?.classList.remove('onto'); const one = document.elementFromPoint(event.clientX, event.clientY)?.closest('.numbers > button');
      onto = one && one !== numbers.children[n - 1] ? one : undefined; onto?.classList.add('onto');
    }, {signal});
    addEventListener('pointerup', () => { const to = onto; end(); if (to) write(`${columns.all[n - 1].id}/ctl`, `swap ${columns.all[to.dataset.n - 1].id}`); }, {signal});
    addEventListener('pointercancel', end, {signal});
  },
  /** Draws the numbers of the columns at the top of the page. */
  draw() {
    const {all} = columns, {seen, numbers} = this;
    while (numbers.children.length > all.length + 1) numbers.lastChild.remove();
    while (numbers.children.length < all.length + 1) {
      const one = document.createElement('button'), n = numbers.children.length + 1; one.textContent = one.dataset.n = n; one.tabIndex = -1;
      one.addEventListener('mousedown', event => event.preventDefault()); one.addEventListener('click', () => this.go(n)); one.addEventListener('pointerdown', down => this.swap(n, down)); numbers.append(one);
    }
    [...numbers.children].forEach((one, n) => {
      const shows = seen.includes(all[n]);
      this.signed(one, all[n], 'A new column');
      one.classList.toggle('seen', shows); one.classList.toggle('empty', all[n]?.windows.all.length === 0); one.ariaCurrent = shows ? 'true' : null; one.classList.toggle('next', n === all.length);
    });
    for (const {windows} of all) windows.draw();
    numbers.classList.toggle('some', all.length > 1);
    this.frame();
    const one = numbers.children[this.at]; numbers.scrollLeft = one.offsetLeft - (numbers.clientWidth - one.offsetWidth) / 2;
  },
  /** Puts two lines above and below the numbers in view. They move with the columns. */
  frame() {
    const {numbers, at, seen} = this; framed(numbers, numbers.children[at], numbers.children[at + seen.length - 1]);
  },
  /** What the number of each column and the letter of each window show, by their ids. */
  signs: {},
  /** Gives the button `one` the sign of `part`. */
  signed(one, part, about = '', does = '') { const sign = this.signs[part?.id]; one.dataset.state = sign?.state ?? ''; one.title = one.ariaLabel = [sign?.about ?? about, does].filter(Boolean).join('. '); },
};
/** Returns the total of the widths `wide` of the places from `from` to before `to`. The columns out of view have the same widths, again and again. */
function sum(wide, from, to) { let all = 0; for (let n = from; n < to; n++) all += wide[mod(n, wide.length)]; return all; }
/** Returns whether the column or window `one` is in view. */
export const visible = one => view.seen.some(column => column === one || (column.windows === one.within && one.within.chosen.includes(one)));
/** Scrolls to the window `one`, which the program has brought into view. */
export function sees(one, behavior = 'instant') {
  if (one.kind === 'column' || !one.within) return;
  // Only on a phone does a column scroll.
  { const strip = one.within.element; strip.scrollBy({top: one.element.getBoundingClientRect().top - strip.getBoundingClientRect().top, behavior}); }
}
/** Returns the window that fills the page. */
function shown() {
  const windows = view.seen[0]?.windows;
  return windows?.all[Math.round(windows.element.scrollTop / windows.element.clientHeight)];
}
let settling;
/** Waits until the view stands still. On a phone, the visible window then becomes the active one. */
export function settles() {
  clearTimeout(settling);
  settling = setTimeout(() => {
    view.settle();
    if (!small.matches) return;
    const one = shown();
    if (!one || one === current) return;
    if (!one.element.contains(document.activeElement)) document.activeElement?.blur?.();
    one.choose(); write(`${one.id}/where`, JSON.stringify(one.where()));
  }, 120);
}
