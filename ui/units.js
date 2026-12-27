// The units of a text around a place: word, sentence, paragraph and more, each inside the next one. A unit is {start, end, level}. A text may be prose, code or data.
// Level 2 is a word, or a part of a sentence; 3 a sentence, or in code a line and in data an item; 4 a paragraph, or in code a statement or lines that stand together; 5 all that is larger.

const CLOSE = {'(': ')', '[': ']', '{': '}', '“': '”', '«': '»'}, LETTER = /[\p{L}\p{N}_$]/u;
const words = new Intl.Segmenter(undefined, {granularity: 'word'}), sentences = new Intl.Segmenter('en', {granularity: 'sentence'});
/** What a file of that kind begins a comment with. */
const COMMENT = {tl: '--', lua: '--', sql: '--', hs: '--', js: '//', mjs: '//', cjs: '//', ts: '//', tsx: '//', jsx: '//', c: '//', h: '//', cc: '//', cpp: '//', zig: '//', go: '//', rs: '//', java: '//', swift: '//', kt: '//',
  css: '/*', py: '#', sh: '#', bash: '#', zsh: '#', rb: '#', yaml: '#', yml: '#', toml: '#', conf: '#', ini: '#', mk: '#', json: '', jsonl: '', html: '', xml: '', svg: ''};
/** What sort of text a file called `name` is: `prose`, `table`, or else code or data by the ending of the name. */
export function sort(name) {
  const ending = name.match(/\.(\w+)$/)?.[1].toLowerCase() ?? '';
  if (ending === 'csv' || ending === 'tsv') return 'table';
  if (ending in COMMENT) return ending;
  return /(^|\/)\+[^/]*$/.test(name) ? 'output' : 'prose';
}

