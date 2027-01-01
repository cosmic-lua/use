// A picture of a window or of the page, for an agent that must see what it made (`picture` in /mnt/acme). The browser gives a page no picture of itself
// without a question to the person, so this copies the elements with their styles into an SVG and draws that. What only the browser draws is missing: the
// selection, the cursor and the colors of code.

/** The fonts of the page with their bytes, by address. An image loads nothing. */
const fonts = new Map();
/** Returns rules as text. An image has no pointer and other answers to the questions of `@media`, so only the rules that hold here go into it. */
const rules = all => [...all].map(rule => rule instanceof CSSMediaRule ? matchMedia(rule.conditionText).matches ? rules(rule.cssRules) : '' : rule.cssText).join('\n');
async function styled() {
  const read = async path => new Uint8Array(await (await fetch(path)).arrayBuffer()).toBase64();
  const sheets = [...[...document.styleSheets].filter(({href, disabled}) => !disabled && (!href || new URL(href).origin === location.origin)), ...document.adoptedStyleSheets];
  let text = sheets.map(sheet => rules(sheet.cssRules)).join('\n');
  for (const [, url] of [...text.matchAll(/url\("([^"]+\.woff2)"\)/g)]) { if (!fonts.has(url)) fonts.set(url, await read(new URL(url, `${location.origin}/`))); text = text.replace(`url("${url}")`, `url(data:font/woff2;base64,${fonts.get(url)})`); }
  // In an SVG, the root is not the element `html`.
  return `${text.replaceAll(':root', 'html')} * { scrollbar-width: none !important; }`;
}
/** Gives `copy` what `of` has on the screen and not in its attributes: where it is scrolled to, and what is typed in it. */
async function same(of, copy) {
  const pairs = [[of, copy]];
  for (let n = 0; n < pairs.length; n++) {
    const [a, b] = pairs[n], {children} = b; [...a.children].forEach((one, k) => pairs.push([one, children[k]]));
  }
  for (const [a, b] of pairs) {
    const {scrollLeft: x, scrollTop: y} = a;
    if (a.tagName === 'IMG' && a.src) { try { b.src = await inline(a.src); } catch { b.removeAttribute('src'); } }
    if (a.tagName === 'INPUT') { b.setAttribute('value', a.value); b.toggleAttribute('checked', a.checked); }
    if (a.tagName === 'TEXTAREA') b.textContent = a.value;
    if (!x && !y) continue;
    if (a.tagName === 'TEXTAREA') { b.style.marginTop = `${-y}px`; b.style.height = `${a.scrollHeight}px`; b.style.overflow = 'hidden'; continue; }
    for (const one of b.children) one.style.translate = `${-x}px ${-y}px`;
  }
}
const inline = async src => { const blob = await (await fetch(src)).blob(); return `data:${blob.type};base64,${new Uint8Array(await blob.arrayBuffer()).toBase64()}`; };

/** Returns a PNG of `element`, or of the whole page, as base64. */
export async function shot(element) {
  const root = document.documentElement, copy = root.cloneNode(true), {clientWidth: width, clientHeight: height} = root;
  const {left, top, width: w, height: h} = element?.getBoundingClientRect() ?? {left: 0, top: 0, width, height};
  if (!w || !h) throw Error('it is not on the screen');
  await same(root, copy); for (const one of copy.querySelectorAll('script, link, meta, style')) one.remove();
  // `cssText` leaves out a `font` with variables if a part of it is set after it, as for the root.
  for (const name of ['font-family', 'font-size', 'font-weight', 'line-height']) copy.style.setProperty(name, getComputedStyle(root).getPropertyValue(name));
  const style = document.createElement('style'); style.textContent = await styled(); copy.querySelector('head').append(style);
  const xml = new XMLSerializer().serializeToString(copy), size = Math.min(devicePixelRatio, 2);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}"><foreignObject width="100%" height="100%">${xml}</foreignObject></svg>`;
  const image = new Image(); image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`; await image.decode();
  // The image is ready before its fonts are, and the browser does not say when they are. A first use starts them.
  new OffscreenCanvas(1, 1).getContext('2d').drawImage(image, 0, 0); await new Promise(done => setTimeout(done, 300));
  const canvas = new OffscreenCanvas(Math.ceil(w * size), Math.ceil(h * size)), pen = canvas.getContext('2d');
  pen.fillStyle = getComputedStyle(document.body).backgroundColor; pen.fillRect(0, 0, canvas.width, canvas.height);
  pen.scale(size, size); pen.drawImage(image, -left, -top, width, height);
  // The marked words have their color from the highlights of the browser.
  const box = element ?? root, color = getComputedStyle(root).getPropertyValue('--marked');
  pen.fillStyle = color; for (const range of CSS.highlights?.get('marked') ?? []) if (box.contains(range.startContainer)) for (const {left: x, top: y, width: wide, height: high} of range.getClientRects()) pen.fillRect(x - left, y - top, wide, high);
  return new Uint8Array(await (await canvas.convertToBlob({type: 'image/png'})).arrayBuffer()).toBase64();
}
