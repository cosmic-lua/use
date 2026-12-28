// Draws the windows that home/apps/windows/main.tl holds, and tells it what the person does. The page has a tag and columns, a column a tag and windows, a window a tag
// and a body. A tag is text, whose words can be commands. Nothing is decided here: what the page changes by itself, it writes to the same paths as any program.

import {Talk} from './talk.js';

/** An element with a class, and what stands in it. */
const made = (name, ...inside) => { const it = document.createElement('div'); it.className = name; it.append(...inside); return it; };

import {askPasskey, makePasskey} from './passkey.mjs';

const machine = new Worker('worker.js', {type: 'module', name: location.search});
// An app on a home screen starts without a network, and the browser does not clear its files by itself.
if (new URLSearchParams(location.search).has('app')) {
  navigator.serviceWorker?.register('offline.js');
  navigator.storage?.persist?.();
}
/** What was written and is not confirmed yet, by its path: what comes for it meanwhile is older. */
const writing = new Map();
/** The last write that the program has done. */
let seen = 0;
let writes = 0;
function write(path, data) {
  // Lines of `ctl` change no text here, so nothing waits for them.
  if (!path.endsWith('/ctl')) writing.set(path, ++writes); else ++writes;
  machine.postMessage({n: writes, path, data});
}

/** Whether the mouse is on a word that has the place `box`. */
const over = (box, {clientX: x, clientY: y}) => x >= box.left - 2 && x <= box.right + 2 && y >= box.top - 2 && y <= box.bottom + 2;
/** Whether one window fills the page, as on a phone (style.css has the same width). */
const small = matchMedia('(max-width: 600px)');
/** Whether the last press was by a finger. */
let finger = false;
addEventListener('pointerdown', event => { finger = event.pointerType === 'touch'; }, true);

/** A word stays a word, so what makes the one under the mouse look like a button lies over it, and lets each press through. */
const button = {
  element: made('button'), tag: null, mouse: null,
  /** Goes to the command of `tag` that the mouse is on, if it is on one. */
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
  words = [];
  static all = new Set();
  /** Colors the words that are commands, in every tag. */
  static mark() {
    button.follow(); const all = [...Tag.all], here = tag => tag.element.parentElement?.matches(':hover, :focus-within, .current > .line');
    CSS.highlights?.set('command', new Highlight(...all.filter(here).flatMap(tag => tag.commands()))); CSS.highlights?.set('quiet', new Highlight(...all.filter(tag => !here(tag)).flatMap(tag => tag.commands())));
  }
  constructor(owner) {
    const element = made('tag');
    Object.assign(element, {contentEditable: 'plaintext-only', role: 'textbox', ariaLabel: 'Tag', spellcheck: false, autocapitalize: 'off', enterKeyHint: 'go'});
    Object.assign(this, {element, owner}); Tag.all.add(this);
    element.addEventListener('input', () => { this.fresh = true; Tag.mark(); write(`${owner.id}/tag`, element.textContent.replaceAll('\n', ' ')); });
    element.addEventListener('keydown', event => {
      if (event.key !== 'Enter' || event.isComposing || event.defaultPrevented) return;
      event.preventDefault();
      this.enter();
    });
    element.addEventListener('pointermove', event => { if (event.pointerType === 'mouse') button.follow(this, event); });
    element.addEventListener('pointerleave', () => { button.leave(); Tag.mark(); });
    for (const type of ['pointerenter', 'focus', 'blur']) element.addEventListener(type, () => Tag.mark());
    for (const [type, down] of [['pointerdown', true], ['pointerup', false], ['pointerleave', false]]) element.addEventListener(type, () => button.element.classList.toggle('down', down));
    // A finger on a command leaves the cursor where it is, so no keyboard comes for that.
    element.addEventListener('mousedown', event => { const word = (finger || event.button === 0) && this.under(event)?.toString(); if (word && (finger || word === 'Talk')) event.preventDefault(); });
    element.addEventListener('click', event => {
      if (finger) {
        const word = this.under(event);
        if (word) this.press(word.toString());
        // What is selected in the window is what the words are about, as after a selection by mouse.
        else if (owner.rendered && owner.held?.text && !owner.asking) owner.begin();
        return;
      }
      // The words go where the cursor was, so it stays there.
      if (this.under(event)?.toString() === 'Talk') { this.press('Talk'); return; }
      const range = getSelection().isCollapsed ? this.at() : undefined, box = range?.getBoundingClientRect();
      // The cursor goes to the nearest word also for a click beside it, which runs nothing.
      if (box && over(box, event)) this.press(range.toString());
    });
  }
  /** The places of the words that are commands, as the program says. */
  commands() {
    const node = this.element.firstChild;
    if (node?.nodeType !== Node.TEXT_NODE) return [];
    return this.words.filter(([, end]) => end <= node.length).map(([start, end]) => {
      const range = new Range(); range.setStart(node, start); range.setEnd(node, end);
      return range;
    });
  }
  /** The command under a finger, which covers more than a mouse does. */
  under({clientX: x, clientY: y}) { return this.commands().find(range => [...range.getClientRects()].some(({left, right, top, bottom}) => x >= left - 4 && x <= right + 4 && y >= top - 6 && y <= bottom + 6)); }
  /** The place of the command that the cursor is in. */
  at() {
    const {focusNode, focusOffset} = getSelection();
    return focusNode ? this.commands().find(range => range.isPointInRange(focusNode, focusOffset)) : undefined;
  }
  /** Says that Enter was pressed, with what the program needs to know what that means: what is selected in the tag, whether the person typed there, and what is selected in the window. */
  enter(note = false) {
    const {owner, element, fresh} = this; if (talk.one === owner) talk.quit();
    const {asking, held} = owner, at = getSelection(), before = new Range(), here = at.rangeCount && element.contains(at.anchorNode) ? at.getRangeAt(0) : undefined;
    before.selectNodeContents(element); if (here) before.setEnd(here.startContainer, here.startOffset);
    const from = before.toString().length;
    write(`${owner.id}/ctl`, `enter ${JSON.stringify({from, to: from + (here ? here.toString().length : 0), note, fresh, asking, held: held && {text: held.text, start: held.start, end: held.end, jumped: held.jumped}})}`);
  }
  /** Runs a line that was typed. */
  run(line) { this.does('run', line); }
  /** Does what a word of the tag or a button in the body is for. */
  press(what) {
    const {owner} = this;
    if (what === 'Back' && owner.kind === 'page') back(); else if (what === 'Talk' && owner.kind !== 'column') speak(owner); else if (what === 'Load_speech') talk.load(owner); else if (what === 'Enter' && owner.kind === 'window') this.enter(); else if (what === 'Note' && owner.kind === 'window') this.enter(true); else if ((what === 'Send' || what === 'Now') && owner.kind === 'window') owner.send(what.toLowerCase()); else this.does('press', what);
  }
  /** Does what a shortcut is for, with the cursor `here` in the tag or not. False says that the keys do what they do in any text. */
  key(what, here) {
    const {owner} = this, window = owner.kind === 'window';
    if (what === 'Back') return back();
    // These are of the text of a tag while the cursor is in it, but where words for a note are to come.
    if (here && (what === 'Undo' || what === 'Redo' || (what === 'All' && !(owner.asking && !this.line)))) return false;
    if (what === 'All') return window && owner.all();
    if (what === 'More' || what === 'Less') return window && owner.grow(what === 'More');
    const send = what === 'Now' ? 'now' : 'send';
    // Words for a note go into the notes first, and then all of those go.
    if ((what === 'Run' || what === 'Now') && window && here && owner.asking && this.line) { this.enter(true); write(`${owner.id}/ctl`, `${send} notes`); return; }
    // It goes from a text to the notes with what is selected, and back from there.
    if (owner.quoting && (what === 'Run' || what === 'Now')) { if (what === 'Now') owner.send('now'); owner.noted(); back(); return; }
    if (what === 'Shell') return window && !owner.rendered && !here && owner.run();
    if (what === 'Run' && window && !owner.free && (!here || owner.asking) && ((owner.held?.text.trim() && !owner.held.jumped) || (owner.rendered && !here))) return owner.quote();
    if (what === 'Run') {
      // Where the tag has the word `Send`, it is that.
      if (this.commands().some(range => range.toString() === 'Send')) return this.press('Send');
      return window && !here && !owner.rendered && owner.run();
    }
    this.press(what);
  }
  does(how, words) { write(`${this.owner.id}/ctl`, `${how} ${words.replaceAll('\n', ' ')}`); }
  /** Puts the cursor where its row begins, but not before the bar. From there it goes to the bar, and then to where the tag begins. */
  begin() {
    const node = this.element.firstChild, bar = /^[^|]*\| ?/.exec(this.element.textContent)?.[0].length ?? 0, at = getSelection();
    if (at.focusNode !== node) return;
    const was = at.focusOffset; at.modify('move', 'backward', 'lineboundary');
    const row = at.focusNode === node ? at.focusOffset : 0;
    if (was > bar && row < bar) at.collapse(node, bar);
    else if (row === was) at.collapse(node, was > bar ? bar : 0);
  }
  /** What stands after the bar. */
  get line() { return this.element.textContent.split('|').slice(1).join('|').trim(); }
  /** Puts `line` after the bar, with the cursor at its end if it is to come here. */
  put(line, cursor = true) {
    const {element} = this;
    element.textContent = `${element.textContent.split('|')[0].trimEnd()} | ${line}`;
    if (cursor) { element.focus(); getSelection().collapse(element.firstChild, element.firstChild.data.length); }
    element.dispatchEvent(new Event('input')); this.fresh = false;
  }
  set(text) {
    const {element} = this, old = element.textContent, at = getSelection();
    if (old === text) return;
    const inside = at.isCollapsed && element.contains(at.focusNode) && at.focusNode.nodeType === Node.TEXT_NODE ? at.focusOffset : -1;
    element.textContent = text;
    if (inside >= 0) {
      let same = 0;
      while (same < inside && old[same] === text[same]) same++;
      // The cursor stays beside the words that it was beside.
      at.collapse(element.firstChild ?? element, Math.max(0, Math.min(text.length, same === inside ? inside : inside + text.length - old.length)));
    }
    Tag.mark();
  }
  gone() { Tag.all.delete(this); if (button.tag === this) button.leave(); Tag.mark(); }
}

