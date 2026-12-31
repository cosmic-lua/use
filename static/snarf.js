// The clipboard of the computer, for the files /dev/snarf and /mnt/snarf of the machine (home/lib/snarf.tl).

/** The time that a question waits for a press of the person, in ms. home/lib/snarf.tl waits a little longer. */
const PATIENCE = 60_000;
/** The most bytes in one answer. The machine reads it as one line, of at most 64 MiB in base64. */
const MOST = 44 << 20;
/** The forms that each browser takes. Others need `ClipboardItem.supports`, or a name with `web ` before it, which only other pages can read. */
const ALWAYS = ['text/plain', 'text/html', 'image/png'];
const takes = type => ALWAYS.includes(type) || Boolean(ClipboardItem.supports?.(type));

/** The questions that wait for a press, and the button for it. */
const waiting = new Set();
let button = null;
/**
 * Does `act`. If the browser refuses it because the person has not pressed anything or is in another program, shows a button and does it again
 * after a press. One press is for all questions that wait.
 */
async function pressed(act, show) {
  try { return await act(); } catch (error) { if (error.name !== 'NotAllowedError') throw error; }
  const press = Promise.withResolvers(), late = setTimeout(() => press.reject(new Error('the browser needs a press for the clipboard, and nobody pressed the button')), PATIENCE);
  waiting.add(press);
  if (!button) {
    button = Object.assign(document.createElement('button'), {className: 'status snarf', textContent: 'A program wants the clipboard: allow'}); show(button);
    button.addEventListener('click', () => { for (const one of waiting) one.resolve(); });
  }
  try { await press.promise; } finally { clearTimeout(late); waiting.delete(press); if (!waiting.size) { button.remove(); button = null; } }
  return act();
}

/** Returns an image as PNG, the only kind of image that all browsers copy. */
async function png(blob) {
  const image = await createImageBitmap(blob).catch(() => { throw new Error(`this browser cannot read the image ${blob.type}`); });
  const canvas = new OffscreenCanvas(image.width, image.height); canvas.getContext('2d').drawImage(image, 0, 0);
  return canvas.convertToBlob({type: 'image/png'});
}

async function copy(forms, show) {
  const all = {};
  for (const [type, data] of Object.entries(forms)) {
    const blob = new Blob([Uint8Array.fromBase64(data)], {type});
    if (takes(type)) all[type] = blob;
    else if (type.startsWith('image/')) { if (!forms['image/png']) all['image/png'] = await png(blob); }
    else if (ClipboardItem.supports?.(`web ${type}`)) all[`web ${type}`] = new Blob([blob], {type: `web ${type}`});
    else throw new Error(`this browser cannot copy ${type}. It can copy ${ALWAYS.join(', ')}`);
  }
  await pressed(() => navigator.clipboard.write([new ClipboardItem(all)]), show);
  return {};
}

/** Returns the types of all forms, and the bytes of those that `wants` accepts. If several things were copied, the first with a form gives it. */
async function read(wants, show) {
  const items = await pressed(() => navigator.clipboard.read(), show), found = new Map(), forms = {};
  for (const item of items) for (const type of item.types) { const name = type.replace(/^web /, ''); if (!found.has(name)) found.set(name, () => item.getType(type)); }
  let size = 0;
  for (const [name, get] of found) if (wants(name)) {
    const blob = await get();
    if ((size += blob.size) > MOST) throw new Error('the clipboard has too much for one read. The most is 44 MiB');
    forms[name] = new Uint8Array(await blob.arrayBuffer()).toBase64();
  }
  return {types: [...found.keys()], forms};
}

/** Answers a message `snarf` (home/lib/host.tl). `show` puts a button in the page. */
export async function clipboard({how, name, forms}, show) {
  try {
    if (!navigator.clipboard?.read) throw new Error('this browser gives a page no clipboard');
    if (how === 'copy') return await copy(forms, show);
    return await read(type => how === 'read' && (name === undefined || type === name), show);
  } catch (error) {
    return {error: error.name === 'NotAllowedError' ? 'the browser does not let this page use the clipboard. Its settings for this site can allow it' : error.message};
  }
}

/** Returns what an event `copy`, `cut` or `paste` moved, for the history of home/lib/snarf.tl, or null for nothing. */
export function copied({type, target, clipboardData, defaultPrevented}) {
  // The answer to a secret question is not shown in a window.
  if (target.matches?.('.secret')) return null;
  const forms = {}, all = {};
  if (type === 'paste') {
    // Windows ends its lines with two letters.
    all['text/plain'] = clipboardData.getData('text/plain').replace(/\r\n?/g, '\n'); all['text/html'] = clipboardData.getData('text/html');
  // The browser fills `clipboardData` after this event, unless the page did.
  } else if (defaultPrevented) all['text/plain'] = clipboardData.getData('text/plain');
  else if (target.selectionStart !== undefined) all['text/plain'] = target.value.slice(target.selectionStart, target.selectionEnd);
  // A text that nobody can edit has nothing to cut.
  else if (type === 'copy' || target.isContentEditable) all['text/plain'] = String(getSelection());
  let size = 0;
  for (const [name, text] of Object.entries(all)) {
    const bytes = new TextEncoder().encode(text);
    if (bytes.length && (size += bytes.length) <= MOST) forms[name] = bytes.toBase64();
  }
  return Object.keys(forms).length ? {how: type === 'paste' ? 'paste' : 'copy', forms} : null;
}