/** The word at `at`. A name such as `home.md:5` or `a/b_c` is one word, unless `plain`. */
function word(text, at, plain) {
  if (LETTER.test(text[at] ?? '') === false && LETTER.test(text[at - 1] ?? '')) at--;
  let start = at, end = at;
  if (plain) {
    while (start > 0 && LETTER.test(text[start - 1])) start--;
    while (end < text.length && LETTER.test(text[end])) end++;
    if (start < end) return {start, end, level: 2};
  }
  while (start > 0 && /\S/.test(text[start - 1])) start--;
  while (end < text.length && /\S/.test(text[end])) end++;
  // Marks around a name are not of it, nor what stands past a dash.
  const run = text.slice(start, end), lead = run.match(/^[^\p{L}\p{N}_$/~@#+.-]*/u)[0].length, name = run.slice(lead).replace(/[^\p{L}\p{N}_$/]+$/u, '');
  if (/^[\w$~@#+./:,=&?%-]+$/.test(name) && /[/_:@=]|\w\.\w|^[+.~]\w/.test(name) && at >= start + lead && at < start + lead + name.length) return {start: start + lead, end: start + lead + name.length, level: 2};
  const found = words.segment(run).containing(Math.min(at - start, run.length - 1));
  return found ? {start: start + found.index, end: start + found.index + found.segment.length, level: 2} : {start: at, end: at, level: 2};
}

/** The sentence at `at` in one paragraph, whose lines may be broken anywhere. */
function sentence(text, at) {
  let start = 0, last = 0;
  for (const {index, segment} of sentences.segment(text.replace(/\s/g, ' '))) {
    // An abbreviation does not end one.
    if (last && !/(^|[\s(])(e\.g|i\.e|etc|vs|cf|approx|no|Mr|Mrs|Ms|Dr|St|\p{Lu})\.\s*$/u.test(text.slice(start, index))) {
      if (at < index) return {start, end: index, level: 3};
      start = index;
    }
    last = index + segment.length;
  }
  return {start, end: text.length, level: 3};
}

/** What stands in brackets or quotes around `at` in one paragraph: without them, and with them. */
function enclosed(text, at) {
  const open = [], out = [];
  for (let n = 0; n < text.length; n++) {
    const one = text[n], from = open.findLastIndex(({close}) => close === one);
    if (from >= 0) { const {start} = open[from]; open.length = from; if (start <= at && at <= n) out.push({start: start + 1, end: n, level: 2}, {start, end: n + 1, level: 2}); }
    else if (one in CLOSE) open.push({close: CLOSE[one], start: n});
    else if (one === '"' || one === '`') open.push({close: one, start: n});
  }
  return out;
}

const moved = (units, by) => units.map(({start, end, level}) => ({start: start + by, end: end + by, level}));
/** The units of one paragraph. */
export const paragraph = (text, at) => [word(text, at), ...enclosed(text, at), sentence(text, at), {start: 0, end: text.length, level: 4}];

/** The lines of a text, each with where it begins and ends, and how far in it stands. */
function lined(text) {
  const out = []; let start = 0;
  for (const line of text.split('\n')) { out.push({start, end: start + line.length, text: line, blank: !line.trim(), in: line.match(/^\s*/)[0].replaceAll('\t', '    ').length}); start += line.length + 1; }
  return out;
}

/** The brackets, strings and comments of a code. */
function scan(text, kind) {
  const mark = COMMENT[kind] || undefined, pairs = [], comments = [], open = [];
  const starts = (what, n) => text.startsWith(what, n);
  for (let n = 0; n < text.length; n++) {
    const one = text[n];
    if (mark && starts(mark, n) && (mark !== '#' || n === 0 || /\s/.test(text[n - 1])) || (mark === '//' && starts('/*', n))) {
      const block = starts('/*', n) ? '*/' : starts('--[[', n) ? ']]' : '\n', found = text.indexOf(block, n + 2), end = found < 0 ? text.length : block === '\n' ? found : found + 2;
      comments.push({start: n, end}); n = end - 1;
    } else if (one === '"' || one === "'" || one === '`') {
      let end = n + 1;
      while (end < text.length && text[end] !== one && (text[end] !== '\n' || one === '`')) end += text[end] === '\\' ? 2 : 1;
      if (text[end] !== one) continue;
      pairs.push({start: n, end: end + 1, commas: [], string: true}); n = end;
    } else if (one === '(' || one === '[' || one === '{') open.push({start: n, close: CLOSE[one], commas: []});
    else if (one === ')' || one === ']' || one === '}') {
      const from = open.findLastIndex(({close}) => close === one);
      if (from >= 0) { const {start, commas} = open[from]; open.length = from; pairs.push({start, end: n + 1, commas}); }
    } else if (one === ',') open.at(-1)?.commas.push(n);
  }
  return {pairs, comments};
}

// What a line begins with that ends the statement above it, and what goes on with it.
const ENDS = /^\s*(end\b|fi\b|done\b|esac\b|until\b|[)\]}]|<\/)/, GOES = /^\s*(else|elseif|elif|except|finally|catch|then|do|\}\s*(else|catch|finally))\b/;
/** The units of a code or of data. */
function code(text, at, kind) {
  const lines = lined(text), {pairs, comments} = scan(text, kind), data = kind === 'json' || kind === 'jsonl', out = [word(text, at, true)];
  // A name with its parts, such as `a.b:c`.
  const left = text.slice(0, at).match(/[\w$.:]*$/)[0].length, right = text.slice(at).match(/^[\w$.:]*/)[0].length, name = text.slice(at - left, at + right), lead = name.match(/^[.:]*/)[0].length;
  out.push({start: at - left + lead, end: at + right - name.slice(lead).match(/[.:]*$/)[0].length, level: 2});
  const of = place => { let low = 0, high = lines.length - 1; while (low < high) { const middle = (low + high + 1) >> 1; if (lines[middle].start <= place) low = middle; else high = middle - 1; } return low; };
  const span = (from, to, level) => { out.push({start: lines[from].start, end: lines[to].end, level}); };
  for (const {start, end, commas, string} of pairs) {
    if (at < start || at > end) continue;
    const first = of(start), last = of(end - 1), more = first !== last;
    out.push({start: start + 1, end: end - 1, level: more ? 5 : 2}, {start, end, level: more ? data ? 4 : 5 : 2});
    if (more && !string) span(first, last, 5);
    if (string) { out.push(...moved(enclosed(text.slice(start + 1, end - 1), at - start - 1), start + 1)); continue; }
    // One of the things between the commas.
    const from = commas.findLast(comma => comma < at) ?? start, to = commas.find(comma => comma >= at) ?? end - 1;
    out.push({start: from + 1, end: to, level: data ? 3 : 2});
  }
  const here = of(at), line = lines[here];
  if (line.blank) return [...out, {start: 0, end: text.length, level: 5}];
  out.push({start: line.start, end: line.end, level: 3});
  const comment = comments.find(({start, end}) => at >= start && at <= end);
  if (comment) {
    // Lines of comments that stand together are a paragraph, whose marks are no words.
    let {start, end} = comment, first = here, last = here;
    const only = n => lines[n] && comments.some(one => one.start === lines[n].start + lines[n].text.search(/\S/) && one.end >= lines[n].end);
    if (only(here)) { while (only(first - 1)) first--; while (only(last + 1)) last++; start = Math.min(start, lines[first].start); end = Math.max(end, lines[last].end); }
    const its = text.slice(start, end).replace(/^[ \t]*(-{2,}|\/{2,}|\/\*+|#+!?|\*(?!\/))/gm, found => ' '.repeat(found.length)).replace(/\*\/$/, '  ');
    out.push(...moved(paragraph(its, at - start), start), {start, end, level: 4});
  }
  /** The last line of the statement that begins in the line `n`. */
  const ending = n => {
    const {in: depth} = lines[n]; let last = n;
    for (let k = n + 1; k < lines.length; k++) {
      if (lines[k].blank) continue;
      if (lines[k].in > depth || (lines[k].in === depth && GOES.test(lines[k].text))) last = k;
      else { if (lines[k].in === depth && last > n && ENDS.test(lines[k].text)) last = k; break; }
    }
    return last;
  };
  /** The first line of the statement that the line `n` is of. */
  const beginning = n => {
    while (n > 0 && (ENDS.test(lines[n].text) || GOES.test(lines[n].text))) { let k = n - 1; while (k > 0 && (lines[k].blank || lines[k].in > lines[n].in)) k--; if (lines[k].in !== lines[n].in) break; n = k; }
    return n;
  };
  let first = beginning(here), level = 4;
  for (;;) {
    const {in: depth} = lines[first], last = ending(first);
    if (last > first) span(first, last, level);
    if (level === 4) {
      // The statements beside it, up to an empty line.
      let from = first, to = last;
      for (let k = from - 1; k >= 0 && !lines[k].blank && lines[k].in >= depth; k = from - 1) { while (k >= 0 && (lines[k].blank || lines[k].in > depth)) k--; if (k < 0 || lines[k].in < depth) break; from = beginning(k); }
      while (lines[to + 1] && !lines[to + 1].blank && lines[to + 1].in === depth && !ENDS.test(lines[to + 1].text)) to = ending(to + 1);
      span(from, to, 4);
    } else {
      // With the comment above it.
      let from = first;
      while (from > 0 && !lines[from - 1].blank && comments.some(({start, end}) => start <= lines[from - 1].end && end >= lines[from - 1].end && lines[from - 1].text.trim() && start <= lines[from - 1].start + lines[from - 1].in)) from--;
      span(from, last, 5);
    }
    if (depth === 0) break;
    let up = first - 1;
    while (up >= 0 && (lines[up].blank || lines[up].in >= depth)) up--;
    if (up < 0) break;
    // All that stands in there.
    let to = up + 1;
    while (lines[to + 1] && (lines[to + 1].blank || lines[to + 1].in >= depth)) to++;
    span(up + 1, to, 5);
    first = beginning(up); level = 5;
  }
  out.push({start: 0, end: text.length, level: 5});
  return out;
}

/** The units of a table of fields: field, row, all. */
function table(text, at) {
  const line = lined(text).findLast(({start}) => start <= at), tab = line.text.includes('\t') ? '\t' : ',';
  let from = line.start, to = line.end, quoted = false;
  for (let n = line.start; n < line.end; n++) {
    if (text[n] === '"') quoted = !quoted;
    else if (text[n] === tab && !quoted) { if (n < at) from = n + 1; else { to = n; break; } }
  }
  return [word(text, at), {start: from, end: to, level: 3}, {start: line.start, end: line.end, level: 4}, {start: 0, end: text.length, level: 5}];
}

const HEAD = /^(#{1,6})\s+/, ITEM = /^(\s*)([-*+]|\d+[.)])\s+(\[[ xX]\]\s+)?/, FENCE = /^\s*(```|~~~)\s*(\w*)/, QUOTE = /^\s*(>\s?)+/;
/** The units of a Markdown text, or of one with no marks. */
function prose(text, at) {
  const lines = lined(text), here = lines.findLastIndex(({start}) => start <= at), out = [{start: 0, end: text.length, level: 5}];
  let fence;
  for (let n = 0; n <= here; n++) { const found = lines[n].text.match(FENCE); if (found) fence = fence === undefined ? {n, kind: found[2]} : n < here ? undefined : fence; }
  const span = (from, to, level, skip = 0) => { out.push({start: lines[from].start + skip, end: lines[to].end, level}); };
  // A section goes from its heading to the next one that is not below it.
  for (let n = here, depth = 7; n >= 0; n--) {
    const its = lines[n].text.match(HEAD)?.[1].length;
    if (!its || its >= depth) continue;
    depth = its;
    let to = n; while (lines[to + 1] && !(lines[to + 1].text.match(HEAD)?.[1].length <= its)) to++;
    span(n, to, 5);
  }
  if (fence) {
    let to = fence.n + 1; while (lines[to] && !FENCE.test(lines[to].text)) to++;
    span(fence.n, Math.min(to, lines.length - 1), 5);
    if (here > fence.n && here < to) { const {start} = lines[fence.n + 1], end = lines[to - 1].end; return [...moved(code(text.slice(start, end), at - start, fence.kind in COMMENT ? fence.kind : 'output'), start), ...out]; }
    return [word(text, at), ...out];
  }
  const {text: line, blank} = lines[here];
  if (blank) return out;
  const head = line.match(HEAD);
  if (/^\s*\|/.test(line)) {
    const from = text.lastIndexOf('|', Math.max(at - 1, lines[here].start)), to = text.indexOf('|', Math.max(at, from + 1));
    let first = here, last = here;
    while (first > 0 && /^\s*\|/.test(lines[first - 1].text)) first--;
    while (lines[last + 1] && /^\s*\|/.test(lines[last + 1].text)) last++;
    out.push(word(text, at), {start: from + 1, end: to < 0 || to > lines[here].end ? lines[here].end : to, level: 3}); span(here, here, 4); span(first, last, 5);
    return out;
  }
  // The paragraph: up to an empty line, a heading, or the next item.
  const stops = n => !lines[n] || lines[n].blank || HEAD.test(lines[n].text) || FENCE.test(lines[n].text);
  let first = here, last = here;
  if (!head) { while (!ITEM.test(lines[first].text) && !stops(first - 1)) first--; while (!stops(last + 1) && !ITEM.test(lines[last + 1].text)) last++; }
  const item = lines[first].text.match(ITEM), skip = head?.[0].length ?? item?.[0].length ?? lines[first].text.match(QUOTE)?.[0].length ?? 0, start = lines[first].start + skip;
  const its = text.slice(start, lines[last].end).replace(/\n\s*(>\s?)+/g, found => ' '.repeat(found.length));
  out.push(...moved(paragraph(its, Math.max(at - start, 0)), start)); span(first, last, 4);
  if (QUOTE.test(lines[here].text)) { while (first > 0 && QUOTE.test(lines[first - 1].text)) first--; while (lines[last + 1] && QUOTE.test(lines[last + 1].text)) last++; span(first, last, 5); }
  // An item with those below it, the item that it is below, and the list.
  for (let n = first; n >= 0 && ITEM.test(lines[n].text);) {
    const deep = lines[n].in;
    const below = k => lines[k] && (lines[k].blank ? lines[k + 1] && !lines[k + 1].blank && lines[k + 1].in > deep : lines[k].in > deep);
    let to = Math.max(n, n === first ? last : n); while (below(to + 1)) to++;
    span(n, to, 5);
    let up = n - 1; while (up >= 0 && (lines[up].blank || lines[up].in >= deep) && !HEAD.test(lines[up].text)) up--;
    if (deep === 0 || up < 0 || !ITEM.test(lines[up].text)) break;
    n = up;
  }
  if (item) {
    const of = k => lines[k] && !lines[k].blank && (ITEM.test(lines[k].text) || lines[k].in > 0);
    while (of(first - 1)) first--;
    while (of(last + 1)) last++;
    span(first, last, 5);
  }
  return out;
}

/** Those of `units` that hold `start` to `end`, each in the next one, without the space around them. */
export function nested(text, units, start, end = start) {
  const all = units.map(one => {
    let {start: from, end: to} = one;
    while (from < to && /\s/.test(text[from])) from++;
    while (to > from && /\s/.test(text[to - 1])) to--;
    return {start: from, end: to, level: one.level};
  }).filter(one => one.start < one.end && one.start <= start && one.end >= end).sort((a, b) => a.end - a.start - b.end + b.start || a.level - b.level);
  const out = [];
  for (const one of all) {
    const last = out.at(-1);
    if (last && one.start === last.start && one.end === last.end) last.level = Math.max(last.level, one.level);
    else if (!last || (one.start <= last.start && one.end >= last.end)) out.push(one);
  }
  return out;
}

/** The place in `text` that is meant by `at`, which may be beside a word or past the end of a line. */
export function meant(text, at) {
  if (/\S/.test(text[at] ?? '')) return at;
  if (/\S/.test(text[at - 1] ?? '')) return at - 1;
  const next = text.slice(at).search(/\S/);
  return next < 0 ? Math.max(text.trimEnd().length - 1, 0) : at + next;
}

/** The units around `at` in a text of that sort. */
export const units = (text, at, kind) => kind === 'prose' ? prose(text, at) : kind === 'table' ? table(text, at) : code(text, at, kind);

/** The text that `root` shows, rendered, as one string, with the units of what was made of Markdown. */
export class Rendered {
  text = ''; nodes = [];
  constructor(root) {
    this.root = root;
    const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    for (let node; (node = walk.nextNode());) { this.nodes.push({node, start: this.text.length}); this.text += node.data; }
  }
  /** The place in the string of a place in the page. */
  at(node, offset) {
    const found = this.nodes.find(one => one.node === node);
    if (found) return found.start + offset;
    const next = this.nodes.find(one => { const range = new Range(); range.setStart(node, offset); return range.comparePoint(one.node, 0) >= 0; });
    return next?.start ?? this.text.length;
  }
  range({start, end}) {
    const range = new Range(), of = place => this.nodes.findLast(one => one.start <= place) ?? this.nodes[0], to = of(Math.max(end - 1, start)), from = of(start);
    range.setStart(from.node, start - from.start); range.setEnd(to.node, end - to.start);
    return range;
  }
  /** What the elements from `first` to `last` show. */
  span(first, last = first) {
    const inside = this.nodes.filter(({node}) => first.contains(node) || last.contains(node)), end = inside.at(-1);
    return end ? {start: inside[0].start, end: end.start + end.node.length} : {start: 0, end: 0};
  }
  units(place) {
    const {root, text} = this, {node} = this.nodes.findLast(one => one.start <= place) ?? {}, out = [{start: 0, end: text.length, level: 5}];
    if (!node) return [];
    let block = node.parentElement.closest('pre, p, h1, h2, h3, h4, h5, h6, td, th, li, dt, dd') ?? node.parentElement;
    if (!root.contains(block)) block = root;
    let its = this.span(block);
    if (block.matches('pre')) out.push(...moved(units(text.slice(its.start, its.end), place - its.start, block.innerHTML.match(/language-(\w+)/)?.[1] in COMMENT ? block.innerHTML.match(/language-(\w+)/)[1] : 'output'), its.start), {...its, level: 5});
    else if (block !== root) {
      if (block.matches('li')) {
        // Its own words, without the list below it.
        const lists = [...block.children].filter(one => one.matches('ul, ol, p, pre, blockquote')).map(one => this.span(one)), before = lists.findLast(({end}) => end <= place), after = lists.find(({start}) => start > place);
        its = {start: before?.end ?? its.start, end: after?.start ?? its.end};
      }
      out.push(...moved(paragraph(text.slice(its.start, its.end), place - its.start), its.start));
      for (let one = node.parentElement; one !== block; one = one.parentElement) out.push({...this.span(one), level: 2});
    }
    for (let one = block; one !== root; one = one.parentElement) out.push({...this.span(one), level: one === block && !one.matches('li, pre') ? 4 : 5});
    // The sections, each from its heading to the next one that is not below it.
    const all = [...root.children], here = all.findIndex(one => one.contains(node)), depth = one => +(one.tagName.match(/^H([1-6])$/)?.[1] ?? 7);
    for (let n = here, least = 7; n >= 0; n--) {
      if (depth(all[n]) >= least) continue;
      least = depth(all[n]);
      let to = n; while (all[to + 1] && depth(all[to + 1]) > least) to++;
      out.push({...{start: this.span(all[n]).start, end: this.span(all[to]).end}, level: 5});
    }
    return out;
  }
}