/** Parts that share the room of one element: windows below one another, or columns side by side. */
class Parts {
  constructor(across) { Object.assign(this, {across, element: made('parts'), all: []}); }
  /** The least size of a part, as style.css has it. */
  get least() { return this.across ? parseFloat(getComputedStyle(this.element.firstElementChild ?? this.element).minWidth) || 120 : 34; }
  /** Where the parts begin, and the room that they share, in pixels. */
  get box() { const {left, top, width, height} = this.element.getBoundingClientRect(); return this.across ? {start: left - this.element.scrollLeft, room: width} : {start: top, room: height}; }
  /** Lays the parts out in the order `all`, each with its `size` as a share. */
  lay() {
    this.all.forEach((part, at) => {
      part.within = this; part.element.style.flex = `${Math.max(part.size, .001) * 1000} 1 0`; // Shares below 1 in all would leave room blank.
      if (this.element.children[at] !== part.element) {
        // An element that is moved forgets how far it was scrolled.
        const scrolled = [...part.element.querySelectorAll('.body')].map(body => [body, body.scrollTop]);
        this.element.insertBefore(part.element, this.element.children[at] ?? null);
        for (const [body, top] of scrolled) body.scrollTop = top;
      }
    });
  }
  /** Sets each size to what it is now, in pixels. */
  measure() { for (const part of this.all) { const box = part.element.getBoundingClientRect(); part.size = this.across ? box.width : box.height; } }
  /** Takes `part` out. The one before it gets its room, or the one after. */
  remove(part) {
    const at = this.all.indexOf(part);
    this.all.splice(at, 1);
    const next = this.all[Math.max(at - 1, 0)];
    if (next) next.size += part.size;
  }
  /** Puts `part` in at `place`, in pixels of the screen: it takes the rest of the part there. */
  put(part, place) {
    const {start, room} = this.box, {least} = this, total = this.all.reduce((sum, one) => sum + one.size, 0);
    if (total === 0) { part.size = room; this.all.push(part); return; }
    let from = start;
    if (place < start + least / 2) {
      const first = this.all[0], most = first.size - least;
      part.size = Math.max(Math.min(part.size, most), least); first.size = Math.max(first.size - part.size, least); this.all.unshift(part);
      return;
    }
    const at = this.all.findIndex((one, n) => { if (place < from + one.size || n === this.all.length - 1) return true; from += one.size; return false; });
    const over = this.all[at], whole = over.size;
    over.size = Math.max(Math.min(place - from, whole - least), least); part.size = Math.max(whole - over.size, least);
    this.all.splice(at + 1, 0, part);
  }
  /** Gives `part` all the room that the others can spare, or each the same where it has that. */
  most(part) {
    this.measure();
    const {least} = this, spare = this.all.every(one => one === part || one.size <= least + 1);
    for (const one of this.all) one.size = spare ? 1 : one === part ? Math.max(this.box.room - least * (this.all.length - 1), least) : least;
    this.lay(); keep();
  }
}

/** The box by which `part` is dragged. `into(event)` says which Parts are under the pointer. */
function handle(part, into) {
  const box = document.createElement('button'); box.className = 'handle'; box.ariaLabel = 'Drag to move, click for more room';
  box.addEventListener('pointerdown', down => {
    if (down.button !== 0) return;
    down.preventDefault();
    const drag = new AbortController(), {signal} = drag, before = new Map();
    let moved = false;
    const hold = parts => { if (!before.has(parts)) { parts.measure(); before.set(parts, parts.all.map(one => [one, one.size])); } };
    hold(part.within);
    // From the start each time, so that the way there leaves nothing behind.
    const back = () => { for (const [parts, was] of before) { parts.all = was.map(([one, size]) => { one.size = size; return one; }); } };
    // At the side of a page that has more columns than it shows, the page scrolls on.
    let last; const strip = columns.element, onward = setInterval(() => {
      if (!moved || small.matches) return;
      const {left, right} = strip.getBoundingClientRect(), by = last.clientX > right - 40 ? 12 : last.clientX < left + 40 ? -12 : 0, was = strip.scrollLeft;
      if (by) { strip.scrollLeft += by; if (strip.scrollLeft !== was) move(last); }
    }, 16);
    const end = () => { clearInterval(onward); drag.abort(); document.documentElement.classList.remove('dragging'); box.classList.remove('held'); };
    const move = event => {
      last = event;
      if (!moved && Math.hypot(event.clientX - down.clientX, event.clientY - down.clientY) < 4) return;
      moved = true; document.documentElement.classList.add('dragging'); box.classList.add('held');
      const to = into(event) ?? part.within;
      hold(to); back();
      const from = [...before].find(([, was]) => was.some(([one]) => one === part))[0];
      if (from.all.length > 1 || from !== to) { from.remove(part); to.put(part, to.across ? event.clientX : event.clientY); }
      for (const parts of before.keys()) parts.lay();
    };
    addEventListener('pointermove', move, {signal});
    addEventListener('pointerup', () => { end(); if (moved) keep(); else part.within.most(part); }, {signal});
    addEventListener('pointercancel', () => { end(); back(); for (const parts of before.keys()) parts.lay(); }, {signal});
  });
  box.addEventListener('keydown', event => { if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); part.within.most(part); } });
  return box;
}

/** The line between `part` and the one before it, by which the room of the two is shared. */
function edge(part) {
  const line = made('edge');
  line.addEventListener('pointerdown', down => {
    const {within} = part, {across, all, least} = within, before = all[all.indexOf(part) - 1];
    if (down.button !== 0 || !before) return;
    down.preventDefault(); line.setPointerCapture(down.pointerId); within.measure();
    const drag = new AbortController(), {signal} = drag, was = before.size, both = was + part.size, at = event => across ? event.clientX : event.clientY;
    line.classList.add('held'); before.sized = part.sized = true;
    for (const one of [before, part]) one.element.style.maxHeight = '';
    line.addEventListener('pointermove', event => { before.size = Math.max(least, Math.min(both - least, was + at(event) - at(down))); part.size = both - before.size; within.lay(); }, {signal});
    for (const type of ['pointerup', 'pointercancel']) line.addEventListener(type, () => { drag.abort(); line.classList.remove('held'); keep(); }, {signal});
  });
  return line;
}

const columns = new Parts(true);
/** Every part of the page, by its id. */
const parts = new Map();

