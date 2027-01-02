// Draws the windows that home/apps/windows/main.tl holds, and reports the actions of the person to it. The page has a tag and columns, a column has
// a tag and windows, and a window has a tag and a body. A tag is text, and its words can be commands. The page makes no decisions. It writes its
// changes to the same paths as any program.

import {Measures, browser, named, watch} from './measure.js';
import {Drawing} from './drawing.js';
import {Shown, change, hidden, moved, shifted} from './folds.js';
import {picture as photo} from './screen.js';
import {clipboard, copied} from './snarf.js';
import './times.js';

/** Returns an element with a class and its children. */
const made = (name, ...inside) => { const it = document.createElement('div'); it.className = name; it.append(...inside); return it; };
/** Returns the sign of work, the icon in motion (style.css). It is visible only where the style shows it. */
const orbit = () => { const it = made('orbit', document.createElement('b')); it.ariaHidden = 'true'; return it; };

import {askPasskey} from './passkey.mjs';
import {ask as ask_known, create, known, remember} from './one-passkey.js';

/** The time at which this script started. */
const scripted = performance.now();
const query = new URLSearchParams(location.search);
/** Whether the machine is a new one that ends with the page (worker.js). Such a page uses nothing that the browser stores for the normal one. */
const NEW = query.has('new');
/**
 * The environment that the address names, as `/~work` does, or nothing at `/`. It has its own disk, keys and lock (lock.js). Any other sign than those of a
 * name becomes `-`, and a capital a small letter, because the storage of a browser can ignore the difference.
 */
const NAMED = /^\/(?:~|%7e)([^/]+)/i.exec(location.pathname)?.[1].replace(/(%[\da-f]{2})+/gi, '-').toLowerCase().replace(/[^\w.-]/g, '-');
if (NAMED) history.replaceState(history.state, '', `/~${NAMED}${location.search}`);
if (NAMED) document.title = `${NAMED} - cosmic`;
const THEME = NAMED ? `theme~${NAMED}` : 'theme';
const begin = () => new Worker(new URL('worker.js', import.meta.url), {type: 'module', name: location.pathname + location.search});
let machine = begin();
const measures = new Measures(records => machine.postMessage({path: 'page/measure', data: JSON.stringify(records)}), ['draw', 'size']);
watch(measures);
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
/** The writes that are not confirmed yet, by path. An update that arrives for such a path is outdated. */
const writing = new Map();
/** The number of the last write that the program has processed. */
let seen = 0;
let writes = 0;
/** The name and the time of each write that the program has not processed yet, by number. */
const sent = new Map();
export function write(path, data, lines, at) {
  // A line of `ctl` does not change a text here, so it needs no confirmation.
  if (!path.endsWith('/ctl')) writing.set(path, ++writes); else ++writes;
  // The number of the last update of the text that this change was made in, or that has the selection of this line.
  const [, id] = /^(.+)\/(?:body|ctl)$/.exec(path) ?? [], on = parts.get(id)?.on;
  sent.set(writes, {name: named(path, data), at: performance.now()});
  machine.postMessage({n: writes, path, data, on, lines, at}); return writes;
}

/** Returns whether the mouse is on a word with the rectangle `box`. */
const over = (box, {clientX: x, clientY: y}) => x >= box.left - 2 && x <= box.right + 2 && y >= box.top - 2 && y <= box.bottom + 2;
/** Returns the place of the text at a point in a browser without `caretPositionFromPoint`. */
const caret = (x, y) => { const at = document.caretRangeFromPoint?.(x, y); return at ? {offsetNode: at.startContainer, offset: at.startOffset} : undefined; };
/** Matches if one window fills the page, as on a phone. style.css uses the same width. */
const small = matchMedia('(max-width: 600px)');
/** Whether the last press was by a finger. */
let finger = false;
/** Whether it was by a mouse, and not by a finger or a pen. */
let mouse = true;
addEventListener('pointerdown', event => { finger = event.pointerType === 'touch'; mouse = event.pointerType === 'mouse'; }, true);

