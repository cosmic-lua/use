// Shows the open comments on a window: one dim line after the end of the line of their words, such as `◂ you: is this still true? (2)`, cut to the
// space there. A click on it opens the comment in a window of its own (home/apps/Comment). The program holds the comments (home/lib/sheet.tl), and
// home/lib/host.tl describes one (`Host.Remark`).

const made = (name, className, ...inside) => { const it = document.createElement(name); it.className = className; it.append(...inside); return it; };
/** Returns the last rectangle of a range that has some width, or its last one. */
const last = range => { const all = [...range.getClientRects()]; return all.findLast(({width}) => width) ?? all.at(-1); };
/** The space before a comment, and the least width that its words need. With less, only its sign shows. */
const BEFORE = 10, LEAST = 90;

/** The comments on the window of `drawing`. `write(line)` sends a line of `ctl`. */
export class Comments {
  element = made('div', 'groups');
  /** What the page shows of each comment, by its id. */
  shown = new Map();
  constructor(drawing, write) {
    Object.assign(this, {drawing, one: drawing.one, write}); const {element} = this;
    // A press on a comment is not for the text around it.
    for (const type of ['pointerdown', 'mousedown', 'touchend', 'click', 'dblclick']) element.addEventListener(type, event => event.stopPropagation());
    // A text field cannot contain the comments, so it scrolls with the wheel on them.
    element.addEventListener('wheel', event => { const {one} = this; if (!one.rendered) one.box.scrollBy(event.deltaX, event.deltaY); }, {passive: true});
  }
  /** Returns whether `node` is in a comment. */
  holds(node) { return this.element.contains(node) && !this.drawing.layer.contains(node); }
  make(id) {
    const sign = made('button', 'remark'), it = {id, sign}; sign.type = 'button'; sign.dataset.id = id;
    sign.addEventListener('click', () => this.write(`talk ${id}`));
    this.shown.set(id, it); this.element.append(sign); return it;
  }
  /** Draws `all`, the comments with their words at the present places. `more` says that the drawing has marks, which are in this element too. */
  draw(all, more) {
    const {one, element, shown} = this;
    for (const its of all) this.fill(shown.get(its.id) ?? this.make(its.id), its);
    for (const it of [...shown.values()]) if (!all.some(({id}) => id === it.id)) { it.sign.remove(); shown.delete(it.id); }
    const within = shown.size || more ? one.rendered ? one.body : one.plain : null;
    if (element.parentNode !== within) { if (!within) element.remove(); else if (one.rendered) within.prepend(element); else within.append(element); }
    if (!shown.size) return;
    element.style.right = one.rendered ? '' : `${one.typed.offsetWidth - one.typed.clientWidth}px`;
    // The comments of each line, in the order of their words.
    const lines = new Map();
    for (const it of [...shown.values()].sort((a, b) => a.its.on.from - b.its.on.from)) {
      const line = it.its.on.from < 0 ? undefined : one.rendered ? this.block(it.its.on) : one.line_end(it.its.on.to);
      it.sign.hidden = line === undefined; if (line !== undefined) lines.set(line, [...lines.get(line) ?? [], it]);
    }
    // All places are read before any is written.
    const places = [...lines].map(([line, its]) => [its, this.place(line)]);
    for (const [its, {left, top, room}] of places) {
      const each = room / its.length, short = each < LEAST; let x = left;
      for (const {sign} of its) { sign.classList.toggle('short', short); Object.assign(sign.style, {left: `${x}px`, top: `${top}px`, maxWidth: short ? '' : `${each - BEFORE}px`}); x += short ? 18 : each; }
    }
  }
  /** Returns the element of the rendered text after whose end a comment stands, or undefined if its words are not visible. */
  block(on) {
    const {body} = this.one, image = this.drawing.image(on), range = image ? undefined : this.one.places().shows(on.from, on.to), node = image ?? range?.endContainer;
    let it = node?.nodeType === Node.TEXT_NODE ? node.parentElement : node ?? (on.to <= on.from ? body.querySelector(':scope > :not(.groups, [hidden])') : undefined); if (!it || !it.getClientRects().length) return undefined;
    const near = it.closest('p, li, h1, h2, h3, h4, h5, h6'); if (near && near !== body && body.contains(near) && !near.closest('table, pre, details, .block')) return near;
    while (it.parentElement !== body) it = it.parentElement;
    return it;
  }
  /** Returns the place after the end of a line, and the space to the edge of the window. If the line has no space at its end, the comment stands at the edge. */
  place(line) {
    const {one, drawing} = this; let range;
    if (one.rendered) { const list = line.querySelector(':scope > :is(ul, ol)'); range = new Range(); range.selectNodeContents(line); if (list) range.setEndBefore(list); }
    else range = one.range(one.text.lastIndexOf('\n', line - 1) + 1, line);
    const {x, y, w, h} = drawing.box(last(range) ?? (one.rendered ? line : range).getBoundingClientRect()), edge = one.box.clientWidth - 8;
    // The first line of the source begins at the padding, also if it is empty. The sign of a heading that folds its section stands there too.
    let left = (w || h ? x + w : parseFloat(getComputedStyle(one.box).paddingLeft)) + BEFORE;
    if (one.rendered ? line.dataset.fold : one.sections.some(({from}) => from === line || from === line + 1)) left += 22;
    left = Math.min(left, edge - 18); return {left, top: y + h / 2, room: edge - left};
  }
  /** Shows the last text of a comment. */
  fill(it, its) {
    it.its = its; const {sign} = it, {line} = its;
    if (sign.textContent !== `◂ ${line}`) { sign.textContent = `◂ ${line}`; Object.assign(sign, {title: line, ariaLabel: `Comment: ${line}`}); }
    sign.classList.toggle('pale', Boolean(its.pale));
  }
}
