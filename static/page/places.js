// Which part of the source each word of a shown text comes from.

import {spot} from './elements.js';

/** Returns the number of the last one of `all` whose `key` is not more than `value`, or -1. The values rise. */
function last_of(all, key, value) { let low = 0, high = all.length; while (low < high) { const middle = (low + high) >> 1; if (all[middle][key] <= value) low = middle + 1; else high = middle; } return low - 1; }
/**
 * The places of the shown words in their source, so that an address has the same meaning in a rendered and a plain window. The program sends them
 * (`Host.Places` in home/lib/host.tl).
 */
export class Places {
  /** The text of all blocks with a line break after each, its nodes, and the runs of it that are from the source. `whole` is the length in the source of a run that stands for it as a whole, such as an image, or 0. Everything rises. */
  shown = ''; nodes = []; runs = [];
  /** `blocks` are those of the program with their elements, `ahead` is the length of the source before them. */
  constructor(blocks, ahead, source) {
    this.of = source;
    for (const block of blocks) {
      const {text, nodes, runs} = block.read ??= Places.read(block), at = this.shown.length;
      for (const one of nodes) this.nodes.push({node: one.node, at: at + one.at});
      for (const one of runs) this.runs.push({at: at + one.at, of: ahead + one.of, long: one.long, whole: one.whole});
      this.shown += `${text}\n`; ahead += block.size;
    }
  }
  /** Reads a block: its text, which has one letter for each image, its nodes and its runs. */
  static read({element, places}) {
    const nodes = [], runs = [], walk = document.createTreeWalker(element, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT, one => one.nodeType === Node.TEXT_NODE || one.localName === 'img' ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP);
    let text = '', at = 0, of = 0;
    for (let node; (node = walk.nextNode());) { nodes.push({node, at: text.length}); text += node.data ?? '\ufffc'; }
    for (let n = 0; n < places.length; n += 4) { at += places[n]; of += places[n + 1]; const long = places[n + 2], whole = places[n + 3]; runs.push({at, of, long, whole}); at += long; of += whole || long; }
    return {text, nodes, runs};
  }
  /** The images of files, with their part of the source. */
  get images() { return this.runs.filter(one => one.whole).flatMap(({at, of, whole}) => { const {node} = this.nodes[last_of(this.nodes, 'at', at)]; return node.localName === 'img' ? [{img: node, from: of, to: of + whole}] : []; }); }
  /** Returns the position in `shown` for the position `offset` in `node`. */
  at(node, offset) {
    const its = this.nodes.find(one => one.node === node); if (its) return its.at + offset;
    const range = new Range(); range.setStart(node, offset);
    return this.nodes.find(one => range.comparePoint(one.node, 0) >= 0)?.at ?? this.shown.length;
  }
  /** Returns the position in the source for the position `offset` in `node`. */
  from(node, offset) {
    const {runs} = this, at = this.at(node, offset), n = last_of(runs, 'at', at), run = runs[n], next = runs[n + 1], end = run && run.at + run.long;
    if (run && at < end) return run.of + (run.whole ? 0 : at - run.at);
    // Behind the last word of a text, the end of that word is meant, and not the next block.
    const text = node.nodeType === Node.TEXT_NODE ? at - offset : at;
    if (!next || (run && end > text && next.at >= text + (node.length ?? 0))) return run ? run.of + (run.whole || run.long) : 0;
    return next.of;
  }
  /** Returns the part of the source that `range` shows, as `{start, end}`. */
  source(range) {
    const {runs} = this, from = this.at(range.startContainer, range.startOffset), to = this.at(range.endContainer, range.endOffset);
    let n = Math.max(last_of(runs, 'at', from), 0); if (runs[n] && runs[n].at + runs[n].long <= from) n++;
    const first = runs[n], last = runs[last_of(runs, 'at', to - 1)];
    if (!first || !last || first.at >= to) return {};
    return {start: first.of + (first.whole ? 0 : Math.max(from - first.at, 0)), end: last.of + (last.whole || Math.min(to - last.at, last.long))};
  }
  /** Returns the range of the nodes for the part of `shown` from `from` to `to`. */
  range(from, to) {
    const {nodes} = this, first = nodes[last_of(nodes, 'at', from)], last = nodes[last_of(nodes, 'at', to - 1)], range = new Range();
    if (first.node.data === undefined) range.setStartBefore(first.node); else range.setStart(first.node, from - first.at);
    if (last.node.data === undefined) range.setEndAfter(last.node); else range.setEnd(last.node, to - last.at);
    return range;
  }
  /** Returns the range that shows the source from `start` to `end`, or undefined if nothing of it is shown. */
  shows(start, end) {
    const {runs} = this; let n = Math.max(last_of(runs, 'of', start), 0); if (runs[n] && runs[n].of + (runs[n].whole || runs[n].long) <= start) n++;
    const first = runs[n], last = runs[last_of(runs, 'of', end - 1)];
    if (!first || !last || first.of >= end) return undefined;
    return this.range(first.at + (first.whole ? 0 : Math.max(start - first.of, 0)), last.at + (last.whole ? last.long : Math.min(end - last.of, last.long)));
  }
  /** Returns the visible range of each part of the source, with the part in `part`. */
  each(parts) { return parts.flatMap(part => { const range = this.shows(part.start, part.end); return range ? [Object.assign(range, {part})] : []; }); }
  /** Returns the box of the letter at the position `at` of the source, or of the next one that is visible. */
  box(at) {
    for (const {at: here, of, long, whole} of this.runs) {
      const from = whole && at < of + whole ? 0 : Math.max(at - of, 0), more = from < long ? this.shown.slice(here + from, here + long).search(/\S/) : -1; if (more < 0) continue;
      const {startContainer: node, startOffset} = this.range(here + from + more, here + from + more + 1), its = spot(node, startOffset); if (its.height) return its;
    }
    return undefined;
  }
}