/** The button that appears around the command under the mouse. It lies over the tag, so that the text does not change, and it lets presses through. */
const button = {
  element: made('button'), tag: null, mouse: null,
  /** Moves to the command of `tag` under the mouse, or disappears if there is none. */
  follow(tag = this.tag, mouse = this.mouse) {
    Object.assign(this, {tag, mouse});
    const box = tag?.commands().map(range => range.getBoundingClientRect()).find(box => over(box, mouse)), {element} = this;
    element.hidden = !box; if (tag) tag.element.style.cursor = box ? 'pointer' : '';
    if (box) { document.body.append(element); Object.assign(element.style, {left: `${box.left - 5}px`, top: `${box.top - 2}px`, width: `${box.width + 10}px`, height: `${box.height + 4}px`}); }
  },
  leave() { if (this.tag) this.tag.element.style.cursor = ''; this.tag = null; this.element.hidden = true; },
};
/** The tag of `owner`, which has an `id` and a `kind`. */
class Tag {
  words = []; dim = []; choices = []; covers = 0;
  /**
   * What the words after the bar are for: `look` for a search, `comment` or `words` for the text, `list` for the choice in a list, or undefined for a
   * line to run. The program says it.
   */
  mode = undefined;
  static all = new Set();
  /** Colors the commands in all tags. */
  static mark() {
    for (const tag of Tag.all) tag.folds();
    button.follow(); const all = [...Tag.all], here = tag => tag.element.parentElement?.matches(':hover, :focus-within, .current > .line');
    // `Put` says that a text is not saved, so it stands out in each window.
    const lit = tag => tag.commands().filter(range => here(tag) || (tag.owner.kind === 'window' && range.toString() === 'Put'));
    CSS.highlights?.set('command', new Highlight(...all.flatMap(lit))); CSS.highlights?.set('quiet', new Highlight(...all.filter(tag => !here(tag)).flatMap(tag => tag.commands()))); CSS.highlights?.set('dim', new Highlight(...all.flatMap(tag => tag.commands(true))));
    if (CSS.highlights) CSS.highlights.get('command').priority = 1;
    CSS.highlights?.set('tool', new Highlight(...all.flatMap(tag => tag.owner.drawing?.tool ? tag.commands().filter(range => range.toString().toLowerCase() === tag.owner.drawing.tool) : [])));
  }
  constructor(owner) {
    const element = made('tag');
    Object.assign(element, {contentEditable: 'plaintext-only', role: 'textbox', ariaLabel: 'Tag', spellcheck: false, autocapitalize: 'off', enterKeyHint: 'go'});
    Object.assign(this, {element, owner}); Tag.all.add(this);
    // What a finger taps to execute the line after the bar, as Option and a click do.
    this.go = Object.assign(document.createElement('button'), {className: 'go', textContent: '▸', title: 'Execute the line', ariaLabel: 'Execute the line', tabIndex: -1});
    this.go.addEventListener('mousedown', event => event.preventDefault()); this.go.addEventListener('click', () => { const node = element.firstChild; element.focus({preventScroll: true}); getSelection().collapse(node, node.length); this.enter(undefined, true, undefined, true); });
    // What shows of the tag at rest: `name … | words`.
    this.short = made('short', this.short_name = document.createElement('span'), this.short_more = document.createElement('i'), this.short_line = document.createElement('span')); this.short.ariaHidden = 'true';
    element.addEventListener('blur', () => { this.barred = false; this.folds(); if (document.hasFocus()) write(`${owner.id}/ctl`, 'leaves'); this.shows(); });
    element.addEventListener('focus', () => { this.folds(); this.shows(); });
    element.addEventListener('input', () => {
      this.fresh = true; Tag.mark(); write(`${owner.id}/tag`, element.textContent.replaceAll('\n', ' '));
      this.alone(); this.grows();
    });
    // No key deletes the text that a list hides.
    element.addEventListener('beforeinput', event => {
      const [range] = this.lists ? event.getTargetRanges() : [], node = element.firstChild, {start} = this;
      if (!range || (range.startContainer === node && range.startOffset >= start)) return;
      event.preventDefault();
      const end = range.endContainer === node ? range.endOffset : node.length;
      if (end > start) { getSelection().setBaseAndExtent(node, start, node, end); document.execCommand('delete'); }
    });
    element.addEventListener('keydown', event => {
      if (event.isComposing || event.defaultPrevented) return;
      if (event.key === 'Escape' && (this.mode === 'look' || this.lists)) { event.preventDefault(); this.does('escape', ''); return; }
      const picks = this.lists && !event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey && {ArrowUp: 'up', ArrowDown: 'down', Tab: 'write'}[event.key];
      if (picks) { event.preventDefault(); this.does('pick', picks); return; }
      if (event.key === 'Tab' && !event.metaKey && !event.ctrlKey && !event.altKey) {
        // Without a completion in progress, Shift+Tab leaves the tag, as elsewhere.
        if (event.shiftKey && !this.completes) return;
        event.preventDefault(); if (this.mode !== 'look') this.complete(event.shiftKey ? 'last' : 'next');
        return;
      }
      if ((event.key === 'ArrowUp' || event.key === 'ArrowDown') && !event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey && !this.mode) {
        const up = event.key === 'ArrowUp', {start} = this, at = getSelection();
        if (this.ends(up)) { event.preventDefault(); this.does('past', up ? 'up' : 'down'); }
        // From a lower row, Up stays in the line after the bar, so that the next Up brings back the line before.
        else if (up && start && at.isCollapsed && at.focusNode === element.firstChild && at.focusOffset > start) { event.preventDefault(); at.modify('move', 'backward', 'line'); if (at.focusOffset < start) at.collapse(element.firstChild, start); }
        return;
      }
      if (event.key === 'Escape' && this.completes) { event.preventDefault(); this.complete('back'); return; }
      if (event.key === 'Escape' && this.barred) { event.preventDefault(); this.unbar(); return; }
      if (event.key !== 'Enter') return;
      event.preventDefault();
      this.enter(undefined, true, event.shiftKey, event.altKey);
    });
    element.addEventListener('pointermove', event => { if (event.pointerType === 'mouse') button.follow(this, event); });
    element.addEventListener('pointerleave', () => { button.leave(); Tag.mark(); });
    for (const type of ['pointerenter', 'focus', 'blur']) element.addEventListener(type, () => Tag.mark());
    for (const [type, down] of [['pointerdown', true], ['pointerup', false], ['pointerleave', false]]) element.addEventListener(type, () => button.element.classList.toggle('down', down));
    // A press on a command does not move the cursor: the person goes on in the text, and the keyboard of a phone stays closed. A drag from it selects text.
    element.addEventListener('mousedown', event => {
      // Option and a click after the bar executes the whole line, or the part of it that is selected.
      if (event.altKey && event.button === 0 && this.after(event)) {
        event.preventDefault(); this.pressed = undefined; const at = getSelection(), node = element.firstChild;
        if (document.activeElement !== element || at.isCollapsed || at.anchorNode !== node) { element.focus({preventScroll: true}); at.collapse(node, node.length); }
        this.enter(undefined, true, undefined, true); return;
      }
      if (this.fresh_open && event.button === 0) { event.preventDefault(); this.pressed = undefined; element.focus({preventScroll: true}); getSelection().collapse(element.firstChild, element.firstChild?.length ?? 0); return; }
      this.pressed = !finger && event.button === 0 && !event.shiftKey && this.on(event) ? event : undefined;
      if (this.pressed || (finger && (this.under(event) || this.under(event, true)))) event.preventDefault();
    });
    element.addEventListener('pointermove', event => {
      const {pressed} = this; if (!pressed || !(event.buttons & 1) || (!pressed.drags && Math.hypot(event.clientX - pressed.clientX, event.clientY - pressed.clientY) < 4)) return;
      const place = ({clientX: x, clientY: y}) => document.caretPositionFromPoint?.(x, y) ?? caret(x, y), node = element.firstChild;
      if (!pressed.drags) { pressed.drags = place(pressed); element.setPointerCapture(event.pointerId); element.focus({preventScroll: true}); }
      const from = pressed.drags, to = place(event); if (from?.offsetNode === node && to?.offsetNode === node) getSelection().setBaseAndExtent(node, from.offset, node, to.offset);
    });
    element.addEventListener('click', event => {
      if (finger) {
        const word = this.under(event);
        if (word) this.press(word.toString()); else if (this.under(event, true)) return;
        // If text is selected in the window, the typed words are about that text, as after a selection by mouse.
        else if (owner.held?.text && !owner.held.jumped && !this.mode) owner.begin();
        return;
      }
      const {pressed} = this, word = pressed && !pressed.drags && this.on(event)?.toString(); this.pressed = undefined; if (!word) return;
      // From another window, the cursor goes to the text of this one.
      if (owner.kind === 'window' && !owner.element.contains(document.activeElement)) owner.box.focus({preventScroll: true});
      this.press(word);
    });
  }
  /** The elements of the tag for its line. */
  get elements() {
    // The line exists once its parts do. The commands stay closed while the mouse is on the right end, and during a drag.
    const {element, short} = this; queueMicrotask(() => {
      const line = element.parentElement;
      line.addEventListener('pointerover', ({target, pointerType, buttons}) => { if (pointerType !== 'touch' && !buttons) this.nears(target === element || this.short_name.contains(target) || this.short_more.contains(target)); });
      line.addEventListener('pointerleave', ({pointerType}) => { if (pointerType !== 'touch') this.nears(false); });
      // A finger opens the commands with a first tap, which does nothing else. They close at the next one outside.
      short.addEventListener('click', () => { if (finger) this.hover(true); });
      // A press with the mouse on a tag at rest is for the line: the commands that come then were not there for it.
      short.addEventListener('mousedown', event => {
        if (finger || event.button !== 0) return; event.preventDefault();
        const words = this.short_line.contains(event.target), {clientX: x, clientY: y} = event, node = element.firstChild, text = element.textContent, bar = text.indexOf('|');
        if (event.metaKey || event.ctrlKey || (event.altKey && !words)) { this.hover(true); return; }
        const at = words && (document.caretPositionFromPoint?.(x, y) ?? caret(x, y)), to = at?.offsetNode?.parentElement === this.short_line ? Math.min(Math.max(bar + at.offset, this.start ?? 0), text.length) : text.length;
        this.opened = performance.now(); element.focus({preventScroll: true}); getSelection().collapse(node, to);
        if (event.altKey && this.line) { getSelection().collapse(node, text.length); this.enter(undefined, true, undefined, true); }
      });
      addEventListener('pointerdown', ({target, pointerType}) => { if (pointerType === 'touch' && this.hovers && !line.contains(target)) this.hover(false); }, true);
      this.folds();
    });
    return [short, element, this.go];
  }
  /** Opens the commands once the mouse has rested on the name or on `…`, and closes them a moment after it left. So a mouse on its way changes nothing. */
  nears(near) {
    if (near === this.near) return; this.near = near; clearTimeout(this.waits);
    if (near !== Boolean(this.hovers)) this.waits = setTimeout(() => this.hover(near), near ? 250 : 200);
  }
  hover(hovers) { clearTimeout(this.waits); this.near = Boolean(hovers); if (hovers === Boolean(this.hovers)) return; this.hovers = hovers; if (hovers) this.opened = performance.now(); Tag.mark(); this.grows(); }
  /** Whether the commands just came under the mouse, so that a press was not for the one that is there now. */
  get fresh_open() { return !finger && performance.now() - (this.opened ?? -1000) < 250; }
  /**
   * At rest, a tag shows its name and the words after the bar. The commands between them show while the mouse is on them, or the cursor is in the tag. Then `…` stands for
   * them, in the color of a command if the text is not saved. A text without a bar is what the page itself says, such as `Locked`, and stays.
   */
  folds() {
    const {element, short, owner, hovers} = this, line = element.parentElement; if (!line) return;
    line.classList.toggle('lined', Boolean(this.line) && !this.mode); const text = element.textContent, bar = text.indexOf('|'), left = (bar < 0 ? text : text.slice(0, bar)).trim(), named = owner.kind === 'window' ? owner.name && left.startsWith(owner.name) ? owner.name : /^\S*[./+]\S*/.exec(left)?.[0] ?? '' : '', more = left.length > named.length;
    const rests = bar >= 0 && more && !hovers && !(document.activeElement === element) && !owner.drawing?.tool; if (!rests && !this.at_rest) return;
    const put = this.words.some(([from, to]) => text.slice(from, to) === 'Put' && !this.dim.some(([one]) => one === from)), its = [named, `${text.slice(bar + 1)}`];
    if (this.short_name.textContent !== its[0]) this.short_name.textContent = its[0]; this.short_more.textContent = '…'; this.short_more.classList.toggle('put', put); if (this.short_line.textContent !== `|${its[1]}`) this.short_line.textContent = `|${its[1]}`;
    this.at_rest = rests; line.classList.toggle('rests', rests);
  }
  /** Returns the ranges of the commands, according to the program, or if `dim` is true, of those that have nothing to do now. */
  commands(dim = false) {
    const node = this.element.firstChild;
    if (node?.nodeType !== Node.TEXT_NODE) return [];
    return this.words.filter(([start, end]) => end <= node.length && this.dim.some(([from]) => from === start) === dim).map(([start, end]) => {
      const range = new Range(); range.setStart(node, start); range.setEnd(node, end);
      return range;
    });
  }
  /** Returns the command under a finger, with a larger margin than for a mouse, or one that has nothing to do now if `dim` is true. */
  under({clientX: x, clientY: y}, dim) { return this.commands(dim).find(range => [...range.getClientRects()].some(({left, right, top, bottom}) => x >= left - 4 && x <= right + 4 && y >= top - 6 && y <= bottom + 6)); }
  /** Whether the mouse is after the bar, where there is a line. */
  after({clientX: x, clientY: y}) {
    const node = this.element.firstChild, {start} = this; if (!start || !this.line) return false;
    const at = document.caretPositionFromPoint?.(x, y) ?? caret(x, y); return at?.offsetNode === node ? at.offset >= start : at?.offsetNode === this.element && at.offset > 0;
  }
  /** Returns the range of the command on which the mouse is. */
  on(event) { return this.commands().find(range => over(range.getBoundingClientRect(), event)); }
  /** Returns the range of the command that contains the cursor. */
  at() {
    const {focusNode, focusOffset} = getSelection();
    return focusNode ? this.commands().find(range => range.isPointInRange(focusNode, focusOffset)) : undefined;
  }
  /** Reports Enter, or the command `key`, with everything that decides its meaning: the selection in the tag, and whether the person typed there. `back` is true for Shift, and `runs` for Option. */
  enter(key, here = true, back = undefined, runs = undefined) {
    const {owner, element, fresh} = this;
    const {mode, held, rendered} = owner, at = getSelection(), before = new Range(), part = at.rangeCount && element.contains(at.anchorNode) ? at.getRangeAt(0) : undefined;
    before.selectNodeContents(element); if (part) before.setEnd(part.startContainer, part.startOffset);
    const from = before.toString().length;
    this.does(key ? `do ${key}` : 'enter', JSON.stringify({here, tag: element.textContent.replaceAll('\n', ' '), from, to: from + (part ? part.toString().length : 0), fresh, back, runs: runs || undefined, lines: key && rendered && held?.text ? selection(owner) : undefined}));
    // The program empties the bar when the line runs. The page does it at once, so that the next words do not join the line.
    if (fresh && !key && !mode && part && (part.collapsed || part.toString().trim() === this.line) && this.start && from >= this.start) { this.set(element.textContent.slice(0, this.start)); this.fresh = false; }
  }
  /** The place of the first letter after the bar and its space, or 0 without a bar. */
  get start() { return /^[^|]*\| ?/.exec(this.element.textContent)?.[0].length ?? 0; }
  /** Whether the cursor is after the bar, in the first visual row of the line (`up`) or in the last one. */
  ends(up) {
    const node = this.element.firstChild, {start} = this, {focusNode, focusOffset} = getSelection(), at = Math.max(focusOffset, start);
    if (!start || focusNode !== node || focusOffset < start - 1) return false;
    const range = new Range(); range.setStart(node, up ? start : at); range.setEnd(node, up ? at : node.length);
    return new Set([...range.getClientRects()].map(({top}) => Math.round(top))).size < 2;
  }
  /** Whether the line after the bar has a list of the program. The list itself can come a little later. */
  get lists() { return this.mode === 'list'; }
  /**
   * While `Go` or `Do` is in the line, only the line is visible, in the place of the whole tag. The text before it stays in the tag, at the left of the
   * edge, as its words are the name and the commands of the window.
   */
  alone() {
    const {element} = this, {style, parentElement: line} = element, alone = this.lists && document.activeElement === element;
    // A tag of two rows keeps its height, so that nothing below it moves.
    if (line) line.style.minHeight = alone && this.room ? `${this.room}px` : '';
    element.classList.toggle('alone', alone); style.textIndent = '';
    if (!alone) return;
    const range = new Range(), node = element.firstChild; range.setStart(node, 0); range.setEnd(node, this.start);
    // In one row, whatever its length.
    style.whiteSpace = 'pre'; const {width} = range.getBoundingClientRect(); style.whiteSpace = ''; style.textIndent = `${-width}px`;
  }
  /** Keeps the cursor in the visible text. */
  stay() {
    if (!this.lists) return;
    const node = this.element.firstChild, {start} = this, {anchorNode, anchorOffset, focusNode, focusOffset} = getSelection(), at = (one, offset) => one === node ? Math.max(offset, start) : offset ? node.length : start;
    const from = at(anchorNode, anchorOffset), to = at(focusNode, focusOffset);
    if (anchorNode !== node || focusNode !== node || from !== anchorOffset || to !== focusOffset) getSelection().setBaseAndExtent(node, from, node, to);
  }
  /** Shows the list of the program in the place of the tag, while the cursor is in the tag. */
  shows() {
    this.alone();
    const {element, choices, chosen} = this, here = this.lists && choices.length > 0 && document.activeElement === element;
    if (!here) { this.list?.remove(); this.list = undefined; return; }
    if (!this.list) {
      this.list = Object.assign(made('choices'), {popover: 'manual', role: 'listbox'});
      // A press on a line leaves the cursor in the tag.
      this.list.addEventListener('mousedown', event => event.preventDefault());
      this.list.addEventListener('click', event => { const n = [...this.list.children].indexOf(event.target.closest('.found')); if (n < 0) return; this.does('pick', String(n + 1)); });
      element.after(this.list); this.list.showPopover();
    }
    this.list.replaceChildren(...choices.map(({text, note, here}, n) => {
      const one = made('found', Object.assign(made('text'), {textContent: text}), Object.assign(made('note'), {textContent: note ?? ''}));
      one.role = 'option'; one.ariaSelected = String(n + 1 === chosen); one.classList.toggle('here', Boolean(here)); return one;
    }));
    const range = new Range(), node = element.firstChild; range.setStart(node, Math.min(this.start, node.length)); range.collapse(true);
    const {left} = range.getBoundingClientRect(), {top, bottom} = element.getBoundingClientRect(), {offsetWidth: width, offsetHeight: height} = this.list;
    this.list.style.left = `${Math.max(4, Math.min(left - 9, innerWidth - width - 4))}px`;
    this.list.style.top = `${bottom + height > innerHeight ? Math.max(4, top - height) : bottom}px`;
  }
  /** Whether the person is in the line of this tag. */
  get inside() { return this.element.parentElement.contains(document.activeElement); }
  /**
   * Gives a tag that has another height its place. While the person is in the tag, more rows lie over the text below it, and nothing else moves. Later,
   * or with another width, the tag takes the space of all its rows. A tag at the bottom (`--tag-side`) always does: it moves no text above it.
   */
  grows() {
    const {element, room, inside} = this, line = element.parentElement, {offsetHeight: tall, offsetWidth: wide} = line, turned = wide !== this.wide;
    if (!tall || (!turned && tall === room + this.covers)) { this.rests(); return; }
    this.wide = wide;
    const covers = room && !turned && tall > room && (inside || this.hovers) && !+getComputedStyle(line).getPropertyValue('--tag-side') && line.getBoundingClientRect().top + tall <= columns.element.getBoundingClientRect().bottom;
    this.takes(covers ? room : tall, tall, !turned && (inside || this.covers > 0));
  }
  /** Takes `room` of the height `tall` of the tag, and lets the rest lie over the text. If `keeps` is true, the text of the window stays where it is, as far as it can. */
  takes(room, tall, keeps) {
    const {owner, element, room: was = room} = this, line = element.parentElement, box = owner instanceof Window ? owner.box : undefined;
    this.room = room; this.covers = tall - room; line.style.setProperty('--over', `${this.covers}px`);
    const place = box ? owner.element : line; place.classList.toggle('covers', this.covers > 0);
    if (!box) return;
    this.rests();
    if (room === was) return;
    // The browser can have limited the scroll to the new height already.
    const limited = box.scrollTop + box.clientHeight >= box.scrollHeight - 1, top = limited ? Math.max(box.last ?? 0, box.scrollTop) : box.scrollTop;
    owner.fit();
    if (keeps && top && !+getComputedStyle(line).getPropertyValue('--tag-side')) { box.scrollTop = top + room - was; box.last = box.scrollTop; }
  }
  /** Limits the text to its window, which does not clip its tag during a cover. */
  rests() {
    const {owner, covers, room} = this;
    if (covers && owner instanceof Window) owner.element.style.setProperty('--rest', `${Math.max(owner.element.clientHeight - room, 0)}px`);
  }
  /** Ends the cover, when the person has left the tag or wants to see the text below it. */
  settles() { if (this.covers && !this.hovers) { const {offsetHeight: tall} = this.element.parentElement; this.takes(tall, tall, true); room(); } }
  /** Whether the right end of the tag lists the matches of a completion. */
  get completes() { return Boolean(this.owner.status?.querySelector('a[href^="!Complete"]')); }
  /** Asks the program to complete the word at the cursor: the `next` or the `last` match, `back` to the typed word, or `end`. */
  complete(how) {
    const {owner, element} = this;
    // As with typing, the completion replaces selected text, such as the line after Cmd+K.
    if ((how === 'next' || how === 'last') && !getSelection().isCollapsed) document.execCommand('delete');
    const {anchorNode, anchorOffset} = getSelection();
    if (how === 'next' || how === 'last') this.fresh = true;
    this.does('complete', JSON.stringify({at: anchorNode === element.firstChild ? anchorOffset : element.textContent.length, how, tag: element.textContent.replaceAll('\n', ' ')}));
  }
  /** Runs a typed line. */
  run(line) { this.does('run', line); }
  /** Runs a command of the tag, a button of the body, or the line of a shortcut. The program answers with `does` if the command is one of `act`. */
  press(what) {
    const {owner} = this;
    if (theirs.has(what)) this.does('press', what); else if (what === 'Back' && owner.kind === 'page') write('page/ctl', 'back'); else if (what === 'Draw' && owner.kind === 'page') sketch(); else if (what === 'Comment' && owner.kind === 'window') this.enter(what); else this.does('press', what);
  }
  /**
   * Does the commands that need the page: the selection, the cursor or the search. A shortcut, a typed line and a press all come here. `here` is true if
   * the command is for the text of the tag. Returns undefined if the program must do it: the page does not know it, it is for the last active window, or
   * the person has an own version. `asked` is true if the program asks for it.
   */
  act(what, here = false, asked = false) {
    const {owner} = this, look = /^Look(?:\s+(.*))?$/.exec(what);
    if (!asked && theirs.has(what)) return undefined;
    if (what === 'Back') { write('page/ctl', 'back'); return true; }
    if (what === 'Bar') { if (here && this.barred) this.unbar(); else this.bar(); return true; }
    // The program shows the list when it gets the tag.
    if (what === 'Go' || what === 'Do') {
      const tag = owner.kind === 'window' ? this : page.tag; if (tag === this && owner.kind === 'window') this.does('lists', '');
      tag.mode = 'list'; tag.put(`${what} `); tag.fresh = tag.barred = true; return true;
    }
    if (owner.kind !== 'window') return undefined;
    if (look) owner.seek(look[1]);
    else if (what === 'Next' || what === 'Previous') this.does(what.toLowerCase(), '');
    else if (what === 'All') owner.all();
    else if (what === 'More' || what === 'Less') owner.grow(what === 'More');
    else if (what === 'Run' || what === 'Now' || what === 'Comment') { owner.placed = true; this.enter(what, here); }
    else return undefined;
    return true;
  }
  /** Runs the line of a shortcut. `here` is true if the cursor is in the tag. Returns false if the browser must handle the keys itself. */
  key(what, here) {
    const {owner} = this;
    // If the cursor is in the tag, these shortcuts apply to the text of the tag, unless the tag waits for the words of a comment.
    if (here && what === 'All' && !(owner.asking && !this.line)) return this.all();
    if (here && (what === 'Undo' || what === 'Redo')) return false;
    const did = this.act(what, here);
    if (did === undefined) this.press(what);
    return did;
  }
  /** Moves the cursor to the line after the bar, and selects it, so that the next words replace it. */
  bar() {
    const {element} = this, text = element.textContent, at = text.indexOf('|') + 1;
    if (!at) this.put(''); else { const start = text[at] === ' ' ? at + 1 : at; element.focus(); getSelection().setBaseAndExtent(element.firstChild, start, element.firstChild, text.length); }
    this.barred = true;
  }
  /** Moves the cursor from the bar back into the text of the window. */
  unbar() { this.barred = false; const {box} = this.owner.box ? this.owner : current ?? {}; box ? box.focus({preventScroll: true}) : this.element.blur(); }
  /** Writes a line of `ctl`, after the selection that it can apply to. */
  does(how, words) { const {owner} = this; write(`${owner.id}/ctl`, `${owner.kind === 'window' ? `held ${JSON.stringify(owner.dot)}\n` : ''}${how} ${words.replaceAll('\n', ' ')}`); }
  /**
   * Moves the cursor to the start of its visual row, but not to the left of the bar. The next press moves it to the bar, and the one after that to
   * the start of the tag.
   */
  begin() {
    const node = this.element.firstChild, bar = /^[^|]*\| ?/.exec(this.element.textContent)?.[0].length ?? 0, at = getSelection();
    if (at.focusNode !== node) return;
    const was = at.focusOffset; at.modify('move', 'backward', 'lineboundary');
    const row = at.focusNode === node ? at.focusOffset : 0;
    if (was > bar && row < bar) at.collapse(node, bar);
    else if (row === was) at.collapse(node, was > bar ? bar : 0);
  }
  /** Selects the side of the bar that contains the cursor. If that side is already selected, selects the whole tag. */
  all() {
    const {element} = this, text = element.textContent, bar = text.indexOf('|'), at = getSelection(), node = element.firstChild;
    if (!node) return;
    const whole = new Range(); whole.selectNodeContents(element);
    const now = at.getRangeAt(0), before = whole.cloneRange(); before.setEnd(now.startContainer, now.startOffset);
    const from = before.toString().length, to = from + now.toString().length, left = to <= bar, right = from > bar;
    const [start, end] = left ? [0, text.slice(0, bar).trimEnd().length] : right ? [bar + 1 + text.slice(bar + 1).search(/\S|$/), text.length] : [0, text.length];
    if (from <= start && to >= end) at.setBaseAndExtent(node, 0, node, text.length); else at.setBaseAndExtent(node, start, node, end);
  }
  /** Returns the text after the bar. */
  get line() { return this.element.textContent.split('|').slice(1).join('|').trim(); }
  /** Sets the text after the bar to `line`. If `cursor` is true, moves the cursor to its end. */
  put(line, cursor = true) {
    const {element} = this;
    element.textContent = `${element.textContent.split('|')[0].trimEnd()} | ${line}`;
    if (cursor) { element.focus(); getSelection().collapse(element.firstChild, element.firstChild.data.length); }
    element.dispatchEvent(new Event('input')); this.fresh = false;
  }
  set(text) {
    const {element} = this, old = element.textContent, at = getSelection();
    if (old === text) return;
    // The selection can still be in a tag that has lost the cursor. To move it would bring the cursor back.
    const inside = document.activeElement === element && element.contains(at.focusNode) && at.focusNode.nodeType === Node.TEXT_NODE ? at.focusOffset : -1;
    element.textContent = text;
    if (inside >= 0) {
      let same = 0;
      while (same < inside && old[same] === text[same]) same++;
      // Keep the cursor beside the same words.
      at.collapse(element.firstChild ?? element, Math.max(0, Math.min(text.length, same === inside ? inside : inside + text.length - old.length)));
    }
    Tag.mark(); this.alone();
  }
  gone() { Tag.all.delete(this); if (button.tag === this) button.leave(); Tag.mark(); }
}
/** Follows the height of each line with a tag, and the tag of each. */
const lines_of = new WeakMap(), lines = new ResizeObserver(all => {
  // The program needs the new height of a tag for a window of a fixed height.
  for (const {target} of all) { const tag = lines_of.get(target), was = tag.room; tag.grows(); tag.owner.windows?.draw(); if (tag.room !== was) room(); }
});
// The person leaves a tag that covers text. A switch to another app does not count. During a press, the text does not move under the mouse.
{
  let held = false; const settle = () => { if (!held && document.hasFocus()) for (const tag of Tag.all) if (tag.covers && !tag.inside) tag.settles(); };
  document.addEventListener('pointerdown', () => { held = true; }, true);
  for (const type of ['pointerup', 'pointercancel', 'dragend']) document.addEventListener(type, () => { held = false; setTimeout(settle); }, true);
  addEventListener('blur', () => { held = false; });
  for (const type of ['focusin', 'focusout']) document.addEventListener(type, () => setTimeout(settle));
}
document.addEventListener('selectionchange', () => { const {activeElement: element} = document; if (element?.classList.contains('tag')) for (const tag of Tag.all) if (tag.element === element) tag.stay(); });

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
  get whole() { return small.matches || document.documentElement.classList.contains('map'); }
  /** Returns the place of the view that has the window `one`. The view moves as little as possible. */
  to(one) { const {at, fits} = this, n = this.all.indexOf(one); return n < at ? n : Math.max(at, n - fits + 1); }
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
  /** Sets each size to the current size in pixels. The sizes of the windows out of view keep their relation to the others. */
  measure() {
    const {seen, all} = this, sum = parts => parts.reduce((sum, one) => sum + one.size, 0), was = sum(seen);
    for (const part of this.across ? all : seen) { const box = part.element.getBoundingClientRect(); part.size = this.across ? box.width : box.height; }
    if (!this.across && was) for (const part of all) if (!seen.includes(part)) part.size *= sum(seen) / was;
  }
  /** Removes `part`. The part before it gets the space, or the part after it if it was the first. A drag can put it back here (`put`). */
  remove(part) {
    const {seen} = this, at = seen.indexOf(part), left = seen.filter(one => one !== part), next = left[Math.max(at - 1, 0)];
    if (part === this.first) this.first = left[0];
    this.all = this.all.filter(one => one !== part); this.left = left;
    if (next) next.size += part.size;
  }
  /** Inserts `part` at `place`, in screen pixels. It takes the rest of the part at that place. */
  put(part, place) {
    const {start, room} = this.box, {least} = this, seen = this.left ?? this.seen, total = seen.reduce((sum, one) => sum + one.size, 0), add = at => { this.all.splice(at, 0, part); this.left = undefined; this.first = this.all[this.to(part)]; };
    if (total === 0) { part.size = room; add(this.all.length); return; }
    let from = start;
    if (place < start + least / 2) {
      const first = seen[0], most = first.size - least;
      part.size = Math.max(Math.min(part.size, most), least); first.size = Math.max(first.size - part.size, least); add(this.all.indexOf(first));
      return;
    }
    const over = seen.find((one, n) => { if (place < from + one.size || n === seen.length - 1) return true; from += one.size; return false; }), whole = over.size;
    over.size = Math.max(Math.min(place - from, whole - least), least); part.size = Math.max(whole - over.size, least);
    add(this.all.indexOf(over) + 1);
  }
  /**
   * Returns a way of the windows from their present sizes to those with which `part` has two thirds of the space. The page goes only a part of it, while
   * a scroll meets resistance, and then the program says the new sizes (`next`).
   */
  toward(part) {
    this.measure();
    const {all, seen} = this, at = this.to(part), next = all.slice(at, at + this.fits), {room} = this.box, most = Math.min(room * 2 / 3, parseFloat(part.element.style.maxHeight) || Infinity);
    const total = next.reduce((sum, one) => sum + (one === part ? 0 : one.size), 0) || 1, now = seen.includes(part) ? part.size : 0, goal = Math.max(now, most);
    return {seen, next, from: all.map(one => seen.includes(one) ? one.size : 0), to: all.map(one => one === part ? goal : next.includes(one) ? one.size * (room - goal) / total : 0), was: all.map(({size}) => size)};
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
function framed(bar, first, last) { if (first && last) { bar.style.setProperty('--from', `${first.offsetLeft}px`); bar.style.setProperty('--wide', `${last.offsetLeft + last.offsetWidth - first.offsetLeft}px`); } }
/** Ends the sizes that `size` gave: the person has set other ones. */
function loose(parts) { if (!parts.across) for (const one of parts.all) if (one.how) { one.how = undefined; one.fit(); } }
/** Returns the column with the windows `parts`. */
const column_of = parts => columns.all.find(({windows}) => windows === parts);
/** The drag of a window or a column that goes on now, so that a layout of the program can come during it (`lay`). */
let dragged;
/** What the handle of a window or a column does. */
const HANDLE = 'Drag to move, click to change the size';
/** Returns the box that drags `part`. `into(event)` returns the Parts under the pointer. */
function handle(part, into) {
  const box = document.createElement('button'), press = () => write(`${part.id}/ctl`, 'size'); box.className = 'handle'; box.ariaLabel = HANDLE;
  box.addEventListener('pointerdown', down => {
    if (down.button !== 0) return;
    down.preventDefault();
    const drag = new AbortController(), {signal} = drag, before = new Map();
    let moved = false, {first} = view, onto, to = part.within;
    const hold = parts => { if (!before.has(parts)) { view.climb?.end?.(); parts.measure(); before.set(parts, {was: parts.all.map(one => [one, one.size, one.how]), from: parts.first}); } };
    hold(part.within);
    // Restore the original layout before each move, so that the path of the pointer has no effect on the result.
    const back = () => { for (const [parts, {was, from}] of before) { parts.all = was.map(([one, size, how]) => { one.size = size; if (one.how !== how) { one.how = how; one.fit?.(); } return one; }); parts.first = from; parts.left = undefined; } view.first = first; };
    // While the pointer rests at a side of the page, the next column comes from there.
    let last, side = 0, since = 0; const onward = setInterval(() => {
      if (!moved || small.matches || !view.more) return;
      const {left, right} = columns.element.getBoundingClientRect(), by = last.clientX > right - 30 ? 1 : last.clientX < left + 30 ? -1 : 0;
      if (by !== side) { side = by; since = performance.now(); }
      if (!by || performance.now() - since < 600) return;
      since = performance.now(); write('page/ctl', `turn ${by}`);
    }, 50);
    // After a layout of the program, the drag goes on from there.
    dragged = {back, again() { before.clear(); if (parts.get(part.id) !== part) { end(); return; } hold(part.within); ({first} = view); if (moved) move(last); }};
    const end = () => { dragged = undefined; clearInterval(onward); onto?.classList.remove('onto'); drag.abort(); document.documentElement.classList.remove('dragging'); box.classList.remove('held'); };
    const move = event => {
      last = event;
      if (!moved && Math.hypot(event.clientX - down.clientX, event.clientY - down.clientY) < 4) return;
      moved = true; document.documentElement.classList.add('dragging'); box.classList.add('held'); view.frame();
      // On the number of a column, the window waits for the release of the button.
      onto?.classList.remove('onto'); onto = part.kind === 'window' ? document.elementFromPoint(event.clientX, event.clientY)?.closest('.numbers > button') : undefined; onto?.classList.add('onto');
      if (onto) { back(); for (const parts of before.keys()) parts.lay(); return; }
      to = into(event) ?? part.within;
      hold(to); back(); for (const parts of before.keys()) loose(parts);
      const from = [...before].find(([, {was}]) => was.some(([one]) => one === part))[0];
      if (to.across) view.put(part, event.clientX);
      else if (from.all.length > 1 || from !== to) { from.remove(part); to.put(part, event.clientY); }
      for (const parts of before.keys()) parts.lay();
    };
    addEventListener('pointermove', move, {signal});
    addEventListener('pointerup', () => { end(); if (onto) write(`${part.id}/ctl`, `move ${columns.all[onto.dataset.n - 1]?.id ?? onto.dataset.n}`); else if (!moved) press(); else if (to.across) write(`${part.id}/ctl`, `move ${columns.all.indexOf(part) + 1}`); else write(`${part.id}/ctl`, `drop ${column_of(to).id} ${Math.round(last.clientY - to.box.start)}`); }, {signal});
    addEventListener('pointercancel', () => { end(); back(); for (const parts of before.keys()) parts.lay(); }, {signal});
  });
  box.addEventListener('keydown', event => { if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); press(); } });
  return box;
}

