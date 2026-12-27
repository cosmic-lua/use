// The page has a tag and columns, a column a tag and windows, a window a tag and a body. A tag is text, whose words can be commands.
import {Markdown} from 'https://run.cosmic.as/20261227-5b64f8ba1/markdown.js';
import {Html} from 'https://run.cosmic.as/20261227-5b64f8ba1/html.js';

/** An element with a class, and what stands in it. */
const made = (name, ...inside) => { const it = document.createElement('div'); it.className = name; it.append(...inside); return it; };

/** A line of text at the top of `owner`, whose words can be the commands that `owner` has. */
class Tag {
  static all = new Set();
  /** Colors the words that are commands, in every tag. */
  static mark() {
    CSS.highlights?.set('command', new Highlight(...[...Tag.all].flatMap(tag => tag.commands())));
  }
  constructor(text, owner) {
    const element = made('tag', text);
    Object.assign(element, {contentEditable: 'plaintext-only', role: 'textbox', ariaLabel: 'Tag', spellcheck: false});
    Object.assign(this, {element, owner}); Tag.all.add(this);
    element.addEventListener('input', Tag.mark);
    element.addEventListener('keydown', event => {
      if (event.key !== 'Enter' || event.isComposing) return;
      event.preventDefault();
      this.run(this.at());
    });
    element.addEventListener('click', event => {
      const range = getSelection().isCollapsed ? this.at() : undefined, box = range?.getBoundingClientRect();
      // The cursor goes to the nearest word also for a click beside it, which runs nothing.
      if (box && event.clientX >= box.left - 2 && event.clientX <= box.right + 2) this.run(range);
    });
    Tag.mark();
  }
  /** The places of the words that are commands. */
  commands() {
    return [...this.element.childNodes].filter(node => node.nodeType === Node.TEXT_NODE).flatMap(node => [...node.data.matchAll(/\S+/g)].filter(([word]) => Object.hasOwn(this.owner.commands, word)).map(found => {
      const range = new Range(); range.setStart(node, found.index); range.setEnd(node, found.index + found[0].length);
      return range;
    }));
  }
  /** The place of the command that the cursor is in. */
  at() {
    const {focusNode, focusOffset} = getSelection();
    return focusNode ? this.commands().find(range => range.isPointInRange(focusNode, focusOffset)) : undefined;
  }
  run(range) { if (range) this.owner.commands[range.toString()](); }
  /** What the owner is called: the first word, unless it is a command. */
  get name() { const word = this.element.textContent.match(/\S+/)?.[0]; return word === undefined || word === '|' || Object.hasOwn(this.owner.commands, word) ? '' : word; }
  gone() { Tag.all.delete(this); Tag.mark(); }
  /** Offers the command `to` in place of `from`, and leaves the rest as the person wrote it. */
  swap(from, to) {
    const now = this.element.textContent, next = now.replace(new RegExp(`(?<!\\S)${from}(?!\\S)`), to);
    if (next !== now) this.element.textContent = next;
    Tag.mark();
  }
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
  /** Puts `part` in, in the lower half of the largest. */
  add(part) {
    this.measure();
    const largest = this.all.reduce((most, one) => one.size > most.size ? one : most, {size: 0});
    part.size = largest.size === 0 ? 1 : largest.size /= 2;
    this.all.splice(this.all.indexOf(largest) + 1, 0, part); this.lay();
  }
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
    this.lay();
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
    addEventListener('pointerup', () => { end(); if (!moved) part.within.most(part); }, {signal});
    addEventListener('pointercancel', () => { end(); back(); for (const parts of before.keys()) parts.lay(); }, {signal});
  });
  box.addEventListener('keydown', event => { if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); part.within.most(part); } });
  return box;
}

const columns = new Parts(true);

class Column {
  constructor() {
    this.commands = {New: () => new Window(this, ' View Get Del | ').edit(), Sort: () => this.sort(), Delcol: () => this.close()};
    this.tag = new Tag('New Sort Delcol | ', this); this.windows = new Parts(false);
    this.element = made('column', made('line', handle(this, () => columns), this.tag.element), this.windows.element);
    columns.add(this);
  }
  sort() { this.windows.measure(); this.windows.all.sort((a, b) => a.tag.name < b.tag.name ? -1 : a.tag.name > b.tag.name ? 1 : 0); this.windows.lay(); }
  close() {
    for (const window of [...this.windows.all]) window.close();
    columns.measure(); columns.remove(this); this.element.remove(); columns.lay(); this.tag.gone();
  }
}

class Window {
  /** Opens in `column`, with `text` in its tag. */
  constructor(column, text) {
    this.commands = {Edit: () => this.edit(), View: () => this.view(), Get: () => this.get(), Del: () => this.close()};
    this.tag = new Tag(text, this); this.text = '';
    this.body = made('body'); Object.assign(this.body, {ariaLabel: 'Body', spellcheck: false, tabIndex: 0});
    const under = event => columns.all.find(({element}) => { const {left, right} = element.getBoundingClientRect(); return event.clientX >= left && event.clientX < right; })?.windows;
    this.element = made('window', made('line', handle(this, under), this.tag.element), this.body);
    column.windows.add(this);
  }
  get editing() { return this.body.classList.contains('text'); }
  /** Shows the body rendered. */
  view() {
    if (this.editing) this.text = this.body.innerText;
    this.body.classList.remove('text'); this.body.contentEditable = 'false';
    this.body.innerHTML = Html.raw(Markdown.html(this.text));
    this.tag.swap('View', 'Edit');
  }
  /** Shows the body as text to change. */
  edit() {
    if (!this.editing) { this.body.classList.add('text'); this.body.contentEditable = 'plaintext-only'; this.body.textContent = this.text; this.body.scrollTop = 0; }
    this.body.focus(); this.tag.swap('Edit', 'View');
  }
  /** Loads the file that the tag names. */
  async get() {
    const {name} = this.tag;
    const reply = name === '' ? null : await fetch(name, {cache: 'no-cache'}).catch(() => null);
    this.text = name === '' ? 'Get: the tag has no name of a file' : reply?.ok ? await reply.text() : `${name}: ${reply ? reply.status === 404 ? 'no such file' : reply.status : 'not reached'}`;
    if (this.editing) this.body.textContent = this.text; else this.view();
  }
  close() { const {within} = this; within.measure(); within.remove(this); this.element.remove(); within.lay(); this.tag.gone(); }
}

const all = new Tag('Newcol | ', {commands: {Newcol: () => new Column()}});
document.querySelector('.page').append(made('line', all.element), columns.element);
new Window(new Column(), 'home.md Edit Get Del | ').get();
Tag.mark();
