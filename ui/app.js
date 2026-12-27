// A column has a tag and windows. A window has a tag and a body. A tag is text, whose words can be commands.
import {Markdown} from 'https://run.cosmic.as/20261227-5b64f8ba1/markdown.js';
import {Html} from 'https://run.cosmic.as/20261227-5b64f8ba1/html.js';

const column = document.querySelector('.column');

/** A line of text at the top of `owner`, whose words can be the commands that `owner` has. */
class Tag {
  static all = new Set();
  /** Colors the words that are commands, in every tag. */
  static mark() {
    CSS.highlights?.set('command', new Highlight(...[...Tag.all].flatMap(tag => tag.commands())));
  }
  constructor(element, owner) {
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
  /** Offers the command `to` in place of `from`, and leaves the rest as the person wrote it. */
  swap(from, to) {
    const now = this.element.textContent, next = now.replace(new RegExp(`(?<!\\S)${from}(?!\\S)`), to);
    if (next !== now) this.element.textContent = next;
    Tag.mark();
  }
}

class Window {
  /** Opens at the end of the column, with the text `tag` in its tag. */
  constructor(tag) {
    this.commands = {Edit: () => this.edit(), View: () => this.view(), Get: () => this.get(), Del: () => this.close()};
    const part = (name, label) => { const it = document.createElement('div'); it.className = name; it.ariaLabel = label; it.spellcheck = false; return it; };
    this.element = document.createElement('section'); this.element.className = 'window';
    const line = part('tag', 'Tag'); line.role = 'textbox'; line.contentEditable = 'plaintext-only'; line.textContent = tag;
    this.body = part('body', 'Body'); this.body.tabIndex = 0;
    this.element.append(line, this.body); column.append(this.element);
    this.tag = new Tag(line, this); this.text = '';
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
  close() { Tag.all.delete(this.tag); this.element.remove(); Tag.mark(); }
}

new Tag(column.querySelector('.tag'), {commands: {New: () => new Window(' View Get Del | ').edit()}});
new Window('home.md Edit Get Del | ').get();