/** Returns the line between `part` and the previous part. A drag of this line divides their space. */
function edge(part) {
  const line = made('edge');
  line.addEventListener('pointerdown', down => {
    view.climb?.end?.();
    const {within} = part, {across, seen, least} = within, before = seen[seen.indexOf(part) - 1];
    if (down.button !== 0 || !before) return;
    down.preventDefault(); line.setPointerCapture(down.pointerId); within.measure();
    const drag = new AbortController(), {signal} = drag, was = before.size, both = was + part.size, wide = seen.map(({size}) => size), n = seen.indexOf(part), at = event => across ? event.clientX : event.clientY;
    line.classList.add('held'); before.sized = part.sized = true; loose(within);
    for (const one of [before, part]) one.element.style.maxHeight = '';
    line.addEventListener('pointermove', event => { before.size = Math.max(least, Math.min(both - least, was + at(event) - at(down))); part.size = both - before.size; if (across) { wide[n - 1] = before.size; wide[n] = part.size; const all = sum(wide, 0, wide.length); view.places = wide.map(one => one / all); } within.lay(); }, {signal});
    for (const type of ['pointerup', 'pointercancel']) line.addEventListener(type, () => { drag.abort(); line.classList.remove('held'); write(`${part.id}/ctl`, `divide ${before.size}`); }, {signal});
  });
  return line;
}

const columns = new Parts(true);
/** All parts of the page, by id. */
const parts = new Map();
/** Returns the remainder of `n / of`, which is never negative. */
const mod = (n, of) => (n % of + of) % of;
// The minimum width of a column, which the theme gives, is read in pixels.
CSS.registerProperty?.({name: '--column-width', syntax: '<length>', inherits: true, initialValue: '320px'});

