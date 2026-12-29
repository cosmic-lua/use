// Shows the marks on a window, and reports what the person draws. home/lib/sheet.tl holds the marks and decides what the commands do. A mark is on words
// (`Host.Mark` in home/lib/host.tl), so its place is found again after each change of the text, its size or its scroll. All numbers of a mark are pixels
// from the start of the text, before a scroll.

import {change} from './folds.js';

const NAMESPACE = 'http://www.w3.org/2000/svg';
const node = (name, attributes = {}, ...inside) => { const it = document.createElementNS(NAMESPACE, name); for (const [key, value] of Object.entries(attributes)) it.setAttribute(key, value); it.append(...inside); return it; };
const letter = /[\p{L}\p{N}_]/u, whole = n => Math.round(n * 10) / 10;
/** An image in the source of a Markdown text. */
const IMAGE = /!\[[^\]\n]*\]\((?:<([^>\n]*)>|([^)\s]*))[^)\n]*\)/g;
/** Returns the last part of an address. */
const last = address => { const name = address.split('/').pop(); try { return decodeURIComponent(name); } catch { return name; } };
/** The number of letters in a line of a text on the window. */
const LINE = 36;

/** Returns `path`, the lines of a pen, with each point changed by `to`. */
const each = (path, to) => path.replace(/(-?[\d.]+)[\s,]+(-?[\d.]+)/g, (_, x, y) => { const at = to({x: +x, y: +y}); return `${whole(at.x)} ${whole(at.y)}`; });
/** Returns the points of such a path. */
const points = path => { const out = []; each(path, at => { out.push(at); return at; }); return out; };
/** Returns the smallest box around `all`. */
const around = all => { const xs = all.map(({x}) => x), ys = all.map(({y}) => y), x = Math.min(...xs), y = Math.min(...ys); return {x, y, w: Math.max(...xs) - x, h: Math.max(...ys) - y}; };
/** Returns the points of a line that are needed to see its form. */
function slim(all) {
  if (all.length < 3) return all;
  const [a, b] = [all[0], all.at(-1)], long = Math.hypot(b.x - a.x, b.y - a.y); let far = 0, at = 0;
  all.forEach(({x, y}, n) => { const off = long ? Math.abs((b.x - a.x) * (a.y - y) - (a.x - x) * (b.y - a.y)) / long : Math.hypot(x - a.x, y - a.y); if (off > far) { far = off; at = n; } });
  return far < .8 ? [a, b] : [...slim(all.slice(0, at + 1)), ...slim(all.slice(at)).slice(1)];
}
/** Returns the words of a text in lines. */
function lines(text) {
  const out = [''];
  for (const word of text.split(/\s+/)) if (out.at(-1) && out.at(-1).length + word.length >= LINE) out.push(word); else out[out.length - 1] += (out.at(-1) && ' ') + word;
  return out;
}
/** Returns `marks` after their text changed from `was` to `now`. The program does the same, and sends the marks again if more than their positions changed. */
function moved(marks, was, now) {
  const {from, past, text} = change(was, now), more = text.length - (past - from);
  const spot = one => {
    if (!one) return one;
    // A change that can be at several places, such as `c` typed before `cups`, is before the words, if possible.
    const back = past - one.from; let [at, end_at] = [from, past];
    if ((past === from) !== (text === '') && back > 0 && from < one.to && back <= from) {
      const both = was.slice(from - back, from) + (text || was.slice(from, past)), long = both.length - back;
      if (both.slice(0, back) === both.slice(long)) { at -= back; end_at -= back; }
    }
    if (end_at <= one.from) return {...one, from: one.from + more, to: one.to + more};
    const start = one.from < from ? one.from : one.from >= past ? one.from + more : from, end = one.to <= from ? one.to : one.to >= past ? one.to + more : from + text.length;
    return {...one, from: start, to: one.to === one.from ? start : Math.max(start, end)};
  };
  return marks.map(mark => ({...mark, on: spot(mark.on), to: spot(mark.to)}));
}

