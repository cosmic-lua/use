// Shows the marks on a window, and reports what the person draws. The program holds the marks and decides on which words they are (home/lib/drawing.tl).
// Here is only what needs the screen: where words stand, the pointer and the shapes. home/lib/host.tl describes a mark (`Host.Mark`) and what goes back
// (`Host.Stroke`). All numbers of a placed mark are pixels from the start of the text, before a scroll.

import {Comments} from './comments.js';
import {change} from './folds.js';

const NAMESPACE = 'http://www.w3.org/2000/svg';
const node = (name, attributes = {}, ...inside) => { const it = document.createElementNS(NAMESPACE, name); for (const [key, value] of Object.entries(attributes)) it.setAttribute(key, value); it.append(...inside); return it; };
const whole = n => Math.round(n * 10) / 10;
/** Returns `path`, the lines of a pen, with each point changed by `to`. */
const each = (path, to) => path.replace(/(-?[\d.]+)[\s,]+(-?[\d.]+)/g, (_, x, y) => { const at = to({x: +x, y: +y}); return `${whole(at.x)} ${whole(at.y)}`; });
/** Returns `marks` after their text changed from `was` to `now`. This only moves the words behind the change. If that is not enough, the program sends the marks again. Until then, a mark without its words is not visible. */
function moved(marks, was, now) {
  const {from, past, text} = change(was, now), more = text.length - (past - from);
  const spot = one => one && one.to > one.from ? past - from && !text && from <= one.from && past >= one.to ? {...one, from: -1, to: -1} : {...one, from: one.from < from ? one.from : one.from >= past ? one.from + more : from, to: one.to <= from ? one.to : one.to >= past ? one.to + more : from + text.length} : one;
  return marks.map(mark => ({...mark, on: spot(mark.on), to: spot(mark.to)}));
}

