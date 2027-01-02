// The handle of a window or a column and the line between two of them. A drag of them changes the layout.

import {made, small} from './elements.js';
import {column_of, columns, parts, report, room} from './layout.js';
import {write} from './machine.js';
import {view} from './view.js';

/** The drag of a handle or a line that goes on now ([`Drag`]), and the number of the call that ended the last one. */
export let dragged, settled = 0;
/**
 * A drag of a handle or a line of `part`. The page draws what the program answers (`try` in home/lib/host.tl). `act(event)` returns the act for the
 * place of the pointer. The next one waits until the page draws the last answer, and only the newest counts.
 */
class Drag {
  constructor(part, {far, act, ends}) {
    const signal = (this.over = new AbortController()).signal; Object.assign(this, {part, act, ends, moved: false});
    const last = dragged; last?.stop(); last?.ends(); dragged = this;
    addEventListener('pointermove', event => { this.last = event; if (!this.moved && !far(event)) return; if (!this.moved) { this.moved = true; report(); } this.shows(act(event)); }, {signal});
    addEventListener('pointerup', () => { this.stop(); if (this.moved) settled = write(`${part.id}/ctl`, this.wants || 'try'); ends(this.moved); }, {signal});
    addEventListener('pointercancel', () => { this.stop(); if (this.moved) settled = write(`${part.id}/ctl`, 'try'); ends(); }, {signal});
  }
  shows(act) { this.wants = act; if (this.waits === undefined && act !== this.sent) { this.sent = act; this.waits = write(`${this.part.id}/ctl`, `try ${act}`); } }
  /** The program has done the call `n`, and the page has its answer. */
  did(n) { if (n === this.waits) requestAnimationFrame(() => { this.waits = undefined; if (dragged === this) this.shows(this.wants); }); }
  /** Something else has changed the layout, so the program needs the new heights, and then the act again. */
  again() {
    if (parts.get(this.part.id) !== this.part) { this.stop(); this.ends(); return; }
    if (this.moved) { report(); this.sent = undefined; this.shows(this.act(this.last)); }
  }
  stop() { this.over.abort(); dragged = undefined; room(); }
}
/** The program has done the call `n`. Once the last drag has ended there too, the page reports its heights again. */
export function did_drag(n) { dragged?.did(n); if (settled && n >= settled) { settled = 0; room(); } }
/** Forgets the calls to a machine that has ended. */
export function forget_drag() { settled = 0; }
/** What the handle of a window or a column does. */
export const HANDLE = 'Drag to move, click to change the size';
/** Returns the box that drags `part`. `into(event)` returns the Parts under the pointer. */
export function handle(part, into) {
  const box = document.createElement('button'), press = () => write(`${part.id}/ctl`, 'size'); box.className = 'handle'; box.ariaLabel = HANDLE;
  box.addEventListener('pointerdown', down => {
    if (down.button !== 0) return;
    down.preventDefault(); view.climb?.end?.();
    let onto, to = part.within;
    const drag = new Drag(part, {
      far: ({clientX: x, clientY: y}) => Math.hypot(x - down.clientX, y - down.clientY) >= 4,
      act(event) {
        document.documentElement.classList.add('dragging'); box.classList.add('held'); view.frame();
        // On the number of a column, the window waits for the release of the button.
        onto?.classList.remove('onto'); onto = part.kind === 'window' ? document.elementFromPoint(event.clientX, event.clientY)?.closest('.numbers > button') : undefined; onto?.classList.add('onto');
        if (onto) return '';
        to = into(event) ?? to;
        return to.across ? `drop ${Math.round(event.clientX - to.box.start)}` : `drop ${column_of(to).id} ${Math.round(event.clientY - to.box.start)}`;
      },
      ends(moved) {
        clearInterval(onward); onto?.classList.remove('onto'); document.documentElement.classList.remove('dragging'); box.classList.remove('held');
        if (moved && onto) write(`${part.id}/ctl`, `move ${columns.all[onto.dataset.n - 1]?.id ?? onto.dataset.n}`); else if (moved === false) press();
      },
    });
    // While the pointer rests at a side of the page, the next column comes from there.
    let side = 0, since = 0; const onward = setInterval(() => {
      if (!drag.moved || small.matches || !view.more) return;
      const {left, right} = columns.element.getBoundingClientRect(), by = drag.last.clientX > right - 30 ? 1 : drag.last.clientX < left + 30 ? -1 : 0;
      if (by !== side) { side = by; since = performance.now(); }
      if (!by || performance.now() - since < 600) return;
      since = performance.now(); write('page/ctl', `turn ${by}`);
    }, 50);
  });
  box.addEventListener('keydown', event => { if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); press(); } });
  return box;
}

/** Returns the line between `part` and the previous part. A drag of this line divides their space. */
export function edge(part) {
  const line = made('edge');
  line.addEventListener('pointerdown', down => {
    view.climb?.end?.();
    const {within} = part, {across, seen} = within, before = seen[seen.indexOf(part) - 1];
    if (down.button !== 0 || !before) return;
    down.preventDefault(); line.setPointerCapture(down.pointerId); line.classList.add('held');
    const {width, height} = before.element.getBoundingClientRect(), by = event => across ? event.clientX - down.clientX : event.clientY - down.clientY;
    new Drag(part, {far: event => by(event) !== 0, act: event => `divide ${Math.round((across ? width : height) + by(event))}`, ends() { line.classList.remove('held'); }});
  });
  return line;
}
