// What the mouse, the fingers and the wheel do on the columns as a whole.

import {glide, mac, mapped, small, still} from './elements.js';
import {columns, parts} from './layout.js';
import {map} from './map.js';
import {ENOUGH, settles, view} from './view.js';

// In the map, nothing inside a window reacts to a press.
for (const type of ['pointerdown', 'mousedown', 'click', 'dblclick']) columns.element.addEventListener(type, event => {
  if (!mapped()) return;
  event.preventDefault(); event.stopPropagation();
  if (type !== 'pointerdown' || !map.on || event.button !== 0 || !event.isPrimary) return;
  const element = event.target.closest('.window') ?? event.target.closest('.column'), part = [...parts.values()].find(one => one.element === element);
  if (part) map.drag(part, event); else map.close();
}, true);
addEventListener('keydown', event => { if (map.on && event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); if (map.held) map.held(); else map.close(); } }, true);
// A pinch with two fingers zooms out to the map.
let apart = 0;
const gap = ({touches: [a, b]}) => Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);
addEventListener('touchstart', event => { apart = event.touches.length === 2 ? gap(event) : 0; }, {passive: true});
addEventListener('touchmove', event => { if (event.touches.length === 2 && apart && !map.on && !pair.over && gap(event) < apart * .7) { apart = 0; map.open(); } }, {passive: true});
/**
 * Two fingers go through the windows of a column, as Cmd and a scroll do: `first` stays still, and the other one scrolls. While `over` is there, the
 * text stays where it is. Two fingers that arrive together, or that both move, are for the map.
 */
