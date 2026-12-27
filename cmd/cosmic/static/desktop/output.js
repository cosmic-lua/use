// What a command said that a window ran: a text below that window, one for each folder, as Acme's `+Errors`. The command gets no input. One that needs it runs in a shell: `win`.
import {el} from './dom.js';
import {PAGE, Shell} from './shell.js';

const COLORS = /\x1b\[[0-9;?]*[A-Za-z]/g;

/** `chats()` opens a talk with the agent, and `types(w, line)` hears a line that the person typed below what stands there. */
export function outputs({kernel, tab, show, front, below, windows, chats, types}) {
  const says = (w, text) => {
    const {text: all} = w, at = getSelection(), typing = document.activeElement === all && at.isCollapsed && !after(all);
    all.querySelector(':scope > br:last-child')?.remove();
    // The last line has a <br>, without which no caret can stand after a newline.
    all.append(text.replace(COLORS, '').replace(/\r\n?/g, '\n')); all.normalize(); all.append(el('br')); all.scrollTop = all.scrollHeight;
    if (typing) at.collapse(all, all.childNodes.length - 1);
  };
  /** What stands in `all` after the caret. */
  const after = all => { const at = getSelection(), rest = document.createRange(); if (!all.contains(at.focusNode)) return ''; rest.setStart(at.focusNode, at.focusOffset); rest.setEnd(all, all.childNodes.length); return rest.toString().trim(); };
  /** Has what follows begin on a line of its own. */
  const begins = w => { if (w.text.textContent && !w.text.textContent.endsWith('\n')) says(w, '\n'); };
  /** The button in the tag of `from` that ends what it runs. */
  const stopping = (from, name, title, onclick) => { const stop = el('button', name, {className: 'running', title, onclick}); from.node.querySelector('header > .bar').before(stop); return stop; };
  /** The text of `folder`, `~` or `~/sub`. */
  function output(folder) {
    const key = 'output ' + folder, there = windows.get(key);
    if (there) return there;
    const w = show(key, folder + '/+Output', 480, 300, {still: true}); w.name = folder + '/+Output'; w.folder = folder; w.output = true;
    w.text = el('div', null, {className: 'said', contentEditable: 'plaintext-only', spellcheck: false, ariaLabel: 'Output'}); w.body.append(w.text);
    w.text.onkeydown = event => {
      if (event.key !== 'Enter' || event.shiftKey || event.isComposing) return;
      const line = w.text.textContent.split('\n').at(-1).trim();
      if (after(w.text) || !line) return;
      event.preventDefault(); begins(w); types(w, line);
    };
    return w;
  }
  /** Runs `line` for the window `from` in `folder`. */
  async function runs(line, folder, from) {
    const w = output(folder), texts = [new TextDecoder(), new TextDecoder()]; below(w); begins(w);
    // A command of the page, as `edit`, asks its terminal for these.
    const none = {window: from.id, cells: () => ({columns: 100, rows: 40}), by_hand: () => true, whole_line: () => false, ran_line: line, print: text => says(w, typeof text === 'string' ? text : new TextDecoder().decode(text)), say: text => says(w, text), hides() {}, advises() {}, wait: () => el('i')};
    const shell = new Shell(none, kernel, tab), at = folder === '~' ? '/home/tab' : '/home/tab' + folder.slice(1);
    const program = kernel.start(['sh', '-c', `cd "$1" && eval "$2"`, 'sh', at, line], {out: (bytes, fd) => says(w, texts[fd - 1].decode(bytes, {stream: true})), exec: (asked, run) => shell.exec(asked, run),
      // What a shell of this page tells its terminal is for none here.
      serve: (kind, rest, to, on) => { if (kind === 'drawn') return shell.serve(kind, rest, to, on); if (!/^(prompt|interrupt|complete|jobs)$/.test(kind)) return false; to({opened: true}); on(() => {}, () => {}); return true; },
      env: {HOME: '/home/tab', PWD: '/home/tab', COSMIC_SHELL_PAGE: PAGE.join(' '), COLUMNS: '100', TERM: 'dumb'}});
    let stop; const late = setTimeout(() => { stop = stopping(from, `Stop ${line.split(' ', 1)[0]}`, line, () => program.kill()); }, 300);
    const status = await program.done; clearTimeout(late); stop?.remove();
    if (status) says(w, `${line}: ${status}\n`);
  }
  /** Says `words` to the agent of `folder`, `whole` with what they are about, for the window `from`. What it answers stands in the text below, and a line that is typed there goes on. */
  async function asks(words, whole, folder, from) {
    const w = output(folder);
    if (!w.talk?.node.isConnected) { w.talk = await chats(); hears(w); front(from); }
    below(w);
    if (w.text.textContent.trimEnd().split('\n').at(-1).trim() !== words) { begins(w); says(w, `✦ ${words}\n`); }
    w.from = from; await w.talk.chat.say(whole);
  }
  /** Writes in the text of `w` what its agent says and does. */
  function hears(w) {
    const {chat} = w.talk, tells = chat.tells.bind(chat); let spoke = false, stop = null;
    chat.tells = event => {
      tells(event);
      if (event.type === 'turn') { stop?.remove(); stop = event.on ? stopping(w.from, 'Stop agent', 'Ends its turn', () => chat.stop()) : null; spoke = false; if (!event.on) begins(w); }
      else if (event.type === 'delta') { if (!spoke) begins(w); spoke = true; says(w, event.text); }
      else if (event.type === 'message' && !event.past && event.message.role === 'assistant') { const text = typeof event.message.content === 'string' ? event.message.content : event.message.content.filter(one => one.type === 'text').map(one => one.text).join('\n'); if (!spoke && text.trim()) { begins(w); says(w, text); } begins(w); spoke = false; }
      else if (event.type === 'did' || event.type === 'note' || event.type === 'ask') { begins(w); says(w, `· ${event.text}\n`); }
      else if (event.type === 'keyless') front(w.talk);
    };
  }
  return {output, runs, asks};
}