/** Tells how much room there is, by which windows.tl places a new window: the height for windows of each column, and of each window its tag and its whole text. */
let telling;
function room() {
  clearTimeout(telling);
  telling = setTimeout(() => {
    // What a program printed takes no more room than its text, with two lines at least.
    for (const part of parts.values()) if (part.kind === 'window') part.element.style.maxHeight = part.fits && !part.sized ? `${part.element.firstChild.offsetHeight + Math.max(part.height, 76) + 2}px` : '';
    const all = [...parts.values()].map(part => part.kind === 'column' ? {id: part.id, height: part.windows.element.clientHeight} : {id: part.id, tag: part.element.firstChild.offsetHeight, text: part.height});
    write('page/room', JSON.stringify({width: columns.element.clientWidth, zone: Intl.DateTimeFormat().resolvedOptions().timeZone, parts: all}));
  }, 60);
}
new ResizeObserver(room).observe(columns.element);
/** Writes where the windows stand now. */
function keep() {
  room();
  const share = ({id, size}) => ({id, size: Math.max(size, .001)});
  write('page/layout', JSON.stringify(columns.all.map(column => ({...share(column), windows: column.windows.all.map(share)}))));
}

class Column {
  kind = 'column';
  constructor(id) {
    this.id = id; this.tag = new Tag(this); this.windows = new Parts(false);
    this.element = made('column', made('line', handle(this, () => columns), this.tag.element), this.windows.element, edge(this));
  }
}

/** The letters and digits of `text`, which Markdown shows as they are, and the place of each. */
function letters(text) {
  const at = []; let bare = '';
  for (let n = 0; n < text.length; n++) { const code = text.charCodeAt(n); if (code > 160 || (code > 47 && code < 58) || (code > 64 && code < 91) || (code > 96 && code < 123)) { bare += text[n]; at.push(n); } }
  return {bare, at};
}
/**
 * Where each letter that `root` shows comes from in `source`, so that an address means the same in a window that is rendered and in one that is not.
 * What is shown comes in the order of the source, so each piece is looked for after the one before.
 */
class Places {
  pieces = []; shown = '';
  constructor(root, source) {
    this.of = source;
    const {bare, at} = letters(source), walk = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, node => node.nodeType === Node.TEXT_NODE ? NodeFilter.FILTER_ACCEPT : node.localName === 'svg' || node.matches('.block summary') ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_SKIP);
    let from = 0;
    for (let node; (node = walk.nextNode());) {
      const its = letters(node.data), found = its.bare ? bare.indexOf(its.bare, from) : -1;
      if (found < 0) { this.pieces.push({node, in: [], of: [], first: this.shown.length}); continue; }
      from = found + its.bare.length;
      this.pieces.push({node, in: its.at, of: at.slice(found, from), first: this.shown.length}); this.shown += its.bare;
    }
  }
  /** The place in the source of the place `offset` in `node`. */
  from(node, offset) {
    const range = new Range(); range.setStart(node, offset);
    let before = -1, after = this.of.length;
    for (const {node: its, in: inside, of} of this.pieces) for (const [k, n] of inside.entries()) {
      if (range.comparePoint(its, n) < 0) { before = of[k]; continue; }
      if (its === node && n === offset) return of[k];
      after = of[k]; const sign = node.data?.[offset], found = sign?.trim() ? this.of.indexOf(sign, before + 1) : -1;
      return found >= 0 && found < after ? found : after;
    }
    return Math.max(before, 0);
  }
  /** Has `range`, whose letters are those from `first` to `last` of the source, take the marks beside them that show too and are in the source from `start` to `end`. */
  marks(range, first, last, start, end) {
    const all = this.pieces.map(({node}) => node), space = /\s/, letter = one => letters(one).bare;
    for (const [step, node, offset, set] of [[1, range.endContainer, range.endOffset, 'setEnd'], [-1, range.startContainer, range.startOffset, 'setStart']]) {
      let rest = step > 0 ? this.of.slice(last + 1, end) : [...this.of.slice(start, first)].reverse().join('');
      let at = all.indexOf(node), n = step > 0 ? offset : offset - 1;
      while (rest && all[at]) {
        const {data} = all[at], sign = data[n];
        if (sign === undefined) { at += step; n = step > 0 ? 0 : (all[at]?.length ?? 0) - 1; continue; }
        if (!space.test(sign)) {
          const found = letter(sign) ? -1 : rest.indexOf(sign);
          if (found < 0) break;
          rest = rest.slice(found + 1); range[set](all[at], step > 0 ? n + 1 : n);
        }
        n += step;
      }
    }
    return range;
  }
  /** The part of the source that `range` shows, as `{start, end}`. */
  source(range) {
    let start, end;
    for (const {node, in: inside, of} of this.pieces) {
      if (!range.intersectsNode(node)) continue;
      const from = node === range.startContainer ? range.startOffset : 0, to = node === range.endContainer ? range.endOffset : node.length;
      inside.forEach((n, k) => { if (n >= from && n < to) { start ??= of[k]; end = of[k] + 1; } });
    }
    return start === undefined ? {} : {start, end};
  }
  /** What shows the letters for which `wanted(place in the source, place in what is shown)` holds. */
  range(wanted) {
    const range = new Range(); let some = false;
    for (const {node, in: inside, of, first} of this.pieces) inside.forEach((n, k) => {
      if (!wanted(of[k], first + k)) return;
      if (!some) { range.setStart(node, n); some = true; }
      range.setEnd(node, n + 1);
    });
    return some ? range : undefined;
  }
  /** Where `text` shows: at `start` to `end` of the source, or else at the nearest place that has it. */
  find({text = '', start, end}) {
    let first, last;
    const {bare} = letters(text), range = end === undefined ? undefined : this.range(of => { const its = of >= start && of < end; if (its) { first ??= of; last = of; } return its; });
    if (range) this.marks(range, first, last, start, end);
    if (range && (!bare || letters(range.toString()).bare === bare)) return range;
    if (!bare) return undefined;
    const near = start === undefined ? 0 : this.pieces.findLast(({of}) => of[0] <= start)?.first ?? 0, {shown} = this;
    let best = -1;
    for (let at = shown.indexOf(bare); at >= 0; at = shown.indexOf(bare, at + 1)) if (best < 0 || Math.abs(at - near) < Math.abs(best - near)) best = at;
    return best < 0 ? undefined : this.range((_, at) => at >= best && at < best + bare.length);
  }
}

// Where the person is. A jump is a step in the history of the browser, so its Back and Forward go along the jumps. The program knows where each one went.
let current;
const step = () => history.state?.step ?? 0;
/** Goes to the window `to`: `go` does that. */
function jump(to, go) {
  const from = parts.has(current?.id) ? current.where() : undefined, n = step();
  go(); to.box.focus(); to.choose(); sees(to);
  if (!from) return;
  history.pushState({step: n + 1}, '');
  write('page/ctl', `jumped ${JSON.stringify({n, from, to: to.where()})}`);
}
function back() { if (step() > 0) history.back(); }
addEventListener('popstate', () => write('page/ctl', `go ${step()}`));
/** Whether a window of that name shows what a program prints. */
const prints = name => /(^|\/)\+[^/]*$/.test(name);

