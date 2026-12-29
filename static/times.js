// A time in a text shows how long ago it is (lib/shown.tl). The time in full appears in a small box over the page, which moves nothing: while the mouse
// or the focus of the keys is on the time, or after a click or a tap, until the next one.

/** The space between the box and the edge of the window, and the time. */
const EDGE = 4;
const box = Object.assign(document.createElement('div'), {className: 'full', popover: 'manual', role: 'tooltip'});
/** The time that the box belongs to, and whether a click opened it. */
let at = null, stays = false;
/** The place of the letters. They belong to `::after`, so the time itself has a width but no height, on the line of the letters. */
const place = time => time.getClientRects()[0] ?? time.getBoundingClientRect();

function show(time, clicked) {
  const {left, bottom: line} = place(time), was = at;
  at = time; stays = clicked;
  if (!box.isConnected) document.body.append(box);
  box.textContent = time.dataset.long;
  const edge = (time.closest('.window') ?? document.documentElement).getBoundingClientRect(), size = parseFloat(getComputedStyle(time, '::after').fontSize);
  box.style.maxWidth = `${edge.width - 2 * EDGE}px`; box.showPopover();
  const {offsetWidth: width, offsetHeight: height} = box, above = line - size - EDGE - height;
  box.style.left = `${Math.max(edge.left + EDGE, Math.min(left, edge.right - width - EDGE))}px`;
  box.style.top = `${above < edge.top + EDGE ? line + size * .4 + EDGE : above}px`;
  // A scroll, a window that takes another place, a change of the text and the map all move the time, and then the box is at no time.
  const stands = () => { if (at !== time) return; const now = place(time); if (time.isConnected && now.left === left && now.bottom === line) requestAnimationFrame(stands); else hide(); };
  if (was !== time) requestAnimationFrame(stands);
}
/** Hides the box. */
function hide() {
  if (!at) return;
  at = null; stays = false;
  if (box.isConnected) box.hidePopover();
}

const time_of = ({target}) => target.closest?.('time[data-long]') ?? null;
// A finger has no place on the page until it taps.
document.addEventListener('pointerover', event => { const time = time_of(event); if (event.pointerType === 'mouse' && time && time !== at && !event.buttons) show(time, false); });
document.addEventListener('pointerout', event => { if (at && !stays && time_of(event) === at) hide(); });
document.addEventListener('focusin', event => {
  const time = time_of(event); if (time) show(time, false);
});
// Only the keys give a time the focus. With the mouse, a drag that starts on it would select nothing, and the keys would no longer go to the text. After a
// tap, the browser sets the focus when the finger has already left, so the time waits for the click.
let pressed = null;
const released = () => { if (pressed) pressed.tabIndex = 0; pressed = null; };
document.addEventListener('pointerdown', event => { released(); pressed = time_of(event); pressed?.removeAttribute('tabindex'); }, true);
for (const type of ['click', 'pointercancel', 'keydown']) addEventListener(type, released, true);
document.addEventListener('focusout', event => { if (at && !stays && time_of(event) === at) hide(); });
document.addEventListener('click', event => {
  if (box.contains(event.target)) return;
  const time = time_of(event), plain = !(event.metaKey || event.ctrlKey || event.altKey) && getSelection().isCollapsed;
  if (time && plain && !(stays && time === at)) show(time, true); else hide();
}, true);
addEventListener('keydown', ({key}) => { if (key === 'Escape') hide(); }, true);
