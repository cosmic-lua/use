// What a window shows: a field with a plain text and its colors, or a rendered text.

import {pictured} from './clipboard.js';
import {made, spot} from './elements.js';
import {room} from './layout.js';
import {seen, write} from './machine.js';
import {Places} from './places.js';
import {COLORS, lit, unpick} from './selection.js';
import {Shown, change, hidden, moved, shifted} from '../folds.js';

/** The text of a window. `Window` adds the tag, the size and what the person does with the mouse. */
export class Body {
  text = ''; latest = ''; rendered = false; held = null; lighted = null;
  constructor() {
    this.body = made('body'); Object.assign(this.body, {ariaLabel: 'Body', tabIndex: 0});
    this.typed = document.createElement('textarea'); this.typed.className = 'typed'; Object.assign(this.typed, {ariaLabel: 'Body', spellcheck: false});
    // The layer with the same text behind the field, because a field cannot show highlights.
    this.under = made('under'); this.under.ariaHidden = 'true'; this.under.inert = true; this.signs = made('signs'); this.plain = made('plain', this.under, this.typed, this.signs);
    this.typed.addEventListener('scroll', () => this.level());
    // A browser's find that ignores `inert` scrolls the colored text to a match. The field follows it, so that its selection and cursor stay on the same words.
    this.under.addEventListener('scroll', () => { if (this.under.scrollTop !== this.leveled) { this.typed.scrollTop = this.under.scrollTop; this.level(); } });
    this.typed.addEventListener('input', event => this.edited(event.isComposing));
    // The selection before a change tells what the change replaced. While an input method works, the field differs from the text that it shows, so each
    // change counts from the text at the start (`base`).
    const picks = () => { this.picked = [this.typed.selectionStart, this.typed.selectionEnd]; };
    // Undo and redo of the browser change other places than the selection.
    this.typed.addEventListener('beforeinput', event => { if (event.inputType.startsWith('history')) this.picked = undefined; else if (!event.isComposing) picks(); });
    this.typed.addEventListener('compositionstart', () => { picks(); if (this.visible.parts.length) this.base = {visible: this.visible, sections: this.sections}; });
    for (const type of ['compositionend', 'blur']) this.typed.addEventListener(type, () => { if (this.base) this.edited(); });
    this.typed.addEventListener('beforeinput', event => { if (this.console && event.inputType === 'insertLineBreak' && !event.isComposing) { event.preventDefault(); this.tag.does('enter', '{"body":true}'); const {length} = this.text; this.held = null; this.point(length, length); lit(); } });
    this.typed.addEventListener('keydown', event => {
      const {key, shiftKey, metaKey, ctrlKey, altKey, isComposing} = event, {tag} = this;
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
      if (!this.visible.parts.some(one => one.from < to && one.to > from)) return;
      event.preventDefault(); event.clipboardData.setData('text/plain', this.text.slice(from, to));
      if (type === 'cut') { const {typed} = this; picks(); typed.setRangeText('', typed.selectionStart, typed.selectionEnd, 'end'); typed.dispatchEvent(new Event('input')); }
    });
    // A drag would move only the visible text.
    this.typed.addEventListener('dragstart', event => { const [from, to] = this.cursor; if (this.visible.parts.some(one => one.from <= to && one.to >= from)) event.preventDefault(); });
    this.signs.addEventListener('mousedown', event => event.preventDefault());
    this.signs.addEventListener('click', event => { const {at} = event.target.dataset; if (at !== undefined) this.fold(+at, event.altKey); });
    new ResizeObserver(() => { this.sign(); this.pitch = undefined; this.trims(); }).observe(this.typed);
  }
  /** Returns the visible range of a selection. */
  shows(held) { return held.range && !held.range.collapsed && (this.rendered ? this.body : this.plain).contains(held.range.startContainer) ? held.range : this.find(held); }
  /** Moves the cursor to the end of the text. */
  write() { const {typed, visible: {last}} = this; typed.setSelectionRange(last, last); typed.scrollTop = typed.scrollHeight; }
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
    if (text.includes('\r')) { this.visible = new Shown(text, []); return; }
    this.visible = new Shown(text, hidden(this.sections));
  }
  /** Returns the end of the line of the source that has the position `at`, or undefined if a collapsed section hides it. */
  line_end(at, text = this.text) { const found = text.indexOf('\n', at), end = found < 0 ? text.length : found; return hidden(this.sections).some(({from, to}) => end > from && end <= to) ? undefined : end; }
  /** Takes what the person typed. While an input method works (`composing`), the text of the field stays as it is. */
  edited(composing) {
    const {typed, text: old, base, picked} = this, {visible, sections} = base ?? this;
    // Without a collapsed section, the field has the whole text. The browser has changed all line breaks in it to `\n`.
    const others = visible.parts.length, edit = others ? visible.typed(typed.value, typed.selectionEnd, picked) : {...(sections.length ? change(old, typed.value) : {from: 0, past: 0, text: ''}), all: typed.value}, {all, from, text} = edit;
    const at = others ? from + text.length : typed.selectionEnd, closed = sections.some(one => one.closed);
    if (!composing) this.base = this.picked = undefined;
    this.held = this.lighted = null; this.slide(old, all); this.text = this.latest = all; this.mapped = null;
    this.sections = old.includes('\r') ? [] : moved(sections, edit); this.look_at(all);
    if (this.visible.text !== typed.value && !composing) { typed.value = this.visible.text; this.point(at, at); }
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
    if (this.drawing.sent.comments.length) this.drawing.draw();
    this.fit(); lit(); this.found(); this.follow_end();
    // The rendered text can come after the state of the window.
    if (this.rendered && this.stays && Math.abs(this.stays.top - this.body.scrollTop) < 1) this.stay(this.stays);
  }
}
