// The shortcuts.

import {mac} from './elements.js';
import {page, parts} from './layout.js';
import {active, current} from './selection.js';
import {Tag} from './tag.js';

/** The action of each key, such as `cmd+shift+z`, from the person's file `shortcuts.tl` (shortcuts.tl). */
let shortcuts = {};
/** The words of the tags of which the person has an own version. The program runs them. */
export let theirs = new Set();
/** Takes the shortcuts `keys` and the words `own` from the program. */
export function take_keys(keys, own) { shortcuts = keys; theirs = new Set(own); }
/** On a Mac, Ctrl+A and Ctrl+E move to the start and the end of the visual row, even in a wrapped line. The Mac itself uses the ends of the line. */
if (mac) document.addEventListener('keydown', event => {
  const {key, target} = event;
  if (event.defaultPrevented || !event.ctrlKey || event.metaKey || event.altKey || event.shiftKey || (key !== 'a' && key !== 'e') || !(target.isContentEditable || target.matches?.('textarea, input'))) return;
  event.preventDefault();
  const tag = key === 'a' && (target === page.tag.element ? page : [...parts.values()].find(one => one.tag.element === target))?.tag;
  if (tag) tag.begin(); else getSelection().modify('move', key === 'a' ? 'backward' : 'forward', 'lineboundary');
});
/** Returns the action for the keys of `event`. Except on a Mac, Ctrl also matches Cmd in the file. */
function shortcut({key, code, metaKey, ctrlKey, altKey, shiftKey}) {
  // Option changes a letter into a sign, and Shift changes a digit, so use the code of the key.
  const plain = code.match(/^Key(.)$|^Digit(.)$/), name = ((altKey || /^D/.test(code)) && plain ? plain[1] ?? plain[2] : code === 'Space' ? ' ' : key).toLowerCase();
  const held = first => [first, altKey && 'alt', shiftKey && 'shift', name].filter(Boolean).join('+');
  return (ctrlKey && !metaKey ? shortcuts[held('ctrl')] : undefined) ?? (mac && ctrlKey ? undefined : shortcuts[held((metaKey || ctrlKey) && 'cmd')]);
}
// A shortcut applies to the tag or window with the cursor, or to the active window if there is no cursor.
addEventListener('keydown', event => {
  if (event.isComposing) return;
  const does = shortcut(event), at = document.activeElement, tag = [...Tag.all].find(one => one.element === at);
  if (!does || at.matches('.secret, .label, .answer') || (at.matches('.draft') && ['All', 'Undo', 'Redo'].includes(does))) return;
  if (at.matches('.draft') && (does === 'Run' || does === 'Now')) { event.preventDefault(); current.send(does === 'Now'); return; }
  const owner = tag?.owner ?? active() ?? page;
  if (owner.tag.key(does, Boolean(tag)) !== false) event.preventDefault();
}, true);