/** The marks of the window `one`. `write(line)` sends a line of `ctl`, and returns its number. */
export class Drawing {
  tool = undefined; chosen = undefined;
  /** The mark of the last click, and its time. */
  clicked = undefined;
  /** The marks as the program sent them and the text that they fit, and the same for the text that the window shows. */
  sent = {marks: [], comments: [], of: ''}; now = this.sent;
  /** The mark that the pointer draws or moves now, and those that the program has not taken yet, each with the number of its line. */
  waits = undefined; asked = [];
  constructor(one, write) {
    Object.assign(this, {one, write});
    this.ink = node('svg', {class: 'ink'}); this.layer = document.createElement('div'); this.layer.className = 'layer'; this.layer.append(this.ink); this.comments = new Comments(this, write);
    this.element = document.createElement('div'); this.element.className = 'drawing'; this.element.tabIndex = -1; this.element.append(this.layer);
    const {body, typed, element} = one, later = () => this.later();
    new MutationObserver(all => { if (all.some(({target, addedNodes, removedNodes}) => { const {comments} = this, nodes = [...addedNodes, ...removedNodes]; return !comments.element.contains(target) && !(nodes.length && nodes.every(one => one === comments.element)); })) later(); }).observe(body, {childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ['open', 'hidden']});
    for (const box of [body, typed]) { box.addEventListener('scroll', () => this.scroll()); new ResizeObserver(later).observe(box); }
    body.addEventListener('load', later, true); for (const type of ['input', 'compositionend']) typed.addEventListener(type, later); document.fonts?.ready.then(later);
    element.addEventListener('pointerdown', event => this.down(event), true);
    // While the person draws, the text gets no clicks.
    for (const type of ['mousedown', 'click', 'dblclick', 'contextmenu']) element.addEventListener(type, event => { if (this.inside(event)) { event.preventDefault(); event.stopPropagation(); } }, true);
    this.element.addEventListener('wheel', event => one.box.scrollBy(event.deltaX, event.deltaY), {passive: true});
    this.element.addEventListener('keydown', event => {
      if (event.target !== this.element || !this.tool || event.metaKey || event.ctrlKey || event.altKey) return;
      if ((event.key === 'Backspace' || event.key === 'Delete') && this.chosen) this.write(`erase ${this.chosen}`);
      else if (event.key === 'Escape' && this.chosen) { this.chosen = undefined; this.draw(); }
      else if (event.key === 'Escape') this.write('draw done');
      else return;
      event.preventDefault(); event.stopPropagation();
    });
  }
  /** Takes the marks, the open comments and the tool from the program. */
  set(marks, comments, tool) {
    const {one} = this;
    this.sent = this.now = {marks, comments, of: one.latest};
    if (!marks.some(({id}) => id === this.chosen)) this.chosen = undefined;
    const other = tool !== this.tool;
    if (this.tool && !tool) { this.keep(); this.chosen = undefined; if (document.activeElement === this.element) one.box.focus({preventScroll: true}); }
    this.tool = tool; one.element.classList.toggle('draws', Boolean(tool)); one.element.dataset.tool = tool ?? '';
    // The keys are for the marks, also after a click on a tool in the tag.
    if (tool && other && !this.field && one.element.classList.contains('current')) this.focus();
    this.draw();
  }
  /** The program has done all lines up to the number `n`. */
  did(n) { if (this.asked.length) { this.asked = this.asked.filter(one => one.n > n); this.draw(); } }
  /** Takes the keys. A cursor that stays in the tag would take them back at its next change. */
  focus() { getSelection().removeAllRanges(); this.element.focus({preventScroll: true}); }
  /** The marks for the text that the window shows now. */
  get marks() { return this.fitted.marks; }
  /** The marks and the comments for that text. */
  get fitted() {
    const {text} = this.one;
    if (text === this.sent.of) this.now = this.sent;
    else if (text !== this.now.of) this.now = {marks: moved(this.now.marks, this.now.of, text), comments: moved(this.now.comments, this.now.of, text), of: text};
    return this.now;
  }
  /** Draws the marks again before the next frame. */
  later() { if (this.sent.marks.length || this.sent.comments.length || this.tool) this.soon ??= requestAnimationFrame(() => { this.soon = undefined; this.draw(); }); }
  /** Moves the marks with the source, which cannot contain them. In a rendered text they are in the text, so the browser scrolls both in one step. */
  scroll() { const {box, rendered} = this.one; this.layer.style.transform = rendered ? '' : `translate(${-box.scrollLeft}px, ${-box.scrollTop}px)`; }

  /** Returns the position of the event in the text. The map shows the windows smaller. */
  at({clientX, clientY}) { const {left, top, size} = this.origin(); return {x: (clientX - left) / size, y: (clientY - top) / size}; }
  /** Returns the start of the text on the screen, and its size there. */
  origin() { const {box} = this.one, {left, top, width} = box.getBoundingClientRect(), size = width / box.offsetWidth || 1; return {left: left + box.clientLeft * size - box.scrollLeft * size, top: top - box.scrollTop * size, size}; }
  /** Returns the box of a rectangle of the screen. */
  box({left: x, top: y, width, height}) { const {left, top, size} = this.origin(); return {x: (x - left) / size, y: (y - top) / size, w: width / size, h: height / size}; }

