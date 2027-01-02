// The active window, the jumps between windows, and the selection in each.

import {parts, windows} from './layout.js';
import {write} from './machine.js';
import {sees, view} from './view.js';

/** The active window, and the number of the last write that named it. */
export let current, chose = 0;
/** Makes `one` the active window. */
export function activate(one) { current = one; }
/** Stores the number of a write that named the active window. */
export function chose_at(n) { chose = n; }
/** Returns the active window, or undefined if it is closed. */
export const active = () => parts.has(current?.id) ? current : undefined;
/** Returns the active window, or else the first one in view. */
export const active_or_first = () => active() ?? view.seen.flatMap(({windows}) => windows.all)[0];
// Each jump is an entry in the browser history, so Back and Forward of the browser follow the jumps. The program stores the position of each entry.
const step = () => history.state?.step ?? 0;
/** The entry where the page is, and the number of steps that it makes itself because the program has gone back. */
let entry = step(), follows = 0;
/** Jumps to the window `to`, which `go` shows. */
export function jump(to, go) {
  const from = active()?.where();
  sees(to, 'smooth'); go(); to.box.focus({preventScroll: true}); to.choose();
  if (!from) return;
  history.pushState({step: entry = step() + 1}, '');
  write('page/ctl', `jumped ${JSON.stringify({from, to: to.where()})}`);
}
addEventListener('popstate', () => { const by = step() - entry; entry += by; if (follows) follows--; else if (by) write('page/ctl', `go ${by}`); });
/** Goes back to the entry before, as the program has. */
export function step_back() { if (entry > follows) { follows++; history.back(); } }

/** Takes the mark of `cells` off, without a trace, because `draw` compares elements. */
export function unpick(one) { one.classList.remove('picked'); if (!one.className) one.removeAttribute('class'); }
/** Marks the cells of tables and the code in paragraphs that `ranges` hold whole. The style fills them, so that a selection over them has no gaps. */
function cells(ranges) {
  const now = new Set();
  for (const range of ranges) {
    const over = range.commonAncestorContainer; if (over.nodeType !== 1) continue;
    for (const cell of (over.closest('table') ?? over).querySelectorAll('th, td, :not(pre) > code')) {
      if (!range.intersectsNode(cell) || cell.contains(over)) continue;
      const walk = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT), first = walk.nextNode(); let last = first; for (let one; (one = walk.nextNode());) last = one;
      if (!first || (range.isPointInRange(first, 0) && range.isPointInRange(last, last.length))) now.add(cell);
    }
  }
  for (const one of document.querySelectorAll('.picked')) if (!now.has(one)) unpick(one);
  for (const one of now) one.classList.add('picked');
}

/**
 * Colors the selection of each window, which stays visible while the cursor is in a tag. In a rendered text, the style hides the selection of the
 * browser. A field with the cursor shows its own, because each new highlight draws the whole colored layer behind it again.
 */
export function picked() {
  if (!CSS.highlights) return;
  const all = new Highlight(...windows().map(one => one.held && document.activeElement !== one.typed && one.shows(one.held)).filter(Boolean));
  all.priority = 1; CSS.highlights.set('held', all);
  cells([...all]);
}
/** Colors the selections, the marks of programs and the changes. */
export function lit() {
  picked();
  const all = windows().filter(one => one.marked);
  CSS.highlights?.set('marked', new Highlight(...all.flatMap(one => one.marked.map(({from: start, to: end}) => one.find({start, end}))).filter(Boolean)));
  CSS.highlights?.set('new', new Highlight(...windows().map(one => one.lighted && one.find(one.lighted)).filter(Boolean)));
}
/** Returns the selected text of a window, with the line breaks that the person sees. */
export function selection({held, rendered}) {
  if (!rendered || !held.range) return held.text;
  // Only a selection of the browser gives the visible lines, so create one briefly.
  const at = getSelection(), {anchorNode, anchorOffset, focusNode, focusOffset} = at;
  at.removeAllRanges(); at.addRange(held.range); const text = at.toString() || held.text;
  if (anchorNode) at.setBaseAndExtent(anchorNode, anchorOffset, focusNode, focusOffset); else at.removeAllRanges();
  return text;
}
/** Starts or ends the drawing on the active window. */
export function sketch() { const one = active_or_first(); if (one) { one.choose(); one.tag.does('draw', ''); } }

/** The ranges of each kind of word in all windows. style.css sets their colors. */
export const COLORS = Object.fromEntries(['comment', 'constant', 'function', 'keyword', 'number', 'operator', 'property', 'string', 'type', 'emphasis', 'heading', 'link', 'mark', 'quote', 'strong'].map(kind => { const all = new Highlight(); all.priority = -1; CSS.highlights?.set(`c-${kind}`, all); return [kind, all]; }));