/** Whether the person wants less motion. */
const still = matchMedia('(prefers-reduced-motion: reduce)');
/** A scroll moves the view after this many pixels. Before that, the page follows by this share of the way. The rest of the move takes QUICK milliseconds. */
const ENOUGH = 80, RESIST = .35, QUICK = 140;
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
const view = {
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
    const {at} = this, wide = this.widths(), map = document.documentElement.classList.contains('map');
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
  /** Returns the window of `column` where the person was last. A scroll shows it before the program does. */
  last({windows: {all}, was}) { return all.includes(was) ? was : all[0]; },
  /** After a scroll by the person, the column at the left side of the page is the first one. */
  settle() {
    const {all} = columns, wide = this.widths(), strip = columns.element;
    if (document.documentElement.classList.contains('map') || !all.length || !this.more || (this.pull && !this.pull.done)) return;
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
    if (!this.climb || this.climb.done || this.climb.all !== all || (!touch && now - this.climb.at > 120)) { this.climb?.end?.(); this.climb = {all, touch, off: 0, most: 0}; }
    const its = this.climb; its.at = now; its.last = y; its.most = Math.max(its.most, Math.abs(y)); its.off = Math.max(-ENOUGH, Math.min(touch ? y : its.off + y, ENOUGH)); its.way = Math.sign(its.off);
    clearTimeout(its.timer);
    // The first scroll over a column that is not active goes to the window where the person was last.
    const {rises} = this, active = rises?.windows === windows && rises.from === current && all.includes(rises.its.one) ? rises.its.one : current, here = active?.within === windows, last = here ? active : small.matches ? shown() : this.last(column), one = here || small.matches ? all[all.indexOf(last) + its.way] : last;
    if (one !== its.one) { its.end?.(); its.done = false; its.one = one; its.sizes = one && !small.matches ? windows.toward(one) : undefined; its.part = 0; }
    if (!one) return false;
    if (Math.abs(its.off) < ENOUGH) {
      if (its.sizes && !still.matches) { its.part = Math.abs(its.off) / ENOUGH * RESIST; windows.blend(its.sizes, its.part); }
      if (!touch) its.timer = setTimeout(() => this.falls(column), 120);
      // Something else that changes the windows ends the scroll at once.
      its.end = () => { clearTimeout(its.timer); its.end = undefined; its.done = true; if (its.part && windows.all === all) windows.blend(its.sizes, its.part = 0); };
      return false;
    }
    its.done = its.turned = true; its.end = undefined;
    if (small.matches) { sees(one, 'smooth'); one.box.focus({preventScroll: true}); one.choose(); write(`${one.id}/where`, JSON.stringify(one.where())); return true; }
    this.rises = {its, windows, from: current}; write(`${column.id}/ctl`, its.way > 0 ? 'next' : 'previous');
    return true;
  },
  /** Ends a scroll in `column` that did not go far enough: the windows go back to their sizes. */
  falls({windows}) { const its = this.climb; if (!its || its.done || its.all !== windows.all) return; its.done = true; if (its.sizes) this.glide(its, windows, 0); },
  /** Moves the sizes of a scroll to `part` of the way. If another scroll or change comes before the end, it calls `its.end`. */
  glide(its, windows, part) {
    const {sizes, part: from} = its, {all} = windows, began = performance.now(); let over = false;
    its.end = () => { if (over) return; over = true; its.end = undefined; if (windows.all === all) { windows.blend(sizes, part); room(); } };
    const step = time => {
      if (over) return;
      const done = Math.min(1, Math.max(0, time - began) / QUICK);
      if (done === 1 || windows.all !== all) { its.end(); return; }
      windows.blend(sizes, from + (part - from) * (1 - (1 - done) ** 3)); requestAnimationFrame(step);
    };
    if (still.matches) its.end(); else requestAnimationFrame(step);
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
    const strip = columns.element, from = strip.scrollLeft, to = this.start, began = performance.now();
    if (Math.abs(to - from) < 1 || still.matches) return this.rest();
    const goal = this.goal = {to, until: began + 1000}; strip.style.scrollSnapType = 'none'; settles();
    // After a swipe with a finger, only a scroll of the browser itself ends the one that still goes on.
    if (finger) { strip.scrollTo({left: to, behavior: 'smooth'}); return; }
    const step = now => {
      if (this.goal !== goal) return;
      const part = Math.min(1, Math.max(0, now - began) / QUICK);
      if (part === 1) return this.rest();
      strip.scrollLeft = from + (to - from) * (1 - (1 - part) ** 3); requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  },
  /** Moves the column `part` to the place at `x`. The other columns in view make room, and every place keeps its width. */
  put(part, x) {
    const {all} = columns, wide = this.widths(), others = all.filter(one => one !== part), {at} = this;
    let n = 0, side = columns.element.getBoundingClientRect().left;
    while (n < wide.length - 1 && x >= side + wide[n]) side += wide[n++];
    others.splice(at + n, 0, part); columns.all = others; this.first = others[at];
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

/** Returns the width of the page, the minimum width of a column, and whether the page shows only one. The program answers with the columns that fit. */
const space = () => ({width: columns.element.clientWidth, least: columns.least, single: small.matches});
/**
 * Reports the available space, which windows/main.tl uses to place a new window: the height of each column, and the height of the tag and the full
 * text of each window.
 */
let telling;
function room() {
  clearTimeout(telling);
  telling = setTimeout(() => {
    for (const part of parts.values()) if (part.kind === 'window') part.fit();
    const all = [...parts.values()].map(part => part.kind === 'column' ? {id: part.id, height: part.windows.element.clientHeight} : {id: part.id, tag: part.tag.room ?? part.element.firstChild.offsetHeight, text: part.height, ...part.within && !view.climb?.end && !part.within.whole && part.within.seen.includes(part) ? {high: part.element.getBoundingClientRect().height} : {}, ...parseFloat(part.element.style.maxHeight) ? {most: parseFloat(part.element.style.maxHeight)} : {}});
    write('page/room', JSON.stringify({...space(), zone: Intl.DateTimeFormat().resolvedOptions().timeZone, parts: all}));
  }, 60);
}
new ResizeObserver(() => { view.lay(); write('page/room', JSON.stringify(space())); room(); }).observe(columns.element);
/** Returns the right end of the tag of `owner`. */
function status(owner) {
  const element = made('status');
  element.addEventListener('click', event => Window.prototype.follow.call(owner, event));
  // A press on a match leaves the cursor in the tag.
  element.addEventListener('mousedown', event => { if (event.target.closest('a[href^="!Complete"]')) event.preventDefault(); });
  return element;
}
class Column {
  kind = 'column';
  constructor(id) {
    this.id = id; this.tag = new Tag(this); this.windows = new Parts(false); this.status = status(this);
    this.box = handle(this, () => columns);
    this.element = made('column', made('line', this.box, ...this.tag.elements, this.status, this.windows.letters), this.windows.element, edge(this));
    lines_of.set(this.element.firstChild, this.tag); lines.observe(this.element.firstChild);
  }
}

/** Returns whether `event` is on the sign after the words of the rendered `heading`. */
function signed(heading, {clientX: x, clientY: y}) {
  const words = new Range(); words.selectNodeContents(heading);
  const last = [...words.getClientRects()].at(-1);
  if (!last) return false;
  const {left, bottom} = heading.getBoundingClientRect();
  // If the words fill the line, the sign is on the next one.
  return (x > last.right && x < last.right + last.height * 1.8 && y > last.top - 6 && y < last.bottom + 6) || (y > last.bottom && y < bottom && x > left && x < left + last.height * 1.8);
}
/** Returns the box of the letter `at` in the text `node`. */
function spot(node, at) { const range = new Range(); range.setStart(node, at); range.setEnd(node, Math.min(at + 1, node.length)); return range.getBoundingClientRect(); }
/** Returns the number of the last one of `all` whose `key` is not more than `value`, or -1. The values rise. */
function last_of(all, key, value) { let low = 0, high = all.length; while (low < high) { const middle = (low + high) >> 1; if (all[middle][key] <= value) low = middle + 1; else high = middle; } return low - 1; }
/**
 * The places of the shown words in their source, so that an address has the same meaning in a rendered and a plain window. The program sends them
 * (`Host.Places` in home/lib/host.tl).
 */
class Places {
  /** The text of all blocks with a line break after each, its nodes, and the runs of it that are from the source. `whole` is the length in the source of a run that stands for it as a whole, such as an image, or 0. Everything rises. */
  shown = ''; nodes = []; runs = [];
  /** `blocks` are those of the program with their elements, `ahead` is the length of the source before them. */
  constructor(blocks, ahead, source) {
    this.of = source;
    for (const block of blocks) {
      const {text, nodes, runs} = block.read ??= Places.read(block), at = this.shown.length;
      for (const one of nodes) this.nodes.push({node: one.node, at: at + one.at});
      for (const one of runs) this.runs.push({at: at + one.at, of: ahead + one.of, long: one.long, whole: one.whole});
      this.shown += `${text}\n`; ahead += block.size;
    }
  }
  /** Reads a block: its text, which has one letter for each image, its nodes and its runs. */
  static read({element, places}) {
    const nodes = [], runs = [], walk = document.createTreeWalker(element, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT, one => one.nodeType === Node.TEXT_NODE || one.localName === 'img' ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP);
    let text = '', at = 0, of = 0;
    for (let node; (node = walk.nextNode());) { nodes.push({node, at: text.length}); text += node.data ?? '\ufffc'; }
    for (let n = 0; n < places.length; n += 4) { at += places[n]; of += places[n + 1]; const long = places[n + 2], whole = places[n + 3]; runs.push({at, of, long, whole}); at += long; of += whole || long; }
    return {text, nodes, runs};
  }
  /** The images of files, with their part of the source. */
  get images() { return this.runs.filter(one => one.whole).flatMap(({at, of, whole}) => { const {node} = this.nodes[last_of(this.nodes, 'at', at)]; return node.localName === 'img' ? [{img: node, from: of, to: of + whole}] : []; }); }
  /** Returns the position in `shown` for the position `offset` in `node`. */
  at(node, offset) {
    const its = this.nodes.find(one => one.node === node); if (its) return its.at + offset;
    const range = new Range(); range.setStart(node, offset);
    return this.nodes.find(one => range.comparePoint(one.node, 0) >= 0)?.at ?? this.shown.length;
  }
  /** Returns the position in the source for the position `offset` in `node`. */
  from(node, offset) {
    const {runs} = this, at = this.at(node, offset), n = last_of(runs, 'at', at), run = runs[n], next = runs[n + 1], end = run && run.at + run.long;
    if (run && at < end) return run.of + (run.whole ? 0 : at - run.at);
    // Behind the last word of a text, the end of that word is meant, and not the next block.
    const text = node.nodeType === Node.TEXT_NODE ? at - offset : at;
    if (!next || (run && end > text && next.at >= text + (node.length ?? 0))) return run ? run.of + (run.whole || run.long) : 0;
    return next.of;
  }
  /** Returns the part of the source that `range` shows, as `{start, end}`. */
  source(range) {
    const {runs} = this, from = this.at(range.startContainer, range.startOffset), to = this.at(range.endContainer, range.endOffset);
    let n = Math.max(last_of(runs, 'at', from), 0); if (runs[n] && runs[n].at + runs[n].long <= from) n++;
    const first = runs[n], last = runs[last_of(runs, 'at', to - 1)];
    if (!first || !last || first.at >= to) return {};
    return {start: first.of + (first.whole ? 0 : Math.max(from - first.at, 0)), end: last.of + (last.whole || Math.min(to - last.at, last.long))};
  }
  /** Returns the range of the nodes for the part of `shown` from `from` to `to`. */
  range(from, to) {
    const {nodes} = this, first = nodes[last_of(nodes, 'at', from)], last = nodes[last_of(nodes, 'at', to - 1)], range = new Range();
    if (first.node.data === undefined) range.setStartBefore(first.node); else range.setStart(first.node, from - first.at);
    if (last.node.data === undefined) range.setEndAfter(last.node); else range.setEnd(last.node, to - last.at);
    return range;
  }
  /** Returns the range that shows the source from `start` to `end`, or undefined if nothing of it is shown. */
  shows(start, end) {
    const {runs} = this; let n = Math.max(last_of(runs, 'of', start), 0); if (runs[n] && runs[n].of + (runs[n].whole || runs[n].long) <= start) n++;
    const first = runs[n], last = runs[last_of(runs, 'of', end - 1)];
    if (!first || !last || first.of >= end) return undefined;
    return this.range(first.at + (first.whole ? 0 : Math.max(start - first.of, 0)), last.at + (last.whole ? last.long : Math.min(end - last.of, last.long)));
  }
  /** Returns the visible range of each part of the source, with the part in `part`. */
  each(parts) { return parts.flatMap(part => { const range = this.shows(part.start, part.end); return range ? [Object.assign(range, {part})] : []; }); }
  /** Returns the box of the letter at the position `at` of the source, or of the next one that is visible. */
  box(at) {
    for (const {at: here, of, long, whole} of this.runs) {
      const from = whole && at < of + whole ? 0 : Math.max(at - of, 0), more = from < long ? this.shown.slice(here + from, here + long).search(/\S/) : -1; if (more < 0) continue;
      const {startContainer: node, startOffset} = this.range(here + from + more, here + from + more + 1), its = spot(node, startOffset); if (its.height) return its;
    }
    return undefined;
  }
}

// The active window. The number of the last write that named it.
let current, chose = 0;
// Each jump is an entry in the browser history, so Back and Forward of the browser follow the jumps. The program stores the position of each entry.
const step = () => history.state?.step ?? 0;
/** The entry where the page is, and the number of steps that it makes itself because the program has gone back. */
let entry = step(), follows = 0;
/** Jumps to the window `to`, which `go` shows. */
function jump(to, go) {
  const from = parts.has(current?.id) ? current.where() : undefined;
  sees(to, 'smooth'); go(); to.box.focus({preventScroll: true}); to.choose();
  if (!from) return;
  history.pushState({step: entry = step() + 1}, '');
  write('page/ctl', `jumped ${JSON.stringify({from, to: to.where()})}`);
}
addEventListener('popstate', () => { const by = step() - entry; entry += by; if (follows) follows--; else if (by) write('page/ctl', `go ${by}`); });

/** Takes the mark of `cells` off, without a trace, because `draw` compares elements. */
function unpick(one) { one.classList.remove('picked'); if (!one.className) one.removeAttribute('class'); }
/** Marks the cells of tables and the code in paragraphs that `ranges` hold whole. The style fills them, so that a selection over them has no gaps. */
function cells(ranges) {
  const now = new Set();
  for (const range of ranges) {
    const over = range.commonAncestorContainer; if (over.nodeType !== 1) continue;
    for (const cell of (over.closest('table') ?? over).querySelectorAll('th, td, :not(pre) > code')) {
      if (!range.intersectsNode(cell) || cell.contains(over)) continue;
      const walk = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT), first = walk.nextNode(); let last = first; for (let one; (one = walk.nextNode());) last = one;
      if (!first || (range.isPointInRange(first, 0) && range.isPointInRange(last, last.length))) now.add(cell);
    }
  }
  for (const one of document.querySelectorAll('.picked')) if (!now.has(one)) unpick(one);
  for (const one of now) one.classList.add('picked');
}

/**
 * Colors the selection of each window, which stays visible while the cursor is in a tag. In a rendered text, the style hides the selection of the
 * browser. A field with the cursor shows its own, because each new highlight draws the whole colored layer behind it again.
 */
function picked() {
  if (!CSS.highlights) return;
  const all = new Highlight(...[...parts.values()].map(one => one.kind === 'window' && one.held && document.activeElement !== one.typed && one.shows(one.held)).filter(Boolean));
  all.priority = 1; CSS.highlights.set('held', all);
  cells([...all]);
}
/** Colors the selections, the marks of programs and the changes. */
function lit() {
  picked();
  const all = [...parts.values()].filter(one => one.kind === 'window' && one.marked);
  CSS.highlights?.set('marked', new Highlight(...all.flatMap(one => one.marked.map(({from: start, to: end}) => one.find({start, end}))).filter(Boolean)));
  CSS.highlights?.set('new', new Highlight(...[...parts.values()].map(one => one.lighted && one.find(one.lighted)).filter(Boolean)));
}

/** The action of each key, such as `cmd+shift+z`, from the person's file `shortcuts.tl` (shortcuts.tl). */
let shortcuts = {};
/** The words of the tags of which the person has an own version. The program runs them. */
let theirs = new Set();
/** On a Mac, Ctrl has the keys of readline in every text, such as Ctrl+E and Ctrl+K. So Ctrl does not mean Cmd there. */
const mac = /^(Mac|iP)/.test(navigator.platform);
/** On a Mac, Ctrl+A and Ctrl+E move to the start and the end of the visual row, even in a wrapped line. The Mac itself uses the ends of the line. */
if (mac) document.addEventListener('keydown', event => {
  const {key, target} = event;
  if (event.defaultPrevented || !event.ctrlKey || event.metaKey || event.altKey || event.shiftKey || (key !== 'a' && key !== 'e') || !(target.isContentEditable || target.matches?.('textarea, input'))) return;
  event.preventDefault();
  const tag = key === 'a' && (target === page.tag.element ? page : [...parts.values()].find(one => one.tag.element === target))?.tag;
  if (tag) tag.begin(); else getSelection().modify('move', key === 'a' ? 'backward' : 'forward', 'lineboundary');
});
/** Whether a click is that of the right button in Acme, which follows a word: with Cmd, or with Option and Shift. */
const looks = ({altKey, shiftKey, metaKey, ctrlKey}) => altKey ? shiftKey : metaKey || ctrlKey;
/** Returns the action for the keys of `event`. Except on a Mac, Ctrl also matches Cmd in the file. */
function shortcut({key, code, metaKey, ctrlKey, altKey, shiftKey}) {
  // Option changes a letter into a sign, and Shift changes a digit, so use the code of the key.
  const plain = code.match(/^Key(.)$|^Digit(.)$/), name = ((altKey || /^D/.test(code)) && plain ? plain[1] ?? plain[2] : code === 'Space' ? ' ' : key).toLowerCase();
  const held = first => [first, altKey && 'alt', shiftKey && 'shift', name].filter(Boolean).join('+');
  return (ctrlKey && !metaKey ? shortcuts[held('ctrl')] : undefined) ?? (mac && ctrlKey ? undefined : shortcuts[held((metaKey || ctrlKey) && 'cmd')]);
}
// A shortcut applies to the tag or window with the cursor, or to the active window if there is no cursor.
addEventListener('keydown', event => {
  if (event.isComposing) return;
  const does = shortcut(event), at = document.activeElement, tag = [...Tag.all].find(one => one.element === at);
  if (!does || at.matches('.secret, .label, .answer') || (at.matches('.draft') && ['All', 'Undo', 'Redo'].includes(does))) return;
  if (at.matches('.draft') && (does === 'Run' || does === 'Now')) { event.preventDefault(); current.send(does === 'Now'); return; }
  const owner = tag?.owner ?? (parts.has(current?.id) ? current : page);
  if (owner.tag.key(does, Boolean(tag)) !== false) event.preventDefault();
}, true);
// After a selection, the cursor can be in the tag, but a copy must take the selected text.
addEventListener('copy', event => {
  const {held, tag} = current ?? {};
  if (!held?.text || document.activeElement !== tag.element || !getSelection().isCollapsed) return;
  event.preventDefault(); event.clipboardData.setData('text/plain', selection(current));
});
/** Returns the selected text of a window, with the line breaks that the person sees. */
function selection({held, rendered}) {
  if (!rendered || !held.range) return held.text;
  // Only a selection of the browser gives the visible lines, so create one briefly.
  const at = getSelection(), {anchorNode, anchorOffset, focusNode, focusOffset} = at;
  at.removeAllRanges(); at.addRange(held.range); const text = at.toString() || held.text;
  if (anchorNode) at.setBaseAndExtent(anchorNode, anchorOffset, focusNode, focusOffset); else at.removeAllRanges();
  return text;
}

/** The images in the texts, by path: the time of the last change of the file, and the address of its bytes in this page. */
const pictures = new Map();
/** Gives an `img` its picture. If the file is new or has changed, requests it. */
function pictured(img) {
  const {file, stamp} = img.dataset, known = pictures.get(file);
  if (known?.url) img.src = known.url;
  if (known?.stamp === stamp) return;
  pictures.set(file, {stamp, url: known?.url}); write('page/ctl', `picture ${file}`);
}
/** Shows the bytes of an image file, which came as base64. */
function picture(file, data) {
  const known = pictures.get(file) ?? {}, type = /\.svg$/i.test(file) ? 'image/svg+xml' : ''; if (known.url) URL.revokeObjectURL(known.url);
  known.url = URL.createObjectURL(new Blob([Uint8Array.fromBase64(data)], {type}));
  for (const img of document.querySelectorAll('img[data-file]')) if (img.dataset.file === file) img.src = known.url;
}
/** Stores files from outside, and opens each in a new window beside the window `id`. */
async function bring(files, id = current?.id, pasted = false) {
  for (const file of files) {
    const its = {name: file.name, window: id, type: pasted ? file.type : undefined};
    try { its.data = new Uint8Array(await file.arrayBuffer()).toBase64(); } catch (error) { its.fault = error.message; }
    write('page/drop', JSON.stringify(its));
  }
}
/**
 * Keys in place of the other buttons of a mouse, as in Plan 9: while the button that selects is still down, Option cuts the selection and Cmd pastes over it.
 * A rendered text cannot change, so there Option copies and Cmd does nothing.
 */
const chord = {down: undefined, after: undefined, count: 0};
addEventListener('pointerdown', event => { chord.down = mouse && event.button === 0 && !event.altKey && !event.metaKey && !event.ctrlKey ? event.target : undefined; chord.after = undefined; chord.count++; }, true);
addEventListener('keydown', event => {
  const cuts = event.key === 'Alt', field = document.activeElement, {count} = chord;
  // A press on a handle, a sign or a command leaves the cursor in a text, and that text stays.
  if (!field.contains(chord.down ?? null) || event.repeat || (!cuts && event.key !== (mac ? 'Meta' : 'Control')) || [...Tag.all].some(({element, pressed}) => element === field && pressed && !pressed.drags)) return;
  event.preventDefault(); event.stopPropagation();
  // The mouse can have moved since the last key. The selection by whole units (count) ends here, as its next answer would select other text.
  chord.after?.(); if (current) current.clicked = null;
  const edits = field.matches('textarea, input') || field.isContentEditable, keep = () => { chord.after = selects(field); };
  if (cuts) { document.execCommand(edits ? 'cut' : 'copy'); keep(); return; }
  if (!edits) return;
  const text = () => field.value ?? field.textContent, was = text(), again = selects(field); chord.after = again;
  navigator.clipboard.readText().then(words => {
    // The browser can ask the person first. What they do meanwhile wins.
    if (document.activeElement !== field || text() !== was || chord.count !== count) return;
    again(); paste(field, words); keep();
  }, error => console.warn(`Cmd with the button down: the browser did not give the clipboard (${error.message}). Cmd+V works without that permission.`));
}, true);
/** Returns a function that selects again what is selected in `field` now. */
function selects(field) {
  const {selectionStart: from, selectionEnd: to} = field; if (from !== undefined) return () => field.setSelectionRange(from, to);
  const {anchorNode, anchorOffset, focusNode, focusOffset} = getSelection(); return () => { if (anchorNode?.isConnected && focusNode?.isConnected) getSelection().setBaseAndExtent(anchorNode, anchorOffset, focusNode, focusOffset); };
}
// The browser goes on with the selection while the mouse moves, so the one after the cut or the paste comes back at the end.
addEventListener('pointerup', () => { chord.after?.(); chord.down = undefined; }, true);
// The button can go up where the page does not hear it, and then a key alone must not cut.
for (const type of ['pointercancel', 'blur']) addEventListener(type, () => { chord.down = undefined; });
addEventListener('pointermove', event => { if (!(event.buttons & 1)) chord.down = undefined; }, true);
/** Puts `text` in place of the selection of `field`, as a paste does, and selects it. */
function paste(field, text) {
  const data = new DataTransfer(); data.setData('text/plain', text);
  if (!field.dispatchEvent(new ClipboardEvent('paste', {clipboardData: data, bubbles: true, cancelable: true}))) return;
  const from = field.selectionStart; document.execCommand('insertText', false, text);
  if (from !== undefined) field.setSelectionRange(from, field.selectionEnd);
}
// An image that is pasted opens in a new window. If the clipboard also has text, such as cells of a table, the text is pasted.
addEventListener('paste', event => {
  const files = [...event.clipboardData?.files ?? []], text = event.clipboardData?.getData('text/plain') ?? '';
  if (!files.length || (text && !files.some(({name}) => text.includes(name)))) return;
  event.preventDefault(); event.stopPropagation(); bring(files, undefined, true);
}, true);
// The history of the clipboard has what is copied and pasted in the windows. This runs after the listeners that change what is copied.
for (const type of ['copy', 'cut', 'paste']) addEventListener(type, event => { const its = copied(event); if (its) write('page/copied', JSON.stringify(its)); });
// A file that is dropped on a window opens beside it.
for (const type of ['dragover', 'drop']) addEventListener(type, event => {
  if (!event.dataTransfer.types.includes('Files')) return;
  event.preventDefault(); event.stopPropagation(); event.dataTransfer.dropEffect = 'copy';
  if (type === 'drop') bring([...event.dataTransfer.files], [...parts.values()].find(({element}) => element?.contains(event.target) && element.matches('.window'))?.id ?? current?.id);
}, true);

/** The ranges of each kind of word in all windows. style.css sets their colors. */
const COLORS = Object.fromEntries(['comment', 'constant', 'function', 'keyword', 'number', 'operator', 'property', 'string', 'type', 'emphasis', 'heading', 'link', 'mark', 'quote', 'strong'].map(kind => { const all = new Highlight(); all.priority = -1; CSS.highlights?.set(`c-${kind}`, all); return [kind, all]; }));

class Window {
  kind = 'window'; text = ''; latest = ''; rendered = false; marks = ''; held = null; lighted = null;
  constructor(id) {
    this.id = id; this.tag = new Tag(this);
    this.body = made('body'); Object.assign(this.body, {ariaLabel: 'Body', tabIndex: 0});
    this.typed = document.createElement('textarea'); this.typed.className = 'typed'; Object.assign(this.typed, {ariaLabel: 'Body', spellcheck: false});
    // The layer with the same text behind the field, because a field cannot show highlights.
    this.under = made('under'); this.under.ariaHidden = 'true'; this.under.inert = true; this.signs = made('signs'); this.plain = made('plain', this.under, this.typed, this.signs);
    const under = event => columns.all.find(({element}) => { const {left, right} = element.getBoundingClientRect(); return event.clientX >= left && event.clientX < right; })?.windows;
    this.status = status(this); this.says = made('says');
    this.element = made('window', made('line', this.knob = handle(this, under), ...this.tag.elements, this.says, this.status), this.body, this.plain, this.writes(), edge(this));
    this.drawing = new Drawing(this, line => write(`${id}/ctl`, line)); this.element.append(this.drawing.element);
    this.typed.addEventListener('scroll', () => this.level());
    // A browser's find that ignores `inert` scrolls the colored text to a match. The field follows it, so that its selection and cursor stay on the same words.
    this.under.addEventListener('scroll', () => { if (this.under.scrollTop !== this.leveled) { this.typed.scrollTop = this.under.scrollTop; this.level(); } });
    this.typed.addEventListener('input', event => this.edited(event.isComposing));
    // The selection before a change tells what the change replaced. While an input method works, the field differs from the text that it shows, so each
    // change counts from the text at the start (`base`).
    const picks = () => { this.picked = [this.typed.selectionStart, this.typed.selectionEnd]; };
    // Undo and redo of the browser change other places than the selection.
    this.typed.addEventListener('beforeinput', event => { if (event.inputType.startsWith('history')) this.picked = undefined; else if (!event.isComposing) picks(); });
    this.typed.addEventListener('compositionstart', () => { picks(); if (this.visible.others.length) this.base = {visible: this.visible, sections: this.sections}; });
    for (const type of ['compositionend', 'blur']) this.typed.addEventListener(type, () => { if (this.base) this.edited(); });
    this.typed.addEventListener('beforeinput', event => { if (this.console && event.inputType === 'insertLineBreak' && !event.isComposing) { event.preventDefault(); this.tag.does('enter', '{"body":true}'); const {length} = this.text; this.held = null; this.point(length, length); lit(); } });
    this.typed.addEventListener('keydown', event => {
      const {key, shiftKey, metaKey, ctrlKey, altKey, isComposing} = event, {tag} = this; this.pressing = key;
      // An answer to an earlier Tab must not move the cursor back.
      if (!event.defaultPrevented) this.placed = false;
      if (!this.console || metaKey || ctrlKey || altKey || isComposing) return;
      if (key === 'Escape' && tag.completes) { event.preventDefault(); this.complete('back'); }
      // In the last line, Up and Down bring back the lines that ran, as in a tag. Above it, they move the cursor.
      if ((key === 'ArrowUp' || key === 'ArrowDown') && !shiftKey && !this.text.includes('\n', this.cursor[0])) {
        event.preventDefault(); this.write(); this.placed = true; write(`${this.id}/ctl`, `past ${key === 'ArrowUp' ? 'up' : 'down'} body`);
        return;
      }
      // As in a tag, Shift+Tab leaves the text if there is no completion.
      if (key !== 'Tab' || (shiftKey && !tag.completes)) return;
      // Above the last line there is nothing to complete, and Tab leaves the text too.
      if (this.text.includes('\n', this.cursor[0])) return;
      event.preventDefault(); this.complete(shiftKey ? 'last' : 'next');
    });
    this.typed.addEventListener('blur', () => { if (this.console && (this.completing || this.tag.completes)) this.complete('end'); });
    // The lines that end in pasted text run, if it goes to the last line.
    this.typed.addEventListener('paste', event => { this.ends = this.console && !this.text.includes('\n', this.cursor[1]) ? event.clipboardData.getData('text/plain').split(/\r\n?|\n/).length - 1 || undefined : undefined; });
    // Another text in the field would end the word that an input method composes. The program sends the text again after the next change.
    this.typed.addEventListener('compositionstart', () => { this.composing = true; });
    // A field that moves in the page loses the focus without a `compositionend`.
    for (const type of ['compositionend', 'blur']) this.typed.addEventListener(type, () => { this.composing = false; if (this.missed) write(`${this.id}/body`, this.text); this.missed = false; if (this.coming) this.outline(this.coming.sections, this.coming.units); });
    // Only the visible text is in the field, so a copy adds the collapsed sections.
    for (const type of ['copy', 'cut']) this.typed.addEventListener(type, event => {
      const [from, to] = this.cursor;
      if (!this.visible.others.some(one => one.from < to && one.to > from || one.more && one.from >= from && one.from < to)) return;
      event.preventDefault(); event.clipboardData.setData('text/plain', this.text.slice(from, to));
      if (type === 'cut') { const {typed} = this; picks(); typed.setRangeText('', typed.selectionStart, typed.selectionEnd, 'end'); typed.dispatchEvent(new Event('input')); }
    });
    // A drag would move only the visible text.
    this.typed.addEventListener('dragstart', event => { const [from, to] = this.cursor; if (this.visible.others.some(one => one.from <= to && one.to >= from)) event.preventDefault(); });
    this.signs.addEventListener('mousedown', event => event.preventDefault());
    this.signs.addEventListener('click', event => { const {at} = event.target.dataset; if (at !== undefined) this.fold(+at, event.altKey); });
    new ResizeObserver(() => { this.sign(); this.pitch = undefined; this.trims(); }).observe(this.typed);
    // A second finger can scroll from window to window (`pair`), so it chooses none.
    for (const type of ['focusin', 'pointerdown']) this.element.addEventListener(type, ({isPrimary}) => { if (isPrimary !== false) this.choose(); });
    this.body.addEventListener('pointerdown', event => {
      // A Shift-click extends the selection, even after the cursor has left it.
      const from = event.shiftKey && this.held && this.find(this.held);
      if (from) getSelection().setBaseAndExtent(from.startContainer, from.startOffset, from.endContainer, from.endOffset);
      this.before = this.held;
      // Another button, or a press on a box to tick, leaves the selection of the browser as it is.
      // A finger can also begin a scroll here (see touches).
      if (event.button === 0 && mouse && !event.target.closest('input')) { this.held = null; lit(); }
      // A drag over the words can end on the sign, so the press must begin there too.
      this.pressed = event.target.dataset.fold !== undefined && signed(event.target, event);
    });
    // The window follows the output of a program while its end is almost visible, until the person scrolls up. The state survives a change of the
    // size.
    this.follows = true;
    for (const box of [this.body, this.typed]) {
      let top = 0; box.addEventListener('scroll', () => { if (box === this.box) { if (this.near) this.follows = true; else if (box.scrollTop < top) this.follows = false; } top = box.last = box.scrollTop; });
      // With another width, the lines break at other places, and the first line in view stays the first one.
      let wide = 0;
      new ResizeObserver(() => {
        if (box !== this.box) return;
        const {line} = this, {clientWidth} = box, turned = wide && clientWidth && wide !== clientWidth; wide = clientWidth;
        // Chrome keeps the place of the field itself, and the layer behind it must have that place before it is measured.
        if (turned && !this.rendered) this.level();
        if (turned && line?.box === box && line.node.isConnected && line.at < line.node.length && box.scrollTop) box.scrollTop += spot(line.node, line.at).top - box.getBoundingClientRect().top - line.y;
        this.follow_end();
      }).observe(box);
    }
    for (const element of [this.element.firstChild, this.element]) { lines_of.set(element, this.tag); lines.observe(element); }
    // A person who scrolls up at the top of the text wants to see the lines that the tag covers.
    this.element.addEventListener('wheel', event => { if (event.deltaY < 0 && this.box.scrollTop <= 0) this.tag.settles(); }, {passive: true});
    // Store the position in the text, so that it can be restored when the window opens again.
    let telling;
    for (const box of [this.body, this.typed]) box.addEventListener('scroll', () => { clearTimeout(telling); telling = setTimeout(() => { if (!parts.has(id)) return; write(`${id}/where`, JSON.stringify(this.where())); if (box === this.box) this.lines(); }, 150); });
    for (const box of [this.body, this.typed]) box.addEventListener('mousedown', event => { if (!mouse && !event.target.closest('input')) this.drop(); this.count(event); });
    document.addEventListener('selectionchange', () => {
      this.over_gap();
      if (this.selected()) this.hold();
    });
    const hold = () => {
      // While the tag takes the words of a comment, only the person changes the selection, and then the field is active.
      if (this.asking && document.activeElement !== this.typed) return;
      const [from, to] = this.cursor;
      if (from === to ? !this.held : this.held?.start === from && this.held.end === to) return;
      this.held = from === to ? null : {text: this.text.slice(from, to), start: from, end: to}; picked();
    };
    for (const type of ['select', 'keyup', 'pointerup']) this.typed.addEventListener(type, hold);
    for (const type of ['focus', 'blur']) this.typed.addEventListener(type, picked);
    // In a plain window, a Cmd-click or Ctrl-click follows the word, and so does a click with Option and Shift.
    this.typed.addEventListener('click', event => {
      if (!looks(event)) return;
      // Shift would move the cursor elsewhere, so the press leaves it (count).
      const at = event.altKey ? this.under_mouse(event) : this.cursor[0]; if (at !== undefined) this.look(at, event);
    });
    this.typed.addEventListener('pointerdown', () => { this.before = this.held; if (mouse) { this.held = null; lit(); } });
    for (const box of [this.body, this.typed]) this.touches(box);
    // A rendered body is not editable, so typed text goes to the tag: select a text, then type a comment on it.
    this.body.addEventListener('keydown', event => {
      if (event.target !== this.body) return;
      if (event.defaultPrevented || event.key.length !== 1 || event.key === ' ' || event.metaKey || event.ctrlKey || event.altKey) return;
      event.preventDefault();
      // In a text that belongs only to the person, typing continues at the end, unless text is selected.
      if (this.input && !this.held) { this.draft.focus(); document.execCommand('insertText', false, event.key); }
      else if (this.free && !this.held) this.compose(event.key); else this.begin(event.key);
    });
    this.body.addEventListener('click', event => {
      const {target} = event;
      if (target.dataset.fold !== undefined && target.parentElement === this.body && this.pressed && signed(target, event)) { this.fold(this.sections[this.elements().indexOf(target)].at, event.altKey); return; }
      // With Option, a press on a link runs its text (see count).
      if (event.altKey && !event.shiftKey) { event.preventDefault(); return; }
      this.follow(event);
    });
    // A press on the selection starts a new selection. Without this, the browser drags the selected words.
    this.body.addEventListener('pointerdown', event => { if (event.pointerType === 'mouse' && event.button === 0 && !event.shiftKey && !event.target.closest('input') && !getSelection().isCollapsed) getSelection().removeAllRanges(); });
    // A change in a block changes the text.
    this.body.addEventListener('input', event => this.changed(event.target));
    this.body.addEventListener('submit', event => event.preventDefault());
    // A Cmd-click or Ctrl-click follows any word, or the selection, and so does a click with Option and Shift.
    this.body.addEventListener('pointerdown', event => {
      if (!looks(event) || event.target.closest('a')) return;
      const at = this.under_mouse(event);
      if (at !== undefined) { event.preventDefault(); this.look(at, event); }
    });
  }
  /** Makes the field below the text, for messages to the program of the window. Enter sends the message, and Shift+Enter breaks the line. */
  writes() {
    const field = this.draft = document.createElement('textarea'), send = document.createElement('button'); this.above = made('above'); this.above.hidden = true; this.message = made('message', this.above, field, send);
    Object.assign(field, {className: 'draft', rows: 1, ariaLabel: 'Message', placeholder: 'Message'}); Object.assign(send, {type: 'button', textContent: 'Send', title: 'Send'});
    this.message.hidden = true;
    field.addEventListener('input', () => write(`${this.id}/draft`, field.value));
    field.addEventListener('keydown', event => { if (event.key === 'Escape' && !event.isComposing) { event.preventDefault(); this.box.focus({preventScroll: true}); }
      // The keyboard of a phone has no Shift for a new line, so Enter begins one there, and the button sends. Safari gives the code 229 to the Enter that
      // ends the choice of a Japanese or Chinese word.
      else if (event.key === 'Enter' && !event.isComposing && event.keyCode !== 229 && !event.shiftKey && !event.altKey && !event.metaKey && !event.ctrlKey && !this.breaks && !finger) { event.preventDefault(); this.send(); } });
    field.addEventListener('focus', () => this.hints());
    // A press on the button leaves the cursor where it is, and the keyboard of a phone open.
    send.addEventListener('mousedown', event => event.preventDefault()); send.addEventListener('click', () => this.send());
    return this.message;
  }
  /** Sends the message. If `now` is true, the program stops its work for it. The page empties the field at once, so that the next letters belong to the next message. */
  send(now) {
    if (!this.draft.value.trim()) { this.draft.focus(); return; }
    write(`${this.id}/ctl`, now ? 'say now' : 'say'); this.draft.value = '';
  }
  /** Reports a change in a block: the piece of the text, and its new content. */
  changed(part) {
    const {block} = part.closest('.block')?.dataset ?? {}, {from, was, name, on, off, now} = part.dataset;
    if (!block || from === undefined) return;
    const is = part.type === 'checkbox' ? part.checked ? on : off : now ?? part.value;
    if (is === was) return;
    this.telling = writes + 1; write(`${this.id}/ctl`, `change ${JSON.stringify({block: +block, from: +from, was, now: is, name})}`);
    // The next change replaces this content, also if it is made with another button of the same choice.
    for (const one of part.closest('.block').querySelectorAll('[data-from]')) if (one.dataset.from === from) one.dataset.was = is;
  }
  /** Follows a link in the body or the status, or runs its command. */
  follow(event) {
    const link = event.target.closest('a'), {press, open} = link?.dataset ?? {};
    if (!link) return;
    event.preventDefault();
    if (press !== undefined) this.tag.press(press); else if (open !== undefined) write(`${this.id}/ctl`, `plumb ${open}`);
  }
  /** Takes the state that the program reported, and shows the words for it. The handle has the sign of the state (`view.signs`). */
  works(state, words) { if (this.now === state && this.says.textContent === words) return; this.now = state; this.says.textContent = this.says.title = words; this.element.classList.toggle('works', state === 'works'); }
  /** Reports that the person has seen the result of the program. */
  saw() { if (this.now === 'done' || this.now === 'failed') this.tag.does('seen', ''); }
  /** Makes this window active. Only the active window has a selection. With `named`, the program has named it. */
  choose(named = false) {
    if (current !== this) current?.element?.classList.remove('current');
    const other = current !== this; if (other) current?.saw(); current = this; const column = column_of(this.within); if (column) column.was = this; this.element.classList.add('current'); if (other) { Tag.mark(); view.draw(); }
    // A command in the tag of the page is for the window where the person is, also after only a click there.
    if (other) { const n = write(`${this.id}/ctl`, `${named ? 'dot' : 'held'} ${JSON.stringify(this.dot)}`); if (!named) chose = n; }
    this.saw();
  }
  /** Returns whether text is selected in the rendered body. A selection that starts in this window also ends in it, wherever the mouse is. */
  selected() {
    const at = getSelection(), {body} = this;
    if (at.isCollapsed || !body.contains(at.anchorNode) || this.drawing.comments.holds(at.anchorNode)) return false;
    if (!body.contains(at.focusNode)) at.extend(body, body.compareDocumentPosition(at.focusNode) & Node.DOCUMENT_POSITION_FOLLOWING ? body.childNodes.length : body.childNodes.length - this.texts.length);
    return !at.isCollapsed;
  }
  /** Stores the selection of the rendered text. */
  hold(range = getSelection().getRangeAt(0).cloneRange()) {
    const {range: was} = this.held ?? {};
    // If the selection was made by its position in the source, that position is more exact than one derived from the rendered text.
    if (was && was.startContainer === range.startContainer && was.startOffset === range.startOffset && was.endContainer === range.endContainer && was.endOffset === range.endOffset) return;
    this.held = {text: range.toString(), ...this.places().source(range), range}; picked();
  }
  /** Returns the position in the source under the mouse. */
  under_mouse({clientX, clientY}) {
    const {typed, under} = this, {offsetNode, offset} = document.caretPositionFromPoint?.(clientX, clientY) ?? (this.rendered && caret(clientX, clientY)) ?? {}, places = this.places();
    let node = offsetNode, at = offset;
    if (!this.rendered) { if (node && node !== typed) return undefined; node = under.firstChild; if (!offsetNode) at = typed.selectionStart; }
    if (!node || !(this.rendered ? this.body : under).contains(node)) return undefined;
    // Beside a table the browser gives the whole text, so find the row or the block at the mouse, or else the next one.
    if (this.rendered && (node === this.body || node.parentElement.closest('table')) && node.nodeType !== Node.TEXT_NODE) {
      const area = it => it.getBoundingClientRect(), words = it => document.createTreeWalker(it, NodeFilter.SHOW_TEXT, one => one.data.trim() ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP);
      const all = [...this.body.querySelectorAll(':scope > :not(table, .groups), tr')], its = all.findLast(it => clientY >= area(it).top && clientY <= area(it).bottom) ?? all.find(it => area(it).top > clientY);
      const parts = its?.localName === 'tr' ? [...its.children].filter(it => it.textContent.trim()) : its ? [its] : [], part = parts.findLast(it => clientX >= area(it).left) ?? parts[0];
      const past = part && clientY >= area(its).top && clientX > area(part).right, text = part && (past ? words(part).lastChild() : words(part).firstChild());
      if (text) { node = text; at = past ? text.length : 0; }
    }
    // The browser puts the cursor at the nearer side of a letter, but the letter itself is meant.
    if (at > 0 && node.nodeType === Node.TEXT_NODE && /\S/.test(node.data[at - 1] ?? '')) {
      const range = new Range(); range.setStart(node, at - 1); range.setEnd(node, at);
      const {left, right, top, bottom} = range.getBoundingClientRect();
      if (clientX >= left && clientX < right && clientY >= top && clientY <= bottom) at--;
    }
    if (!this.rendered) return this.visible.in(at);
    // Above or below its block, the mouse is on an empty line between two blocks. In the source, that is the line beside the block.
    const {top, bottom} = node.parentElement.closest('li, p, .body > *')?.getBoundingClientRect() ?? {}, source = places.of;
    if (clientY < top) return Math.max(source.lastIndexOf('\n', places.from(node, at)), 0);
    if (clientY > bottom) { const end = source.indexOf('\n', places.from(node, at)); return end < 0 ? source.length : /\s/.test(source[end + 1] ?? ' ') ? end + 1 : end; }
    return places.from(node, at);
  }
  /**
   * Handles the second and later clicks at one position. A drag extends the selection by whole units. units.tl defines the units, such as a word or
   * a sentence. A click with Option runs the word, as the middle button does in Acme (see runs).
   */
  count(event) {
    if (event.button !== 0) return;
    // Quick Cmd-clicks each follow the word, so they select nothing.
    const times = event.detail;
    if (looks(event)) { if (times > 1 || event.altKey) event.preventDefault(); return; }
    this.clicked = null;
    if (event.altKey) { if (!(this.rendered && this.pressed) && !event.target.closest('input, button, select, summary')) this.runs(event); return; }
    // A Shift-click after a whole unit, such as a sentence, extends the selection to the end of another unit of that kind. If the selection is not a
    // unit, the browser extends it by letters.
    const {before, whole} = this, reach = event.shiftKey && before && whole && before.start === whole.start && before.end === whole.end;
    const at = times < 2 && !reach ? undefined : this.under_mouse(event);
    if (at === undefined) return;
    event.preventDefault();
    const its = this.clicked = {down: true, to: at};
    write(`${this.id}/ctl`, reach ? `reach ${at}` : `select ${at} ${times}`);
    const move = moved => {
      const to = this.under_mouse(moved);
      if (to === undefined || to === its.to || this.clicked !== its) return;
      its.to = to; write(`${this.id}/ctl`, reach ? `reach ${to}` : `select ${at} ${times} ${to}`);
    };
    addEventListener('mousemove', move); addEventListener('mouseup', () => {
      removeEventListener('mousemove', move); its.down = false;
      // The browser moves the cursor when a click ends inside a selection, so select again afterwards.
      if (!this.rendered && its.last && this.clicked === its) setTimeout(() => this.take(its.last));
    }, {once: true});
  }
  /** Runs the word under the mouse, or the selection if the mouse is on it. After a drag, runs the words that it selected. */
  runs(event) {
    // A double click runs the word once.
    if (event.detail > 1) { event.preventDefault(); return; }
    const at = this.under_mouse(event), {before} = this, run = () => { this.placed = true; this.tag.enter('Run', false, undefined, true); }, ends = new AbortController(), {signal} = ends;
    if (at !== undefined && before?.text && at >= before.start && at < before.end) { event.preventDefault(); this.take(before); run(); return; }
    addEventListener('mouseup', up => {
      ends.abort();
      if (Math.hypot(up.clientX - event.clientX, up.clientY - event.clientY) < 4) { if (at !== undefined) write(`${this.id}/ctl`, `execute ${at}`); return; }
      if (this.rendered) { if (this.selected()) this.hold(); } else { const [start, end] = this.cursor; this.held = start === end ? null : {text: this.text.slice(start, end), start, end}; }
      if (this.held?.text.trim()) run();
    }, {signal});
    // The browser would drag an image, and then the button goes up without a `mouseup`.
    addEventListener('dragstart', its => its.preventDefault(), {signal});
    for (const type of ['pointercancel', 'blur', 'pointerdown']) addEventListener(type, () => ends.abort(), {signal});
  }
  /**
   * Handles the taps of a finger in `box`. The second of two quick taps selects a word, and each tap on the selection, quick or slow, selects the next
   * larger unit. The program chooses the unit. Another tap removes the selection, and a scroll keeps it.
   */
  touches(box) {
    let down, last; this.tapping = this.dropped = 0;
    const near = (one, other, most) => Math.hypot(one.x - other.x, one.y - other.y) <= most;
    box.addEventListener('touchstart', event => {
      const [{clientX: x, clientY: y}] = event.touches; down = event.touches.length === 1 ? {x, y, at: event.timeStamp} : undefined;
    }, {passive: true});
    box.addEventListener('touchend', event => {
      const [touch] = event.changedTouches, up = {x: touch.clientX, y: touch.clientY, at: event.timeStamp}, {target} = event, before = last; last = undefined;
      if (!down || event.touches.length || this.drawing.tool || !near(up, down, 10) || target.closest('input, select, button') || target.dataset.fold !== undefined && signed(target, touch)) return;
      // A long press selects a word. After any other slow tap comes a mousedown.
      if (up.at - down.at > 400) return;
      last = up;
      const on = !!this.held?.text && [...this.shows(this.held)?.getClientRects() ?? []].some(it => over(it, touch)), quick = !!before && up.at - before.at < 400 && near(up, before, 24);
      if (!on && (!quick || target.closest('a, time, summary'))) { this.drop(); return; }
      const at = this.under_mouse(touch); if (at === undefined) return;
      // The browser would move the cursor or follow the link.
      event.preventDefault(); this.choose(); box.focus({preventScroll: true});
      // Until the program answers, it knows the selection better than the page.
      write(`${this.id}/ctl`, `${this.tapping > this.dropped ? '' : `held ${JSON.stringify(on ? this.dot : {})}\n`}tap ${at}`); this.tapping++;
    });
    box.addEventListener('touchcancel', () => { down = last = undefined; });
  }
  /** Removes the selection after a tap beside it. The answers to earlier taps are too late now. */
  drop() { this.held = null; this.dropped = this.tapping; lit(); }
  /** Applies a selection from the program. An answer to a click is ignored if another click followed. */
  chosen(part, mine) {
    const {clicked, growing} = this;
    // Each tap has an answer. It is ignored if the person has tapped beside the selection since.
    if (mine && this.tapping) { this.tapping--; if (this.dropped) this.dropped--; else { this.whole = part; this.take(part); } return; }
    if (mine && !clicked && !growing) return;
    if (clicked) clicked.last = part;
    this.growing = false; this.whole = part; this.take(part);
  }
  /** Selects a part of the text. If the person is typing in the tag, the cursor stays there. */
  take({start, end}) {
    const away = document.activeElement === this.tag.element; this.reveal(start);
    if (start === end) { if (!this.rendered) this.point(start, end); else if (!away) getSelection().removeAllRanges(); this.held = null; lit(); return; }
    const range = this.find({start, end});
    if (!range) return;
    if (!this.rendered) { if (!away) { this.typed.focus({preventScroll: true}); this.point(start, end); } }
    else if (!away) getSelection().setBaseAndExtent(range.startContainer, range.startOffset, range.endContainer, range.endOffset);
    this.held = {text: this.rendered ? range.toString() : this.text.slice(start, end), start, end, range}; lit();
  }
  /** Requests the next larger unit, or the previous one. */
  grow(more) {
    const at = getSelection();
    let {start, end} = this.held ?? (this.rendered ? {} : {start: this.cursor[0], end: this.cursor[1]});
    if (start === undefined && this.rendered && this.body.contains(at.anchorNode)) start = end = this.places().from(at.anchorNode, at.anchorOffset);
    if (start === undefined) return;
    this.growing = true; write(`${this.id}/ctl`, more ? `more ${start} ${end}` : 'less');
  }
  /** Returns the visible range of a selection. */
  shows(held) { return held.range && !held.range.collapsed && (this.rendered ? this.body : this.plain).contains(held.range.startContainer) ? held.range : this.find(held); }
  /** Makes the text editable and types `letters` at its end. */
  compose(letters) {
    if (this.letters === undefined) { this.letters = ''; write(`${this.id}/ctl`, 'source'); }
    this.letters += letters;
  }
  all() {
    if (!this.rendered) { this.typed.focus(); this.typed.select(); return; }
    this.body.focus(); getSelection().setBaseAndExtent(this.body, this.body.childNodes.length - this.texts.length, this.body, this.body.childNodes.length);
  }
  /** Returns the selection for the program, or the cursor of a plain window. */
  get dot() {
    const {held} = this, mark = this.drawing.chosen;
    return held ? {text: held.text, start: held.start, end: held.end, jumped: held.jumped, mark} : this.rendered ? {mark} : {text: '', start: this.cursor[1], end: this.cursor[1], mark};
  }
  /** Follows the word at a position, or the selection if it contains the position. Reports `again` if the mouse has not moved since the last time. */
  look(at, {clientX: x, clientY: y}) {
    const {text, start, end} = this.held ?? this.before ?? {}, {looked} = this; this.looked = {x, y};
    write(`${this.id}/ctl`, `held ${JSON.stringify({text, start, end})}\nlook ${at}${looked && Math.hypot(x - looked.x, y - looked.y) < 4 ? ' again' : ''}`);
  }
  /** Writes `Look` in the tag, with the `words`, the selected words, or those that are there already. The program searches while the person types. */
  seek(words) {
    const {tag, held} = this, {element} = tag, inside = tag.mode === 'look' && document.activeElement === element;
    words ??= !inside && held?.text && held.text.length < 200 && !held.text.includes('\n') ? held.text.trim() : /^Look\s+(.*)$/.exec(tag.line)?.[1] ?? '';
    if (!inside) this.sought();
    tag.put(`Look ${words}`);
    const node = element.firstChild; getSelection().setBaseAndExtent(node, node.length - words.length, node, node.length);
  }
  /** Says where a search begins: at the selection, at the cursor, or at the first visible line. */
  sought() {
    const {held, box} = this, {left, top} = box.getBoundingClientRect(); this.tag.mode = 'look';
    this.tag.does('find', String(held?.start ?? (document.activeElement === this.typed ? this.cursor[0] : this.under_mouse({clientX: left + 24, clientY: top + 24})) ?? 0));
  }
  /** Highlights the matches, given as the start and the end of each. */
  matched(ranges) {
    const all = ranges.map(([start, end]) => ({start, end})), its = this.places();
    const found = this.rendered ? its.each(all) : all.map(({start, end}) => this.range(start, end));
    CSS.highlights?.set('found', new Highlight(...found));
  }
  /** Moves the cursor to the end of the text. */
  write() { const {typed, visible: {last}} = this; typed.setSelectionRange(last, last); typed.scrollTop = typed.scrollHeight; }
  /** The name of the window, according to the program. */
  name = '';
  get box() { return this.rendered ? this.body : this.typed; }
  /** The elements of the rendered text, without the comments on it (comments.js). */
  get texts() { return [...this.body.children].filter(one => !one.matches('.groups')); }
  /** Returns the height of the whole text. */
  get height() {
    const {box, body, under} = this;
    if (box.scrollHeight > box.clientHeight + 1) return box.scrollHeight;
    // Whole pixels, as in `scrollHeight`.
    if (this.rendered) { const last = this.texts.findLast(one => !one.hidden); return last ? Math.round(last.getBoundingClientRect().bottom - body.getBoundingClientRect().top + body.scrollTop + parseFloat(getComputedStyle(body).paddingBottom) + parseFloat(getComputedStyle(last).marginBottom)) : 14; }
    this.mirror();
    // Without a height of its own, the layer reports the height of its text, including empty lines at the end.
    under.style.height = '0'; const tall = under.scrollHeight; under.style.height = '';
    return tall;
  }
  /**
   * A window with the output of a program is not taller than its text, but has at least two lines. New text and its height come in the same
   * picture. Otherwise the text would not fit for a moment, and would move and show its scrollbar.
   */
  fit() { const {how} = this, tag = this.tag.room ?? this.element.firstChild.offsetHeight; this.element.style.maxHeight = how === 'tag' ? `${tag}px` : this.fits && !this.sized && how !== 'all' ? `${tag + Math.max(this.height, 76) + 2}px` : ''; }
  /** Returns the position in this window: the selection and the visible part. */
  where() { const {held} = this; return {id: this.id, name: this.name, held: held && {text: held.text, start: held.start, end: held.end, jumped: held.jumped}, top: this.box.scrollTop, follows: this.follows}; }
  /** Restores such a position. */
  back({held, top, follows}, cursor = true) {
    if (follows === false) this.follows = false;
    if (cursor) { sees(this, 'smooth'); this.box.focus({preventScroll: true}); this.choose(); }
    if (held && !this.rendered && this.text.slice(held.start, held.end) === held.text) this.point(held.start, held.end);
    // If the text has changed since, the selection is gone.
    const now = held && this.find(held); this.held = now && (this.rendered ? now.toString() : this.text.slice(held.start, held.end)) === held.text ? held : null;
    this.box.scrollTop = top; lit();
  }
  /** Makes the window active again where it stands, because the active one was closed. The person can have scrolled it since the last jump. */
  again() { sees(this, 'smooth'); this.box.focus({preventScroll: true}); this.choose(); }
  /** Returns the first letter in view, as its node and its place there. */
  first() {
    const {box, under, rendered} = this, top = box.getBoundingClientRect().top + 1;
    if (!rendered) this.mirror();
    const node_in = root => {
      const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
      for (let node; (node = walk.nextNode());) { if (!node.data.trim()) continue; const its = new Range(); its.selectNodeContents(node); const {height, bottom} = its.getBoundingClientRect(); if (height && bottom > top) return node; }
    };
    let node = rendered ? undefined : under.firstChild;
    if (rendered) for (const one of this.texts) if (!one.hidden && one.getBoundingClientRect().bottom > top && (node = node_in(one))) break;
    if (!node?.length) return undefined;
    // A line break and some spaces have no place of their own, so the next letter counts.
    const next = n => { while (n < node.length && (!node.data[n].trim() || !spot(node, n).height)) n++; return n; };
    let low = 0, high = node.length;
    while (low < high) { const middle = (low + high) >> 1, at = next(middle); if (at === node.length || spot(node, at).bottom > top) high = middle; else low = middle + 1; }
    const at = next(low); return at < node.length ? {node, at} : undefined;
  }
  /** Remembers the first line in view, for a change of the width. */
  lines() { const {box} = this, its = this.first(); this.line = its && {...its, box, y: spot(its.node, its.at).top - box.getBoundingClientRect().top}; }
  /** Returns what must keep its height in view when `Source` or `View` changes the form of the text: the selection or the cursor if it is in view, else the first line. */
  anchor() {
    const {box, held, rendered, stays} = this, {top, bottom} = box.getBoundingClientRect();
    // Without a scroll in between, the way back is exact.
    if (stays && Math.abs(stays.top - box.scrollTop) < 1) return stays;
    const at = held?.start ?? (rendered ? undefined : this.cursor[0]), its = at === undefined ? undefined : this.place_of(at), first = its && its.top >= top && its.bottom <= bottom ? undefined : this.first();
    if (its && !first) return {at, y: its.top - top};
    return first && {at: rendered ? this.places().from(first.node, first.at) : this.visible.in(first.at), y: spot(first.node, first.at).top - top};
  }
  /** Returns the box of the letter at the position `at` of the source, or of the next one that is visible. */
  place_of(at) {
    if (!this.rendered) { this.mirror(); const node = this.under.firstChild; for (let n = this.visible.out(at); n < node.length; n++) { const its = spot(node, n); if (its.height) return its; } return undefined; }
    return this.places().box(at);
  }
  /** Scrolls so that the text of `anchor` has its height again. */
  stay(anchor) {
    // The field can have moved behind the rendered text, for another width.
    if (!this.rendered) this.level();
    const {box} = this, its = this.place_of(anchor.at);
    if (its) box.scrollTop += its.top - box.getBoundingClientRect().top - anchor.y;
    if (!this.rendered) this.level();
    this.stays = {...anchor, top: box.scrollTop}; this.lines();
  }
  /** Whether the tag has the words that the person types for the body. */
  get asking() { return this.tag.mode === 'comment' || this.tag.mode === 'words'; }
  /** Makes the tag ready for words for the text, which begin with `text`. The program returns the previous line afterwards. */
  begin(text = '', cursor = true) { if (!this.asking) this.tag.mode = 'words'; this.tag.does('words', ''); this.tag.put(text, cursor); }
  /** Returns the places of the shown words in the source. */
  places() {
    if (!this.rendered) this.mirror();
    const {rendered, visible: {text}} = this;
    return this.mapped ??= rendered ? new Places(this.blocks, this.ahead, this.text) : new Places([{element: this.under, places: [0, 0, text.length, 0], size: text.length}], 0, text);
  }
  /** Returns the visible range for a part of the source, or undefined if nothing of it is shown. */
  find({start, end}) { return start === undefined ? undefined : this.rendered ? this.places().shows(start, end) : this.range(start, end); }
  /** Returns the visible range of the source from `start` to `end`. */
  range(start, end) {
    this.mirror();
    const {under: {firstChild: node}, visible: shown} = this, range = new Range(); range.setStart(node, Math.min(shown.out(start), node.length)); range.setEnd(node, Math.min(shown.out(end), node.length));
    return range;
  }
  /** The start and the end of the selection in the source. */
  get cursor() { const {typed: {selectionStart: from, selectionEnd: to}, visible: shown} = this; return [shown.in(from), to > from ? shown.end(from, to) : shown.in(to)]; }
  /** Selects a part of the source. */
  point(start, end) { this.typed.setSelectionRange(this.visible.out(start), this.visible.out(end)); }
  /** The headings of the text and their sections (`sections` in home/lib/host.tl), those that came for the next text, and the source without the closed ones, which is the text of the field. */
  sections = []; coming = null; visible = new Shown('', []);
  /** Sets the visible text for the source `text`. Positions in a text with `\r` differ from those in the field, so nothing is hidden there. */
  look_at(text) {
    const {visible: {of}} = this;
    if (this.gaps.length && text !== of) { const its = change(of, text); this.gaps = this.gaps.map(one => ({...one, to: shifted(one.to, its)})); }
    if (text.includes('\r')) { this.visible = new Shown(text, []); return; }
    const parts = hidden(this.sections), lines = new Map();
    for (const {to, lines: more} of this.gaps) { const at = this.line_end(to, text); if (at !== undefined) lines.set(at, (lines.get(at) ?? 0) + more); }
    this.visible = new Shown(text, parts, [...lines].map(([at, more]) => ({at, lines: more})).sort((a, b) => a.at - b.at));
  }
  /** The empty lines that the field has for the comments: the end of their words (`to`) and the number of `lines` below the line of these. */
  gaps = [];
  /** Returns the end of the line of the source that has the position `at`, or undefined if a collapsed section hides it. */
  line_end(at, text = this.text) { const found = text.indexOf('\n', at), end = found < 0 ? text.length : found; return hidden(this.sections).some(({from, to}) => end > from && end <= to) ? undefined : end; }
  /** Makes room below lines of the source for the comments: `high` pixels below the line of the words that end at `to`. The first line in view stays. */
  gap(all) {
    if (this.rendered || this.composing) return;
    const {typed, box} = this, one = all.length ? parseFloat(getComputedStyle(typed).lineHeight) : 1, gaps = all.map(({to, high}) => ({to, lines: Math.ceil(high / one)}));
    if (JSON.stringify(gaps) === JSON.stringify(this.gaps)) return;
    const [start, end] = this.cursor, whole = !typed.value, first = box.scrollTop ? this.first() : undefined, line = first && {at: this.visible.in(first.at), y: spot(first.node, first.at).top - box.getBoundingClientRect().top}, {scrollTop} = box;
    this.gaps = gaps; this.look_at(this.text); if (this.visible.text === typed.value) return;
    typed.value = this.visible.text; if (!whole) this.point(start, end); this.mapped = null; this.mirror(); const {last} = this; if (this.colored && last?.text === this.text) this.color(last.at, last.units);
    box.scrollTop = scrollTop; const now = line && this.place_of(line.at); if (now) box.scrollTop += now.top - box.getBoundingClientRect().top - line.y;
    this.level(); this.sign(); this.fit(); this.follow_end(); room(); lit();
  }
  /** Moves the cursor out of the empty lines for the comments. The keys up and down go on to the next line of the text. */
  over_gap() {
    const {typed, visible: shown} = this; if (!shown.gaps.length || document.activeElement !== typed || this.composing) return;
    const {selectionStart: from, selectionEnd: to, selectionDirection: way} = typed, moving = () => way === 'backward' ? typed.selectionStart : typed.selectionEnd, gap = shown.gap(moving()); if (!gap) return;
    const {pressing} = this, up = pressing === 'ArrowUp', walks = up || pressing === 'ArrowDown';
    if (walks) for (let n = gap.past - gap.from; n > 0 && shown.gap(moving()); n--) getSelection().modify(from === to ? 'move' : 'extend', up ? 'backward' : 'forward', 'line');
    const still = shown.gap(moving()); if (!still || from !== to) return;
    // Behind the last line, there is no next one.
    const at = (walks ? !up : pressing === 'ArrowRight') && still.past <= shown.text.length ? still.past : still.from; typed.setSelectionRange(at, at);
  }
  /** Takes what the person typed. While an input method works (`composing`), the text of the field stays as it is. */
  edited(composing) {
    const {typed, text: old, base, picked} = this, {visible, sections} = base ?? this;
    // Without a collapsed section and a comment, the field has the whole text. The browser has changed all line breaks in it to `\n`.
    const others = visible.others.length, edit = others ? visible.typed(typed.value, typed.selectionEnd, picked) : {...(sections.length ? change(old, typed.value) : {from: 0, past: 0, text: ''}), all: typed.value}, {all, from, text} = edit;
    const at = others ? from + text.length : typed.selectionEnd, closed = sections.some(one => one.closed);
    if (!composing) this.base = this.picked = undefined;
    this.held = this.lighted = null; this.slide(old, all); this.text = this.latest = all; this.mapped = null;
    this.sections = old.includes('\r') ? [] : moved(sections, edit); this.look_at(all);
    if (this.visible.text !== typed.value && !composing) { typed.value = this.visible.text; this.point(at, at); }
    else if (!composing && this.visible.gap(typed.selectionEnd)) this.point(at, at);
    // The program opens the section that hides the new words.
    if (all !== old) write(`${this.id}/body`, all, this.ends, closed ? at : undefined);
    this.ends = undefined;
    if (this.colored) this.mirror(); this.sign(); lit();
  }
  /** Completes the word at the cursor in the last line of a console, as Tab does in a tag. */
  complete(how) {
    const {typed} = this; this.completing = how === 'next' || how === 'last'; this.placed = true;
    // As with typing, the completion replaces selected text.
    if (this.completing && typed.selectionStart !== typed.selectionEnd) { typed.setRangeText('', typed.selectionStart, typed.selectionEnd, 'end'); this.edited(); }
    const {text, cursor: [from]} = this, start = text.lastIndexOf('\n') + 1;
    write(`${this.id}/ctl`, `complete ${JSON.stringify({at: Math.max(from - start, 0), how, tag: text.slice(start), body: true})}`);
  }
  /** Returns the elements of the headings in the rendered text. */
  elements() { return [...this.body.children].filter(one => /^H[1-6]$/.test(one.nodeName)); }
  /** Collapses or opens the section of the heading at `at`. With `all`, does the same to each section whose heading has that level. */
  fold(at, all) { write(`${this.id}/ctl`, `fold ${at}${all ? ' all' : ''}`); }
  /** Opens the sections that hide the position `at`. */
  reveal(at) {
    const hides = one => one.closed && at > one.from && at <= one.to;
    if (!this.sections.some(hides)) return;
    this.sections = this.sections.map(one => hides(one) ? {...one, closed: false} : one); this.refold(); write(`${this.id}/ctl`, `reveal ${at}`);
  }
  /** Takes the sections of the text that has `units` letters. An input method must keep its text in the field, so they wait for its end. */
  outline(sections, units) {
    this.coming = units !== this.latest.length || this.composing ? {sections, units} : null;
    if (!this.coming) { this.sections = sections; this.refold(); }
  }
  /** Shows the open sections and hides the closed ones. The cursor and the visible part stay. */
  refold() {
    const {box, rendered, typed} = this, [start, end] = this.cursor, {scrollTop} = box;
    // The rendered text can be older than the sections. It then comes next.
    if (rendered) { if (this.elements().length === this.sections.length) this.collapse(this.texts); }
    else {
      this.look_at(this.text); this.sign();
      if (this.visible.text === typed.value) return;
      typed.value = this.visible.text; this.point(start, end); this.mirror(); const {last} = this; if (this.colored && last?.text === this.text) this.color(last.at, last.units);
    }
    box.scrollTop = scrollTop; this.mapped = null; room(); lit();
  }
  /** Hides the elements of the closed sections in `all`, the elements of the rendered text, and marks each heading. */
  collapse(all) {
    const heads = all.filter(one => /^H[1-6]$/.test(one.nodeName)); let n = 0, past = 0;
    // Without one element for each heading, it is not clear which section belongs to an element.
    const known = heads.length === this.sections.length;
    for (const [i, one] of all.entries()) {
      const its = known && heads[n] === one ? this.sections[n++] : undefined;
      if (its && its.at >= past) past = 0;
      one.hidden = past > 0;
      if (!its) { delete one.dataset.fold; continue; }
      const next = all[i + 1], some = next && !(heads[n] === next && this.sections[n].at >= its.to);
      if (some) one.dataset.fold = its.closed ? 'closed' : 'open'; else delete one.dataset.fold;
      if (some && !past && its.closed) past = its.to;
    }
  }
  /** Draws the signs of the headings over the field, each after the words of its heading. */
  sign() {
    if (this.signing) return;
    // In a long text, wait for a pause.
    const later = this.text.length > 50_000 ? does => setTimeout(does, 300) : requestAnimationFrame;
    this.signing = later(() => {
      this.signing = undefined; const {signs, plain, text, sections, typed} = this;
      if (this.rendered || !this.markdown || text.includes('\r')) { signs.replaceChildren(); return; }
      const top = plain.getBoundingClientRect().top - typed.scrollTop; this.mirror();
      const {parts} = this.visible, {firstChild: node} = this.under, out = [], left = plain.getBoundingClientRect().left;
      const box = (start, end) => { const range = new Range(); range.setStart(node, this.visible.out(start)); range.setEnd(node, this.visible.out(end)); return range.getBoundingClientRect(); };
      for (const {at, from, to, closed} of sections) {
        if (to <= from || parts.some(one => at >= one.from && at < one.to)) continue;
        const sign = made('sign'), under = text.lastIndexOf('\n', from - 1), past = under > at ? under : from, last = box(past - 1, past); Object.assign(sign.dataset, {at, fold: closed ? 'closed' : 'open'}); Object.assign(sign.style, {top: `${last.top - top}px`, left: `${last.right - left}px`, height: `${last.height}px`}); out.push(sign);
      }
      signs.replaceChildren(...out); this.level();
    });
  }
  mark(marked) { this.marked = marked; lit(); }
  /** Selects a part of the text and scrolls to it. */
  show(start, end) {
    this.reveal(start);
    const text = this.text.slice(start, end), at = this.find({start, end});
    if (!at) return;
    this.held = {start, end, text: this.rendered ? at.toString() : text, jumped: true};
    if (!this.rendered) this.point(start, end);
    lit(); this.sight(at);
  }
  /** Scrolls to `range`, unless it is visible. */
  sight(range) {
    // A place in a collapsed section opens it.
    if (range.startContainer.parentElement?.closest('[hidden]')) this.reveal(this.places().from(range.startContainer, range.startOffset));
    const fold = range.startContainer.parentElement?.closest('details'); if (fold) fold.open = true;
    if (range.getBoundingClientRect().top < this.element.firstChild.getBoundingClientRect().bottom) this.tag.settles();
    const {box} = this, {top, bottom} = box.getBoundingClientRect(), its = range.getBoundingClientRect();
    if (its.top < top || its.bottom > bottom) box.scrollTop += its.top - top - 60;
    // A table or a code block that is too wide scrolls sideways.
    const wide = range.startContainer.parentElement?.closest('table, pre'); if (!wide || !box.contains(wide)) return;
    const {left, right} = wide.getBoundingClientRect(), [first = its] = range.getClientRects();
    if (first.left < left || first.right > right) wide.scrollLeft += first.left - left - 60;
  }
  /** Briefly highlights a change by someone else: the new words, or a line at the position of a deletion. */
  light(start, end) {
    const {text, box} = this;
    if (!this.rendered) this.point(end, end);
    if (!this.asking) this.held = null; this.gone?.remove();
    if (start < end) {
      // Extend the highlight to whole words.
      while (start > 0 && /\S/.test(text[start - 1]) && /\S/.test(text[start])) start--;
      while (end < text.length && /\S/.test(text[end]) && /\S/.test(text[end - 1])) end++;
    }
    const its = this.lighted = {start, end}, range = start < end && this.find(its);
    lit();
    if (range) this.sight(range);
    else {
      this.lighted = null;
      // Use the nearest visible letter before that position, or else the first one after it.
      const before = text.slice(0, start).search(/\w\W*$/), after = start + Math.max(text.slice(start).search(/\w/), 0), at = before < 0 ? after : before;
      const near = this.find({start: at, end: at + 1});
      if (near) {
        this.sight(near);
        const letter = near.getBoundingClientRect(), {left, width} = box.getBoundingClientRect(), whole = start === 0 || text[start - 1] === '\n', line = made('gone');
        Object.assign(line.style, whole ? {left: `${left + 16}px`, width: `${width - 32}px`, height: '2px', top: `${before < 0 ? letter.top - 4 : letter.bottom + 4}px`}
          : {left: `${letter.right}px`, width: '2px', height: `${letter.height}px`, top: `${letter.top}px`});
        document.body.append(this.gone = line);
        const away = () => line.remove();
        setTimeout(away, 2000); setTimeout(() => box.addEventListener('scroll', away, {once: true}), 50);
      }
    }
    setTimeout(() => { if (this.lighted === its) { this.lighted = null; lit(); } }, 2000);
  }
  /** Sets the text. If the window is rendered, the HTML follows separately. */
  set(text) {
    const {coming, latest, sections} = this;
    if (text !== latest && (sections.length || coming)) { this.sections = coming?.units === text.length ? coming.sections : moved(sections, change(latest, text)); this.coming = null; }
    this.slide(latest, text);
    this.latest = text;
    if (this.rendered) return;
    let at = this.cursor;
    // A change above the cursor moves it with its words. Without this, the output of a console moves it into another line.
    if (text !== this.text) { const {from, past, text: now} = change(this.text, text), last = this.text.length; at = at.map(n => n < from || (n === from && n === last) ? n : n >= past ? n + now.length - past + from : Math.min(n, from + now.length)); }
    this.text = text; this.look_at(text); this.mapped = null; this.fill(this.visible.text, at); this.fit(); const under = this.under.textContent, {last} = this;
    if (this.colored) { this.mirror(); if (under !== this.visible.text && last?.text === text) this.color(last.at, last.units); }
    this.found(); this.sign(); this.drawing.later();
  }
  /** Moves the selection and the marks with their words after a change of the text from `old` to `text`. The program sends the marks again if they are other ones. */
  slide(old, text) {
    const {held, marked} = this; if (old === text || held?.start === undefined && !marked?.length) return;
    const its = change(old, text), to = (from, end) => { const start = from >= its.past ? from + its.text.length - (its.past - its.from) : shifted(from, its); return [start, Math.max(start, shifted(end, its))]; };
    if (held?.start !== undefined) { const [start, end] = to(held.start, held.end); this.held = text.slice(start, end).trim() ? {...held, start, end, text: this.rendered ? held.text : text.slice(start, end), range: undefined} : null; }
    if (marked) this.marked = marked.flatMap(one => { const [from, end] = to(one.from, one.to); return from < end ? [{from, to: end}] : []; });
  }
  /** Copies the text of the field to the layer behind it. Only the changed part is replaced, so that the colors stay with their words. */
  mirror() {
    const {under, visible: {text}} = this, node = under.firstChild ?? under.appendChild(document.createTextNode('')), old = node.data;
    if (old === text) return;
    const most = Math.min(old.length, text.length); let from = 0, end = 0;
    while (from < most && old.charCodeAt(from) === text.charCodeAt(from)) from++;
    while (end < most - from && old.charCodeAt(old.length - 1 - end) === text.charCodeAt(text.length - 1 - end)) end++;
    node.replaceData(from, old.length - from - end, text.slice(from, text.length - end)); this.mapped = null;
    this.level();
  }
  /** Scrolls the colored text to where the field is. */
  level() { this.under.scrollTop = this.typed.scrollTop; this.leveled = this.under.scrollTop; this.signs.style.transform = `translateY(${-this.typed.scrollTop}px)`; const {element} = this.drawing.comments; element.style.transform = this.rendered ? '' : this.signs.style.transform; this.trims(); }
  /** Cuts the strip above the letters of a next line off at the bottom. There, a selection would show its background without a letter. */
  trims() {
    const {typed} = this, high = this.pitch ??= parseFloat(getComputedStyle(typed).lineHeight), rest = (typed.scrollTop + typed.clientHeight - 14) % high;
    this.plain.style.setProperty('--cut', typed.scrollTop + typed.clientHeight < typed.scrollHeight - 14 && rest < high * .3 ? `${rest}px` : '0px');
  }
  /**
   * Colors the text. `at` contains the positions for each kind of word: the distance from the previous one and the length, in UTF-16 units. The
   * field then shows only its cursor, and the layer behind it shows the text.
   */
  color(at, units) {
    if (at && units !== this.text.length) return;
    this.uncolor(); this.colored = Boolean(at); this.plain.classList.toggle('colored', this.colored);
    if (!at) return;
    this.last = {at, units, text: this.text}; this.mirror(); this.ranges = [];
    const node = this.under.firstChild, {visible: shown} = this;
    for (const [kind, places] of Object.entries(at)) {
      const all = COLORS[kind]; if (!all) continue;
      for (let n = 0, from = 0; n < places.length; n += 2) {
        from += places[n]; const range = new Range(); range.setStart(node, shown.out(from)); range.setEnd(node, shown.out(from + places[n + 1])); all.add(range); this.ranges.push([all, range]);
      }
    }
  }
  uncolor() { for (const [all, range] of this.ranges ?? []) all.delete(range); this.ranges = null; }
  /** Scrolls a stored window to its previous position when it receives its first text. */
  found() {
    const {text} = this;
    if (text && !this.shown) { this.shown = true; if (this.before) this.back(this.before, false); }
  }
  /** Puts `text`, the visible text, into the field. `at` is the selection in the source. */
  fill(text, at) {
    const {typed} = this, {selectionStart, scrollTop} = typed, whole = selectionStart === typed.value.length;
    if (typed.value === text) return;
    typed.value = text;
    if (!whole) this.point(...at);
    if (this.marked || this.held || this.lighted) lit();
    typed.scrollTop = scrollTop; this.follow_end();
  }
  /** Asks below the tag for the key that a program needs, or whether to delete one. A program can choose the words for a field, but not those of the button that deletes. The worker keeps the key, and no program receives it. */
  ask(asks) {
    const now = JSON.stringify(asks);
    if (now === this.asks) return;
    this.asks = now; this.secret?.remove(); this.secret = null;
    if (!asks) return;
    const {host, begins, prompt, wrong, forget} = asks, field = document.createElement(forget ? 'button' : 'input');
    if (forget) {
      Object.assign(field, {className: 'secret', textContent: `Delete the key for ${host}`});
      field.addEventListener('click', () => machine.postMessage({forget: {id: this.id, host}}));
      this.secret = field; this.element.firstChild.after(field);
      return;
    }
    Object.assign(field, {className: 'secret', type: 'password', autocomplete: 'off', ariaLabel: prompt, placeholder: prompt});
    field.addEventListener('keydown', event => {
      const key = field.value.trim();
      if (event.key !== 'Enter' || !key) return;
      field.value = '';
      if (new RegExp(`^(?:${begins})\\S{8,}$`).test(key)) machine.postMessage({keep: {id: this.id, host, key}}); else field.placeholder = wrong;
    });
    this.secret = field; this.element.firstChild.after(field); field.focus();
  }
  /** Names the key Enter on the keyboard of a phone for what it does in the field. */
  hints() { this.draft.enterKeyHint = this.breaks || finger ? 'enter' : 'send'; }
  state({rendered, asks, free, fits, console, markdown, input, lines, tab}) {
    this.breaks = Boolean(lines); this.hints();
    // A phone changes no letter of a line for the shell.
    if (this.console !== console) { this.console = console; Object.assign(this.typed, {autocapitalize: console ? 'off' : ''}); this.typed.setAttribute('autocorrect', console ? 'off' : 'on'); }
    // The cursor goes to the field of a program that has just started, unless the person types in the tag. It was in the text, which can be hidden by now: then nothing has it.
    if (input !== !this.message.hidden) { this.message.hidden = !input; if (input && !finger && !map.on && (document.activeElement === this.tag.element ? !this.tag.line : this.element.contains(document.activeElement) || (this === current && document.activeElement === document.body))) this.draft.focus({preventScroll: true}); }
    this.markdown = markdown; this.input = input; this.plain.style.tabSize = tab;
    this.fits = fits;
    this.free = free;
    this.ask(asks);
    const turns = this.shown && !this.body.hidden !== rendered && this.latest, anchor = turns ? this.anchor() : undefined;
    this.rendered = rendered; this.body.hidden = !rendered; this.plain.hidden = rendered; this.mapped = null;
    this.set(this.latest); this.follow_end();
    if (rendered) this.collapse(this.texts);
    // If the text is the same as before, no message `html` comes.
    if (turns) this.fit();
    if (this.drawing.sent.comments.length) this.drawing.draw(); else this.drawing.later();
    if (anchor) {
      if (!rendered && this.held && this.text.slice(this.held.start, this.held.end) === this.held.text) this.point(this.held.start, this.held.end);
      this.stay(anchor);
    }
    if (!rendered && this.letters !== undefined) {
      this.reveal(this.text.length);
      const {typed, letters} = this, {last} = this.visible, now = typed.value.slice(0, last), gap = !now || now.endsWith('\n\n') ? '' : now.endsWith('\n') ? '\n' : '\n\n'; this.letters = undefined;
      typed.focus(); typed.setRangeText(gap + letters, last, last, 'end'); typed.dispatchEvent(new Event('input')); typed.scrollTop = typed.scrollHeight;
    }
  }
  /** Returns whether the end of the text is almost visible, so that the window follows new text. */
  get near() { const {scrollHeight, scrollTop, clientHeight} = this.box; return scrollHeight - scrollTop - clientHeight <= Math.max(60, clientHeight / 3); }
  /** Scrolls to the end if the window follows its text. If text is selected there, or the cursor is between its start and its end, the window does not scroll. */
  follow_end() {
    const {box} = this;
    if (this.follows && !(this.fits && this.rendered) && this.prints && !this.held?.text && (document.activeElement !== this.typed || [0, this.text.length].includes(this.cursor[1]))) box.scrollTop = box.scrollHeight;
  }
  /** Updates the element `is` to `next` if both have the same structure. The inputs keep their content while the program has not received the person's last change. */
  grown(is, next) {
    const same = (a, b) => a.nodeName === b.nodeName && a.childNodes.length === b.childNodes.length && [...a.childNodes].every((one, n) => same(one, b.childNodes[n]));
    if (!same(is, next)) return false;
    const take = (a, b) => {
      if (a.nodeType === Node.TEXT_NODE) { if (b.data.startsWith(a.data)) a.appendData(b.data.slice(a.length)); else a.data = b.data; return; }
      if (a.nodeType !== Node.ELEMENT_NODE) return;
      const typing = a.localName === 'input' && this.telling > seen;
      if (!typing) {
        for (const {name} of [...a.attributes]) if (!b.hasAttribute(name)) a.removeAttribute(name);
        for (const {name, value} of b.attributes) if (a.getAttribute(name) !== value) a.setAttribute(name, value);
        if (a.localName === 'input') { if (a.value !== b.value) a.value = b.value; a.checked = b.checked; }
      }
      a.childNodes.forEach((one, n) => take(one, b.childNodes[n]));
    };
    take(is, next); return true;
  }
  /** The blocks of the rendered text with their elements, and the length of the source before them. */
  blocks = []; ahead = 0;
  /** Puts `coming` in the place of `gone` blocks of the rendered text from the number `from` on (`Host.Block`). Equal elements stay in place, which prevents a flash and keeps the selection. */
  draw({from: first = 1, gone = this.blocks.length, ahead = 0, blocks: coming = []}) {
    this.text = this.latest; this.ahead = ahead; this.body.querySelectorAll('.picked').forEach(unpick);
    this.drawing.comments.loose();
    const left = this.blocks.slice(first - 1, first - 1 + gone), old = left.map(({element}) => element), before = this.blocks[first - 1 + gone]?.element ?? null;
    const next = coming.map(({html}) => { const its = document.createElement('template'); its.innerHTML = html; its.content.querySelectorAll('img[data-file]').forEach(pictured); return its.content.firstElementChild; });
    let from = 0, end = 0;
    // Keep the open state of each `details`.
    const all = (elements, what) => elements.flatMap(one => [...one.matches(what) ? [one] : [], ...one.querySelectorAll(what)]), folds = all(old, 'details'), named = new Map(folds.map(one => [one.querySelector('.act > .state > a')?.dataset.press, one]));
    // The same fold can have another place now. One whose view says something else begins again.
    all(next, 'details').forEach((one, n) => { const was = named.get(one.querySelector('.act > .state > a')?.dataset.press ?? '') ?? folds[n]; if (was && was.dataset.at === one.dataset.at) one.open = was.open; });
    this.blocks.splice(first - 1, gone, ...coming.map(({places, size}, n) => ({element: next[n], places, size})));
    const texts = this.blocks.map(({element}) => element); this.collapse(texts);
    /** Keeps the element `one` for the new block number `n`. */
    const keep = (n, one) => { this.blocks[first - 1 + n].element = one; };
    // Update a block in place, so that a field keeps its cursor and a bar moves smoothly.
    if (old.length === next.length) for (const [n, one] of old.entries()) if (one.matches('.block') && next[n].matches('.block') && this.grown(one, next[n])) keep(n, next[n] = one.cloneNode(true));
    while (from < Math.min(old.length, next.length) && old[from].isEqualNode(next[from])) { keep(from, old[from]); from++; }
    while (end < Math.min(old.length, next.length) - from && old.at(-1 - end).isEqualNode(next.at(-1 - end))) { end++; keep(next.length - end, old.at(-end)); }
    // Append new words to the last paragraph instead of replacing it.
    if (old.length - end > from && next.length - end > from && next[from].textContent.startsWith(old[from].textContent) && this.grown(old[from], next[from])) { keep(from, old[from]); from++; }
    for (const one of old.slice(from, old.length - end)) one.remove();
    const behind = old[old.length - end] ?? before;
    for (const one of next.slice(from, next.length - end)) this.body.insertBefore(one, behind);
    this.mapped = null;
    // The comments make their room before anything is measured.
    if (this.drawing.sent.comments.length) this.drawing.draw();
    this.fit(); lit(); this.found(); this.follow_end();
    // The rendered text can come after the state of the window.
    if (this.rendered && this.stays && Math.abs(this.stays.top - this.body.scrollTop) < 1) this.stay(this.stays);
  }
}

/** Shows exactly the columns and windows that `rows` lists. `next` is the part that the layout answers for or that the next message goes to. */
function lay(rows, next) {
  // A scroll waits for this layout, and goes on from the sizes that show now.
  const rises = view.rises?.windows.all.includes(parts.get(next)) ? view.rises : undefined, high = new Map(rises?.windows.all.filter(one => !one.element.classList.contains('off')).map(one => [one, one.element.getBoundingClientRect().height])), low = rises?.windows.seen;
  if (rises) rises.its.one = parts.get(next);
  if (rises || column_of(view.rises?.windows)?.id === next) view.rises = undefined; view.climb?.end?.(); dragged?.back(); map.drops?.();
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
  if (current && !parts.has(current.id)) current = undefined;
  if (map.on) map.fit();
  // An element that moves to another column loses the cursor.
  if (here && document.activeElement === document.body) current?.box.focus({preventScroll: true});
  // So does the tag of a column that is out of view now.
  const left = columns.all.find(one => one.tag.element === document.activeElement);
  if (left && !visible(left) && !map.on) { left.tag.element.blur(); if (current && visible(current)) current.box.focus({preventScroll: true}); }
  dragged?.again();
  if (rises && !map.on) view.rise(rises, high, low);
}

/** The person's theme in the form of CSS, applied after theme.css. The browser stores it, so that the page has it before the program runs. `?plain` ignores it. */
const own = new CSSStyleSheet();
document.adoptedStyleSheets = [own];
const PLAIN = query.has('plain');
/** Returns the CSS of a theme, which has the form of `Theme` in home/lib/host.tl. theme.css has the same variables. */
function dress({scheme, colors, night, sans, mono, sizes, rendered = {}, tags}) {
  const fonts = names => names.map(name => /^[a-z-]+$/.test(name) ? name : JSON.stringify(name)).join(', '), units = {spacing: '', width: 'rem', column_width: 'rem'};
  const all = {'color-scheme': night ? 'light dark' : scheme, '--sans': fonts(sans), '--mono': fonts(mono), '--tag-side': tags === 'bottom' ? 1 : 0};
  for (const [name, day] of Object.entries(colors)) all[`--${name}`] = night ? `light-dark(${day}, ${night[name]})` : day;
  for (const [name, size] of Object.entries(sizes)) all[`--${name}`] = `${size}${units[name] ?? 'px'}`;
  for (const [name, size] of Object.entries(rendered)) all[`--rendered_${name}`] = size;
  return `:root { ${Object.entries(all).map(([name, value]) => `${name.startsWith('--') ? name.replaceAll('_', '-') : name}: ${value};`).join(' ')} }`;
}
/** Applies the style that `dress` returned. */
function wear(style) { if (PLAIN) return; if (!NEW) localStorage.setItem(THEME, style); own.replaceSync(style); for (const part of parts.values()) { part.pitch = undefined; part.trims?.(); } room(); shade(); }
/** Gives the browser's bar on a phone or in an app window the color of the page's tag. */
function shade() { const line = document.querySelector('.page > .line'); if (line) document.querySelector('meta[name=theme-color]').content = getComputedStyle(line).backgroundColor; }
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', shade); addEventListener('load', shade);
wear(NEW ? '' : localStorage.getItem(THEME) ?? '');

/** The height of the bar above a column in the map, as set in style.css. A drag of the bar moves the column. */
const BAR = 22;
/** The map of all windows. The page zooms out, including columns that are out of view, and a press on a window zooms in. */
const map = {
  on: false,
  /** Turns the layout for the map on or off, and restores the scroll position of each column. The map shows the columns in the order of their numbers. */
  turn(on) {
    const strip = columns.element, all = columns.all.map(({windows}) => windows.element);
    if (on && !document.documentElement.classList.contains('map')) this.was = all.map(one => [one, one.scrollTop]);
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
    const one = parts.has(current?.id) ? current : view.seen.flatMap(({windows}) => windows.all)[0];
    if (this.on) return this.close();
    if (!one) return;
    const place = one.element.getBoundingClientRect(); document.activeElement?.blur?.(); getSelection().removeAllRanges(); button.leave();
    this.on = true; this.from = view.first; this.turn(true);
    for (const part of parts.values()) if (part.kind === 'window') part.element.dataset.name = part.tag.element.textContent.trim().split(/[\s|]/)[0];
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
    const to = one ?? (parts.has(current?.id) ? current : undefined);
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
/** Returns whether the column or window `one` is in view. */
const visible = one => view.seen.some(column => column === one || (column.windows === one.within && one.within.chosen.includes(one)));
/** Scrolls to the window `one`, which the program has brought into view. */
function sees(one, behavior = 'instant') {
  if (one.kind === 'column' || !one.within) return;
  // Only on a phone does a column scroll.
  { const strip = one.within.element; strip.scrollBy({top: one.element.getBoundingClientRect().top - strip.getBoundingClientRect().top, behavior}); }
}
// In the map, nothing inside a window reacts to a press.
for (const type of ['pointerdown', 'mousedown', 'click', 'dblclick']) columns.element.addEventListener(type, event => {
  if (!document.documentElement.classList.contains('map')) return;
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
    const strip = over.column.windows.element, high = strip.clientHeight, far = over.from - over.y, from = strip.scrollTop, began = performance.now();
    const to = Math.max(0, Math.min(over.top + (on && Math.abs(far) >= ENOUGH ? Math.sign(far) * high : 0), strip.scrollHeight - high));
    const end = this.end = () => { if (this.end !== end) return; this.end = undefined; strip.scrollTop = to; strip.style.scrollSnapType = ''; settles(); };
    const step = now => {
      if (this.end !== end) return;
      const part = still.matches ? 1 : Math.min(1, Math.max(0, now - began) / QUICK);
      if (part === 1) { end(); return; }
      strip.scrollTop = from + (to - from) * (1 - (1 - part) ** 3); requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  },
};
columns.element.addEventListener('touchstart', event => pair.begins(event), {passive: false});
/** Returns the window that fills the page. */
function shown() {
  const windows = view.seen[0]?.windows;
  return windows?.all[Math.round(windows.element.scrollTop / windows.element.clientHeight)];
}
let settling;
/** Waits until the view stands still. On a phone, the visible window then becomes the active one. */
function settles() {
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
  if (wheel.held && !event.ctrlKey && column && !document.documentElement.classList.contains('map')) {
    event.preventDefault(); if (Math.abs(deltaX) <= Math.abs(deltaY)) view.step(column, deltaY * unit); else if (view.more) view.drag(x);
    return;
  }
  if (Math.abs(deltaX) <= Math.abs(deltaY) || event.ctrlKey) return;
  // Without Cmd, a sideways scroll moves only wide text below the pointer. It never moves the columns.
  for (let one = target; one !== columns.element; one = one.parentElement) if (one.scrollWidth > one.clientWidth + 1 && /auto|scroll/.test(getComputedStyle(one).overflowX) && (x < 0 ? one.scrollLeft > 0 : one.scrollLeft + one.clientWidth < one.scrollWidth - 1)) return;
  event.preventDefault();
}, {passive: false});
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

/** Starts or ends the drawing on the active window. */
function sketch() { const one = parts.has(current?.id) ? current : view.seen.flatMap(({windows}) => windows.all)[0]; if (one) { one.choose(); one.tag.does('draw', ''); } }
const page = {id: 'page', kind: 'page'};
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
  const next = begin(); woke = false; next.onmessage = machine.onmessage; next.onerror = machine.onerror; next.addEventListener('message', locks);
  machine.terminate(); machine = next;
  // Reset what a reload would reset.
  document.activeElement?.blur?.(); if (map.on) { map.on = false; map.turn(false); }
  view.mine = view.rises = undefined;
  lay([]); writing.clear(); sent.clear(); seen = 0; page.status.textContent = ''; tell('Loading cosmic', true);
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
  did({n, error}) { seen = n; if (n >= map.dropped) map.drops?.(); for (const one of parts.values()) one.drawing?.did(n); for (const [path, last] of writing) if (last <= n) writing.delete(path); if (error) console.warn(error); },

  layout({columns, id}) { document.querySelector('.page').classList.remove('loads'); lay(columns, id); },
  strip({rows}) { if (rows) view.rows = rows; },
  signs({signs}) { view.signs = signs; view.draw(); for (const one of parts.values()) if (one.kind === 'window') view.signed(one.knob, one, '', HANDLE); },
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
  shortcuts({shortcuts: keys, own}) { shortcuts = keys; theirs = new Set(own); },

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
    const {tag, element} = one ?? {};
    if (body) { if (one?.placed && document.activeElement === one.typed) { one.held = null; one.point(to, to); lit(); } return; }
    if (to !== undefined) { if (tag) { tag.fresh = true; if (document.activeElement === tag.element) getSelection().collapse(tag.element.firstChild, Math.min(to, tag.element.textContent.length)); } return; }
    if (one?.console) { if (!finger || document.activeElement === one.typed) { one.typed.focus({preventScroll: true}); one.write(); one.follows = true; } return; }
    // The map shows no cursor.
    if (one?.input && !finger && !map.on) { one.draft.focus({preventScroll: true}); return; }
    if (tag && !finger && !map.on) { tag.element.focus({preventScroll: true}); getSelection().collapse(tag.element.firstChild, tag.element.firstChild.length); }
  },
  place({data, how}, one) { if (!one || (how === 'lost' && seen < chose)) return; const at = JSON.parse(data); if (how === 'before') one.before = at; else if (how === 'lost') one.again(); else one.back(at); },
  answer({how, text}, one) { one?.drawing.comments.open(how, text); },
  // A command that needs the page. The words of a comment that the person types now belong to it.
  does({how}, one) { one?.tag.act(how, Boolean(one.asking) && document.activeElement === one.tag.element, true); },
  map() { map.open(); },
  back() { if (entry > follows) { follows++; history.back(); } },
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