  /** The image that is the whole text of the window, if there is one. */
  get whole() { const all = this.one.rendered ? this.one.body.querySelectorAll('img') : []; return all.length === 1 && /\/body\.svg$/.test(all[0].dataset.file) ? all[0] : undefined; }
  /** Returns the box of a range of the screen, or undefined if it is not visible. */
  around(range) {
    const all = [...range?.getClientRects() ?? []].filter(({width, height}) => width && height); if (!all.length) return undefined;
    const left = Math.min(...all.map(one => one.left)), top = Math.min(...all.map(one => one.top));
    return this.box({left, top, width: Math.max(...all.map(one => one.right)) - left, height: Math.max(...all.map(one => one.bottom)) - top});
  }
  /** Returns the image of `spot`, if it is on one that the window shows. */
  image({from, to, picture}) { return picture && (to > from ? this.one.rendered && this.one.places().images.find(one => one.from === from)?.img : this.whole) || undefined; }
  /** Returns the box of the words of `spot` now, or undefined if they are not visible. `scale` is that of an image. */
  words(spot) {
    const {one} = this, {from, to, picture, wide} = spot, image = from < 0 ? undefined : this.image(spot);
    if (from < 0) return undefined;
    if (image) { const box = this.box(image.getBoundingClientRect()); return {...box, scale: wide ? box.w / wide : 1}; }
    if (to <= from) return {x: 0, y: 0, w: 0, h: 0, scale: 1};
    // In the source, a program's mark on a picture is on its words.
    const box = (!picture || !one.rendered && !wide) && this.around(one.rendered ? one.places().shows(from, to) : one.range(from, to));
    return box ? {...box, scale: 1} : undefined;
  }
  /** Returns `mark` with its numbers for the text as it is on the screen now, or undefined if its words are not visible. */
  place(mark) {
    const on = this.words(mark.on), end = mark.to ? this.words(mark.to) : on;
    if (!on || !end) return undefined;
    if (mark.path) return {...mark, path: each(mark.path, ({x, y}) => ({x: on.x + x * on.scale, y: on.y + y * on.scale}))};
    const points = mark.points?.flatMap(([u, v, x, y], n) => { const its = n && mark.kind === 'arrow' ? end : on; return [its.x + u * its.w + x * its.scale, its.y + v * its.h + y * its.scale]; });
    if (points) return {...mark, points: mark.kind === 'box' ? [points[0], points[1], Math.max(points[2], points[0] + 6), Math.max(points[3], points[1] + 6)] : points};
    // Without points, the arrow goes from the side of the one words to the near side of the others.
    const right = end.x > on.x + on.w, down = end.y > on.y + on.h, level = !down && end.y + end.h > on.y;
    return {...mark, points: level ? [right ? on.x + on.w + 3 : on.x - 3, on.y + on.h / 2, right ? end.x - 5 : end.x + end.w + 5, end.y + end.h / 2] : [on.x + on.w / 2, down ? on.y + on.h : on.y, end.x + end.w / 2, down ? end.y - 3 : end.y + end.h + 3]};
  }
  /** Returns the shape of a placed mark. */
  shape({kind, points: at, path, text, lines = [text]}) {
    if (kind === 'pen') return node('path', {d: path});
    if (kind === 'box') return node('rect', {x: at[0], y: at[1], width: Math.max(at[2] - at[0], 0), height: Math.max(at[3] - at[1], 0), rx: 4});
    if (kind === 'text') return node('text', {x: at[0], y: at[1]}, ...lines.map((line, n) => { const row = node('tspan', {x: at[0], dy: n ? '1.3em' : 0}); row.textContent = line; return row; }));
    const [x1, y1, x2, y2] = at, turn = Math.atan2(y2 - y1, x2 - x1), long = Math.min(12, Math.hypot(x2 - x1, y2 - y1) / 2), side = by => `${x2 - long * Math.cos(turn + by)} ${y2 - long * Math.sin(turn + by)}`;
    return node('path', {d: `M${x1} ${y1}L${x2} ${y2}M${side(.5)}L${x2} ${y2}L${side(-.5)}`});
  }
  draw() {
    const {one, ink, element} = this, {box} = one;
    Object.assign(element.style, {left: `${box.offsetLeft + (box === one.typed ? one.plain.offsetLeft : 0)}px`, top: `${box.offsetTop + (box === one.typed ? one.plain.offsetTop : 0)}px`, width: `${box.clientWidth}px`, height: `${box.clientHeight}px`});
    // The comments first, because their groups move the text.
    this.comments.draw(this.fitted.comments, one.rendered && Boolean(this.marks.length || this.tool || this.asked.length || this.waits)); this.scroll();
    const place = one.rendered && this.comments.element.isConnected ? this.comments.element : element; if (this.layer.parentNode !== place) place.append(this.layer);
    const late = [...this.asked.map(({mark}) => mark), ...this.waits ? [this.waits] : []], all = [...this.marks.filter(({id}) => !late.some(one => one.id === id)), ...late.filter((one, n) => !one.id || !late.slice(n + 1).some(({id}) => id === one.id))];
    ink.replaceChildren(...all.flatMap(mark => {
      const its = late.includes(mark) ? mark : this.place(mark);
      if (!its) return [];
      const {id = '', kind, pale, points: at} = its, shape = this.shape(its), chosen = id && id === this.chosen, all = node('g', {class: `mark ${kind}${pale ? ' gone' : ''}${chosen ? ' chosen' : ''}`, 'data-id': id});
      const hit = shape.cloneNode(true); hit.setAttribute('class', 'hit'); all.append(shape, hit);
      const ends = kind === 'box' ? [[0, 1], [2, 1], [2, 3], [0, 3]] : kind === 'arrow' ? [[0, 1], [2, 3]] : [];
      if (chosen) for (const [x, y] of ends) all.append(node('circle', {cx: at[x], cy: at[y], r: 5, 'data-x': x, 'data-y': y}));
      return [all];
    }));
    // The paper behind a text, so that it can be read over other text.
    for (const text of ink.querySelectorAll('.text > text:first-child')) { const {x, y, width, height} = text.getBBox(); text.before(node('rect', {class: 'paper', x: x - 5, y: y - 3, width: width + 10, height: height + 6, rx: 3})); }
  }