/** Colors what is selected in each window, which stays so while the cursor is in a tag, and what a program marked. */
function lit() {
  const all = [...parts.values()].filter(one => one.kind === 'window' && (one.held || one.marks));
  CSS.highlights?.set('held', new Highlight(...all.map(one => one.held && one.shows(one.held)).filter(Boolean)));
  CSS.highlights?.set('marked', new Highlight(...all.flatMap(one => one.marks.split(/\n{2,}/).map(mark => {
    // A mark is a text, after its place in the source where that is known: `#120,#140 the text`.
    const [, start, end, text] = mark.match(/^#(\d+),#(\d+) (.*)$/s) ?? [];
    return one.find(start ? {start: +start, end: +end, text} : {text: mark});
  })).filter(Boolean)));
  CSS.highlights?.set('new', new Highlight(...[...parts.values()].map(one => one.lighted && one.find(one.lighted)).filter(Boolean)));
}

/** What keys do, by their names such as `cmd+shift+z`: the person's file `shortcuts`, as shortcuts.tl reads it. */
let shortcuts = {};
/** A Mac has the keys of readline with Ctrl in each text, such as Ctrl+E and Ctrl+K, so there Ctrl is not Cmd. */
const mac = /^(Mac|iP)/.test(navigator.platform);
/** On a Mac Ctrl+A and Ctrl+E go to where the row begins and ends, also where a long line only wraps there. The Mac itself would go to the ends of the line. */
if (mac) document.addEventListener('keydown', event => {
  const {key, target} = event;
  if (event.defaultPrevented || !event.ctrlKey || event.metaKey || event.altKey || event.shiftKey || (key !== 'a' && key !== 'e') || !(target.isContentEditable || target.matches?.('textarea, input'))) return;
  event.preventDefault();
  const tag = key === 'a' && (target === page.tag.element ? page : [...parts.values()].find(one => one.tag.element === target))?.tag;
  if (tag) tag.begin(); else getSelection().modify('move', key === 'a' ? 'backward' : 'forward', 'lineboundary');
});
/** What the keys of `event` do. Cmd in the file is also Ctrl, but on a Mac. */
function shortcut({key, code, metaKey, ctrlKey, altKey, shiftKey}) {
  // With Option a letter types a sign, and with Shift a digit.
  const plain = code.match(/^Key(.)$|^Digit(.)$/), name = ((altKey || /^D/.test(code)) && plain ? plain[1] ?? plain[2] : code === 'Space' ? ' ' : key).toLowerCase();
  const held = first => [first, altKey && 'alt', shiftKey && 'shift', name].filter(Boolean).join('+');
  return (ctrlKey && !metaKey ? shortcuts[held('ctrl')] : undefined) ?? (mac && ctrlKey ? undefined : shortcuts[held((metaKey || ctrlKey) && 'cmd')]);
}
// Shortcuts are for the tag or the window where the cursor is, or with the cursor nowhere for the window where the person was.
addEventListener('keydown', event => {
  if (event.isComposing) return;
  const does = shortcut(event), at = document.activeElement, tag = [...Tag.all].find(one => one.element === at);
  if (!does || at.className === 'secret') return;
  const owner = tag?.owner ?? (parts.has(current?.id) ? current : page);
  if (owner.tag.key(does, Boolean(tag)) !== false) event.preventDefault();
}, true);
// The cursor is in the tag after a selection, so a copy is of what was selected.
addEventListener('copy', event => {
  const {held, tag} = current ?? {};
  if (!held?.text || document.activeElement !== tag.element || !getSelection().isCollapsed) return;
  let {text} = held;
  if (current.rendered && held.range) {
    // Only a selection of the browser has the lines of what shows, so there is one for a moment.
    const at = getSelection(), {focusNode, focusOffset} = at;
    at.removeAllRanges(); at.addRange(held.range); text = at.toString() || text; at.collapse(focusNode, focusOffset);
  }
  event.preventDefault(); event.clipboardData.setData('text/plain', text);
});

/** The places of each kind of word in every window, which style.css colors. */
const COLORS = Object.fromEntries(['comment', 'constant', 'function', 'keyword', 'number', 'operator', 'property', 'string', 'type', 'emphasis', 'heading', 'link', 'mark', 'quote', 'strong'].map(kind => { const all = new Highlight(); all.priority = -1; CSS.highlights?.set(`c-${kind}`, all); return [kind, all]; }));

class Window {
  kind = 'window'; text = ''; latest = ''; rendered = false; marks = ''; held = null; asking = null; lighted = null;
  constructor(id) {
    this.id = id; this.tag = new Tag(this);
    this.body = made('body'); Object.assign(this.body, {ariaLabel: 'Body', tabIndex: 0});
    this.typed = document.createElement('textarea'); this.typed.className = 'typed'; Object.assign(this.typed, {ariaLabel: 'Body', spellcheck: false});
    // The same text behind the field, since a highlight cannot show in a field.
    this.under = made('under'); this.under.ariaHidden = 'true'; this.plain = made('plain', this.under, this.typed);
    const under = event => columns.all.find(({element}) => { const {left, right} = element.getBoundingClientRect(); return event.clientX >= left && event.clientX < right; })?.windows;
    this.status = made('status'); this.status.addEventListener('click', event => this.follow(event));
    this.element = made('window', made('line', handle(this, under), this.tag.element, this.status), this.body, this.plain, edge(this));
    this.tag.element.addEventListener('focusout', () => {
      // Without words the line that stood there comes back.
      if (this.asking && !this.tag.line) { const {line} = this.asking; this.asking = null; this.tag.put(line, false); }
    });
    this.typed.addEventListener('scroll', () => { this.under.scrollTop = this.typed.scrollTop; });
    this.typed.addEventListener('input', () => { this.text = this.latest = this.typed.value; this.held = this.lighted = null; this.mapped = null; write(`${id}/body`, this.text); if (this.colored) this.mirror(); lit(); });
    for (const type of ['focusin', 'pointerdown']) this.element.addEventListener(type, () => { this.choose(); });
    this.body.addEventListener('pointerdown', event => {
      // With Shift a click takes the selection further, which the cursor had left.
      const from = event.shiftKey && this.held && this.find(this.held);
      if (from) getSelection().setBaseAndExtent(from.startContainer, from.startOffset, from.endContainer, from.endOffset);
      this.before = this.held; this.held = null; lit();
    });
    // What a program prints is followed while its end is about in sight, until the person goes up from there. A smaller window has the same end.
    this.follows = true;
    for (const box of [this.body, this.typed]) {
      let top = 0; box.addEventListener('scroll', () => { if (box === this.box) { if (this.near) this.follows = true; else if (box.scrollTop < top) this.follows = false; } top = box.scrollTop; });
      new ResizeObserver(() => { if (box === this.box) this.follow_end(); }).observe(box);
    }
    // Where the person is in the text is kept, for when it is shown again.
    let telling;
    for (const box of [this.body, this.typed]) box.addEventListener('scroll', () => { clearTimeout(telling); telling = setTimeout(() => { if (parts.has(id)) write(`${id}/where`, JSON.stringify(this.where())); }, 150); });
    for (const box of [this.body, this.typed]) box.addEventListener('mousedown', event => this.count(event));
    document.addEventListener('selectionchange', () => {
      if (this.selected()) this.hold();
    });
    const hold = () => {
      const {value, selectionStart: from, selectionEnd: to} = this.typed;
      this.held = from === to ? null : {text: value.slice(from, to), start: from, end: to}; lit();
    };
    for (const type of ['select', 'keyup', 'pointerup']) this.typed.addEventListener(type, hold);
    // In a text that is not rendered, Cmd or Ctrl and a click follows the word there.
    this.typed.addEventListener('click', event => {
      if (!(event.metaKey || event.ctrlKey)) return;
      write(`${id}/ctl`, `look ${this.typed.selectionStart}`);
    });
    this.typed.addEventListener('pointerdown', () => { this.before = this.held; this.held = null; lit(); });
    // A rendered body takes no text, so what is typed there goes to the tag: point, then talk.
    this.body.addEventListener('keydown', event => {
      if (event.target !== this.body) return;
      if (event.defaultPrevented || event.key.length !== 1 || event.key === ' ' || event.metaKey || event.ctrlKey || event.altKey) return;
      event.preventDefault();
      // In a text that is the person's alone typing goes on at the end, but where something is selected.
      if (this.free && !this.held) this.compose(event.key); else this.begin(event.key);
    });
    this.body.addEventListener('click', event => {
      const time = event.target.closest('time');
      if (time && getSelection().isCollapsed) write(`${id}/ctl`, `whole ${time.dateTime}`);
      this.follow(event);
    });
    // A press on what is selected begins a new selection. A browser would drag those words instead.
    this.body.addEventListener('pointerdown', event => { if (event.pointerType === 'mouse' && event.button === 0 && !event.shiftKey && !event.target.closest('input') && !getSelection().isCollapsed) getSelection().removeAllRanges(); });
    // What the person changes in a block goes into the text.
    this.body.addEventListener('input', event => this.changed(event.target));
    this.body.addEventListener('submit', event => event.preventDefault());
    // Cmd or Ctrl and a click follows any word, or what is selected there.
    this.body.addEventListener('pointerdown', event => {
      if (!(event.metaKey || event.ctrlKey) || event.target.closest('a')) return;
      const at = this.under_mouse(event);
      if (at !== undefined) { event.preventDefault(); write(`${id}/ctl`, `look ${at}`); }
    });
  }
  /** Says that the person changed a part of a block: which piece of the text it is, and what is there now. */
  changed(part) {
    const {block} = part.closest('.block')?.dataset ?? {}, {from, was, name, on, off, now} = part.dataset;
    if (!block || from === undefined) return;
    const is = part.type === 'checkbox' ? part.checked ? on : off : now ?? part.value;
    if (is === was) return;
    this.telling = writes + 1; write(`${this.id}/ctl`, `change ${JSON.stringify({block: +block, from: +from, was, now: is, name})}`);
    // What is typed next takes the place of this.
    part.dataset.was = is;
  }
  /** Goes where a link in the body or the status leads, or does what it is for. */
  follow(event) {
    const link = event.target.closest('a'), to = link?.getAttribute('href');
    if (!to) return;
    event.preventDefault();
    if (to.startsWith('!')) this.tag.press(decodeURIComponent(to.slice(1)));
    else write(`${this.id}/ctl`, `plumb ${link.dataset.open ?? (/^(https?|mailto):/.test(to) ? to : to.replace(/^\.\//, '').replace(/^[^#]*/, decodeURIComponent))}`);
  }
  /** Makes this the window where the person is, the one whose text can be selected. */
  choose() {
    if (current !== this) current?.element?.classList.remove('current');
    const other = current !== this; if (other && current?.quoting) current.noted(); current = this; this.element.classList.add('current'); if (other) Tag.mark();
  }
  /** Whether something is selected in the rendered text. A selection that began here ends here too, wherever the mouse is. */
  selected() {
    const at = getSelection(), {body} = this;
    if (at.isCollapsed || !body.contains(at.anchorNode)) return false;
    if (!body.contains(at.focusNode)) at.extend(body, body.compareDocumentPosition(at.focusNode) & Node.DOCUMENT_POSITION_FOLLOWING ? body.childNodes.length : 0);
    return !at.isCollapsed;
  }
  /** Takes what is selected in the rendered text. */
  hold(range = getSelection().getRangeAt(0).cloneRange()) {
    const {range: was} = this.held ?? {};
    // What was selected by its place in the text is known better than by what shows.
    if (was && was.startContainer === range.startContainer && was.startOffset === range.startOffset && was.endContainer === range.endContainer && was.endOffset === range.endOffset) return;
    this.held = {text: range.toString(), ...this.places().source(range), range}; lit();
  }
  /** The place in the text that is under the mouse. */
  under_mouse({clientX, clientY}) {
    const {typed, under, text} = this, {offsetNode, offset} = document.caretPositionFromPoint?.(clientX, clientY) ?? {}, places = this.places();
    let node = offsetNode, at = offset;
    if (!this.rendered) { if (node && node !== typed) return undefined; if (!node) at = typed.selectionStart; node = under.firstChild; }
    if (!node || !(this.rendered ? this.body : under).contains(node)) return undefined;
    // The cursor goes to the nearer side of a letter, and the letter is what is meant.
    if (at > 0 && node.nodeType === Node.TEXT_NODE && /\S/.test(node.data[at - 1] ?? '')) {
      const range = new Range(); range.setStart(node, at - 1); range.setEnd(node, at);
      const {left, right, top, bottom} = range.getBoundingClientRect();
      if (clientX >= left && clientX < right && clientY >= top && clientY <= bottom) at--;
    }
    return this.rendered ? places.from(node, at, text) : at;
  }
  /** Takes the second click at a place and those after it. The mouse, moved with the button down, takes more of the same. units.tl says what is a word, a sentence or more. */
  count(event) {
    if (event.button !== 0) return;
    this.clicked = null;
    // With Shift a click goes on from a whole thing, such as a sentence, up to the end of another one. Where single letters were selected, the browser does that.
    const {before, whole} = this, reach = event.shiftKey && before && whole && before.start === whole.start && before.end === whole.end;
    const at = event.detail < 2 && !reach ? undefined : this.under_mouse(event);
    if (at === undefined) return;
    event.preventDefault();
    const its = this.clicked = {down: true, to: at};
    write(`${this.id}/ctl`, reach ? `reach ${at}` : `select ${at} ${event.detail}`);
    const move = moved => {
      const to = this.under_mouse(moved);
      if (to === undefined || to === its.to) return;
      its.to = to; write(`${this.id}/ctl`, reach ? `reach ${to}` : `select ${at} ${event.detail} ${to}`);
    };
    addEventListener('mousemove', move); addEventListener('mouseup', () => {
      removeEventListener('mousemove', move); its.down = false;
      // The browser puts the cursor where a click in a selection ends.
      if (!this.rendered && its.last) setTimeout(() => this.take(its.last));
    }, {once: true});
  }
  /** Selects a part of the text, as the program says. What a click asked for is taken only while no other click came after it. */
  chosen(part, mine) {
    const {clicked, growing} = this;
    if (mine && !clicked && !growing) return;
    if (clicked) clicked.last = part;
    this.growing = false; this.whole = part; this.take(part);
  }
  /** Selects a part of the text. While words are typed in the tag, the cursor stays there. */
  take({start, end}) {
    const away = document.activeElement === this.tag.element, range = this.places().find({start, end});
    if (!range) return;
    if (!this.rendered) { if (!away) { this.typed.focus({preventScroll: true}); this.typed.setSelectionRange(start, end); } }
    else if (!away) getSelection().setBaseAndExtent(range.startContainer, range.startOffset, range.endContainer, range.endOffset);
    this.held = {text: this.rendered ? range.toString() : this.text.slice(start, end), start, end, range}; lit();
  }
  /** Asks for the next larger thing, or for the one before. */
  grow(more) {
    const {typed} = this, at = getSelection();
    let {start, end} = this.held ?? (this.rendered ? {} : {start: typed.selectionStart, end: typed.selectionEnd});
    if (start === undefined && this.rendered && this.body.contains(at.anchorNode)) start = end = this.places().from(at.anchorNode, at.anchorOffset, this.text);
    if (start === undefined) return;
    this.growing = true; write(`${this.id}/ctl`, more ? `more ${start} ${end}` : 'less');
  }
  /** Where a selection shows. */
  shows(held) { return held.range?.startContainer.isConnected && !held.range.collapsed ? held.range : this.find(held); }
  /** Selects all of the text. */
  /** Runs the line at the cursor, or what is selected. */
  run() {
    const {value, selectionStart: from, selectionEnd: to} = this.typed;
    const line = from === to ? value.slice(value.lastIndexOf('\n', from - 1) + 1).split('\n')[0] : value.slice(from, to);
    if (line.trim()) this.tag.run(line.trim());
  }
  /** Gives what is selected, or else all of the text, to the program that reads it. A text that is the person's alone is empty at once, so what is typed next is not part of it. */
  send(how) {
    const {held, typed} = this;
    if (held?.text) { write(`${this.id}/ctl`, `${how} ${JSON.stringify({text: held.text, start: held.start, end: held.end})}`); this.held = null; if (!this.rendered) typed.setSelectionRange(typed.selectionEnd, typed.selectionEnd); lit(); return; }
    if (this.free && !this.rendered && typed.value) { typed.value = this.text = this.latest = ''; this.mapped = null; if (this.colored) this.mirror(); lit(); }
    write(`${this.id}/ctl`, how);
  }
  /** Has the text be one to type in, and types `letters` at its end. */
  compose(letters) {
    if (this.letters === undefined) { this.letters = ''; write(`${this.id}/ctl`, 'edit'); }
    this.letters += letters;
  }
  all() {
    if (!this.rendered) { this.typed.focus(); this.typed.select(); return; }
    this.body.focus(); getSelection().selectAllChildren(this.body);
  }
  /** Where words that are said go: where typed ones would. */
  hears() {
    const {typed, rendered, free, held, tag} = this, inside = document.activeElement === typed;
    if (inside || (free && !this.asking && !held?.text)) { const end = this.latest.length; return inside ? {body: true, start: typed.selectionStart, end: typed.selectionEnd} : {body: true, start: end, end}; }
    // They are about what is selected.
    if (held?.text && !held.jumped && !this.asking) { this.asking = {line: tag.line}; tag.put('', !finger); }
    const place = {fresh: tag.fresh || Boolean(this.asking), asking: Boolean(this.asking)}; tag.fresh = true;
    return place;
  }
  /** The last words are there: the cursor goes behind them. On a phone that would bring the keyboard. */
  said(body, at) {
    if (body) { if (document.activeElement === this.typed) this.typed.setSelectionRange(at, at); return; }
    const {element} = this.tag; this.tag.fresh = true;
    if (!finger) { element.focus(); getSelection().collapse(element.firstChild, element.firstChild.data.length); }
  }
  /** Puts what is selected into the notes, and goes there to write about it. With nothing selected it only goes there. */
  quote() {
    const {held, asking, tag, typed} = this, {text, start, end} = held?.jumped ? {} : held ?? {};
    write(`${this.id}/ctl`, `quote ${JSON.stringify({text, start, end})}`);
    if (asking) { this.asking = null; tag.put(asking.line, false); }
    if (!text) return;
    this.held = null; if (!this.rendered) typed.setSelectionRange(end, end); lit();
  }
  /** The words below a quote are there. */
  noted() { this.quoting = false; if (parts.has(this.id)) write(`${this.id}/ctl`, 'noted'); }
  /** Goes to the end of the text, to write there. */
  write() { const {typed} = this; typed.setSelectionRange(typed.value.length, typed.value.length); typed.scrollTop = typed.scrollHeight; }
  /** What the window is called, as the program says. */
  name = '';
  get box() { return this.rendered ? this.body : this.typed; }
  /** How high the whole text is. */
  get height() {
    const {box, body, under} = this;
    if (box.scrollHeight > box.clientHeight + 1) return box.scrollHeight;
    if (this.rendered) return body.lastElementChild ? body.lastElementChild.getBoundingClientRect().bottom - body.getBoundingClientRect().top + body.scrollTop + 14 : 14;
    this.mirror();
    const range = new Range(); range.selectNodeContents(under);
    return range.getBoundingClientRect().height + 28;
  }
  /** Where the person is in this window: what is selected, and what is in sight. */
  where() { const {held} = this; return {id: this.id, name: this.name, held: held && {text: held.text, start: held.start, end: held.end}, top: this.box.scrollTop}; }
  /** Goes to such a place. */
  back({held, top}, cursor = true) {
    if (cursor) { this.box.focus(); this.choose(); }
    if (held && !this.rendered && this.text.slice(held.start, held.end) === held.text) this.typed.setSelectionRange(held.start, held.end);
    this.held = held; this.box.scrollTop = top; lit();
  }
  /** Has the tag take words, which begin with `text`. The line that stood there comes back after them. */
  begin(text = '', note = false) { this.asking ??= {line: this.tag.line}; this.asking.note ||= note; this.tag.put(text); }
  /** What the program made of Enter: `run` a line, a `note`, after which `line` stands in the tag again, or to `ask` for the words of a note. */
  entered(as, line) {
    if (as === 'ask') return this.begin('', true);
    this.asking = null; this.tag.fresh = false;
    if (as !== 'note') return;
    this.held = null; lit(); this.tag.put(line, false);
    // After a note the reading goes on.
    this.box.focus();
  }
  /** Which letter shown comes from where in the text. */
  places() {
    if (!this.rendered) this.mirror();
    return this.mapped ??= new Places(this.rendered ? this.body : this.under, this.text);
  }
  /** Where a part of the text shows. */
  find(part) {
    const {start, end, text} = part;
    if (this.rendered || start === undefined || !text || this.text.slice(start, end) !== text) return this.places().find(part);
    this.mirror();
    const range = new Range(); range.setStart(this.under.firstChild, start); range.setEnd(this.under.firstChild, end);
    return range;
  }
  mark(marks) { this.marks = marks; lit(); }
  /** Selects a part of the text, and brings it in sight. */
  show(start, end) {
    const text = this.text.slice(start, end), at = this.find({start, end, ...(this.rendered ? {} : {text})});
    if (!at) return;
    this.held = {start, end, text: this.rendered ? at.toString() : text, jumped: true};
    if (!this.rendered) this.typed.setSelectionRange(start, end);
    lit(); this.sight(at);
  }
  /** Scrolls to what `range` shows, unless it is in sight. */
  sight(range) {
    const fold = range.startContainer.parentElement?.closest('details'); if (fold) fold.open = true;
    const {box} = this, {top, bottom} = box.getBoundingClientRect(), its = range.getBoundingClientRect();
    if (its.top < top || its.bottom > bottom) box.scrollTop += its.top - top - 60;
  }
  /** Shows for a moment what somebody else changed: the new words, or a line where a text is gone. */
  light(start, end) {
    const {text, box} = this, cursor = document.activeElement === this.typed;
    if (cursor) this.typed.setSelectionRange(end, end);
    this.held = null; this.gone?.remove();
    if (start < end) {
      // Whole words.
      while (start > 0 && /\S/.test(text[start - 1]) && /\S/.test(text[start])) start--;
      while (end < text.length && /\S/.test(text[end]) && /\S/.test(text[end - 1])) end++;
    }
    const its = this.lighted = {start, end, ...(this.rendered ? {} : {text: text.slice(start, end)})}, range = start < end && this.find(its);
    lit();
    if (range) this.sight(range);
    else {
      this.lighted = null;
      // The nearest letter that shows before that place, or else the first one after it.
      const before = text.slice(0, start).search(/\w\W*$/), after = start + Math.max(text.slice(start).search(/\w/), 0), at = before < 0 ? after : before;
      const near = this.find({start: at, end: at + 1, ...(this.rendered ? {} : {text: text.slice(at, at + 1)})});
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
  /** Takes a text. What a rendered one shows comes after it. */
  set(text) {
    this.latest = text;
    if (this.rendered) return;
    this.text = text; this.mapped = null; this.fill(text); if (this.colored) this.mirror(); this.found();
  }
  /** Has the text behind the field be that of the field. Only what is another changes, so the colors stay with their words. */
  mirror() {
    const {under, text} = this, node = under.firstChild ?? under.appendChild(document.createTextNode('')), old = node.data;
    if (old === text) return;
    const most = Math.min(old.length, text.length); let from = 0, end = 0;
    while (from < most && old.charCodeAt(from) === text.charCodeAt(from)) from++;
    while (end < most - from && old.charCodeAt(old.length - 1 - end) === text.charCodeAt(text.length - 1 - end)) end++;
    node.replaceData(from, old.length - from - end, text.slice(from, text.length - end)); this.mapped = null;
    under.scrollTop = this.typed.scrollTop;
  }
  /** Colors the text by `at`: for each kind of word its places, each the units from the last one and how many. The field shows its cursor alone then, and the text behind it shows. */
  color(at, units) {
    if (at && units !== this.text.length) return;
    this.uncolor(); this.colored = Boolean(at); this.plain.classList.toggle('colored', this.colored);
    if (!at) return;
    this.mirror(); this.ranges = [];
    const node = this.under.firstChild;
    for (const [kind, places] of Object.entries(at)) {
      const all = COLORS[kind]; if (!all) continue;
      for (let n = 0, from = 0; n < places.length; n += 2) {
        from += places[n]; const range = new Range(); range.setStart(node, from); range.setEnd(node, from + places[n + 1]); all.add(range); this.ranges.push([all, range]);
      }
    }
  }
  uncolor() { for (const [all, range] of this.ranges ?? []) all.delete(range); this.ranges = null; }
  /** Shows the first text of a window that was here before at the same place. */
  found() {
    const {text} = this;
    if (text && !this.shown) { this.shown = true; if (this.before) this.back(this.before, false); }
  }
  fill(text) {
    const {typed} = this, {selectionStart, selectionEnd, scrollTop} = typed, whole = selectionStart === typed.value.length;
    if (typed.value === text) return;
    typed.value = text;
    if (!whole) typed.setSelectionRange(selectionStart, selectionEnd);
    if (this.marks || this.held || this.lighted) lit();
    typed.scrollTop = scrollTop; this.follow_end();
  }
  /** Asks below the tag for the key that `hidden` names. The worker keeps the key, and no program gets it. */
  ask(hidden) {
    if (hidden === (this.hidden ?? '')) return;
    this.hidden = hidden; this.secret?.remove(); this.secret = null;
    if (!hidden) return;
    const [, host, begins, words] = hidden.match(/^(\S+) (\S+) (.*)$/) ?? [];
    if (!host) return;
    const field = document.createElement('input'), says = before => { field.placeholder = `${before}${words}. It goes only to ${host}`; }; field.className = 'secret';
    Object.assign(field, {type: 'password', autocomplete: 'off', ariaLabel: `${words}, for ${host}`}); says('');
    field.addEventListener('keydown', event => {
      const key = field.value.trim();
      if (event.key !== 'Enter' || !key) return;
      field.value = '';
      if (new RegExp(`^(?:${begins})\\S{8,}$`).test(key)) machine.postMessage({keep: {id: this.id, host, key}}); else says('That is no such key. ');
    });
    this.secret = field; this.element.firstChild.after(field); field.focus();
  }
  state({rendered, hidden, free, fits, quoting}) {
    this.quoting = quoting;
    this.fits = fits;
    this.free = free;
    this.ask(hidden);
    this.rendered = rendered; this.body.hidden = !rendered; this.plain.hidden = rendered; this.mapped = null;
    this.set(this.latest); this.follow_end();
    if (!rendered && this.letters !== undefined) {
      const {typed, letters} = this, gap = !typed.value || typed.value.endsWith('\n\n') ? '' : typed.value.endsWith('\n') ? '\n' : '\n\n'; this.letters = undefined;
      typed.focus(); typed.setRangeText(gap + letters, typed.value.length, typed.value.length, 'end'); typed.dispatchEvent(new Event('input')); typed.scrollTop = typed.scrollHeight;
    }
  }
  /** Whether the end of the text is about in sight, so that what grows there is followed. */
  get near() { const {scrollHeight, scrollTop, clientHeight} = this.box; return scrollHeight - scrollTop - clientHeight <= Math.max(60, clientHeight / 3); }
  /** Goes to the end where that is to be followed. A selection there is being read, so it stays in place. */
  follow_end() {
    const {box} = this;
    if (this.follows && !(this.fits && this.rendered) && prints(this.name) && !this.held?.text && document.activeElement !== this.typed) box.scrollTop = box.scrollHeight;
  }
  /** Has the element `is` be as `next`, where both have the same parts. What the person typed in a field and the program has not heard of yet stays. */
  grown(is, next) {
    const same = (a, b) => a.nodeName === b.nodeName && a.childNodes.length === b.childNodes.length && [...a.childNodes].every((one, n) => same(one, b.childNodes[n]));
    if (!same(is, next)) return false;
    const take = (a, b) => {
      if (a.nodeType === Node.TEXT_NODE) { if (b.data.startsWith(a.data)) a.appendData(b.data.slice(a.length)); else a.data = b.data; return; }
      if (a.nodeType !== Node.ELEMENT_NODE) return;
      const typing = a.localName === 'input' && a === document.activeElement && this.telling > seen;
      if (!typing) {
        for (const {name} of [...a.attributes]) if (!b.hasAttribute(name)) a.removeAttribute(name);
        for (const {name, value} of b.attributes) if (a.getAttribute(name) !== value) a.setAttribute(name, value);
        if (a.localName === 'input') { if (a.value !== b.value) a.value = b.value; a.checked = b.checked; }
      }
      a.childNodes.forEach((one, n) => take(one, b.childNodes[n]));
    };
    take(is, next); return true;
  }
  /** Shows the text rendered, as `html`. What did not change stays as it is, so nothing flashes and a selection there is kept. */
  draw(html) {
    const coming = document.createElement('template'); coming.innerHTML = html;
    this.text = this.latest;
    const old = [...this.body.children], next = [...coming.content.children];
    let from = 0, end = 0;
    // What the person opened stays open.
    const folds = this.body.querySelectorAll('details'); coming.content.querySelectorAll('details').forEach((one, n) => { if (folds[n]) one.open = folds[n].open; });
    // A block stays the same element, so a field keeps its cursor and a bar moves.
    if (old.length === next.length) for (const [n, one] of old.entries()) if (one.matches('.block') && next[n].matches('.block') && this.grown(one, next[n])) next[n].replaceWith(next[n] = one.cloneNode(true));
    while (from < Math.min(old.length, next.length) && old[from].isEqualNode(next[from])) from++;
    while (end < Math.min(old.length, next.length) - from && old.at(-1 - end).isEqualNode(next.at(-1 - end))) end++;
    // Words that come at the end of a paragraph go into that paragraph.
    if (old.length - end > from && next.length - end > from && next[from].textContent.startsWith(old[from].textContent) && this.grown(old[from], next[from])) from++;
    for (const one of old.slice(from, old.length - end)) one.remove();
    const before = old[old.length - end] ?? null;
    for (const one of next.slice(from, next.length - end)) this.body.insertBefore(one, before);
    this.mapped = null;
    lit(); this.found(); this.follow_end();
  }
}

/** Has the page show the columns and windows that `rows` names, and no others. */
function lay(rows) {
  const seen = new Set();
  const part = ({id, size}, Kind) => { if (!parts.has(id)) parts.set(id, new Kind(id)); const it = parts.get(id); it.size = size; seen.add(id); return it; };
  columns.all = rows.map(row => { const column = part(row, Column); column.windows.all = row.windows.map(one => part(one, Window)); return column; });
  columns.lay(); for (const column of columns.all) column.windows.lay();
  room();
  for (const [id, one] of parts) if (!seen.has(id)) { one.element.remove(); one.uncolor?.(); one.tag.gone(); parts.delete(id); }
  // The program says where the person is again.
  if (current && !parts.has(current.id)) current = undefined;
  if (map.on) map.fit();
}

/** The person's own style.css, over the one that came with the page. The browser keeps it, so that the page has it before the program runs. `?plain` leaves it out. */
const own = new CSSStyleSheet();
document.adoptedStyleSheets = [own];
function dress(text) { if (new URLSearchParams(location.search).has('plain')) return; localStorage.setItem('style', text); own.replaceSync(text); room(); shade(); }
/** The bar of a phone or of an app's window has the color of the page's tag. */
function shade() { const line = document.querySelector('.page > .line'); if (line) document.querySelector('meta[name=theme-color]').content = getComputedStyle(line).backgroundColor; }
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', shade); addEventListener('load', shade);
dress(localStorage.getItem('style') ?? '');

/** How high the bar is over a column of the map, by which it is dragged, as style.css has it. */
const BAR = 22;
/** All windows at once: the page zooms out, and a press on a window goes into it. There may be more columns than the page shows. */
const map = {
  on: false,
  /** Lays the page out for the map or not, and gives what each column was scrolled by back to it. */
  turn(on) {
    const strip = columns.element, all = columns.all.map(({windows}) => windows.element);
    if (on && !document.documentElement.classList.contains('map')) this.was = [strip.scrollLeft, all.map(one => [one, one.scrollTop])];
    document.documentElement.classList.toggle('map', on); strip.style.transform = '';
    if (!on) { strip.scrollLeft = this.was[0]; for (const [one, top] of this.was[1]) one.scrollTop = top; }
  },
  /** The transform that puts the place `from` at the place `to`. */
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
  /** Where `one` stands in the page and where the map has it at full size, which is where the way out begins and the way in ends. */
  near(one, place) { columns.element.style.transform = ''; const at = one.element.getBoundingClientRect(); return this.moves(at, place, 1); },
  go(from, to) { return columns.element.animate([{transform: from}, {transform: to}], {duration: matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : 220, easing: 'ease-in-out'}); },
  open() {
    const one = parts.has(current?.id) ? current : columns.all[0]?.windows.all[0];
    if (this.on) return this.close();
    if (!one) return;
    const place = one.element.getBoundingClientRect(); document.activeElement?.blur?.(); getSelection().removeAllRanges(); button.leave();
    this.on = true; this.turn(true);
    for (const part of parts.values()) if (part.kind === 'window') part.element.dataset.name = part.tag.element.textContent.trim().split(/[\s|]/)[0];
    const from = this.near(one, place); this.fit(); this.go(from, columns.element.style.transform);
  },
  /** Where `part` goes for a pointer at `event`: the parts it is among then, its number there, and a line that shows the place. */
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
  /** Puts `part` there. In another column it takes half of the room of the window beside it. */
  move(part, {to, at}) {
    const from = part.within;
    if (from === to) to.all.splice(to.all.indexOf(part), 1);
    else {
      from.remove(part);
      const beside = to.all[at - 1] ?? to.all[at];
      if (beside) { beside.size /= 2; part.size = beside.size; } else part.size = 1;
    }
    to.all.splice(at, 0, part); from.lay(); to.lay(); this.moved = true; keep(); this.fit();
  },
  /** Follows a pointer that went down on `part`: a short press goes into it, and a drag moves it. */
  drag(part, down) {
    const {element} = part, drag = new AbortController(), {signal} = drag, line = made('drop'), size = parseFloat(document.documentElement.style.getPropertyValue('--zoom'));
    let place;
    const end = () => { this.held = undefined; drag.abort(); line.remove(); element.classList.remove('dragged'); element.style.translate = ''; };
    addEventListener('pointermove', event => {
      const x = event.clientX - down.clientX, y = event.clientY - down.clientY;
      if (event.pointerId !== down.pointerId || !place && Math.hypot(x, y) < 6) return;
      if (!place) { element.classList.add('dragged'); document.body.append(line); }
      place = this.place(part, event); element.style.translate = `${x / size}px ${y / size}px`;
      for (const [side, far] of Object.entries(place.mark)) line.style[side] = `${far}px`;
    }, {signal});
    addEventListener('pointerup', event => {
      if (event.pointerId !== down.pointerId) return;
      end(); if (!this.on) return;
      if (place) this.move(part, place); else this.close(part);
    }, {signal});
    addEventListener('pointercancel', end, {signal});
    this.held = end;
  },
  /** Goes into `one`, or back to where the person was. */
  close(one) {
    if (!this.on) return;
    this.on = false;
    const to = one ?? (parts.has(current?.id) ? current : undefined), small = columns.element.style.transform;
    this.turn(false);
    if (!to) return;
    if (one || this.moved) sees(to);
    this.moved = false;
    const place = to.element.getBoundingClientRect(); this.turn(true);
    const end = this.near(to, place), way = this.go(small, end); columns.element.style.transform = end;
    way.finished.finally(() => { if (this.on) return; this.turn(false); if (one?.kind === 'window') jump(one, () => {}); });
  },
};
/** Brings `one` in sight. */
function sees(one, behavior = 'instant') { one.element.scrollIntoView({behavior, block: 'nearest', inline: 'nearest'}); }
// The windows of the map are pictures: nothing in them is pressed.
for (const type of ['pointerdown', 'mousedown', 'click', 'dblclick']) columns.element.addEventListener(type, event => {
  if (!document.documentElement.classList.contains('map')) return;
  event.preventDefault(); event.stopPropagation();
  if (type !== 'pointerdown' || !map.on || event.button !== 0 || !event.isPrimary) return;
  const element = event.target.closest('.window') ?? event.target.closest('.column'), part = [...parts.values()].find(one => one.element === element);
  if (part) map.drag(part, event); else map.close();
}, true);
addEventListener('keydown', event => { if (map.on && event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); if (map.held) map.held(); else map.close(); } }, true);
// Two fingers that come together zoom out.
let apart = 0;
const gap = ({touches: [a, b]}) => Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);
addEventListener('touchstart', event => { apart = event.touches.length === 2 ? gap(event) : 0; }, {passive: true});
addEventListener('touchmove', event => { if (event.touches.length === 2 && apart && !map.on && gap(event) < apart * .7) { apart = 0; map.open(); } }, {passive: true});
/** The window that fills the page. */
function shown() {
  const at = ({element}, across) => across ? Math.round(element.scrollLeft / element.clientWidth) : Math.round(element.scrollTop / element.clientHeight), windows = columns.all[at(columns, true)]?.windows;
  return windows?.all[at(windows, false)];
}
/** After a swipe the person is in the window that shows now. */
let settling;
columns.element.addEventListener('scroll', event => {
  if (!small.matches || map.on || !event.target.matches?.('.parts')) return;
  clearTimeout(settling);
  settling = setTimeout(() => {
    const one = shown();
    if (!one || one === current) return;
    if (!one.element.contains(document.activeElement)) document.activeElement?.blur?.();
    one.choose(); write(`${one.id}/where`, JSON.stringify(one.where()));
  }, 120);
}, true);
/** The keyboard of a phone lies over the page, which is as high as what is left. */
function fit() {
  // The room that a phone wants free at the bottom is there while its keyboard is not.
  document.documentElement.classList.toggle('typing', visualViewport.height < innerHeight - 100);
  document.documentElement.style.setProperty('--high', small.matches ? `${visualViewport.height}px` : '100%'); if (map.on) map.fit();
  if (small.matches) scrollTo(0, 0);
}
visualViewport.addEventListener('resize', fit); small.addEventListener('change', () => { fit(); room(); }); fit();
// An iPhone makes the page larger once the cursor is in small text.
if (/iP(hone|ad|od)/.test(navigator.userAgent)) document.querySelector('meta[name=viewport]').content += ', maximum-scale=1';

const talk = new Talk((one, line) => write(`${one.id}/ctl`, line));
/** Listens for the window `one`, or for the one where the person is, or ends that. */
function speak(one) {
  if (one?.kind !== 'window') one = parts.has(current?.id) ? current : columns.all.flatMap(({windows}) => windows.all)[0];
  if (one) { one.choose(); talk.press(one, () => one.hears()); }
}
const page = {id: 'page', kind: 'page'};
page.tag = new Tag(page); page.tag.set('Loading cosmic');
page.status = made('status'); page.status.addEventListener('click', event => Window.prototype.follow.call(page, event));
document.querySelector('.page').append(made('line', page.tag.element, page.status), columns.element);

/** Whether a passkey opens the machine. */
let locked = false, locking = false;
/** Asks for the passkey `id`, whose key opens the machine. A browser may want a press before it asks, and the person may have ended the ask. */
async function unlock(id) {
  locked = true; page.tag.set('Locked');
  const again = document.createElement('button'), why = made('why');
  const ask = async () => {
    try { const {key} = await askPasskey({id}); columns.element.replaceChildren(); page.tag.set('Loading cosmic'); machine.postMessage({key}); }
    catch (error) { why.textContent = error.message; columns.element.replaceChildren(made('body', again, why)); }
  };
  again.textContent = 'Unlock'; again.addEventListener('click', ask); await ask();
}
/** Locks the machine with a new passkey, or where it has one, until that is given again. */
async function lock_up() {
  if (locked) return location.reload();
  if (locking) return;
  locking = true;
  try {
    const lock = await makePasskey(`cosmic ${new Date().toLocaleString()}`);
    columns.element.replaceChildren(); page.tag.set('Locking'); machine.postMessage({lock});
  } catch (error) { locking = false; write('page/status', `Not locked: ${error.message}`); }
}

machine.addEventListener('message', ({data: {lock, locked: opens, again}}) => {
  if (again) location.reload(); else if (opens) unlock(opens.id); else if (lock) lock_up();
});

machine.onmessage = ({data: {path, data, add, html, words, name, at, times, entered, as, line, place, focus, write: writes_in, show, select, mine, light, latest, came, talk: talks, hush, said, body, map: maps, start, end, jump: jumps, browse, style, shortcuts: keys, status, colors, units, did, error, failed, faults, whole}}) => {
  if (failed) {
    // The person may have changed that program, and then mends it in the one that came.
    const text = document.createElement('pre'), link = document.createElement('a'); text.textContent = faults ?? ''; Object.assign(link, whole ? {href: location.search || '/', textContent: 'Load the page again'} : {href: '?plain', textContent: 'Start with the files as they came. Yours stay in ~/'});
    page.tag.set(failed); columns.element.replaceChildren(made('body', link, text)); return;
  }
  if (did !== undefined) { seen = did; for (const [one, n] of writing) if (n <= did) writing.delete(one); if (error) console.warn(error); return; }
  if (style !== undefined) return dress(style);
  if (keys !== undefined) { shortcuts = keys; return; }
  if (browse !== undefined) { open(browse, '_blank', 'noopener'); return; }
  if (show !== undefined) { const one = parts.get(show), go = () => one.show(start, end); if (one) (jumps ? jump(one, go) : go()); return; }
  if (select !== undefined) { parts.get(select)?.chosen({start, end}, mine); return; }
  if (light !== undefined) { parts.get(light)?.light(start, end); return; }
  if (latest !== undefined) { const one = parts.get(latest); if (one) { one.follows = true; one.follow_end(); } return; }
  if (maps) { map.open(); return; }
  if (talks !== undefined) { speak(talks === 'page' ? page : parts.get(talks)); return; }
  if (hush) { if (talk.live) talk.stop(); return; }
  if (said !== undefined) { parts.get(said)?.said(body, at); return; }
  // What the person started comes in sight. On a phone they are there then.
  if (came !== undefined) { const one = parts.get(came); if (one && !map.on) { if (small.matches && one.kind === 'window') jump(one, () => {}); else sees(one, 'smooth'); } return; }
  if (focus !== undefined) { const one = parts.get(focus); if (one) jump(one, () => {}); return; }
  if (writes_in !== undefined) { const one = parts.get(writes_in); if (one) jump(one, () => one.write()); return; }
  if (place !== undefined) {
    const one = parts.get(place);
    if (!one || (as === 'lost' && current)) return;
    if (as === 'before') one.before = at; else one.back(at);
    return;
  }
  if (entered !== undefined) { parts.get(entered)?.entered?.(as, line); return; }
  if (html !== undefined) { parts.get(html)?.draw(data); return; }
  if (words !== undefined) { const one = words === 'page' ? page : parts.get(words); if (one) { one.name = name; one.tag.words = at; Tag.mark(); } return; }
  if (colors !== undefined) { parts.get(colors)?.color(at, units); return; }
  if (status !== undefined) { const one = status === 'page' ? page : parts.get(status); if (one) { one.status.innerHTML = data; one.element?.classList.toggle('works', /^working/.test(one.status.textContent)); Tag.mark(); } return; }
  if (times !== undefined) { for (const time of document.querySelectorAll('time')) time.dataset.short = times[time.dateTime] ?? time.dataset.short; return; }
  if (path === undefined || writing.has(path)) return;
  if (path === 'page/layout') return lay(JSON.parse(data));
  const [id, file] = path.split('/'), one = id === 'page' ? page : parts.get(id);
  if (!one) return;
  if (file === 'tag') one.tag.set(data);
  else if (file === 'body') { room(); one.set(add === undefined ? data : one.latest + add); }
  else if (file === 'marks') one.mark(data);
  else if (file === 'state') one.state(JSON.parse(data));
};
machine.onerror = event => page.tag.set(`the machine did not start: ${event.message}`);
