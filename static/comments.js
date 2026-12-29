// Shows the open comments on a window. The texts of a comment and a field for an answer are a group under the line of its words. A sign at the end of
// that line folds the group and opens it, and is all that a folded one shows. The program holds the comments (home/lib/sheet.tl), and home/lib/host.tl
// describes one (`Host.Remark`).
//
// In a rendered text, the group stands in the margin below its paragraph. In the source, it lies over empty lines, which only the field has (folds.js).

const made = (name, className, ...inside) => { const it = document.createElement(name); it.className = className; it.append(...inside); return it; };
/** The space above a group and below the last one of a line, in pixels. */
const ABOVE = 6, BELOW = 10;
/** Returns a time in the form of the person's browser. */
const time = at => { const its = new Date(at); return isNaN(its) ? at : its.toLocaleString([], {dateStyle: 'medium', timeStyle: 'short'}); };
/** Returns the last rectangle of a range that has some width, or its last one. */
const last = range => { const all = [...range.getClientRects()]; return all.findLast(({width}) => width) ?? all.at(-1); };

/** The comments on the window of `drawing`. `write(line)` sends a line of `ctl`. */
export class Comments {
  element = made('div', 'groups');
  /** What the page shows of each comment, by its id: the comment, its sign, its group and the parts of that. */
  shown = new Map();
  /** The elements of the rendered text that make room for groups: the property and its value. */
  roomy = new Map();
  /** The id of a comment whose field gets the cursor as soon as the page has it. */
  wanted = undefined;
  constructor(drawing, write) {
    Object.assign(this, {drawing, one: drawing.one, write}); const {element, one} = this;
    this.sizes = new ResizeObserver(() => drawing.later());
    // What the person does in a group is not for the text around it.
    for (const type of ['pointerdown', 'mousedown', 'touchend', 'click', 'dblclick', 'keydown', 'keyup', 'beforeinput', 'input', 'change']) element.addEventListener(type, event => event.stopPropagation());
    element.addEventListener('pointerdown', () => one.choose());
    // A text field cannot contain the groups, so it scrolls with the wheel and the finger on them.
    element.addEventListener('wheel', event => { if (!one.rendered) one.box.scrollBy(event.deltaX, event.deltaY); }, {passive: true});
    let y; element.addEventListener('touchstart', event => { y = event.touches[0].clientY; }, {passive: true});
    element.addEventListener('touchmove', event => { const now = event.touches[0].clientY; if (!one.rendered) one.box.scrollBy(0, y - now); y = now; }, {passive: true});
    // A selection in the text goes on below a group.
    one.element.addEventListener('pointerdown', event => { if (!this.holds(event.target)) element.inert = one.box.contains(event.target); }, true);
    for (const type of ['pointerup', 'pointercancel']) addEventListener(type, () => { element.inert = false; }, true);
  }
  /** Returns whether `node` is in a group or a sign. */
  holds(node) { return this.element.contains(node); }
  /** Whether an open group lies over the text, because the field of a text with `\r` cannot have empty lines for it. It then opens only for a press. */
  get covers() { const {one} = this; return !one.rendered && one.text.includes('\r'); }
  /** Makes the sign and the group of a comment. */
  make(id) {
    const texts = made('div', 'texts'), field = made('textarea', 'answer'), send = made('button', '', 'Answer'), shut = made('button', '', 'Close'), sign = made('button', 'remark'), group = made('div', 'group', texts, field, made('div', 'does', send, shut)), it = {id, sign, group, texts, field};
    Object.assign(field, {rows: 1, ariaLabel: 'Answer', placeholder: 'Answer', enterKeyHint: 'send'}); Object.assign(group, {role: 'group', ariaLabel: 'Comment'}); for (const one of [send, shut, sign]) one.type = 'button';
    group.dataset.id = sign.dataset.id = id;
    sign.addEventListener('click', event => { if (this.covers) { it.over = !it.over; this.drawing.draw(); } else this.say(it, {folded: !it.its.folded, all: event.altKey || undefined}); });
    send.addEventListener('click', () => this.answer(it)); shut.addEventListener('click', () => this.answer(it, true));
    texts.addEventListener('click', event => this.one.follow(event));
    group.addEventListener('keydown', event => {
      if (event.isComposing) return;
      if (event.key === 'Escape') { event.preventDefault(); this.one.box.focus({preventScroll: true}); }
      else if (event.key === 'Enter' && !event.shiftKey && event.target === field) { event.preventDefault(); this.answer(it); }
    });
    this.sizes.observe(group); this.shown.set(id, it); this.element.append(sign, group); return it;
  }
  say({id}, what) { this.write(`comment ${JSON.stringify({id, ...what})}`); }
  /** Adds what the person typed as an answer. If `closed` is true, also closes the comment. */
  answer(it, closed) {
    const words = it.field.value.trim(); if (!words && !closed) { it.field.focus(); return; }
    // An answer to a comment that is closed meanwhile opens it again. The words stay in the field until they are in the comment.
    this.say(it, {words, closed: closed || (it.its.closed ? false : undefined)}); it.sent = words; it.shut = closed;
    if (closed) this.one.box.focus({preventScroll: true});
  }
  /** Puts the cursor in the field of the comment `id`. */
  open(id) {
    const it = this.shown.get(id), {box} = this.one; this.wanted = it && !it.its.folded ? undefined : id; if (this.wanted) return;
    if (this.covers && !it.over) { it.over = true; this.drawing.draw(); }
    it.field.focus({preventScroll: true});
    const its = it.group.getBoundingClientRect(), {top, bottom} = box.getBoundingClientRect(); if (its.bottom > bottom) box.scrollTop += Math.min(its.bottom - bottom + BELOW, its.top - top - 40);
  }
  /** Returns those of `now` that are not in `next` and have words in their field that the person did not close them with. An agent can close a comment while the person types. */
  kept(now, next) { return now.filter(({id}) => !next.some(one => one.id === id) && this.unsent(id)).map(one => ({...one, closed: true, folded: undefined})); }
  unsent(id) { const it = this.shown.get(id), words = it?.field.value.trim(); return Boolean(words) && !(it.shut && words === it.sent); }
  /** Draws `all`, the comments with their words at the present places. */
  draw(all) {
    const {one, element, shown} = this;
    for (const its of all) this.fill(shown.get(its.id) ?? this.make(its.id), its);
    for (const it of [...shown.values()]) if (!all.some(({id}) => id === it.id)) { it.sign.remove(); it.group.remove(); this.sizes.unobserve(it.group); shown.delete(it.id); }
    const within = shown.size ? one.rendered ? one.body : one.plain : null;
    if (element.parentNode !== within) { this.loose(); if (!within) element.remove(); else if (one.rendered) within.prepend(element); else within.append(element); }
    if (!one.rendered) this.loose();
    if (!shown.size) { this.loose(); one.gap([]); return; }
    element.style.right = one.rendered ? '' : `${one.typed.offsetWidth - one.typed.clientWidth}px`;
    // The comments of each line, in the order of their words.
    const lines = new Map();
    for (const it of [...shown.values()].sort((a, b) => a.its.on.from - b.its.on.from)) {
      const line = it.its.on.from < 0 ? undefined : one.rendered ? this.block(it.its.on) : one.line_end(it.its.on.to), {sign, group, its} = it;
      sign.hidden = line === undefined; group.hidden = line === undefined || Boolean(this.covers ? !it.over : its.folded);
      if (line !== undefined) lines.set(line, [...lines.get(line) ?? [], it]);
    }
    const high = its => its.reduce((sum, {group}) => sum + (group.hidden ? 0 : group.offsetHeight + ABOVE), 0);
    if (one.rendered) this.space(new Map([...lines].map(([line, its]) => [line, high(its)]).filter(([, all]) => all)));
    else one.gap([...lines].map(([, its]) => ({to: Math.max(...its.map(({its: {on}}) => on.to)), high: high(its)})).filter(({high: all}) => all).map(({to, high: all}) => ({to, high: all + BELOW})));
    for (const [line, its] of lines) this.put(line, its, high(its));
    if (this.wanted && shown.has(this.wanted)) this.open(this.wanted);
  }
  /** Returns the element of the rendered text after which the group of a comment stands, or undefined if its words are not visible. */
  block(on) {
    const {body} = this.one, image = this.drawing.image(on), range = image ? undefined : this.one.places().find({start: on.from, end: on.to}), node = image ?? range?.endContainer;
    let it = node?.nodeType === Node.TEXT_NODE ? node.parentElement : node ?? (on.to <= on.from ? body.querySelector(':scope > :not(.groups, [hidden])') : undefined); if (!it || !it.getClientRects().length) return undefined;
    const near = it.closest('p, li, h1, h2, h3, h4, h5, h6'); if (near && near !== body && body.contains(near) && !near.closest('table, pre, details, .block')) return near;
    while (it.parentElement !== body) it = it.parentElement;
    return it;
  }
  /** Makes the room for the groups: in the margin below each element, or above the list in it. */
  space(all) {
    const now = new Map([...all].map(([line, high]) => { const list = line.querySelector(':scope > :is(ul, ol)'); return [list ?? line, [list ? 'marginTop' : 'marginBottom', `${high + BELOW}px`]]; }));
    for (const [it, [name]] of this.roomy) if (now.get(it)?.[0] !== name) this.loosen(it, name);
    for (const [it, [name, value]] of now) if (it.style[name] !== value) it.style[name] = value;
    this.roomy = now;
  }
  loosen(it, name) { it.style[name] = ''; if (!it.getAttribute('style')) it.removeAttribute('style'); }
  /** Takes the room away, so that the rendered text is as the program sent it. */
  loose() { for (const [it, [name]] of this.roomy) this.loosen(it, name); this.roomy = new Map(); }
  /** Puts the signs at the end of a line, and the open groups below it. */
  put(line, its, all) {
    const {one, drawing} = this; let range, under;
    if (one.rendered) {
      const list = line.querySelector(':scope > :is(ul, ol)'); range = new Range(); range.selectNodeContents(line); if (list) range.setEndBefore(list);
      const {y, h} = drawing.box(line.getBoundingClientRect()); under = list ? drawing.box(list.getBoundingClientRect()).y - all - BELOW : y + h;
    } else { range = one.range(one.text.lastIndexOf('\n', line - 1) + 1, line); }
    const at = last(range) ?? (one.rendered ? line : range).getBoundingClientRect(), {x, y, w, h} = drawing.box(at); under ??= y + h;
    // The first line of the source begins at the padding, also if it is empty.
    let left = at.width || at.height ? x + w : parseFloat(getComputedStyle(one.box).paddingLeft), top = under + ABOVE;
    // The sign of a heading that folds its section stands there too.
    if (one.rendered ? line.dataset.fold : one.sections.some(({from}) => from === line || from === line + 1)) left += 22;
    for (const {sign, group} of its) {
      Object.assign(sign.style, {left: `${Math.min(left + 6, one.box.clientWidth - sign.offsetWidth)}px`, top: `${y + h / 2}px`}); left += sign.offsetWidth + 4;
      if (group.hidden) continue;
      group.style.top = `${top}px`; top += group.offsetHeight + ABOVE;
    }
  }
  /** Shows the present texts of a comment. */
  fill(it, its) {
    it.its = its; const {sign, group, texts} = it, first = its.says[0].text, folded = this.covers ? !it.over : Boolean(its.folded), words = `${folded ? '▸' : '▾'}${its.says.length}`;
    group.classList.toggle('closed', Boolean(its.closed)); if (sign.textContent !== words) sign.textContent = words;
    if (sign.title !== first) Object.assign(sign, {title: first, ariaLabel: `Comment: ${first}`}); sign.ariaExpanded = String(!folded); sign.classList.toggle('pale', Boolean(its.pale));
    const now = JSON.stringify(its.says); if (now === it.now) return; it.now = now;
    if (it.sent && its.says.some(({text: said, by}) => !by && said === it.sent)) { const {value} = it.field; if (value.trimStart().startsWith(it.sent)) it.field.value = value.trimStart().slice(it.sent.length).trimStart(); it.sent = undefined; }
    // The field stays in view below a new text.
    if (document.activeElement === it.field) this.wanted = it.id;
    texts.replaceChildren(...its.says.map(({at, by, html}) => { const text = made('div', 'text'); text.innerHTML = html; return made('div', 'said', made('div', 'who', made('b', '', by ?? 'you'), ` ${time(at)}`), text); }));
  }
}