/** The marks of the window `one`. `write(line)` sends a line of `ctl`. */
export class Drawing {
  tool = undefined; chosen = undefined;
  /** The mark of the last click, and its time. */
  clicked = undefined;
  /** The marks as the program sent them and the text that they fit, and the same for the text that the window shows. */
  sent = {marks: [], of: ''}; now = this.sent;
  /** A mark that the program does not have yet, and the time and the box of the last line of the pen. */
  waits = undefined; wrote = undefined;
  constructor(one, write) {
    Object.assign(this, {one, write});
    this.ink = node('svg', {class: 'ink'}); this.layer = document.createElement('div'); this.layer.append(this.ink);
    this.element = document.createElement('div'); this.element.className = 'drawing'; this.element.tabIndex = -1; this.element.append(this.layer);
    const {body, typed, element} = one, later = () => this.later();
    new MutationObserver(later).observe(body, {childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ['open', 'hidden']});
    for (const box of [body, typed]) { box.addEventListener('scroll', () => this.scroll()); new ResizeObserver(later).observe(box); }
    body.addEventListener('load', later, true); typed.addEventListener('input', later); document.fonts?.ready.then(later);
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
  /** Takes the marks and the tool from the program. */
  set(marks, tool) {
    const {one} = this;
    this.sent = this.now = {marks, of: one.latest}; this.waits = undefined;
    if (!marks.some(({id}) => id === this.chosen)) this.chosen = undefined;
    // The program answers to a line of the pen with the id of its mark. If the mark changes after that, for example by `Undo`, the next line starts from there.
    const {wrote} = this, its = wrote && marks.findLast(({id, path}) => wrote.id ? id === wrote.id : path === wrote.path);
    if (its?.path === wrote?.path && its) { wrote.id = its.id; wrote.done = true; } else if (wrote?.done) this.wrote = undefined;
    const other = tool !== this.tool;
    if (this.tool && !tool) { this.keep(); this.chosen = undefined; if (document.activeElement === this.element) one.box.focus({preventScroll: true}); }
    this.tool = tool; one.element.classList.toggle('draws', Boolean(tool)); one.element.dataset.tool = tool ?? '';
    // The keys are for the marks, also after a click on a tool in the tag.
    if (tool && other && !this.field && one.element.classList.contains('current')) this.focus();
    this.draw();
  }
  /** Takes the keys. A cursor that stays in the tag would take them back at its next change. */
  focus() { getSelection().removeAllRanges(); this.element.focus({preventScroll: true}); }
  /** The marks for the text that the window shows now. */
  get marks() {
    const {text} = this.one;
    if (text === this.sent.of) this.now = this.sent;
    else if (text !== this.now.of) this.now = {marks: moved(this.now.marks, this.now.of, text), of: text};
    return this.now.marks;
  }
  /** Draws the marks again before the next frame. */
  later() { if (this.sent.marks.length || this.tool) this.soon ??= requestAnimationFrame(() => { this.soon = undefined; this.draw(); }); }
  scroll() { const {box} = this.one; this.layer.style.transform = `translate(${-box.scrollLeft}px, ${-box.scrollTop}px)`; }

  /** Returns the position of the event in the text. The map shows the windows smaller. */
  at({clientX, clientY}) { const {left, top, size} = this.origin(); return {x: (clientX - left) / size, y: (clientY - top) / size}; }
  /** Returns the start of the text on the screen, and its size there. */
  origin() { const {box} = this.one, {left, top, width} = box.getBoundingClientRect(), size = width / box.offsetWidth || 1; return {left: left + box.clientLeft * size - box.scrollLeft * size, top: top - box.scrollTop * size, size}; }
  /** Returns the box of a rectangle of the screen. */
  box({left: x, top: y, width, height}) { const {left, top, size} = this.origin(); return {x: (x - left) / size, y: (y - top) / size, w: width / size, h: height / size}; }

  /** Returns the image that the words of `spot` show, if they are one. */
  image({text, from}) {
    const {one} = this, all = one.rendered ? [...one.body.querySelectorAll('img')] : [];
    // The whole text of the window can be an image too.
    if (!text) return all.length === 1 && /\/body\.svg$/.test(all[0].dataset.file) ? all[0] : undefined;
    return text.startsWith('![') ? this.images().find(({its}) => its.index === from)?.img : undefined;
  }
  /** Returns the images of the rendered text, each with its place in the source. An image without a file, or in code, is only in the source. */
  images() {
    const {one} = this, source = [...one.text.matchAll(IMAGE)], out = []; let n = 0;
    for (const img of one.body.querySelectorAll('img')) {
      const name = last(img.dataset.file ?? img.src), at = source.findIndex(([, a, b], k) => k >= n && last(a ?? b) === name);
      if (at >= 0) { out.push({img, its: source[at]}); n = at + 1; }
    }
    return out;
  }
  /** Returns the box of the words of `spot` now, or undefined if they are not visible. `scale` is that of an image. */
  words(spot) {
    const {one} = this, {from, to, text, box: was} = spot, image = this.image(spot);
    if (image) { const box = this.box(image.getBoundingClientRect()); return {...box, scale: was && was[2] ? box.w / was[2] : 1}; }
    if (text.startsWith('![')) return undefined;
    if (!text) return {x: 0, y: 0, w: 0, h: 0, scale: 1};
    // Without its words, the mark is at the next letter, or else at the last one.
    const gone = to <= from, next = gone ? one.text.slice(from).search(/\S/) : 0, start = next < 0 ? Math.max(one.text.trimEnd().length - 1, 0) : from + next, end = gone ? start + 1 : to, range = one.rendered ? one.places().find({start, end}) : one.range(start, end);
    if (gone && !range) return {x: was?.[0] ?? 0, y: was?.[1] ?? 0, w: 24, h: 20, scale: 1, gone};
    const all = [...range?.getClientRects() ?? []].filter(({width, height}) => height && (width || gone));
    if (!all.length) return undefined;
    const left = Math.min(...all.map(one => one.left)), top = Math.min(...all.map(one => one.top));
    return {...this.box({left, top, width: Math.max(...all.map(one => one.right)) - left, height: Math.max(...all.map(one => one.bottom)) - top}), ...(gone ? {w: 24} : {}), scale: 1, gone};
  }
  /** Returns `mark` with its numbers for the text as it is on the screen now, or undefined if its words are not visible. */
  place(mark) {
    const on = this.words(mark.on), to = mark.to && this.words(mark.to);
    if (!on || (mark.to && !to)) return undefined;
    const gone = on.gone || to?.gone, [x, y] = mark.on.box ?? [on.x, on.y], move = at => ({x: on.x + (at.x - x) * on.scale, y: on.y + (at.y - y) * on.scale});
    if (mark.kind === 'pen') return {...mark, gone, path: each(mark.path, move)};
    const [x1, y1, x2, y2] = mark.points ?? [];
    if (mark.kind === 'text') { const at = x1 === undefined ? {x: on.x, y: on.y + on.h + 18} : move({x: x1, y: y1}); return {...mark, gone, points: [at.x, at.y]}; }
    if (mark.kind === 'arrow') {
      // Without numbers, the arrow goes from the side of the one text to the near side of the other.
      if (x1 === undefined) { const end = to ?? on, right = end.x > on.x + on.w, down = end.y > on.y + on.h, level = !down && end.y + end.h > on.y; return {...mark, gone, points: level ? [right ? on.x + on.w + 3 : on.x - 3, on.y + on.h / 2, right ? end.x - 5 : end.x + end.w + 5, end.y + end.h / 2] : [on.x + on.w / 2, down ? on.y + on.h : on.y, end.x + end.w / 2, down ? end.y - 3 : end.y + end.h + 3]}; }
      const a = move({x: x1, y: y1}), end = to ?? on, [u, v] = mark.to?.box ?? mark.on.box ?? [end.x, end.y];
      return {...mark, gone, points: [a.x, a.y, end.x + (x2 - u) * end.scale, end.y + (y2 - v) * end.scale]};
    }
    if (x1 === undefined) return {...mark, gone, points: [on.x - 4, on.y - 2, on.x + on.w + 4, on.y + on.h + 2]};
    const a = move({x: x1, y: y1}), box = mark.on.box;
    // The box keeps its distance from the words at each side, so it grows and shrinks with them.
    if (gone || !box) { const b = move({x: x2, y: y2}); return {...mark, gone, points: [a.x, a.y, b.x, b.y]}; }
    return {...mark, gone, points: [a.x, a.y, Math.max(a.x + 6, on.x + on.w + (x2 - box[0] - box[2]) * on.scale), Math.max(a.y + 6, on.y + on.h + (y2 - box[1] - box[3]) * on.scale)]};
  }
  /** Returns the shape of a placed mark. */
  shape({kind, points: at, path, text}) {
    if (kind === 'pen') return node('path', {d: path});
    if (kind === 'box') return node('rect', {x: at[0], y: at[1], width: Math.max(at[2] - at[0], 0), height: Math.max(at[3] - at[1], 0), rx: 4});
    if (kind === 'text') return node('text', {x: at[0], y: at[1]}, ...lines(text).map((line, n) => { const row = node('tspan', {x: at[0], dy: n ? '1.3em' : 0}); row.textContent = line; return row; }));
    const [x1, y1, x2, y2] = at, turn = Math.atan2(y2 - y1, x2 - x1), long = Math.min(12, Math.hypot(x2 - x1, y2 - y1) / 2), side = by => `${x2 - long * Math.cos(turn + by)} ${y2 - long * Math.sin(turn + by)}`;
    return node('path', {d: `M${x1} ${y1}L${x2} ${y2}M${side(.5)}L${x2} ${y2}L${side(-.5)}`});
  }
  draw() {
    const {one, ink, element} = this, {box} = one;
    Object.assign(element.style, {left: `${box.offsetLeft + (box === one.typed ? one.plain.offsetLeft : 0)}px`, top: `${box.offsetTop + (box === one.typed ? one.plain.offsetTop : 0)}px`, width: `${box.clientWidth}px`, height: `${box.clientHeight}px`});
    this.scroll();
    const all = this.marks.filter(({id}) => id !== this.waits?.id); if (this.waits) all.push(this.waits);
    ink.replaceChildren(...all.flatMap(mark => {
      const its = mark === this.waits ? mark : this.place(mark);
      if (!its) return [];
      const {id = '', kind, gone, points: at} = its, shape = this.shape(its), chosen = id && id === this.chosen, all = node('g', {class: `mark ${kind}${gone ? ' gone' : ''}${chosen ? ' chosen' : ''}`, 'data-id': id});
      const hit = shape.cloneNode(true); hit.setAttribute('class', 'hit'); all.append(shape, hit);
      const ends = kind === 'box' ? [[0, 1], [2, 1], [2, 3], [0, 3]] : kind === 'arrow' ? [[0, 1], [2, 3]] : [];
      if (chosen) for (const [x, y] of ends) all.append(node('circle', {cx: at[x], cy: at[y], r: 5, 'data-x': x, 'data-y': y}));
      return [all];
    }));
    // The paper behind a text, so that it can be read over other text.
    for (const text of ink.querySelectorAll('.text > text:first-child')) { const {x, y, width, height} = text.getBBox(); text.before(node('rect', {class: 'paper', x: x - 5, y: y - 3, width: width + 10, height: height + 6, rx: 3})); }
  }

  /** Returns whether the event is on the text of the window while the person draws. */
  inside(event) { const {one, tool, element, field} = this, {target} = event; return Boolean(tool) && target !== field && (one.box.contains(target) || element.contains(target)) && !(target === one.box && event.offsetX > one.box.clientWidth); }
  /** Returns the id of the mark at the event. */
  under({clientX, clientY}) { return document.elementsFromPoint(clientX, clientY).find(one => this.ink.contains(one) && one.closest('.mark'))?.closest('.mark').dataset.id || undefined; }
  /** Returns the position in the source that is nearest to a point of the text. */
  source({x, y}) {
    const {one, element} = this, {left, top, size} = this.origin(), {left: l, right, top: t, bottom} = one.box.getBoundingClientRect(), into = (n, least, most) => Math.max(least + 2, Math.min(most - 2, n)), {box} = one, was = box.scrollTop;
    // The browser finds only text that is in view. The marks lie over it.
    const down = top + y * size, more = down < t || down > bottom ? (down - (t + bottom) / 2) / size : 0;
    element.style.visibility = 'hidden'; if (more) box.scrollTop = was + more;
    try { return one.under_mouse({clientX: into(left + x * size, l, right), clientY: into(down - (box.scrollTop - was) * size, t, bottom)}); } finally { element.style.visibility = ''; if (more) box.scrollTop = was; }
  }
  /** Returns `spot` with the box of its words as it is now. */
  boxed(spot) { const {x, y, w, h} = this.words(spot) ?? {x: 0, y: 0, w: 0, h: 0}; return {...spot, box: [x, y, w, h].map(whole)}; }
  /** Returns the words from the point `a` to the point `b`, which a mark there is on. */
  spot(a, b = a) {
    const {one} = this, {text} = one, {left, top, size} = this.origin(), boxed = spot => this.boxed(spot);
    const middle = {x: (left + (a.x + b.x) / 2 * size), y: top + (a.y + b.y) / 2 * size};
    if (one.rendered) {
      const images = [...one.body.querySelectorAll('img')], n = images.findIndex(img => { const {left, right, top, bottom} = img.getBoundingClientRect(); return middle.x >= left && middle.x <= right && middle.y >= top && middle.y <= bottom; });
      if (n >= 0 && /\/body\.svg$/.test(images[n].dataset.file)) return boxed({from: 0, to: 0, text: ''});
      const its = n >= 0 && this.images().find(({img}) => img === images[n])?.its; if (its) return boxed({from: its.index, to: its.index + its[0].length, text: its[0]});
    }
    const one_end = this.source(a), other = this.source(b);
    if (one_end === undefined || other === undefined || !/[\p{L}\p{N}]/u.test(text)) return boxed({from: 0, to: 0, text: ''});
    let from = Math.min(one_end, other), to = Math.max(one_end, other);
    while (from > 0 && letter.test(text[from - 1]) && letter.test(text[from] ?? ' ')) from--;
    while (to < text.length && letter.test(text[to]) && (to === from || letter.test(text[to - 1]))) to++;
    // Beside a line, the browser can give the start of the next one. Take the nearest one of this word, the word before and the word after.
    const its = text.slice(from, to), found = letter.test(its);
    if (!found || a === b) {
      const before = /[\p{L}\p{N}_]+(?=[^\p{L}\p{N}_]*$)/u.exec(text.slice(0, from)), next = /[\p{L}\p{N}_]+/u.exec(text.slice(to));
      const near = [found && [[its], from], [before, before?.index], [next, to + next?.index]].filter(one => one).filter(([word]) => word).map(([[word], start]) => {
        const its = {from: start, to: start + word.length, text: word}, box = this.words(its), {x, y} = {x: (a.x + b.x) / 2, y: (a.y + b.y) / 2};
        return {...its, far: box ? Math.hypot(Math.max(box.x - x, 0, x - box.x - box.w), Math.max(box.y - y, 0, y - box.y - box.h)) : Infinity};
      }).sort((one, other) => one.far - other.far)[0];
      ({from, to} = near);
    }
    while (from < to && /\s/.test(text[from])) from++;
    while (to > from && /\s/.test(text[to - 1])) to--;
    return boxed({from, to, text: text.slice(from, to)});
  }
  /** Returns `mark`, whose numbers are for the text as it is now, with the words that it is on. */
  on(mark) {
    const {kind, points: at, path} = mark, [x1, y1, x2, y2] = at ?? [];
    if (kind === 'arrow') return {...mark, on: this.spot({x: x1, y: y1}), to: this.spot({x: x2, y: y2})};
    if (kind === 'text') return {...mark, on: this.spot({x: x1, y: y1 - 5})};
    if (kind === 'box') { const x = Math.min(8, (x2 - x1) / 4), y = Math.min(6, (y2 - y1) / 4); return {...mark, on: this.spot({x: x1 + x, y: y1 + y}, {x: x2 - x, y: y2 - y})}; }
    const {x, y, w, h} = around(points(path));
    // A flat line is below its words or through them. A circle is a little larger than its words.
    if (h < 14) return {...mark, on: this.spot({x, y: y - 6}, {x: x + w, y: y - 6})};
    return {...mark, on: this.spot({x: x + w * .12, y: y + h * .25}, {x: x + w * .88, y: y + h * .75})};
  }
  /** Sends a new or changed mark, and shows it until the program answers. If the ends of an arrow in `keeps` did not move, they stay on their words. */
  send(mark, keeps = {}) {
    const {id, kind, on, to, points: at, path, text} = {...this.on(mark), ...keeps}, its = {id, kind, on, to, points: at?.map(whole), path, text};
    this.waits = its; this.draw(); this.write(`stroke ${JSON.stringify(its)}`);
  }

  /** Follows a pointer: a drag draws, or moves the selected mark or one of its ends. A click selects the mark there. */
  down(event) {
    if (!this.inside(event) || event.button !== 0) return;
    event.preventDefault(); event.stopPropagation(); this.keep(); this.one.choose(); this.focus();
    const {tool, one} = this, start = this.at(event), id = this.under(event), end = event.target.dataset?.x !== undefined ? event.target.dataset : undefined, mark = id && id === this.chosen ? this.marks.find(its => its.id === id) : undefined, from = mark && this.place(mark);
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
        if (tool === 'pen' && !from) this.wrote_line(slim(trail)); else this.send(drawn(this.at(up)), end && from.kind === 'arrow' ? end.x === '0' ? {to: mark.to && this.boxed(mark.to)} : {on: this.boxed(mark.on)} : {});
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
  /** Sends a line of the pen. A line soon after another one and near it is a part of the same mark, as in a written word. */
  wrote_line(trail) {
    const now = performance.now(), {wrote, one: {text}} = this, box = around(trail), path = `M${trail.map(({x, y}) => `${whole(x)} ${whole(y)}`).join('L')}`;
    const near = ({x, y, w, h}) => box.x < x + w + 30 && box.x + box.w > x - 30 && box.y < y + h + 30 && box.y + box.h > y - 30;
    const last = wrote?.id && now - wrote.at < 1500 && near(wrote.box) ? this.marks.find(({id}) => id === wrote.id) : undefined;
    // The program can still be at work on the line before this one, so its path comes from here.
    const before = last && (wrote.text === text ? wrote : this.place(last)), its = before ? {kind: 'pen', id: last.id, path: before.path + path} : {kind: 'pen', path};
    this.wrote = {at: now, box: around(points(its.path)), id: its.id, path: its.path, text}; this.send(its);
  }
  /** Opens a field for a text at a point, or for the text of `mark`. */
  ask([x, y], mark) {
    const field = document.createElement('input'); Object.assign(field, {className: 'label', value: mark?.text ?? '', ariaLabel: 'Text on the window'});
    Object.assign(field.style, {left: `${x - 5}px`, top: `${y - 20}px`}); this.field = field; this.layer.append(field); field.focus({preventScroll: true});
    this.keeps = () => {
      const text = field.value.trim(); this.keeps = this.field = undefined; field.remove();
      if (text && text !== mark?.text) this.send({...mark, kind: 'text', points: [x, y], text}, mark && {on: this.boxed(mark.on)}); else if (mark && !text) this.write(`erase ${mark.id}`);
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