  /** Returns whether the event is on the text of the window while the person draws. */
  inside(event) { const {one, tool, element, field} = this, {target} = event; return Boolean(tool) && target !== field && !this.comments.holds(target) && (one.box.contains(target) || this.layer.contains(target) || element.contains(target)) && !(target === one.box && event.offsetX > one.box.clientWidth); }
  /** Returns the id of the mark at the event. */
  under({clientX, clientY}) { return document.elementsFromPoint(clientX, clientY).find(one => this.ink.contains(one) && one.closest('.mark'))?.closest('.mark').dataset.id || undefined; }
  /** Returns the position in the source that is nearest to a point of the text. */
  source({x, y}) {
    const {one, element} = this, {left, top, size} = this.origin(), {left: l, right, top: t, bottom} = one.box.getBoundingClientRect(), into = (n, least, most) => Math.max(least + 2, Math.min(most - 2, n)), {box} = one, was = box.scrollTop;
    // The browser finds only text that is in view. The marks lie over it.
    const down = top + y * size, more = down < t || down > bottom ? (down - (t + bottom) / 2) / size : 0;
    const {layer} = this; layer.style.visibility = element.style.visibility = 'hidden'; if (more) box.scrollTop = was + more;
    try { return one.under_mouse({clientX: into(left + x * size, l, right), clientY: into(down - (box.scrollTop - was) * size, t, bottom)}); } finally { layer.style.visibility = element.style.visibility = ''; if (more) box.scrollTop = was; }
  }
  /** Returns the words near the part of the text from `top` to `bottom`, as `Host.Near`. */
  near(top, bottom) {
    const {one, whole: picture} = this, {text} = one, flat = (from, to, {x, y, w, h}) => ({from, to, x: whole(x), y: whole(y), w: whole(w), h: whole(h)});
    if (picture) return {at: 0, text: '', words: [flat(0, 0, this.box(picture.getBoundingClientRect()))]};
    // One word above and one below are enough, but beside a table the browser can give another row.
    const ends = [this.source({x: 0, y: top - 30}) ?? 0, this.source({x: one.box.clientWidth, y: bottom + 30}) ?? text.length], half = at => at + (/[\uDC00-\uDFFF]/.test(text[at] ?? '') ? 1 : 0), at = half(Math.max(Math.min(...ends) - 200, 0)), past = half(Math.max(...ends) + 200), part = text.slice(at, past);
    const images = one.rendered ? one.places().images.filter(({from, to}) => from >= at && to <= at + part.length) : [];
    const words = [...part.matchAll(/[\p{L}\p{N}_]+/gu)].map(its => ({start: at + its.index, end: at + its.index + its[0].length})).filter(({start}) => !images.some(({from, to}) => start >= from && start < to));
    const all = [...one.places().each(one.rendered ? words : words.map(({start, end}) => ({start: one.visible.out(start), end: one.visible.out(end), from: start, to: end}))).flatMap(range => { const box = this.around(range), {start, end, from = start, to = end} = range.part; return box ? [flat(from - at, to - at, box)] : []; }), ...images.map(({from, to, img}) => flat(from - at, to - at, this.box(img.getBoundingClientRect())))];
    return {at, text: part, words: all.sort((a, b) => a.from - b.from)};
  }
  /** Shows `mark` until the program has taken it, and sends `its` parts. */
  ask_for(mark, its) { const n = this.write(`stroke ${JSON.stringify(its)}`); this.asked.push({n, mark}); this.draw(); }
  /** Sends a new or changed mark. `end` is the end of an arrow that the person moved. */
  send(mark, end) {
    const {id, kind, points, path} = mark, ys = points ? points.filter((_, n) => n % 2) : []; if (path) each(path, at => { ys.push(at.y); return at; });
    const was = end && this.marks.find(one => one.id === id), box = spot => { const its = spot && this.words(spot); return its && [its.x, its.y, its.w, its.h].map(whole); };
    this.ask_for(mark, {id, kind, points: points?.map(whole), path, text: mark.text, near: this.near(Math.min(...ys), Math.max(...ys)), moved: end, ...(end === 1 ? {to: box(was.to)} : end === 2 ? {on: box(was.on)} : {})});
  }

