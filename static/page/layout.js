// The columns and the windows in them: their place and size on the page, and the reports of it to the program.

import {dragged, edge, handle, settled} from './drag.js';
import {made, mapped, small} from './elements.js';
import {seen, write} from './machine.js';
import {Tag, lines, lines_of} from './tag.js';
import {view} from './view.js';

/**
 * Parts that share the space of one element: windows below each other, or columns side by side. A column shows some of its windows, as the program
 * says: `view.rows` of them, or its own number `rows`, one after the other from `first` on. The others wait above and below. The `letters` of all are then in the tag of the column.
 */
class Parts {
  constructor(across) {
    Object.assign(this, {across, element: made('parts'), all: [], first: undefined});
    if (!across) this.letters = made('others');
  }
  /** Returns the minimum size of a part, as set by the theme. */
  get least() { return this.across ? Math.min(parseFloat(getComputedStyle(this.element).getPropertyValue('--column-width')) || 320, this.element.clientWidth || Infinity) : 34; }
  /** The parts that share the space: the columns or the windows in view. */
  get seen() { return this.across ? view.seen : this.all.slice(this.at, this.at + this.fits); }
  /** The windows in view when the page does not show all of them, as the map does. */
  get chosen() { const n = small.matches ? this.all.length : Math.min(this.all.length, this.rows ?? view.rows), at = Math.max(0, Math.min(this.all.indexOf(this.first), this.all.length - n)); return this.all.slice(at, at + n); }
  /** The place of the first window in view, and the number of windows in view. A phone has its own way to show one, and the map shows all. */
  get at() { return Math.max(0, Math.min(this.all.indexOf(this.first), this.all.length - this.fits)); }
  get fits() { return this.whole ? this.all.length : Math.min(this.all.length, this.rows ?? view.rows); }
  get whole() { return small.matches || mapped(); }
  /** Returns the start of the parts and their total space, in pixels. */
  get box() { const {left, top, width, height} = this.element.getBoundingClientRect(); return this.across ? {start: left, room: width} : {start: top, room: height}; }
  /** Places the parts in the order of `all`. The `size` of each part is its share. */
  lay() {
    if (!this.across && !this.whole) this.first = this.all[this.at];
    const {seen, moves} = this, shown = moves?.shown ?? seen;
    this.all.forEach((part, at) => {
      part.within = this;
      if (!this.across) {
        // If the shares add up to less than 1, the browser leaves space blank. A window out of view keeps its place in its text.
        part.element.style.flex = shown.includes(part) ? `${Math.max(part.size, .001) * 1000} 1 0` : '0 0 0px'; part.knob.textContent = part.letter ?? '';
        part.element.classList.toggle('off', !shown.includes(part)); part.element.classList.toggle('moves', moves !== undefined && !moves.stay.includes(part)); part.element.classList.toggle('leads', part === shown[0]);
      }
      if (this.element.children[at] !== part.element) {
        // An element loses its scroll position when it moves.
        const scrolled = [...part.element.querySelectorAll('.body, .typed')].map(body => [body, body.scrollTop]);
        this.element.insertBefore(part.element, this.element.children[at] ?? null);
        for (const [body, top] of scrolled) body.scrollTop = top;
      }
    });
    if (this.across) view.lay(); else this.draw();
  }
  /**
   * Draws the letters of the windows in the tag of the column, if some are out of view. Two lines mark those in view. If the line is too short, the
   * commands of the tag give way first, and then `…` takes the place of the letters at the ends. It shows if a window behind it needs the person.
   */
  draw() {
    const {all, at, fits, letters: bar, whole} = this, line = bar.parentElement, some = !whole && all.length > fits; bar.classList.toggle('some', some); if (!some) { bar.replaceChildren(); return; }
    const wide = parseFloat(getComputedStyle(bar).getPropertyValue('--letter')) || 27, most = Math.max(fits + 2, Math.floor(((line?.clientWidth || Infinity) - 92) / wide));
    let from = 0, to = all.length;
    if (to > most) { from = Math.max(0, Math.min(at - Math.floor((most - fits) / 2), to - most)); to = from + most; if (from) from = Math.min(from + 1, at); if (to < all.length) to = Math.max(to - 1, at + fits); }
    const rest = (some, near) => { const urgent = some.find(one => ['waits', 'failed'].includes(view.signs[one.id]?.state)); return some.length ? [{parts: some, to: urgent ?? near, state: urgent && view.signs[urgent.id].state}] : []; };
    const shows = [...rest(all.slice(0, from), all[from - 1]), ...all.slice(from, to).map(one => ({to: one})), ...rest(all.slice(to), all[to])];
    while (bar.children.length > shows.length) bar.lastChild.remove();
    while (bar.children.length < shows.length) {
      const one = document.createElement('button'); one.tabIndex = -1; bar.append(one);
      one.addEventListener('mousedown', event => event.preventDefault()); one.addEventListener('click', () => write(`${one.to.id}/ctl`, 'focus'));
    }
    shows.forEach(({parts, to: part, state}, n) => {
      const one = bar.children[n], n_of = all.indexOf(part), shown = !parts && n_of >= at && n_of < at + fits; one.to = part; one.textContent = parts ? '…' : part.letter ?? ''; one.classList.toggle('seen', shown); one.ariaCurrent = shown ? 'true' : null;
      view.signed(one, part); if (parts) { one.dataset.state = state ?? ''; one.title = one.ariaLabel = parts.map(({id}) => view.signs[id]?.about).filter(Boolean).join(', '); }
    });
    framed(bar, bar.querySelector('.seen'), [...bar.querySelectorAll('.seen')].at(-1));
  }
  /** Sets the size of each window to its current height in pixels. The sizes of the windows out of view keep their relation to the others. */
  measure() {
    const {seen, all} = this, sum = parts => parts.reduce((sum, one) => sum + one.size, 0), was = sum(seen);
    for (const part of seen) part.size = part.element.getBoundingClientRect().height;
    if (was) for (const part of all) if (!seen.includes(part)) part.size *= sum(seen) / was;
  }
  /** Returns a way of the windows from their present heights to those of `rows`, which the program has sent. The page goes only a part of it, while a scroll meets resistance. */
  toward(rows) {
    this.measure();
    const {all, seen} = this, its = new Map(rows.map(row => [parts.get(row.id), row])), next = all.filter(one => its.get(one)?.seen), sum = next.reduce((sum, one) => sum + its.get(one).size, 0), {room} = this.box;
    return {seen, next, from: all.map(one => seen.includes(one) ? one.size : 0), to: all.map(one => next.includes(one) ? its.get(one).size * room / sum : 0), was: all.map(({size}) => size)};
  }
  /** Shows the sizes at `part` of the `way`. At its start and at its end, only the windows in view have a size. */
  blend({seen, next, from, to, was}, part) {
    const {all} = this, ends = part === 0 || part === 1, shown = part === 1 ? next : seen;
    all.forEach((one, n) => { one.size = ends && !shown.includes(one) ? was[n] : from[n] + (to[n] - from[n]) * part; });
    this.moves = ends || next[0] === seen[0] ? undefined : {shown: all.filter(one => seen.includes(one) || next.includes(one)), stay: seen.filter(one => next.includes(one))};
    if (ends) this.first = shown[0];
    this.lay();
  }
}

