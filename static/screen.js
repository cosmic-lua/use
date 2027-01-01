// Pictures of the page and of a window, for the files /dev/screen, /dev/window and `window` of each window (home/lib/pictures.tl). No browser gives a page its
// own pixels. So this copies the elements as they are now into an SVG image, which the browser draws on a canvas.

/** The text of each style sheet, by its address. Its fonts are in it, because an image loads nothing. */
const sheets = new Map();
const bytes = async url => { const got = await fetch(url); if (!got.ok) throw new Error(`${url}: ${got.status}`); return new Uint8Array(await got.arrayBuffer()); };
async function sheet(href) {
  let css = new TextDecoder().decode(await bytes(href));
  for (const [, url] of css.matchAll(/url\(([^)"']+\.woff2)\)/g)) css = css.replace(`url(${url})`, `url(data:font/woff2;base64,${(await bytes(new URL(url, href))).toBase64()})`);
  return css;
}
/** Returns all styles. A copy has no highlights (CSS.highlights), so their words are in elements with a class there, such as `lit-command`. */
async function styles() {
  const all = await Promise.all([...document.styleSheets, ...document.adoptedStyleSheets].map(its => {
    if (!its.href) return [...its.cssRules].map(({cssText}) => cssText).join('\n');
    if (!sheets.has(its.href)) { const text = sheet(its.href); sheets.set(its.href, text); text.catch(() => sheets.delete(its.href)); }
    return sheets.get(its.href);
  }));
  // An image has no mouse, and the page can have one.
  const css = all.join('\n').replace(/::highlight\(([\w-]+)\)/g, ' .lit-$1').replace(/\((any-)?(hover|pointer): ?[a-z]+\)/g, asks => matchMedia(asks).matches ? '(min-width: 0)' : '(max-width: 0)');
  // A link in an image leads nowhere, so the browser gives it no line.
  return `a[href] { text-decoration-line: underline; }
${css}
    .lit-selected { background: var(--pick); } .typed .lit-selected { color: var(--text); } .empty-field { color: var(--soft); }
    *, ::before, ::after { animation: none !important; transition: none !important; scrollbar-width: none !important; scrollbar-gutter: auto !important; }`;
}

/** Returns the highlighted and selected parts of each text node. A later part lies over an earlier one. */
function highlights() {
  const found = new Map(), add = (node, from, to, name) => { if (from < to) { if (!found.has(node)) found.set(node, []); found.get(node).push({from, to, name}); } };
  const mark = (range, name) => {
    const {startContainer: start, startOffset: from, endContainer: end, endOffset: to} = range;
    if (start === end && start.nodeType === Node.TEXT_NODE) return add(start, from, to, name);
    const walk = document.createTreeWalker(range.commonAncestorContainer, NodeFilter.SHOW_TEXT);
    for (let node; (node = walk.nextNode());) if (range.intersectsNode(node)) add(node, node === start ? from : 0, node === end ? to : node.length, name);
  };
  for (const [name, ranges] of [...CSS.highlights ?? []].sort(([, a], [, b]) => a.priority - b.priority)) for (const range of ranges) mark(range, name);
  const chosen = getSelection(); if (!chosen.isCollapsed) mark(chosen.getRangeAt(0), 'selected');
  return found;
}
/** Returns `text` as nodes, with its `parts` in elements. */
function texts(text, parts = []) {
  if (!parts.length) return [document.createTextNode(text)];
  const starts = new Map(), ends = new Map(), put = (all, at, part) => { if (!all.has(at)) all.set(at, []); all.get(at).push(part); };
  parts.forEach((part, n) => { part.n = n; put(starts, part.from, part); put(ends, part.to, part); });
  const places = [...new Set([0, ...starts.keys(), ...ends.keys(), text.length])].sort((a, b) => a - b), here = new Set();
  return places.slice(0, -1).map((from, n) => {
    for (const part of ends.get(from) ?? []) here.delete(part); for (const part of starts.get(from) ?? []) here.add(part);
    return [...here].sort((a, b) => b.n - a.n).reduce((inside, {name}) => { const it = document.createElement('span'); it.className = `lit-${name}`; it.append(inside); return it; }, document.createTextNode(text.slice(from, places[n + 1])));
  });
}

/** Returns a field for a text as an element that can be scrolled. */
function field(node) {
  const it = document.createElement('div'), {value, selectionStart: from, selectionEnd: to} = node, its = getComputedStyle(node);
  it.className = node.className; it.hidden = node.hidden;
  for (const name of ['font', 'padding', 'border', 'color', 'background', 'white-space', 'overflow-wrap', 'box-sizing', 'flex']) it.style.setProperty(name, its.getPropertyValue(name));
  Object.assign(it.style, {width: `${node.offsetWidth}px`, height: `${node.offsetHeight}px`});
  if (value) it.append(...texts(value, from < to && node === document.activeElement ? [{from, to, name: 'selected'}] : []));
  else if (node.placeholder) { const words = document.createElement('span'); words.className = 'empty-field'; words.textContent = node.placeholder; it.append(words); }
  return it;
}
/** Returns an image with its pixels in it. */
function image(node, twin) {
  if (!node.naturalWidth) return twin;
  const canvas = document.createElement('canvas'), {width, height} = node.getBoundingClientRect();
  canvas.width = Math.max(1, width); canvas.height = Math.max(1, height); canvas.getContext('2d').drawImage(node, 0, 0, canvas.width, canvas.height);
  twin.src = canvas.toDataURL(); Object.assign(twin.style, {width: `${node.offsetWidth}px`, height: `${node.offsetHeight}px`});
  return twin;
}
/** Returns a copy of `node` with what the page holds beside its elements: what is typed, chosen and scrolled. `lit` has the highlights, and `whole` says that
  the window `node` counts also if it is not in view. */
function copy(node, lit, whole = false) {
  if (node.nodeType === Node.TEXT_NODE) { const all = document.createDocumentFragment(); all.append(...texts(node.data, lit.get(node))); return all; }
  if (node.nodeType !== Node.ELEMENT_NODE || node.matches('head, script, template')) return document.createDocumentFragment();
  const area = node instanceof HTMLTextAreaElement, twin = area ? field(node) : node.cloneNode(false);
  // Nobody sees what is in these, and the copy is made faster without it.
  if (node.hidden) return twin;
  if (!whole && node.matches('.window')) { const {left, right, top, bottom} = node.getBoundingClientRect(); if (right <= 0 || left >= innerWidth || bottom <= 0 || top >= innerHeight || node.matches('.off')) return twin; }
  if (node instanceof HTMLImageElement) return image(node, twin);
  if (node instanceof HTMLInputElement) { if (/^(checkbox|radio)$/.test(node.type)) twin.toggleAttribute('checked', node.checked); else twin.setAttribute('value', node.value); return twin; }
  if (node.matches(':popover-open')) { twin.removeAttribute('popover'); twin.style.zIndex = 2147483647; }
  if (!area) for (const child of node.childNodes) twin.append(copy(child, lit));
  const {scrollLeft: left, scrollTop: top, clientWidth: wide, clientHeight: high} = node;
  // The bars are not in the picture, but the text keeps its width.
  if (wide && (node.offsetWidth > wide || node.offsetHeight > high)) {
    const its = getComputedStyle(node), px = name => parseFloat(its.getPropertyValue(name)) || 0, right = node.offsetWidth - wide - px('border-left-width') - px('border-right-width'), below = node.offsetHeight - high - px('border-top-width') - px('border-bottom-width');
    if (right > .6) twin.style.paddingRight = `${px('padding-right') + right}px`; if (below > .6) twin.style.paddingBottom = `${px('padding-bottom') + below}px`;
  }
  if (left || top || area) {
    twin.style.overflow = 'hidden';
    if ([...twin.childNodes].some(child => child.nodeType === Node.TEXT_NODE || child.matches('[class^=lit-]'))) { const all = document.createElement('div'); all.append(...twin.childNodes); twin.append(all); }
    for (const child of twin.children) child.style.translate = `${-left}px ${-top}px`;
  }
  return twin;
}
/** Returns a copy of the page that has only `window`, at its top left. A window that is not in view gets the height of its column. */
function alone(window, lit, {width, height}) {
  // The live window has that height while it is copied, so that its text has its real place. The browser draws nothing in between.
  const off = window.matches('.off'), {cssText} = window.style, places = off ? [...window.querySelectorAll('.body, .typed, .under')].map(node => [node, node.scrollTop]) : [];
  if (off) { window.classList.remove('off'); Object.assign(window.style, {position: 'absolute', flex: 'none', width: `${width}px`, height: `${height}px`, maxHeight: 'none'}); }
  let twin;
  try { twin = copy(window, lit, true); } finally {
    if (off) { window.style.cssText = cssText; window.classList.add('off'); for (const [node, top] of places) node.scrollTop = top; }
  }
  Object.assign(twin.style, {position: 'fixed', left: 0, top: 0, width: `${width}px`, height: `${height}px`, flex: 'none', maxHeight: 'none', translate: 'none'});
  for (let node = window.parentElement; node; node = node.parentElement) { const around = node.cloneNode(false); around.style.transform = 'none'; around.append(twin); twin = around; }
  twin.classList.remove('map');
  return twin;
}

/** Returns a picture as PNG in base64, of the element `window` or of the page. It has one pixel for each point of the page. */
export async function picture(window) {
  const css = await styles();
  if (window && !window.isConnected) throw new Error('this window is closed');
  const root = document.documentElement, lit = highlights();
  const size = window ? {width: window.offsetWidth, height: window.matches('.off') ? window.parentElement.clientHeight : window.offsetHeight} : {width: innerWidth, height: innerHeight};
  if (!size.width || !size.height) throw new Error('the page has no size now');
  const twin = window ? alone(window, lit, size) : copy(root, lit);
  const make = name => document.createElementNS('http://www.w3.org/2000/svg', name), svg = make('svg'), inside = make('foreignObject'), style = document.createElement('style');
  // The rules for `:root` are for the first element, and the widths in `@media` are those of the image.
  svg.setAttribute('class', twin.className); svg.style.cssText = root.style.cssText;
  const high = Math.max(innerHeight, size.height), fonts = [...document.fonts];
  for (const it of [svg, inside]) { it.setAttribute('width', innerWidth); it.setAttribute('height', high); }
  style.textContent = css; twin.prepend(style); inside.append(twin); svg.append(inside);
  // Below the picture is a letter in each font, in squares of 20 points.
  svg.setAttribute('height', high + 20);
  fonts.forEach(({family, weight}, n) => { const letter = make('text'); letter.textContent = 'M'; Object.assign(letter.style, {fontFamily: family, fontWeight: weight, fontSize: '14px', lineHeight: 1, fill: '#fff'}); letter.setAttribute('x', n * 20 + 2); letter.setAttribute('y', high + 16); svg.append(letter); });
  // XML has no place for most control characters.
  const text = new XMLSerializer().serializeToString(svg).replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\ufffe\uffff]/g, ' ');
  // Chromium gives no pixels of such an image that is a Blob.
  const drawn = new Image(); drawn.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(text)}`;
  await drawn.decode();
  // The browser reads the fonts of an image only when it draws it, and leaves the words out until then.
  const few = Object.assign(document.createElement('canvas'), {width: 20 * fonts.length, height: 20}), look = few.getContext('2d', {willReadFrequently: true});
  for (let n = 0; n < 100 && few.width; n++) {
    look.clearRect(0, 0, few.width, 20); look.drawImage(drawn, 0, -high);
    if (fonts.every((_, at) => look.getImageData(at * 20, 0, 20, 20).data.some(Boolean))) break;
    await new Promise(done => setTimeout(done, 20));
  }
  const canvas = Object.assign(document.createElement('canvas'), size), sheet = canvas.getContext('2d');
  sheet.fillStyle = getComputedStyle(root).backgroundColor; sheet.fillRect(0, 0, size.width, size.height); sheet.drawImage(drawn, 0, 0);
  const blob = await new Promise(done => canvas.toBlob(done, 'image/png')); if (!blob) throw new Error('the browser cannot make a picture of this size');
  return new Uint8Array(await blob.arrayBuffer()).toBase64();
}
