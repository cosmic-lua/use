// Helpers for the elements of the page, and what the page knows of the device and the pointer.

/** Returns an element with a class and its children. */
export const made = (name, ...inside) => { const it = document.createElement('div'); it.className = name; it.append(...inside); return it; };
/** Returns the sign of work, the icon in motion (style.css). It is visible only where the style shows it. */
export const orbit = () => { const it = made('orbit', document.createElement('b')); it.ariaHidden = 'true'; return it; };
/** Returns whether the mouse is on a word with the rectangle `box`. */
export const over = (box, {clientX: x, clientY: y}) => x >= box.left - 2 && x <= box.right + 2 && y >= box.top - 2 && y <= box.bottom + 2;
/** Returns the place of the text at a point, also in a browser without `caretPositionFromPoint`. */
export const caret = (x, y) => { if (document.caretPositionFromPoint) return document.caretPositionFromPoint(x, y); const at = document.caretRangeFromPoint?.(x, y); return at ? {offsetNode: at.startContainer, offset: at.startOffset} : undefined; };
/** Matches if one window fills the page, as on a phone. style.css uses the same width. */
export const small = matchMedia('(max-width: 600px)');
/** Whether the last press was by a finger. */
export let finger = false;
/** Whether it was by a mouse, and not by a finger or a pen. */
export let mouse = true;
addEventListener('pointerdown', event => { finger = event.pointerType === 'touch'; mouse = event.pointerType === 'mouse'; }, true);
/** Whether the person wants less motion. */
export const still = matchMedia('(prefers-reduced-motion: reduce)');
/** On a Mac, Ctrl has the keys of readline in every text, such as Ctrl+E and Ctrl+K. So Ctrl does not mean Cmd there. */
export const mac = /^(Mac|iP)/.test(navigator.platform);
/** Returns the box of the letter `at` in the text `node`. */
export function spot(node, at) { const range = new Range(); range.setStart(node, at); range.setEnd(node, Math.min(at + 1, node.length)); return range.getBoundingClientRect(); }
/** The time of a short move, in milliseconds. */
const QUICK = 140;
/** Calls `move` in each frame with the part of the way that is done, fast at first and then slower, and `end` at the end. If `goes()` is false, it stops without an end. */
export function glide(goes, move, end) {
  const began = performance.now(), step = now => {
    if (!goes()) return;
    const part = Math.min(1, Math.max(0, now - began) / QUICK);
    if (part === 1) end(); else { move(1 - (1 - part) ** 3); requestAnimationFrame(step); }
  };
  requestAnimationFrame(step);
}
/** Whether the page shows the map, or moves to it or from it. */
export const mapped = () => document.documentElement.classList.contains('map');
