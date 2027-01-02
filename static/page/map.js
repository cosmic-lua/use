// The map of all windows.

import {made, mapped, still} from './elements.js';
import {column_of, columns, windows} from './layout.js';
import {write} from './machine.js';
import {active, active_or_first, jump} from './selection.js';
import {button} from './tag.js';
import {sees, view, visible} from './view.js';

/** The height of the bar above a column in the map, as set in style.css. A drag of the bar moves the column. */
const BAR = 22;
/** The map of all windows. The page zooms out, including columns that are out of view, and a press on a window zooms in. */
export const map = {
  on: false,
  /** Turns the layout for the map on or off, and restores the scroll position of each column. The map shows the columns in the order of their numbers. */
  turn(on) {
    const strip = columns.element, all = columns.all.map(({windows}) => windows.element);
    if (on && !mapped()) this.was = all.map(one => [one, one.scrollTop]);
    document.documentElement.classList.toggle('map', on); strip.style.transform = ''; for (const {windows} of columns.all) windows.lay(); view.rest();
    if (!on) for (const [one, top] of this.was) one.scrollTop = top;
  },
  /** Returns the transform that moves the position `from` to the position `to`. */
  moves(from, to, size) { const {left, top} = columns.element.getBoundingClientRect(); return `translate(${to.left - left - (from.left - left) * size}px, ${to.top - top - (from.top - top) * size}px) scale(${size})`; },
  /** Fits all columns into the page. */
  fit() {
    const strip = columns.element; strip.style.transform = '';
    const boxes = [...strip.querySelectorAll('.column, .window')].map(one => one.getBoundingClientRect()), edge = side => Math[side === 'left' || side === 'top' ? 'min' : 'max'](...boxes.map(box => box[side]));
    const left = edge('left'), top = edge('top'), width = edge('right') - left, height = edge('bottom') - top, line = document.querySelector('.page > .line').getBoundingClientRect().bottom, room = {width: innerWidth, height: document.querySelector('.page').clientHeight - line - BAR};
    const size = Math.min((room.width - 24) / width, (room.height - 24) / height, .85);
    document.documentElement.style.setProperty('--zoom', size);
    strip.style.transform = this.moves({left, top}, {left: (room.width - width * size) / 2, top: line + BAR + (room.height - height * size) / 2}, size);
  },
  /**
   * Returns the transform between the position of `one` on the page and its position in the map. The zoom out starts with it, and the zoom in ends
   * with it.
   */
  near(one, place) { columns.element.style.transform = ''; const at = one.element.getBoundingClientRect(); return this.moves(at, place, 1); },
  go(from, to) { return columns.element.animate([{transform: from}, {transform: to}], {duration: still.matches ? 0 : 220, easing: 'ease-in-out'}); },
  open() {
    const one = active_or_first();
    if (this.on) return this.close();
    if (!one) return;
    const place = one.element.getBoundingClientRect(); document.activeElement?.blur?.(); getSelection().removeAllRanges(); button.leave();
    this.on = true; this.from = view.first; this.turn(true);
    for (const {element, tag} of windows()) element.dataset.name = tag.element.textContent.trim().split(/[\s|]/)[0];
    const from = this.near(one, place); this.fit(); this.go(from, columns.element.style.transform);
  },
  /** Returns the destination of `part` for a pointer at `event`: its new siblings, its index among them, and a line that marks the place. */
  place(part, event) {
    const {clientX: x, clientY: y} = event, box = one => one.element.getBoundingClientRect(), others = parts => parts.all.filter(one => one !== part);
    if (part.kind === 'column') {
      const all = others(columns), at = all.filter(one => { const {left, right} = box(one); return x > (left + right) / 2; }).length, whole = columns.element.getBoundingClientRect(), side = all[at] ? box(all[at]).left : box(all[at - 1]).right;
      return {to: columns, at, mark: {left: side - 2, top: box(columns.all[0]).top, width: 4, height: whole.height}};
    }
    const far = one => { const {left, right} = box(one); return Math.max(left - x, x - right, 0); }, to = columns.all.reduce((best, one) => far(one) < far(best) ? one : best), all = others(to.windows), at = all.filter(one => { const {top, bottom} = box(one); return y > (top + bottom) / 2; }).length;
    const {left, width, top} = box(to);
    return {to: to.windows, at, mark: {left, width, height: 4, top: (all[at] ? box(all[at]).top : all.length ? box(all[at - 1]).bottom : top) - 2}};
  },
  /** Follows a pointer that was pressed on `part`: a short press opens it, and a drag moves it. */
  drag(part, down) {
    const {element} = part, drag = new AbortController(), {signal} = drag, line = made('drop'), size = parseFloat(document.documentElement.style.getPropertyValue('--zoom'));
    let place;
    const end = () => { this.held = undefined; drag.abort(); line.remove(); element.classList.remove('dragged'); element.style.translate = ''; };
    this.drops?.();
    addEventListener('pointermove', event => {
      const x = event.clientX - down.clientX, y = event.clientY - down.clientY;
      if (event.pointerId !== down.pointerId || !place && Math.hypot(x, y) < 6) return;
      if (!place) { element.classList.add('dragged'); document.body.append(line); }
      place = this.place(part, event); element.style.translate = `${x / size}px ${y / size}px`;
      for (const [side, far] of Object.entries(place.mark)) line.style[side] = `${far}px`;
    }, {signal});
    addEventListener('pointerup', event => {
      if (event.pointerId !== down.pointerId) return;
      const by = element.style.translate; end(); if (!this.on) return;
      if (!place) { this.close(part); return; }
      // It stays where the person left it until the program has moved it.
      element.style.translate = by; this.dropped = write(`${part.id}/ctl`, `move ${place.to === columns ? '' : `${column_of(place.to).id} `}${place.at + 1}`);
      this.from = undefined; this.drops = () => { this.drops = undefined; element.style.translate = ''; };
    }, {signal});
    addEventListener('pointercancel', end, {signal});
    this.held = end;
  },
  /** Ends what a drag shows, once the program has done the call `dropped`. */
  drops: undefined, dropped: 0,
  /** Zooms in to `part`, whose column the program has brought into view. */
  goes: undefined,
  came(part) { const {goes} = this; this.goes = undefined; this.close(goes?.to === part ? goes.one : part); },
  /** Zooms in to `one`, or back to the active window. */
  close(one) {
    if (!this.on) return;
    const to = one ?? active();
    // The program first brings its column into view.
    const goes = one || view.first !== this.from;
    if (to && goes && !visible(to)) { this.goes = {to, one}; write(`${to.id}/ctl`, to.kind === 'column' ? 'show' : 'focus'); return; }
    this.on = false;
    const small = columns.element.style.transform;
    this.turn(false);
    if (!to) return;
    if (goes) sees(to);
    const place = to.element.getBoundingClientRect(); this.turn(true);
    const end = this.near(to, place), way = this.go(small, end); columns.element.style.transform = end;
    way.finished.finally(() => { if (this.on) return; this.turn(false); if (one?.kind === 'window') jump(one, () => {}); });
  },
};
