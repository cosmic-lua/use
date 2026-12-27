// The window of a folder: its body is the names in it, as text. A press of the right button on a name, or one with Alt, opens it, as in Acme.
import {el} from './dom.js';

/** The window of `folder`, "" or "sub/", among `files()`, the paths of all files. `opens(path)` brings a file up. */
export function folders({show, windows, front, files, opens, note}) {
  async function folder(at = '') {
    const key = 'folder ' + at, there = windows.get(key);
    if (there) { front(there); there.draws(); return there; }
    const w = show(key, '~/' + at, 480, 420); w.name = '~/' + at; w.folder = ('~/' + at).replace(/\/$/, '');
    const list = el('div', null, {className: 'folder'}); w.body.append(list);
    w.draws = async () => {
      const names = new Set(at ? ['../'] : []);
      for (const path of await files()) if (path.startsWith(at)) { const [, name] = /^([^/]+\/?)/.exec(path.slice(at.length)) ?? []; if (name && !name.startsWith('.')) names.add(name); }
      if ([...names].join('\n') !== [...list.children].map(one => one.textContent).join('\n')) list.replaceChildren(...[...names].sort().map(name => el('span', name)));
    };
    const pressed = event => {
      const name = event.target.closest('.folder > span')?.textContent;
      if (!name || (event.type === 'click' && !event.altKey && !event.metaKey && !event.ctrlKey)) return;
      event.preventDefault(); event.stopPropagation();
      Promise.resolve(name === '../' ? folder(at.replace(/[^/]+\/$/, '')) : name.endsWith('/') ? folder(at + name) : opens(at + name)).catch(error => note(error.message));
    };
    list.addEventListener('click', pressed, true); list.addEventListener('contextmenu', pressed);
    await w.draws();
    return w;
  }
  return folder;
}