const pair = {
  first: undefined, over: undefined,
  begins(event) {
    const {touches, timeStamp} = event;
    if (touches.length === 1) { const [{identifier: id, clientX: x, clientY: y, target}] = touches; this.ends(); this.end?.(); this.first = {id, x, y, target, at: timeStamp, free: getSelection().isCollapsed}; return; }
    const {first} = this, held = this.finger(event), other = [...touches].find(one => one !== held), column = other && columns.all.find(({element}) => element.contains(other.target));
    if (touches.length !== 2 || !held || held.target !== first.target || !column || map.on || other.target.closest('.draws') || timeStamp - first.at < 120 || !this.rests(held)) { this.ends(); this.first = undefined; return; }
    event.preventDefault(); this.end?.();
    // A finger that stays still selects a word, which is not what the person wants here.
    if (first.free && !getSelection().isCollapsed) getSelection().removeAllRanges();
    const strip = column.windows.element, phone = small.matches;
    this.over = {id: other.identifier, column, phone, turned: false, from: other.clientY, y: other.clientY, top: Math.round(strip.scrollTop / strip.clientHeight) * strip.clientHeight};
    if (phone) strip.style.scrollSnapType = 'none';
    // The events of a finger go to the element where it began, also after a program has taken that out of the page.
    for (const {target} of [held, other]) {
      target.addEventListener('touchmove', this.moves, {passive: false});
      for (const type of ['touchend', 'touchcancel']) target.addEventListener(type, this.lifts, {passive: false});
    }
  },
  finger({touches}) { return [...touches].find(({identifier}) => identifier === this.first?.id); },
  /** Whether the first finger is still where it began. */
  rests({clientX, clientY}) { return Math.hypot(clientX - this.first.x, clientY - this.first.y) <= 12; },
  moves: event => {
    const {over} = pair, held = pair.finger(event);
    if (!over) return;
    event.preventDefault();
    if (held && !pair.rests(held)) { pair.ends(); pair.first = undefined; return; }
    const other = [...event.touches].find(({identifier}) => identifier === over.id), strip = over.column.windows.element, high = strip.clientHeight;
    if (!other || other.clientY === over.y) return;
    over.y = other.clientY; const far = over.from - over.y;
    if (over.phone) strip.scrollTop = over.top + Math.max(-high, Math.min(far, high)); else over.turned ||= view.step(over.column, far, true);
  },
  lifts: event => {
    const held = pair.finger(event), {over} = pair;
    event.preventDefault();
    if (over && !(held && [...event.touches].some(({identifier}) => identifier === over.id))) pair.ends(event.type === 'touchend');
    if (!held) pair.first = undefined;
    for (const {target} of event.changedTouches) {
      if ([...event.touches].some(one => one.target === target)) continue;
      target.removeEventListener('touchmove', pair.moves); for (const type of ['touchend', 'touchcancel']) target.removeEventListener(type, pair.lifts);
    }
  },
  /** Ends the scroll. On a phone, the window that follows the finger goes on to its place, or back if the finger did not go far (`on`). */
  ends(on = false) {
    const {over} = this; this.over = undefined;
    if (!over) return;
    if (!over.phone) { if (!over.turned) view.falls(over.column); return; }
    const strip = over.column.windows.element, high = strip.clientHeight, far = over.from - over.y, from = strip.scrollTop;
    const to = Math.max(0, Math.min(over.top + (on && Math.abs(far) >= ENOUGH ? Math.sign(far) * high : 0), strip.scrollHeight - high));
    const end = this.end = () => { if (this.end !== end) return; this.end = undefined; strip.scrollTop = to; strip.style.scrollSnapType = ''; settles(); };
    if (still.matches) requestAnimationFrame(end); else glide(() => this.end === end, done => { strip.scrollTop = from + (to - from) * done; }, end);
  },
};
columns.element.addEventListener('touchstart', event => pair.begins(event), {passive: false});
columns.element.addEventListener('scroll', event => { if (!map.on && event.target.matches?.('.parts') && (small.matches || event.target === columns.element)) settles(); }, true);
// A finger takes over from a move that still goes on.
columns.element.addEventListener('touchstart', () => { if (view.goal) { view.goal = undefined; columns.element.style.scrollSnapType = ''; } }, {passive: true});
/** The scroll of a wheel or a trackpad that goes on now, and whether it began with Cmd (`held`). It goes on as it began. As in `spent`, one that became much slower and then faster is a new one. */
const wheel = {at: 0, held: false, last: 0, most: 0, slows: false};
columns.element.addEventListener('wheel', event => {
  const {deltaX, deltaY, deltaMode, target} = event, unit = deltaMode ? 16 : 1, x = deltaX * unit, column = columns.all.find(({element}) => element.contains(target));
  // With Cmd (Alt on other computers, where the browser zooms with Ctrl), the scroll moves between windows and columns, and never the text below the pointer.
  const now = performance.now(), far = Math.max(Math.abs(deltaX), Math.abs(deltaY)) * unit;
  if (now - wheel.at > 120 || (wheel.slows && far >= wheel.last * 1.5 + 20)) Object.assign(wheel, {held: event.metaKey || (!mac && event.altKey), most: 0, slows: false});
  wheel.most = Math.max(wheel.most, far); wheel.slows ||= far < wheel.most / 2; wheel.last = far; wheel.at = now;
  if (wheel.held && !event.ctrlKey && column && !mapped()) {
    event.preventDefault(); if (Math.abs(deltaX) <= Math.abs(deltaY)) view.step(column, deltaY * unit); else if (view.more) view.drag(x);
    return;
  }
  if (Math.abs(deltaX) <= Math.abs(deltaY) || event.ctrlKey) return;
  // Without Cmd, a sideways scroll moves only wide text below the pointer. It never moves the columns.
  for (let one = target; one !== columns.element; one = one.parentElement) if (one.scrollWidth > one.clientWidth + 1 && /auto|scroll/.test(getComputedStyle(one).overflowX) && (x < 0 ? one.scrollLeft > 0 : one.scrollLeft + one.clientWidth < one.scrollWidth - 1)) return;
  event.preventDefault();
}, {passive: false});
