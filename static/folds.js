// The visible part of a text, where the sections that a person collapsed are hidden, and empty lines make room for the comments (comments.js). The program of the windows holds the sections (home/lib/sections.tl) and
// sends them (`sections` in home/lib/host.tl). All positions are in UTF-16 units.

/** Returns the parts of the text that the closed ones of `sections` hide, in order. A section inside a closed one is not listed. */
export function hidden(sections) {
  let past = 0;
  return sections.filter(({at, from, to, closed}) => closed && at >= past && to > from && (past = to));
}

/** Returns the change from the text `old` to `now`: the letters from `from` to before `past` of `old` became `text`. */
export function change(old, now, most = Infinity) {
  const least = Math.min(old.length, now.length); let from = 0, end = 0;
  while (from < Math.min(least, most) && old.charCodeAt(from) === now.charCodeAt(from)) from++;
  while (end < least - from && old.charCodeAt(old.length - 1 - end) === now.charCodeAt(now.length - 1 - end)) end++;
  return {from, past: old.length - end, text: now.slice(from, now.length - end)};
}

/**
 * Returns `sections` after such a change of the text, until the next ones come. What was hidden stays hidden, unless the change replaced all of it.
 */
export function moved(sections, {from, past, text}) {
  const more = text.length - (past - from), to = at => at >= past ? at + more : Math.min(at, from);
  return sections.filter(one => one.from >= past || one.from < from || one.to > past).map(one => ({...one, at: to(one.at), from: to(one.from), to: to(one.to)}));
}

/** Returns the position `at` after such a change. A position in the changed letters is then behind them. */
export function shifted(at, {from, past, text}) { return at <= from ? at : at >= past ? at + text.length - (past - from) : from + text.length; }

/** Converts positions between a text and the text that the field shows: without the hidden `parts`, and with the empty lines of `gaps`. A gap has the end of a line (`at`) and the number of its `lines`. */
export class Shown {
  constructor(text, parts, gaps = []) {
    this.of = text; this.parts = parts; this.gaps = gaps;
    /** What is different, in order: the letters from `from` to before `to` are not there, and `more` new lines are. */
    this.others = [...gaps.map(({at, lines}) => ({from: at, to: at, more: lines})), ...parts.map(({from, to}) => ({from, to, more: 0}))].sort((a, b) => a.from - b.from);
    let at = 0; this.text = this.others.map(({from, to, more}) => { const its = text.slice(at, from); at = to; return its + '\n'.repeat(more); }).join('') + text.slice(at);
  }
  /** Returns the visible position for a position in the text. The end of a line is before its gap. */
  out(at) { let now = at; for (const {from, to, more} of this.others) { if (at <= from) break; now += more - (Math.min(at, to) - from); } return now; }
  /** Returns the position in the text for a visible position. At a hidden part, this is the position before it, or behind it if `behind` is true. In a gap, it is the end of its line, where a hidden part can also begin. */
  in(at, behind) {
    for (const {from, to, more} of this.others) {
      if (at < from || (at === from && !behind)) break;
      if (more && at <= from + more) return behind ? this.parts.find(one => one.from === from)?.to ?? from : from;
      at += to - from - more;
    }
    return at;
  }
  /** Returns the gap that has the visible position `at`, as its first and its last position in the lines after it, or undefined. */
  gap(at) { const its = this.gaps.find(one => { const from = this.out(one.at); return at > from && at <= from + one.lines; }); return its && {from: this.out(its.at), past: this.out(its.at) + its.lines + 1}; }
  /** The visible end of the text, without a gap after it. */
  get last() { const part = this.parts.at(-1); return this.out(part?.to === this.of.length ? part.from : this.of.length); }
  /** Returns the visible start of the last collapsed heading if its section goes on to the end of the text, or else -1. */
  get final() { const last = this.parts.at(-1); return last?.to === this.of.length ? this.out(last.at) : -1; }
  /** Returns the position in the text for the visible end `to` of a selection from `from`. A selection of the whole last heading includes its section. */
  end(from, to) { return to >= this.last && from <= this.final ? this.of.length : this.in(to); }
  /**
   * Returns the text after the person changed the visible text to `now`, with the cursor at `cursor`. `picked` is the selection before that, as its
   * visible start and end. A hidden part is deleted only if the person deleted the letters on both sides of it, or if a selection up to the end of the
   * text began before its heading, or at the heading and nothing replaced it.
   */
  typed(now, cursor, picked) {
    const old = this.text; let from, past; if (now === old) return {from: this.in(cursor), past: this.in(cursor), text: '', all: this.of};
    // The new words stand in the place of the selection. If that is not so, a key deleted letters, or the browser changed other words.
    if (picked && now.length - (old.length - picked[1]) >= picked[0] && now.startsWith(old.slice(0, picked[0])) && now.endsWith(old.slice(picked[1]))) [from, past] = picked;
    else { past = old.length - (now.length - cursor); from = Math.min(change(old, now, cursor).from, past); }
    let text = now.slice(from, now.length - (old.length - past));
    // The cursor is not always at the end of the new words, for example with an input method.
    if (past < 0 || old.slice(past) !== now.slice(now.length - (old.length - past))) ({from, past, text} = change(old, now));
    const began = picked && picked[1] > picked[0] && picked[1] >= this.last ? picked[0] : Infinity;
    const start = this.in(from, past > from), {final} = this; let end = past >= this.last && (began < final || (began === final && now.length === began)) ? this.of.length : Math.max(start, this.in(past));
    // The person deleted only a line of a gap: the key deletes the line break behind it.
    if (end === start && past > from && !text) end = Math.min(start + 1, this.of.length);
    return {from: start, past: end, text, all: this.of.slice(0, start) + text + this.of.slice(end)};
  }
}
