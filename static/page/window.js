// A window: its tag, its text, and what the person does with them.

import {Body} from './body.js';
import {edge, handle} from './drag.js';
import {caret, finger, made, mouse, over, spot} from './elements.js';
import {columns, follow, parts, status} from './layout.js';
import {machine, write, writes} from './machine.js';
import {map} from './map.js';
import {activate, chose_at, current, lit, picked} from './selection.js';
import {Tag, lines, lines_of} from './tag.js';
import {sees, view} from './view.js';
import {Drawing} from '../drawing.js';
/** Whether a click is that of the right button in Acme, which follows a word: with Cmd, or with Option and Shift. */
const looks = ({altKey, shiftKey, metaKey, ctrlKey}) => altKey ? shiftKey : metaKey || ctrlKey;
/** Returns whether `event` is on the sign after the words of the rendered `heading`. */
function signed(heading, {clientX: x, clientY: y}) {
  const words = new Range(); words.selectNodeContents(heading);
  const last = [...words.getClientRects()].at(-1);
  if (!last) return false;
  const {left, bottom} = heading.getBoundingClientRect();
  // If the words fill the line, the sign is on the next one.
  return (x > last.right && x < last.right + last.height * 1.8 && y > last.top - 6 && y < last.bottom + 6) || (y > last.bottom && y < bottom && x > left && x < left + last.height * 1.8);
}

export class Window extends Body {
  kind = 'window'; name = '';
  constructor(id) {
    super();
    this.id = id; this.tag = new Tag(this);
    const under = event => columns.all.find(({element}) => { const {left, right} = element.getBoundingClientRect(); return event.clientX >= left && event.clientX < right; })?.windows;
    this.status = status(this); this.says = made('says');
    this.element = made('window', made('line', this.knob = handle(this, under), ...this.tag.elements, this.says, this.status), this.body, this.plain, this.writes(), edge(this));
    this.drawing = new Drawing(this, line => write(`${id}/ctl`, line)); this.element.append(this.drawing.element);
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
    // A rendered body is not editable, so typed text goes to the message of a program, or to the end of a text that belongs only to the person.
    this.body.addEventListener('keydown', event => {
      if (event.target !== this.body) return;
      if (event.defaultPrevented || event.key.length !== 1 || event.key === ' ' || event.metaKey || event.ctrlKey || event.altKey) return;
      if (this.input) { event.preventDefault(); this.draft.focus(); document.execCommand('insertText', false, event.key); }
      else if (this.free) { event.preventDefault(); this.compose(event.key); }
    });
    this.body.addEventListener('click', event => {
      const {target} = event;
      if (target.dataset.fold !== undefined && target.parentElement === this.body && this.pressed && signed(target, event)) { this.fold(this.sections[this.elements().indexOf(target)].at, event.altKey); return; }
      // With Option, a press on a link runs its text (see count).
      if (event.altKey && !event.shiftKey) { event.preventDefault(); return; }
      follow(this, event);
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
  /** Takes the state that the program reported, and shows the words for it. The handle has the sign of the state (`view.signs`). */
  works(state, words) { if (this.now === state && this.says.textContent === words) return; this.now = state; this.says.textContent = this.says.title = words; this.element.classList.toggle('works', state === 'works'); }
  /** Reports that the person has seen the result of the program. */
  saw() { if (this.now === 'done' || this.now === 'failed') this.tag.does('seen', ''); }
  /** Makes this window active. Only the active window has a selection. With `named`, the program has named it. */
  choose(named = false) {
    if (current !== this) current?.element?.classList.remove('current');
    const other = current !== this; if (other) current?.saw(); activate(this); this.element.classList.add('current'); if (other) { Tag.mark(); view.draw(); }
    // A command in the tag of the page is for the window where the person is, also after only a click there.
    if (other) { const n = write(`${this.id}/ctl`, `${named ? 'dot' : 'held'} ${JSON.stringify(this.dot)}`); if (!named) chose_at(n); }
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
  /** Returns the position in the source under the mouse. Plain text has none in a browser without `caretPositionFromPoint`. */
  under_mouse({clientX, clientY}) {
    const {typed, under} = this, {offsetNode, offset} = (this.rendered || document.caretPositionFromPoint ? caret(clientX, clientY) : undefined) ?? {}, places = this.places();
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
  /**
   * A window with the output of a program is not taller than its text, but has at least two lines. New text and its height come in the same
   * picture. Otherwise the text would not fit for a moment, and would move and show its scrollbar.
   */
  fit() { const {how} = this, tag = this.tag.room ?? this.element.firstChild.offsetHeight; this.element.style.maxHeight = how === 'tag' ? `${tag}px` : this.fits && !how ? `${tag + Math.max(this.height, 76) + 2}px` : ''; }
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
  /** Whether the tag has the words that the person types for the body. */
  get asking() { return this.tag.mode === 'comment' || this.tag.mode === 'words'; }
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
}
