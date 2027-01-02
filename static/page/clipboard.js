// Pictures and files that come into the windows, and what is copied and pasted.

import {mac, mouse} from './elements.js';
import {windows} from './layout.js';
import {write} from './machine.js';
import {current, selection} from './selection.js';
import {Tag} from './tag.js';
import {copied} from '../snarf.js';
/** The images in the texts, by path: the time of the last change of the file, and the address of its bytes in this page. */
const pictures = new Map();
/** Gives an `img` its picture. If the file is new or has changed, requests it. */
export function pictured(img) {
  const {file, stamp} = img.dataset, known = pictures.get(file);
  if (known?.url) img.src = known.url;
  if (known?.stamp === stamp) return;
  pictures.set(file, {stamp, url: known?.url}); write('page/ctl', `picture ${file}`);
}
/** Shows the bytes of an image file, which came as base64. */
export function picture(file, data) {
  const known = pictures.get(file) ?? {}, type = /\.svg$/i.test(file) ? 'image/svg+xml' : ''; if (known.url) URL.revokeObjectURL(known.url);
  known.url = URL.createObjectURL(new Blob([Uint8Array.fromBase64(data)], {type}));
  for (const img of document.querySelectorAll('img[data-file]')) if (img.dataset.file === file) img.src = known.url;
}
/** Stores files from outside, and opens each in a new window beside the window `id`. */
async function bring(files, id = current?.id, pasted = false) {
  for (const file of files) {
    const its = {name: file.name, window: id, type: pasted ? file.type : undefined};
    try { its.data = new Uint8Array(await file.arrayBuffer()).toBase64(); } catch (error) { its.fault = error.message; }
    write('page/drop', JSON.stringify(its));
  }
}
/**
 * Keys in place of the other buttons of a mouse, as in Plan 9: while the button that selects is still down, Option cuts the selection and Cmd pastes over it.
 * A rendered text cannot change, so there Option copies and Cmd does nothing.
 */
const chord = {down: undefined, after: undefined, count: 0};
addEventListener('pointerdown', event => { chord.down = mouse && event.button === 0 && !event.altKey && !event.metaKey && !event.ctrlKey ? event.target : undefined; chord.after = undefined; chord.count++; }, true);
addEventListener('keydown', event => {
  const cuts = event.key === 'Alt', field = document.activeElement, {count} = chord;
  // A press on a handle, a sign or a command leaves the cursor in a text, and that text stays.
  if (!field.contains(chord.down ?? null) || event.repeat || (!cuts && event.key !== (mac ? 'Meta' : 'Control')) || [...Tag.all].some(({element, pressed}) => element === field && pressed && !pressed.drags)) return;
  event.preventDefault(); event.stopPropagation();
  // The mouse can have moved since the last key. The selection by whole units (count) ends here, as its next answer would select other text.
  chord.after?.(); if (current) current.clicked = null;
  const edits = field.matches('textarea, input') || field.isContentEditable, keep = () => { chord.after = selects(field); };
  if (cuts) { document.execCommand(edits ? 'cut' : 'copy'); keep(); return; }
  if (!edits) return;
  const text = () => field.value ?? field.textContent, was = text(), again = selects(field); chord.after = again;
  navigator.clipboard.readText().then(words => {
    // The browser can ask the person first. What they do meanwhile wins.
    if (document.activeElement !== field || text() !== was || chord.count !== count) return;
    again(); paste(field, words); keep();
  }, error => console.warn(`Cmd with the button down: the browser did not give the clipboard (${error.message}). Cmd+V works without that permission.`));
}, true);
/** Returns a function that selects again what is selected in `field` now. */
function selects(field) {
  const {selectionStart: from, selectionEnd: to} = field; if (from !== undefined) return () => field.setSelectionRange(from, to);
  const {anchorNode, anchorOffset, focusNode, focusOffset} = getSelection(); return () => { if (anchorNode?.isConnected && focusNode?.isConnected) getSelection().setBaseAndExtent(anchorNode, anchorOffset, focusNode, focusOffset); };
}
// The browser goes on with the selection while the mouse moves, so the one after the cut or the paste comes back at the end.
addEventListener('pointerup', () => { chord.after?.(); chord.down = undefined; }, true);
// The button can go up where the page does not hear it, and then a key alone must not cut.
for (const type of ['pointercancel', 'blur']) addEventListener(type, () => { chord.down = undefined; });
addEventListener('pointermove', event => { if (!(event.buttons & 1)) chord.down = undefined; }, true);
/** Puts `text` in place of the selection of `field`, as a paste does, and selects it. */
function paste(field, text) {
  const data = new DataTransfer(); data.setData('text/plain', text);
  if (!field.dispatchEvent(new ClipboardEvent('paste', {clipboardData: data, bubbles: true, cancelable: true}))) return;
  const from = field.selectionStart; document.execCommand('insertText', false, text);
  if (from !== undefined) field.setSelectionRange(from, field.selectionEnd);
}
// An image that is pasted opens in a new window. If the clipboard also has text, such as cells of a table, the text is pasted.
addEventListener('paste', event => {
  const files = [...event.clipboardData?.files ?? []], text = event.clipboardData?.getData('text/plain') ?? '';
  if (!files.length || (text && !files.some(({name}) => text.includes(name)))) return;
  event.preventDefault(); event.stopPropagation(); bring(files, undefined, true);
}, true);
// After a selection, the cursor can be in the tag, but a copy must take the selected text.
addEventListener('copy', event => {
  const {held, tag} = current ?? {};
  if (!held?.text || document.activeElement !== tag.element || !getSelection().isCollapsed) return;
  event.preventDefault(); event.clipboardData.setData('text/plain', selection(current));
});
// The history of the clipboard has what is copied and pasted in the windows. This runs after the listeners that change what is copied.
for (const type of ['copy', 'cut', 'paste']) addEventListener(type, event => { const its = copied(event); if (its) write('page/copied', JSON.stringify(its)); });
// A file that is dropped on a window opens beside it.
for (const type of ['dragover', 'drop']) addEventListener(type, event => {
  if (!event.dataTransfer.types.includes('Files')) return;
  event.preventDefault(); event.stopPropagation(); event.dataTransfer.dropEffect = 'copy';
  if (type === 'drop') bring([...event.dataTransfer.files], windows().find(({element}) => element.contains(event.target))?.id ?? current?.id);
}, true);
