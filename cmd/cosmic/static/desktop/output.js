// What a command said that a window ran: a text below that window, one for each folder, as Acme's `+Errors`. The command gets no input. One that needs it runs in a shell: `win`.
import {el} from './dom.js';
import {PAGE, Shell} from './shell.js';

const COLORS = /\x1b\[[0-9;?]*[A-Za-z]/g;

export function outputs({kernel, tab, show, below, windows}) {
  /** The text of `folder`, `~` or `~/sub`. */
  function output(folder) {
    const key = 'output ' + folder, there = windows.get(key);
    if (there) return there;
    const w = show(key, folder + '/+Output', 480, 300, {still: true}); w.name = folder + '/+Output'; w.folder = folder; w.output = true;
    w.text = el('div', null, {className: 'said', contentEditable: 'plaintext-only', spellcheck: false, ariaLabel: 'Output'}); w.body.append(w.text);
    return w;
  }
  /** Runs `line` for the window `from` in `folder`. */
  async function runs(line, folder, from) {
    const w = output(folder), texts = [new TextDecoder(), new TextDecoder()]; below(w);
    const says = text => { w.text.append(text.replace(COLORS, '').replace(/\r\n?/g, '\n')); w.text.normalize(); w.text.scrollTop = w.text.scrollHeight; };
    // A command of the page, as `edit`, asks its terminal for these.
    const none = {window: from.id, cells: () => ({columns: 100, rows: 40}), by_hand: () => true, whole_line: () => false, ran_line: line, print: text => says(typeof text === 'string' ? text : new TextDecoder().decode(text)), say: says, hides() {}, advises() {}, wait: () => el('i')};
    const shell = new Shell(none, kernel, tab), at = folder === '~' ? '/home/tab' : '/home/tab' + folder.slice(1);
    const program = kernel.start(['sh', '-c', `cd "$1" && eval "$2"`, 'sh', at, line], {out: (bytes, fd) => says(texts[fd - 1].decode(bytes, {stream: true})), exec: (asked, run) => shell.exec(asked, run),
      // What a shell of this page tells its terminal is for none here.
      serve: (kind, rest, to, on) => { if (kind === 'drawn') return shell.serve(kind, rest, to, on); if (!/^(prompt|interrupt|complete|jobs)$/.test(kind)) return false; to({opened: true}); on(() => {}, () => {}); return true; },
      env: {HOME: '/home/tab', PWD: '/home/tab', COSMIC_SHELL_PAGE: PAGE.join(' '), COLUMNS: '100', TERM: 'dumb'}});
    const stop = el('button', `Stop ${line.split(' ', 1)[0]}`, {className: 'running', title: line, onclick: () => program.kill()});
    const late = setTimeout(() => from.node.querySelector('header > .bar').before(stop), 300);
    const status = await program.done; clearTimeout(late); stop.remove();
    if (status) says(`${line}: ${status}\n`);
  }
  return {output, runs};
}
