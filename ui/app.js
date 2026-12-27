// Draws the windows that windows.tl holds, and tells it what the person does. The page has a tag and columns, a column a tag and windows, a window a tag
// and a body. A tag is text, whose words can be commands. Nothing is decided here: what the page changes by itself, it writes to the same paths as any program.
import {Markdown} from 'https://run.cosmic.as/20261227-5b64f8ba1/markdown.js';
import {Html} from 'https://run.cosmic.as/20261227-5b64f8ba1/html.js';

/** An element with a class, and what stands in it. */
const made = (name, ...inside) => { const it = document.createElement('div'); it.className = name; it.append(...inside); return it; };

const machine = new Worker('worker.js', {type: 'module'});
/** What was written and is not confirmed yet, by its path: what comes for it meanwhile is older. */
const writing = new Map();
let writes = 0;
function write(path, data) {
  // Lines of `ctl` change no text here, so nothing waits for them.
  if (!path.endsWith('/ctl')) writing.set(path, ++writes); else ++writes;
  machine.postMessage({n: writes, path, data});
}

/** The words that a window has from the start, so none of them is its name. */
const WORDS = ['Edit', 'View', 'Get', 'Put', 'Stop', 'Del', 'Note', 'Undo', 'Redo'];

/** Whether the mouse is on a word that has the place `box`. */
const over = (box, {clientX: x, clientY: y}) => x >= box.left - 2 && x <= box.right + 2 && y >= box.top - 2 && y <= box.bottom + 2;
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
  static all = new Set();
  /** Colors the words that are commands, in every tag. */
  static mark() { button.follow(); CSS.highlights?.set('command', new Highlight(...[...Tag.all].flatMap(tag => tag.commands()))); }
  constructor(owner) {
    const element = made('tag');
    Object.assign(element, {contentEditable: 'plaintext-only', role: 'textbox', ariaLabel: 'Tag', spellcheck: false});
    Object.assign(this, {element, owner}); Tag.all.add(this);
    element.addEventListener('input', () => { this.fresh = true; Tag.mark(); write(`${owner.id}/tag`, element.textContent.replaceAll('\n', ' ')); });
    element.addEventListener('keydown', event => {
      if (isAll(event) && owner.asking && !this.line) { event.preventDefault(); owner.all(); return; }
      if (owner.grow && isGrow(event)) { event.preventDefault(); owner.grow(event.key === 'ArrowUp'); return; }
      if (event.key !== 'Enter' || event.isComposing) return;
      event.preventDefault();
      const chosen = getSelection().toString().trim(), {focusNode, focusOffset} = getSelection();
      const text = element.textContent, bar = text.indexOf('|'), before = new Range(), at = this.at();
      before.setStart(element, 0); before.setEnd(focusNode, focusOffset);
      if (chosen && before.toString().length <= bar) return this.press(chosen);
      if (at) return this.press(at.toString());
      if (chosen) return this.run(chosen);
      // Past the bar stands one line for the shell.
      if (bar < 0 || before.toString().length <= bar || !text.slice(bar + 1).trim()) return;
      // With something that the person selected in the window, a line that was typed is a note about it. What is typed in the body is for the program, where that takes lines.
      const {asking, held} = owner;
      if (owner.give && (held?.text && (asking || !held.jumped) ? asking || this.fresh : asking && (asking.note || !owner.input))) return owner.give();
      owner.asking = null; this.fresh = false; this.run(text.slice(bar + 1).trim());
    });
    element.addEventListener('pointermove', event => { if (event.pointerType === 'mouse') button.follow(this, event); });
    element.addEventListener('pointerleave', () => button.leave());
    for (const [type, down] of [['pointerdown', true], ['pointerup', false], ['pointerleave', false]]) element.addEventListener(type, () => button.element.classList.toggle('down', down));
    element.addEventListener('click', event => {
      const range = getSelection().isCollapsed ? this.at() : undefined, box = range?.getBoundingClientRect();
      // The cursor goes to the nearest word also for a click beside it, which runs nothing.
      if (box && over(box, event)) this.press(range.toString());
    });
  }
  /** The places of the words that are commands: all before the bar, but for the name of a window. */
  commands() {
    const node = this.element.firstChild;
    if (node?.nodeType !== Node.TEXT_NODE) return [];
    const words = [...node.data.split('|')[0].matchAll(/\S+/g)];
    if (this.owner.kind === 'window' && words.length && !WORDS.includes(words[0][0])) words.shift();
    return words.map(found => {
      const range = new Range(); range.setStart(node, found.index); range.setEnd(node, found.index + found[0].length);
      return range;
    });
  }
  /** The place of the command that the cursor is in. */
  at() {
    const {focusNode, focusOffset} = getSelection();
    return focusNode ? this.commands().find(range => range.isPointInRange(focusNode, focusOffset)) : undefined;
  }
  /** Runs a line that was typed. */
  run(line) { this.does('run', line); }
  /** Does what a word of the tag or a button in the body is for. */
  press(what) {
    const {owner} = this;
    if (what === 'Back' && owner.kind === 'page') back(); else if (what === 'Note' && owner.give) owner.give(); else this.does('press', what);
  }
  does(how, words) { write(`${this.owner.id}/ctl`, `${how} ${words.replaceAll('\n', ' ')}`); }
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
  get least() { return this.across ? 120 : 34; }
  /** Where the parts begin, and the room that they share, in pixels. */
  get box() { const {left, top, width, height} = this.element.getBoundingClientRect(); return this.across ? {start: left, room: width} : {start: top, room: height}; }
  /** Lays the parts out in the order `all`, each with its `size` as a share. */
  lay() {
    this.all.forEach((part, at) => {
      part.within = this; part.element.style.flex = `${Math.max(part.size, .001)} 1 0`;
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
    for (const one of this.all) one.size = spare ? 1 : one === part ? this.box.room - least * (this.all.length - 1) : least;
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
    const end = () => { drag.abort(); document.documentElement.classList.remove('dragging'); box.classList.remove('held'); };
    const move = event => {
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

const columns = new Parts(true);
/** Every part of the page, by its id. */
const parts = new Map();

/** Tells how much room there is, by which windows.tl places a new window: the height for windows of each column, and of each window its tag and its whole text. */
let telling;
function room() {
  clearTimeout(telling);
  telling = setTimeout(() => {
    const all = [...parts.values()].map(part => part.kind === 'column' ? {id: part.id, height: part.windows.element.clientHeight} : {id: part.id, tag: part.element.firstChild.offsetHeight, text: part.height});
    write('page/room', JSON.stringify({width: columns.element.clientWidth, parts: all}));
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
    this.element = made('column', made('line', handle(this, () => columns), this.tag.element), this.windows.element);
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
    const {bare, at} = letters(source), walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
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

// Where the person is, and where they were. A jump is a step in the history of the browser, so its Back and Forward go along them.
let current, returning, trail = [];
const kept = JSON.parse(localStorage.getItem('where') ?? '{}'), steps = () => history.state?.steps ?? 0;
/** Goes to the window `to`: `go` does that. */
function jump(to, go) {
  const from = parts.has(current?.id) ? current.where() : undefined;
  if (returning) { const at = returning; returning = undefined; to.back(at); to.flash(); return; }
  if (from) { trail.push({from, to: to.id}); history.replaceState({steps: steps(), at: from}, ''); }
  go(); to.box.focus(); to.choose(); to.flash();
  if (from) history.pushState({steps: steps() + 1, at: to.where()}, '');
}
function back() { if (steps() > 0) history.back(); }
addEventListener('popstate', ({state}) => {
  const {at} = state ?? {}, to = parts.get(at?.id);
  if (to) { to.back(at); to.flash(); }
  // A window that was closed opens again at the same place.
  else if (at?.name && !prints(at.name)) { returning = at; write('page/ctl', `plumb ${at.name}`); }
});
/** Whether a window of that name shows what a program prints. */
const prints = name => /(^|\/)\+[^/]*$/.test(name);
/** Remembers the place in a window, for when it is shown again. */
const remember = one => { if (one.kind === 'window') kept[one.name || one.id] = one.where(); };
addEventListener('pagehide', () => { for (const one of parts.values()) remember(one); localStorage.setItem('where', JSON.stringify(Object.fromEntries(Object.entries(kept).slice(-200)))); });

/** The times that a click has shown whole. */
const whole = new Set();
/** How long ago the time `text` is, or how long until then: `now`, `5m`, `3h`, `2d`, and a date where that is over a week. */
function short(text) {
  const at = new Date(text), away = (Date.now() - at) / 1000, size = Math.abs(away);
  if (whole.has(text)) return at.toLocaleString([], {dateStyle: 'full', timeStyle: 'long'});
  if (size < 60) return 'now';
  if (size < 7 * 86400) { const [n, unit] = size < 3600 ? [60, 'm'] : size < 86400 ? [3600, 'h'] : [86400, 'd'], count = `${Math.floor(size / n)}${unit}`; return away < 0 ? `in ${count}` : `${count} ago`; }
  return at.toLocaleDateString([], {month: 'short', day: 'numeric', ...(at.getFullYear() === new Date().getFullYear() ? {} : {year: 'numeric'})});
}
/** Shows each time in `root` as it is now: Markdown makes a `time` of one that is written in full. The text keeps the whole time, so a selection and a copy have it. */
function tick(root = document) {
  for (const time of root.querySelectorAll('time')) {
    const now = short(time.dateTime);
    if (time.dataset.short !== now) time.dataset.short = now;
    time.title ||= new Date(time.dateTime).toLocaleString([], {dateStyle: 'full', timeStyle: 'long'});
  }
}
setInterval(() => tick(), 10000);
/** Makes a link of each address in `root`, such as `home.md:5` or `+ls:2,4`. */
function linked(root) {
  const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT), nodes = [];
  for (let node; (node = walk.nextNode());) if (!node.parentElement?.closest('a, pre, time')) nodes.push(node);
  for (const node of nodes) {
    const found = [...node.data.matchAll(/(?<![\w\/:.+~-])[\w.+\/~-]*[A-Za-z][\w.+\/~-]*:\d+(?:,\d+)?(?![\w:,])/g)];
    for (const {0: address, index} of found.reverse()) {
      const link = document.createElement('a'); link.href = encodeURI(`./${address}`); link.dataset.open = address; link.textContent = address;
      node.splitText(index + address.length); node.splitText(index).replaceWith(link);
    }
  }
}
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

/** Whether Cmd or Ctrl and A was pressed. */
const isAll = event => event.key.toLowerCase() === 'a' && (event.metaKey || event.ctrlKey) && !event.altKey;
/** Whether Option or Alt was pressed with the arrow up or down, which selects more or less. */
const isGrow = event => (event.key === 'ArrowUp' || event.key === 'ArrowDown') && event.altKey && !event.metaKey && !event.ctrlKey && !event.shiftKey;
// With the cursor nowhere, it is for the window where the person was.
addEventListener('keydown', event => { if (isAll(event) && document.activeElement === document.body) { event.preventDefault(); if (parts.has(current?.id)) current.all(); } });
// The cursor is in the tag after a selection, so a copy is of what was selected.
addEventListener('copy', event => {
  const {held, tag} = current ?? {};
  if (!held?.text || document.activeElement !== tag.element || !getSelection().isCollapsed) return;
  event.preventDefault(); event.clipboardData.setData('text/plain', held.text);
});

class Window {
  kind = 'window'; text = ''; rendered = false; marks = ''; held = null; asking = null; lighted = null;
  constructor(id) {
    this.id = id; this.tag = new Tag(this);
    this.body = made('body'); Object.assign(this.body, {ariaLabel: 'Body', tabIndex: 0});
    this.typed = document.createElement('textarea'); this.typed.className = 'typed'; Object.assign(this.typed, {ariaLabel: 'Body', spellcheck: false});
    // The same text behind the field, since a highlight cannot show in a field.
    this.under = made('under'); this.under.ariaHidden = 'true'; this.plain = made('plain', this.under, this.typed);
    const under = event => columns.all.find(({element}) => { const {left, right} = element.getBoundingClientRect(); return event.clientX >= left && event.clientX < right; })?.windows;
    this.element = made('window', made('line', handle(this, under), this.tag.element), this.body, this.plain);
    this.tag.element.addEventListener('focusout', () => {
      // Without words the line that stood there comes back.
      if (this.asking && !this.tag.line) { const {line} = this.asking; this.asking = null; this.tag.put(line, false); }
    });
    this.typed.addEventListener('scroll', () => { this.under.scrollTop = this.typed.scrollTop; });
    this.typed.addEventListener('input', () => { this.text = this.typed.value; this.held = this.lighted = null; this.mapped = null; write(`${id}/body`, this.text); lit(); });
    // The browser knows only what was typed here, and not what a program changed.
    for (const box of [this.typed, this.body]) box.addEventListener('keydown', event => {
      if (event.key.toLowerCase() !== 'z' || !(event.metaKey || event.ctrlKey) || event.altKey) return;
      event.preventDefault(); this.tag.press(event.shiftKey ? 'Redo' : 'Undo');
    });
    this.typed.addEventListener('keydown', event => {
      if (event.key !== 'Enter' || !(event.metaKey || event.ctrlKey)) return;
      event.preventDefault();
      const {value, selectionStart: from, selectionEnd: to} = this.typed;
      const line = from === to ? value.slice(value.lastIndexOf('\n', from - 1) + 1).split('\n')[0] : value.slice(from, to);
      if (line.trim()) this.tag.run(line.trim());
    });
    for (const type of ['focusin', 'pointerdown']) this.element.addEventListener(type, () => { this.choose(); });
    this.body.addEventListener('pointerdown', event => {
      // With Shift a click takes the selection further, which the cursor had left.
      const from = event.shiftKey && this.held && this.find(this.held);
      if (from) getSelection().setBaseAndExtent(from.startContainer, from.startOffset, from.endContainer, from.endOffset);
      this.held = null; lit();
      if (event.pointerType !== 'touch') addEventListener('pointerup', () => setTimeout(() => this.hop()), {once: true});
    });
    this.body.addEventListener('keydown', event => { if (isAll(event)) { event.preventDefault(); this.all(); } });
    for (const box of [this.body, this.typed]) {
      box.addEventListener('keydown', event => { if (isGrow(event)) { event.preventDefault(); this.grow(event.key === 'ArrowUp'); } });
      box.addEventListener('mousedown', event => this.count(event));
    }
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
    this.typed.addEventListener('pointerdown', () => { this.held = null; lit(); });
    // A rendered body takes no text, so what is typed there goes to the tag: point, then talk.
    this.body.addEventListener('keydown', event => {
      if (event.key.length !== 1 || event.key === ' ' || event.metaKey || event.ctrlKey || event.altKey) return;
      event.preventDefault(); this.begin(event.key);
    });
    this.body.addEventListener('click', event => {
      const time = event.target.closest('time');
      if (time && getSelection().isCollapsed) { if (!whole.delete(time.dateTime)) whole.add(time.dateTime); tick(); }
      const link = event.target.closest('a'), to = link?.getAttribute('href');
      if (!to) return;
      event.preventDefault();
      if (to.startsWith('!')) this.tag.press(decodeURIComponent(to.slice(1)));
      else this.plumb(link.dataset.open ?? (/^(https?|mailto):/.test(to) ? to : to.replace(/^\.\//, '').replace(/^[^#]*/, decodeURIComponent)));
    });
    // Cmd or Ctrl and a click follows any word, or what is selected there.
    this.body.addEventListener('pointerdown', event => {
      if (!(event.metaKey || event.ctrlKey) || event.target.closest('a')) return;
      const at = this.under_mouse(event);
      if (at !== undefined) { event.preventDefault(); write(`${id}/ctl`, `look ${at}`); }
    });
  }
  /** Makes this the window where the person is, the one whose text can be selected. */
  choose() {
    if (current !== this) current?.element?.classList.remove('current');
    current = this; this.element.classList.add('current');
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
    const at = event.detail < 2 ? undefined : this.under_mouse(event);
    if (at === undefined) return;
    event.preventDefault();
    const its = this.clicked = {down: true, to: at};
    write(`${this.id}/ctl`, `select ${at} ${event.detail}`);
    const move = moved => {
      const to = this.under_mouse(moved);
      if (to === undefined || to === its.to) return;
      its.to = to; write(`${this.id}/ctl`, `select ${at} ${event.detail} ${to}`);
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
    this.growing = false; this.take(part);
    if (!clicked?.down) this.hop();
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
  all() {
    if (!this.rendered) { this.typed.focus(); this.typed.select(); return; }
    this.body.focus(); getSelection().selectAllChildren(this.body); this.hop();
  }
  /** Once something is selected in a rendered text, the cursor goes to the tag, where words about it are typed. */
  hop() {
    if (!this.rendered || document.activeElement === this.tag.element || !this.selected() || !getSelection().toString().trim()) return;
    this.hold(); this.begin();
  }
  /** Has the plumber decide what `text` means. */
  plumb(text) { if (text) write(`${this.id}/ctl`, `plumb ${text}`); }
  get name() { const word = this.tag.element.textContent.match(/^\s*(\S+)/)?.[1] ?? ''; return WORDS.includes(word) ? '' : word; }
  get box() { return this.rendered ? this.body : this.typed; }
  /** How high the whole text is. */
  get height() {
    const {box, body, under} = this;
    if (box.scrollHeight > box.clientHeight + 1) return box.scrollHeight;
    if (this.rendered) return body.lastElementChild ? body.lastElementChild.getBoundingClientRect().bottom - body.getBoundingClientRect().top + body.scrollTop + 14 : 14;
    if (under.textContent !== this.text) { under.textContent = this.text; this.mapped = null; }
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
  /** Draws the eye here. */
  flash() { this.element.firstChild.animate?.([{background: 'var(--link)'}, {}], {duration: 500}); }
  /** Has the tag take words, which begin with `text`. The line that stood there comes back after them. */
  begin(text = '', note = false) { this.asking ??= {line: this.tag.line}; this.asking.note ||= note; this.tag.put(text); }
  /** Makes a note of the words in the tag and what is selected here, one of which is enough. */
  give() {
    const {tag, asking} = this, ready = tag.line && (asking || tag.fresh), {text = '', start, end} = this.held ?? {};
    if (!ready && !text) return this.begin('', true);
    const words = ready ? tag.line : '', back = asking ? asking.line : ready ? '' : tag.line;
    this.asking = null; this.held = null; lit();
    tag.put(back, false);
    // After a note the reading goes on.
    this.box.focus();
    write(`${this.id}/ctl`, `note ${JSON.stringify({words, text, start, end})}`);
  }
  /** Which letter shown comes from where in the text. */
  places() {
    if (!this.rendered && this.under.textContent !== this.text) { this.under.textContent = this.text; this.mapped = null; }
    return this.mapped ??= new Places(this.rendered ? this.body : this.under, this.text);
  }
  /** Where a part of the text shows. */
  find(part) {
    const {start, end, text} = part;
    if (this.rendered || start === undefined || this.text.slice(start, end) !== text) return this.places().find(part);
    if (this.under.textContent !== this.text) { this.under.textContent = this.text; this.mapped = null; }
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
  set(text) {
    this.text = text; this.mapped = null;
    if (this.rendered) this.draw(); else this.fill(text);
    // The first text of a window that was here before is shown at the same place.
    if (text && !this.shown) { this.shown = true; const at = kept[this.name || this.id]; if (at) this.back(at, false); }
  }
  fill(text) {
    const {typed} = this, end = typed.scrollTop + typed.clientHeight >= typed.scrollHeight - 4, {selectionStart, selectionEnd, scrollTop} = typed, whole = selectionStart === typed.value.length;
    if (typed.value === text) return;
    typed.value = text;
    if (!whole) typed.setSelectionRange(selectionStart, selectionEnd);
    if (this.marks || this.held || this.lighted) lit();
    typed.scrollTop = end && document.activeElement !== typed ? typed.scrollHeight : scrollTop;
  }
  /** Asks for a text that is not shown, as `hidden` says, below the tag. */
  ask(hidden) {
    if (hidden === (this.secret?.ariaLabel ?? '')) return;
    this.secret?.remove(); this.secret = null;
    if (!hidden) return;
    const field = document.createElement('input'); field.className = 'secret';
    Object.assign(field, {type: 'password', autocomplete: 'off', placeholder: hidden, ariaLabel: hidden});
    field.addEventListener('keydown', event => { if (event.key === 'Enter' && field.value.trim()) write(`${this.id}/ctl`, `typed ${field.value.trim()}`); });
    this.secret = field; this.element.firstChild.after(field); field.focus();
  }
  state({rendered, hidden, input}) {
    this.input = input;
    this.ask(hidden);
    this.rendered = rendered; this.body.hidden = !rendered; this.plain.hidden = rendered; this.mapped = null;
    this.set(this.text);
  }
  /** Shows the text rendered. What did not change stays as it is, so nothing flashes and a selection there is kept. */
  draw() {
    const coming = document.createElement('template'); coming.innerHTML = Html.raw(Markdown.html(this.text));
    linked(coming.content); tick(coming.content); tick(this.body);
    const {body} = this, last = body.scrollTop + body.clientHeight >= body.scrollHeight - 8 && body.scrollHeight > 0;
    const old = [...this.body.children], next = [...coming.content.children];
    let from = 0, end = 0;
    while (from < Math.min(old.length, next.length) && old[from].isEqualNode(next[from])) from++;
    while (end < Math.min(old.length, next.length) - from && old.at(-1 - end).isEqualNode(next.at(-1 - end))) end++;
    for (const one of old.slice(from, old.length - end)) one.remove();
    const before = old[old.length - end] ?? null;
    for (const one of next.slice(from, next.length - end)) this.body.insertBefore(one, before);
    this.mapped = null;
    // What grows is followed, as long as its end was in sight.
    if (last && prints(this.name)) body.scrollTop = body.scrollHeight;
    lit();
  }
}

/** Has the page show the columns and windows that `rows` names, and no others. */
function lay(rows) {
  const seen = new Set();
  const part = ({id, size}, Kind) => { if (!parts.has(id)) parts.set(id, new Kind(id)); const it = parts.get(id); it.size = size; seen.add(id); return it; };
  columns.all = rows.map(row => { const column = part(row, Column); column.windows.all = row.windows.map(one => part(one, Window)); return column; });
  columns.lay(); for (const column of columns.all) column.windows.lay();
  room();
  const last = current;
  for (const [id, one] of parts) if (!seen.has(id)) { remember(one); one.element.remove(); one.tag.gone(); parts.delete(id); }
  if (!last || parts.has(last.id)) return;
  // Whoever closes a window is again where they were when they came to it.
  trail = trail.filter(({from}) => parts.has(from.id));
  const {from} = trail.findLast(({to}) => to === last.id) ?? trail.at(-1) ?? {}; current = undefined;
  if (from) { parts.get(from.id).back(from); parts.get(from.id).flash(); }
}

const page = {id: 'page', kind: 'page'};
page.tag = new Tag(page); page.tag.set('Loading cosmic');
document.querySelector('.page').append(made('line', page.tag.element), columns.element);

machine.onmessage = ({data: {path, data, add, focus, show, select, mine, light, start, end, jump: jumps, browse, did, error, failed}}) => {
  if (failed) { page.tag.set(failed); return; }
  if (did !== undefined) { for (const [one, n] of writing) if (n <= did) writing.delete(one); if (error) console.warn(error); return; }
  if (browse !== undefined) { open(browse, '_blank', 'noopener'); return; }
  if (show !== undefined) { const one = parts.get(show), go = () => one.show(start, end); if (one) (jumps ? jump(one, go) : go()); return; }
  if (select !== undefined) { parts.get(select)?.chosen({start, end}, mine); return; }
  if (light !== undefined) { parts.get(light)?.light(start, end); return; }
  if (focus !== undefined) { const one = parts.get(focus); if (one) jump(one, () => {}); return; }
  if (path === undefined || writing.has(path)) return;
  if (path === 'page/layout') return lay(JSON.parse(data));
  const [id, file] = path.split('/'), one = id === 'page' ? page : parts.get(id);
  if (!one) return;
  if (file === 'tag') one.tag.set(data);
  else if (file === 'body') { room(); one.set(add === undefined ? data : one.text + add); }
  else if (file === 'marks') one.mark(data);
  else if (file === 'state') one.state(JSON.parse(data));
};
machine.onerror = event => page.tag.set(`the machine did not start: ${event.message}`);
