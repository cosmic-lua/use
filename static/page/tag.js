// The tag of a window, a column or the page.

import {caret, finger, made, over} from './elements.js';
import {theirs} from './keys.js';
import {columns, page, room} from './layout.js';
import {write} from './machine.js';
import {current, selection, sketch} from './selection.js';

/** The button that appears around the command under the mouse. It lies over the tag, so that the text does not change, and it lets presses through. */
export const button = {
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
export class Tag {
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
      const place = ({clientX: x, clientY: y}) => caret(x, y), node = element.firstChild;
      if (!pressed.drags) { pressed.drags = place(pressed); element.setPointerCapture(event.pointerId); element.focus({preventScroll: true}); }
      const from = pressed.drags, to = place(event); if (from?.offsetNode === node && to?.offsetNode === node) getSelection().setBaseAndExtent(node, from.offset, node, to.offset);
    });
    element.addEventListener('click', event => {
      if (finger) {
        const word = this.under(event);
        if (word) this.press(word.toString()); else if (this.under(event, true)) return;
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
        const at = words && caret(x, y), to = at?.offsetNode?.parentElement === this.short_line ? Math.min(Math.max(bar + at.offset, this.start ?? 0), text.length) : text.length;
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
    const {element, owner, hovers} = this, line = element.parentElement; if (!line) return;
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
    const at = caret(x, y); return at?.offsetNode === node ? at.offset >= start : at?.offsetNode === this.element && at.offset > 0;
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
    const {owner, element, room: was = room} = this, line = element.parentElement, box = owner.kind === 'window' ? owner.box : undefined;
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
    if (covers && owner.kind === 'window') owner.element.style.setProperty('--rest', `${Math.max(owner.element.clientHeight - room, 0)}px`);
  }
  /** Ends the cover, when the person has left the tag or wants to see the text below it. */
  settles() { if (this.covers && !this.hovers) { const {offsetHeight: tall} = this.element.parentElement; this.takes(tall, tall, true); room(); } }
  /** Whether the right end of the tag lists the matches of a completion. */
  get completes() { return Boolean(this.owner.status?.querySelector('a[href^="!Complete"]')); }
  /** Asks the program to complete the word at the cursor: the `next` or the `last` match, `back` to the typed word, or `end`. */
  complete(how) {
    const {element} = this;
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
export const lines_of = new WeakMap(), lines = new ResizeObserver(all => {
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
