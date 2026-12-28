// Sections of Markdown that a person collapsed at their headings. A fold is the position of its heading in the text. All positions are in UTF-16 units.

/** Returns the headings of `text`: `at` is the start of the line, `end` the end of the heading, `level` 1 to 6. */
export function headings(text) {
  const out = []; let at = 0, fence, before;
  for (const line of text.split('\n')) {
    const end = at + line.length, mark = /^ {0,3}(`{3,}|~{3,})(.*)$/.exec(line);
    if (fence) { if (mark && mark[1].startsWith(fence) && !mark[2].trim()) fence = undefined; before = undefined; }
    else if (mark && !(mark[1][0] === '`' && mark[2].includes('`'))) { fence = mark[1]; before = undefined; }
    else {
      const sharp = /^ {0,3}(#{1,6})(?=[ \t]|$)/.exec(line), under = before && /^ {0,3}(=+|-+)[ \t]*$/.exec(line);
      if (sharp) { out.push({at, end, level: sharp[1].length}); before = undefined; }
      else if (under) { out.push({at: before.at, end, level: under[1][0] === '=' ? 1 : 2}); before = undefined; }
      // Only a paragraph can become a heading by the line below it.
      else if (!line.trim() || /^( {4}|\t| {0,3}(>|[-+*]([ \t]|$)|\d{1,9}[.)]([ \t]|$)|([-_*][ \t]*){3,}$|\||<))/.test(line) && !before) before = undefined;
      else before ??= {at};
    }
    at = end + 1;
  }
  return out;
}

/** Returns the part of the text below the heading number `n` of `all`, up to the next heading of its level: from `from` to before `to`. */
export function section(text, all, n) {
  const next = all.slice(n + 1).find(({level}) => level <= all[n].level);
  // The line break before the next heading, or at the end of the text, stays visible, so that the cursor can go below the heading.
  return {from: all[n].end, to: next ? next.at - 1 : text.length - (text.endsWith('\n') ? 1 : 0)};
}

/** Returns the parts of `text` that `folds` hide, in order. A section inside a collapsed one is not listed. */
export function hidden(text, folds) {
  if (!folds.length) return [];
  const all = headings(text), out = []; let past = 0;
  for (const [n, {at}] of all.entries()) {
    if (at < past || !folds.includes(at)) continue;
    const {from, to} = section(text, all, n);
    if (to > from) { out.push({at, from, to}); past = to; }
  }
  return out;
}

/** Returns the change from the text `old` to `now`: the letters from `from` to before `past` of `old` became `text`. */
export function change(old, now, most = Infinity) {
  const least = Math.min(old.length, now.length); let from = 0, end = 0;
  while (from < Math.min(least, most) && old.charCodeAt(from) === now.charCodeAt(from)) from++;
  while (end < least - from && old.charCodeAt(old.length - 1 - end) === now.charCodeAt(now.length - 1 - end)) end++;
  return {from, past: old.length - end, text: now.slice(from, now.length - end)};
}

/** Returns such a change with its start moved to the start of a line, if that is the same change: a line that came before a heading does not split its `##`. */
export function lined(old, {from, past, text}) {
  const insert = from === past, piece = insert ? text : text ? '' : old.slice(from, past); let back = 0;
  if (!piece.includes('\n')) return {from, past, text};
  const begins = at => at === 0 || old[at - 1] === '\n';
  while (!begins(from - back)) { if (old[from - back - 1] !== piece.at(-1 - back % piece.length)) return {from, past, text}; back++; }
  const turn = back % piece.length;
  return {from: from - back, past: past - back, text: insert && turn ? text.slice(-turn) + text.slice(0, -turn) : text};
}

/** Returns where `folds` are after such a change. A fold whose heading is gone is left out. */
export function moved(folds, now, {from, past, text}) {
  if (!folds.length) return folds;
  const kept = new Set(headings(now).map(({at}) => at));
  return folds.map(at => at < from ? at : at >= past ? at + text.length - (past - from) : -1).filter(at => kept.has(at));
}

/** Converts positions between a text and the text without its hidden parts. */
export class Shown {
  constructor(text, folds, parts = hidden(text, folds)) { this.of = text; this.parts = parts; let at = 0; this.text = this.parts.map(({from, to}) => { const its = text.slice(at, from); at = to; return its; }).join('') + text.slice(at); }
  /** Returns the visible position for a position in the text. */
  out(at) { let less = 0; for (const {from, to} of this.parts) { if (at <= from) break; less += Math.min(at, to) - from; } return at - less; }
  /** Returns the position in the text for a visible position. At a hidden part, this is the position before it, or behind it if `behind` is true. */
  in(at, behind) { for (const {from, to} of this.parts) { if (at < from || (at === from && !behind)) break; at += to - from; } return at; }
  /** Returns the visible start of the last collapsed heading if its section goes on to the end of the text, or else -1. */
  get final() { const last = this.parts.at(-1); return last?.to === this.of.length ? this.out(last.at) : -1; }
  /** Returns the position in the text for the visible end `to` of a selection from `from`. A selection of the whole last heading includes its section. */
  end(from, to) { return to === this.text.length && from <= this.final ? this.of.length : this.in(to); }
  /** Returns the view of the text `all` after a change that `typed` returned, with the same parts hidden, whatever the headings are now. */
  after({from, past, text, all}) {
    const more = text.length - (past - from);
    return new Shown(all, [], this.parts.filter(one => one.to <= from || one.from >= past).map(one => one.to <= from ? one : {at: one.at < from ? one.at : one.at + more, from: one.from + more, to: one.to + more}));
  }
  /**
   * Returns the text after the person changed the visible text to `now`, with the cursor at `cursor`. A hidden part is deleted only if the person
   * deleted the letters on both sides of it. `began` is the start of a selection up to the end of the text that the change replaced: it includes the
   * last hidden part if it began before the heading, or at the heading and nothing replaced it.
   */
  typed(now, cursor, began = Infinity) {
    const old = this.text; let past = old.length - (now.length - cursor), from = Math.min(change(old, now, cursor).from, past), text = now.slice(from, cursor);
    // The cursor is not always at the end of the new words, for example with an input method.
    if (past < 0 || old.slice(past) !== now.slice(cursor)) ({from, past, text} = change(old, now));
    const start = this.in(from, past > from), {final} = this, end = past === old.length && (began < final || (began === final && now.length === began)) ? this.of.length : Math.max(start, this.in(past));
    return {from: start, past: end, text, all: this.of.slice(0, start) + text + this.of.slice(end)};
  }
}