  /** Follows a pointer: a drag draws, or moves the selected mark or one of its ends. A click selects the mark there. */
  down(event) {
    if (!this.inside(event) || event.button !== 0) return;
    event.preventDefault(); event.stopPropagation(); this.keep(); this.one.choose(); this.focus();
    const {tool, one} = this, start = this.at(event), id = this.under(event), end = event.target.dataset?.x !== undefined ? event.target.dataset : undefined, mark = id && id === this.chosen ? this.marks.find(its => its.id === id) : undefined, from = mark && this.place(mark);
    if (tool === 'erase' && !from) { this.rub(event); return; }
    const drag = new AbortController(), {signal} = drag, trail = [start]; let moves = false;
    /** Returns the mark for the pointer at `to`. */
    const drawn = to => {
      if (from) {
        const x = to.x - start.x, y = to.y - start.y, by = at => ({x: at.x + x, y: at.y + y});
        if (end) { const at = [...from.points]; at[end.x] += x; at[end.y] += y; return {...from, points: from.kind === 'box' ? [Math.min(at[0], at[2]), Math.min(at[1], at[3]), Math.max(at[0], at[2]), Math.max(at[1], at[3])] : at}; }
        return {...from, points: from.points?.map((n, k) => k % 2 ? n + y : n + x), path: from.path && each(from.path, by)};
      }
      if (tool === 'box') return {kind: 'box', points: [Math.min(start.x, to.x), Math.min(start.y, to.y), Math.max(start.x, to.x), Math.max(start.y, to.y)]};
      if (tool === 'arrow') return {kind: 'arrow', points: [start.x, start.y, to.x, to.y]};
      if (tool === 'pen') return {kind: 'pen', path: `M${trail.map(({x, y}) => `${whole(x)} ${whole(y)}`).join('L')}`};
      return undefined;
    };
    const {pointerId} = event, off = () => { drag.abort(); this.waits = undefined; };
    addEventListener('pointermove', move => {
      if (move.pointerId !== pointerId) return;
      for (const its of move.getCoalescedEvents?.().length ? move.getCoalescedEvents() : [move]) trail.push(this.at(its));
      moves ||= Math.hypot(trail.at(-1).x - start.x, trail.at(-1).y - start.y) > 3;
      if (moves) { this.waits = drawn(trail.at(-1)); this.draw(); }
    }, {signal});
    addEventListener('pointerup', up => {
      if (up.pointerId !== pointerId) return;
      off();
      if (moves && (from || tool !== 'text')) {
        this.send(drawn(this.at(up)), end && from.kind === 'arrow' ? end.x === '0' ? 1 : 2 : undefined);
        return;
      }
      // The browser reports no double click, because the shape under the first click is drawn again.
      const twice = id && id === this.clicked?.id && up.timeStamp - this.clicked.at < 500, its = twice && this.marks.find(one => one.id === id); this.clicked = {id, at: up.timeStamp};
      if (its?.kind === 'text') { const placed = this.place(its); if (placed) return this.ask(placed.points, its); }
      if (id || tool !== 'text') this.chosen = id; else { this.chosen = undefined; this.draw(); return this.ask([start.x, start.y + 5]); }
      this.draw();
    }, {signal});
    addEventListener('pointercancel', () => { off(); this.draw(); }, {signal});
    signal.addEventListener('abort', () => { if (!one.element.isConnected) this.waits = undefined; });
  }
  /** Follows the pointer as an eraser: the marks that it crosses become pale, and go when it is released. */
  rub(event) {
    const drag = new AbortController(), {signal} = drag, {pointerId} = event, gone = new Set(); let last = event;
    const at = ({clientX, clientY}) => {
      // Escape can end the drawing during the drag.
      if (this.tool !== 'erase') return;
      // A fast pointer jumps, so the points between are crossed too.
      const steps = Math.ceil(Math.hypot(clientX - last.clientX, clientY - last.clientY) / 4) || 1, {clientX: x, clientY: y} = last;
      for (let n = 0; n <= steps; n++) { const id = this.under({clientX: x + (clientX - x) * n / steps, clientY: y + (clientY - y) * n / steps}); if (id) gone.add(id); }
      last = {clientX, clientY}; for (const one of this.ink.children) one.classList.toggle('rubbed', gone.has(one.dataset.id));
    };
    this.chosen = undefined; at(event);
    addEventListener('pointermove', move => { if (move.pointerId === pointerId) for (const its of move.getCoalescedEvents?.().length ? move.getCoalescedEvents() : [move]) at(its); }, {signal});
    addEventListener('pointerup', up => { if (up.pointerId !== pointerId) return; drag.abort(); at(up); if (gone.size && this.tool === 'erase') this.write(`erase ${[...gone].join(' ')}`); }, {signal});
    addEventListener('pointercancel', () => { drag.abort(); this.draw(); }, {signal});
  }
  /** Opens a field for a text at a point, or for the text of `mark`. */
  ask([x, y], mark) {
    const field = document.createElement('input'); Object.assign(field, {className: 'label', value: mark?.text ?? '', ariaLabel: 'Text on the window'});
    Object.assign(field.style, {left: `${x - 5}px`, top: `${y - 20}px`}); this.field = field; this.layer.append(field);
    // At the right edge, the field moves to the left, so that the text does not scroll to it.
    const {box} = this.one; field.style.left = `${Math.max(Math.min(x - 5, box.scrollLeft + box.clientWidth - field.offsetWidth), 0)}px`; field.focus({preventScroll: true});
    this.keeps = () => {
      const text = field.value.trim(); this.keeps = this.field = undefined; field.remove();
      if (text && !mark) this.send({kind: 'text', points: [x, y], text}); else if (text && text !== mark.text) this.ask_for({...mark, points: [x, y], text, lines: undefined}, {id: mark.id, kind: 'text', text}); else if (mark && !text) this.write(`erase ${mark.id}`);
    };
    field.addEventListener('keydown', event => {
      event.stopPropagation();
      if (event.isComposing || (event.key !== 'Enter' && event.key !== 'Escape')) return;
      event.preventDefault(); if (event.key === 'Escape') field.value = mark?.text ?? ''; this.keep(); this.focus();
    });
    field.addEventListener('blur', () => this.keep());
  }
  /** Takes the text of an open field. */
  keep() { this.keeps?.(); }
}
