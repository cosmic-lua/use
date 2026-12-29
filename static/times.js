// A time in a text shows how long ago it is (lib/shown.tl). The time in full appears in a small box over the page, which moves nothing: while the mouse
// or the focus of the keys is on the time, or after a click or a tap, until the next one.

/** The space between the box and the edge of the window, and the time. */
const EDGE = 4;
const box = Object.assign(document.createElement('div'), {className: 'full', id: 'full', popover: 'manual', role: 'tooltip'});
/** The time that the box belongs to, and whether a click opened it. */
let at = null, stays = false;

function show(time, clicked) {
  if (at !== time) hide();
  at = time; stays = clicked;
  if (!box.isConnected) document.body.append(box);
  box.textContent = time.dataset.long; time.setAttribute('aria-describedby', box.id);
  // The letters of the time belong to `::after`, so its own box has a width but no height, on the line of the letters.
  const edge = (time.closest('.window') ?? document.documentElement).getBoundingClientRect(), {left, bottom: line} = time.getClientRects()[0] ?? time.getBoundingClientRect(), size = parseFloat(getComputedStyle(time, '::after').fontSize);
  box.style.maxWidth = `${edge.width - 2 * EDGE}px`; box.showPopover();
  const {offsetWidth: width, offsetHeight: height} = box, above = line - size - EDGE - height;
  box.style.left = `${Math.max(edge.left + EDGE, Math.min(left, edge.right - width - EDGE))}px`;
  box.style.top = `${above < edge.top + EDGE ? line + size * .4 + EDGE : above}px`;
}
/** Hides the box. */
function hide() {
  if (!at) return;
  at.removeAttribute('aria-describedby'); at = null; stays = false;
  if (box.isConnected) box.hidePopover();
}
/** Hides the box if its time is no longer in the page. */
export const untimed = () => { if (at && !at.isConnected) hide(); };

const time_of = ({target}) => target.closest?.('time[data-long]') ?? null;
// A finger has no place on the page until it taps.
document.addEventListener('pointerover', event => { const time = time_of(event); if (event.pointerType === 'mouse' && time && time !== at && !event.buttons) show(time, false); });
document.addEventListener('pointerout', event => { if (at && !stays && time_of(event) === at) hide(); });
document.addEventListener('focusin', event => {
  const time = time_of(event); if (!time) return;
  // After a click, the keys still go to the text.
  if (time.matches(':focus-visible')) show(time, false); else time.closest('.body')?.focus({preventScroll: true});
});
document.addEventListener('focusout', event => { if (at && !stays && time_of(event) === at) hide(); });
document.addEventListener('click', event => {
  if (box.contains(event.target)) return;
  const time = time_of(event), plain = !(event.metaKey || event.ctrlKey || event.altKey) && getSelection().isCollapsed;
  if (time && plain && !(stays && time === at)) show(time, true); else hide();
}, true);
addEventListener('keydown', ({key}) => { if (key === 'Escape') hide(); }, true);
addEventListener('scroll', ({target}) => { if (at && target.contains(at)) hide(); }, {capture: true, passive: true});
addEventListener('resize', hide);