/** Puts the two lines of `bar` above and below its buttons from `first` to `last`, which are those in view. They move with the view. */
export function framed(bar, first, last) { if (first && last) { bar.style.setProperty('--from', `${first.offsetLeft}px`); bar.style.setProperty('--wide', `${last.offsetLeft + last.offsetWidth - first.offsetLeft}px`); } }
/** Returns the column with the windows `parts`. */
export const column_of = parts => columns.all.find(({windows}) => windows === parts);

export const columns = new Parts(true);
/** All parts of the page, by id. */
export const parts = new Map();
/** Returns all windows. */
export const windows = () => [...parts.values()].filter(({kind}) => kind === 'window');
/** The page itself. It also has a tag, but no place among the parts. */
export const page = {id: 'page', kind: 'page'};
// The minimum width of a column, which the theme gives, is read in pixels.
CSS.registerProperty?.({name: '--column-width', syntax: '<length>', inherits: true, initialValue: '320px'});

/** Returns the width of the page, the minimum width of a column, and whether the page shows only one. The program answers with the columns that fit. */
const space = () => ({width: columns.element.clientWidth, least: columns.least, single: small.matches});
/**
 * Reports the available space, which windows/main.tl uses to place a new window: the height of each column, and the height of the tag and the full
 * text of each window.
 */
let telling;
export function room() {
  clearTimeout(telling); telling = undefined;
  // What a drag shows is not the layout of the program until that has done its end.
  if (!dragged && seen >= settled) telling = setTimeout(() => { if (seen >= settled) report(); }, 60);
}
export function report() {
  clearTimeout(telling); telling = undefined;
  for (const one of windows()) one.fit();
  const all = [...parts.values()].map(part => part.kind === 'column' ? {id: part.id, height: part.windows.element.clientHeight} : {id: part.id, tag: part.tag.room ?? part.element.firstChild.offsetHeight, text: part.height, ...part.within && !view.climb?.end && !part.within.whole && part.within.seen.includes(part) ? {high: part.element.getBoundingClientRect().height} : {}, ...parseFloat(part.element.style.maxHeight) ? {most: parseFloat(part.element.style.maxHeight)} : {}});
  write('page/room', JSON.stringify({...space(), zone: Intl.DateTimeFormat().resolvedOptions().timeZone, parts: all}));
}
new ResizeObserver(() => { view.lay(); write('page/room', JSON.stringify(space())); room(); }).observe(columns.element);
/** Follows a link in the body or the status of `owner`, or runs its command. */
export function follow(owner, event) {
  const link = event.target.closest('a'), {press, open} = link?.dataset ?? {};
  if (!link) return;
  event.preventDefault();
  if (press !== undefined) owner.tag.press(press); else if (open !== undefined) write(`${owner.id}/ctl`, `plumb ${open}`);
}
/** Returns the right end of the tag of `owner`. */
export function status(owner) {
  const element = made('status');
  element.addEventListener('click', event => follow(owner, event));
  // A press on a match leaves the cursor in the tag.
  element.addEventListener('mousedown', event => { if (event.target.closest('a[href^="!Complete"]')) event.preventDefault(); });
  return element;
}
export class Column {
  kind = 'column';
  constructor(id) {
    this.id = id; this.tag = new Tag(this); this.windows = new Parts(false); this.status = status(this);
    this.box = handle(this, () => columns);
    this.element = made('column', made('line', this.box, ...this.tag.elements, this.status, this.windows.letters), this.windows.element, edge(this));
    lines_of.set(this.element.firstChild, this.tag); lines.observe(this.element.firstChild);
  }
}
