// The tag of a window on a wide screen: one line above its body, as in Acme. On its left are the window's name and the words that the desktop has for it. On its right is a text of
// the person's, which stays: commands, and words for the agent, with a `;` between two. A press places the cursor there, and marks the piece around it. Enter runs that piece, and so
// does a press of the middle button, or one with Alt, on any piece. What is selected runs as it is.
const mark = name => { const one = new Highlight(); CSS.highlights.set(name, one); return one; };
const at_cursor = mark('piece'), ran = mark('ran'), asks = mark('asks');
/** How long the line under a piece shows that it runs. */
const RAN_MS = 500;

/** The pieces of `text`, {from, to}, without the spaces around them. A `;` in quotes parts nothing. */
function parts(text) {
  const all = []; let quote = '', from = 0;
  const ends = to => { const got = text.slice(from, to), inner = got.trim(); if (inner) { const begin = from + got.indexOf(inner); all.push({from: begin, to: begin + inner.length, end: to}); } from = to + 1; };
  for (let at = 0; at < text.length; at++) {
    const sign = text[at];
    if (sign === '\\' && quote !== "'") at++;
    else if (quote) quote = sign === quote ? '' : quote;
    else if (/['"`]/.test(sign)) quote = sign;
    else if (sign === ';') ends(at);
  }
  // An apostrophe in words for the agent opens a quote that nothing ends.
  ends(text.length);
  return all;
}

export function lines({wins, does, fails, chosen, sets, pieces}) {
  const text = line => line.textContent.replace(/\s*\n\s*/g, ' ');
  function range(line, {from, to}) {
    line.normalize();
    const got = document.createRange(), node = line.firstChild, most = node?.length ?? 0;
    if (!node) return null;
    got.setStart(node, Math.min(from, most)); got.setEnd(node, Math.min(to, most)); return got;
  }
  /** Where the place `offset` of `node` is in the text of `line`. */
  function place(line, node, offset) { const got = document.createRange(); got.setStart(line, 0); got.setEnd(node, offset); return got.toString().length; }
  const under = (line, at) => parts(text(line)).find(({from, end}) => at >= from - 1 && at <= end);
  function selected(line) {
    const got = getSelection();
    if (!got.rangeCount || !line.contains(got.anchorNode) || !line.contains(got.focusNode)) return null;
    const one = place(line, got.anchorNode, got.anchorOffset), other = place(line, got.focusNode, got.focusOffset);
    return {from: Math.min(one, other), to: Math.max(one, other)};
  }
  function marks(line) {
    at_cursor.clear();
    const at = selected(line), piece = at && at.from === at.to && under(line, at.from), got = piece && range(line, piece);
    if (got) at_cursor.add(got);
  }
  /** Runs what is in `line` at `at`: what is selected there, or the piece. */
  async function runs(w, line, at, about) {
    const now = selected(line), piece = now && now.from < now.to && at >= now.from && at <= now.to ? now : under(line, at);
    if (!piece) return;
    const words = text(line).slice(piece.from, piece.to), got = range(line, piece);
    ran.add(got); setTimeout(() => ran.delete(got), RAN_MS);
    keeps(w, line);
    await acts(w, words, about, true);
  }
  /** Does `words` for `w`, from its tag or its body: `whole` where they are no lone word, which may be meant for the agent. */
  async function acts(w, words, about, whole) {
    // A word that the desktop has for the window does the same wherever it stands.
    const own = [...w.node.querySelectorAll('header > button:not([hidden]):has(.word), header > :is(.save, .run, .stop, .output):not([hidden])')].find(one => (one.querySelector('.word') ?? one).textContent === words);
    if (own) return own.click();
    // A shell to type in has a window, as Acme's program `win` gives it.
    if (words === 'win') return void wins();
    for (const one of await pieces(w, words)) if (whole || !one.words) await does(w, one, one.words ? about : null);
  }
  function keeps(w, line) { const now = text(line).trim(); if (now !== w.tag) sets(w, now).catch(fails); }
  /** Colors what goes to the agent. */
  function colors(w, found) {
    const line = w.node.querySelector('.scratch'), all = parts(text(line));
    for (const one of w.asks ?? []) asks.delete(one);
    w.asks = found.length === all.length ? all.filter((_, i) => found[i].words).map(piece => range(line, piece)).filter(Boolean) : [];
    for (const one of w.asks) asks.add(one);
  }
  return {
    acts,
    /** Has `found`, the pieces of the tag of `w`, in sight. What the person types there meanwhile stays. */
    shows(w, found) { const line = w.node.querySelector('.scratch'); if (document.activeElement !== line && line.textContent !== w.tag) line.textContent = w.tag; colors(w, found); },
    opens(w) {
      const line = w.node.querySelector('.scratch'), save = w.node.querySelector('.save');
      let unsaved = w.unsaved, about = null;
      const saves = () => { w.node.classList.toggle('unsaved', !!unsaved); save.hidden = !unsaved || !w.saves; };
      Object.defineProperty(w, 'unsaved', {configurable: true, enumerable: true, get: () => unsaved, set(value) {
        // What a window shows may be a window of its own for its program, made from this one.
        if (this !== w) return void Object.defineProperty(this, 'unsaved', {value, writable: true, configurable: true, enumerable: true});
        unsaved = value; saves();
      }});
      save.onclick = () => w.saves().catch(fails);
      line.onfocus = () => marks(line); line.oninput = () => marks(line);
      line.onblur = () => { at_cursor.clear(); keeps(w, line); };
      line.onkeydown = event => {
        if (event.isComposing) return;
        if (event.key === 'Escape') { event.stopPropagation(); line.blur(); w.terminal?.input.focus({preventScroll: true}); }
        if (event.key === 'Enter') { event.preventDefault(); const at = selected(line); if (at) runs(w, line, at.to, chosen()).catch(fails); }
      };
      // The press may drop what is selected in the body, so it is read first.
      line.addEventListener('pointerdown', () => { about = chosen(); });
      line.addEventListener('mousedown', event => { if (event.button === 1 || (event.button === 0 && event.altKey)) event.preventDefault(); });
      const pressed = event => {
        if (event.type === 'auxclick' ? event.button !== 1 : !event.altKey) return;
        const got = document.caretPositionFromPoint?.(event.clientX, event.clientY) ?? document.caretRangeFromPoint?.(event.clientX, event.clientY), node = got?.offsetNode ?? got?.startContainer;
        if (node && line.contains(node)) runs(w, line, place(line, node, got.offset ?? got.startOffset), about).catch(fails);
      };
      line.addEventListener('click', pressed); line.addEventListener('auxclick', pressed);
    },
    moved() { const line = document.activeElement?.closest?.('.window > header > .scratch'); if (line) marks(line); },
  };
}
