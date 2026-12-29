// The microphone. It sends recognized words to the window program, which puts them in the place of typed words. On an iPhone, Apple recognizes the
// speech. On a computer, the graphics chip does (voice.js), and the sound does not leave the computer.
import {Recognition, load, missing} from './voice.js';

const IOS = /iP(hone|ad|od)/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const Apple = self.SpeechRecognition ?? self.webkitSpeechRecognition, LAST_MS = 1500;
/** If the sound never gets louder than `SILENT` in the first `SILENT_MS`, the window says that the microphone gives no sound. */
const SILENT = 0.002, SILENT_MS = 3000;
/** The message for each error of a recognition. */
const FAULTS = {
  'not-allowed': IOS ? 'allow the microphone and speech recognition for this page in Settings' : 'allow the microphone for this page, with the button beside its address',
  'service-not-allowed': 'iOS has no speech recognition for an app on the home screen. Use the microphone key of the keyboard, or open this page in Safari',
};

/** The number of levels in a dot of the wave, the pixels from one dot to the next, and the width of the smallest and of the largest dot. */
const EACH = 4, WIDE = 10, LEAST = 2, MOST = 6;
/** The sound as a row of dots above the words of a tag, which moves to the left. A dot is the loudest of `EACH` levels. The wave disappears when no more levels arrive. */
export class Wave {
  element = document.createElement('canvas'); dots = []; count = 0;
  constructor() { Object.assign(this.element, {className: 'wave', hidden: true, role: 'img', ariaLabel: 'Sound'}); }
  /** Adds levels between 0 and 1. */
  add(...levels) {
    const {element} = this;
    element.hidden = false; clearTimeout(this.rests); this.rests = setTimeout(() => this.clear(), 1000);
    const {clientWidth: wide, clientHeight: high} = element, scale = devicePixelRatio, most = Math.ceil(wide / WIDE), brush = element.getContext('2d');
    for (const level of levels) { if (this.count++ % EACH) this.dots.push(Math.max(this.dots.pop(), level)); else this.dots.push(level); }
    this.dots = this.dots.slice(-Math.max(most, 1));
    // This also erases the canvas.
    element.width = wide * scale; element.height = high * scale; brush.scale(scale, scale); brush.fillStyle = getComputedStyle(element).color;
    this.dots.forEach((level, n) => { brush.beginPath(); brush.arc(wide - (this.dots.length - n - .5) * WIDE, high / 2, (LEAST + Math.max(0, Math.min(level, 1)) * (MOST - LEAST)) / 2, 0, 2 * Math.PI); brush.fill(); });
  }
  clear() { clearTimeout(this.rests); this.dots = []; this.count = 0; this.element.hidden = true; }
}
/** Converts loudness to the height of a wave: 0 for the noise of a quiet room, and almost 1 for a loud voice. */
const height = loud => Math.max(0, 1 + Math.log10(Math.max(loud, 1e-6)) / 2.5);

/** `tell(one, line)` sends a line of `ctl` to the window `one`. */
export class Talk {
  live = null; one = null; loads = false;
  constructor(tell) { this.tell = tell; }
  says(one, text) { this.tell(one, `talks ${text}`); }
  /** Says how the speech goes: `listening`, `loud`, `silent` or `writing`. The program has the words for it. */
  hearing(one, state) { this.tell(one, `hears ${state}`); }
  /** Starts to listen for the window `one`, or stops. `place()` returns the destination of typed text. */
  press(one, place) {
    if (this.live) return this.stop();
    // Safari allows the start only during the press.
    if (IOS) return Apple ? this.listen(one, place, Apple) : this.says(one, 'this browser has no speech recognition');
    missing().then(size => {
      if (size === null) this.says(one, 'speech recognition needs a graphics chip, and this browser gives no access to one');
      else if (size) this.says(one, `[Load ${Math.ceil(size / 1e6)} MB for speech](!Load_speech)`);
      else if (!this.live) this.listen(one, place, Recognition);
    }).catch(error => this.says(one, `speech recognition failed: ${error.message}`));
  }
  async load(one) {
    if (this.loads) return;
    this.loads = true; let last = -1;
    try { await load(part => { const now = Math.floor(part * 100); if (now !== last) this.says(one, `loading ${last = now}%`); }); this.says(one, 'ready: press Talk and speak'); }
    catch (error) { this.says(one, `the speech model did not load: ${error.message}. [Load again](!Load_speech)`); }
    this.loads = false;
  }
  /** Returns whether spoken words are still to come in the window `one`, or an action that waits for them. */
  hears(one) { return this.one === one && Boolean(this.live || this.then); }
  listen(one, place, Hears) {
    const live = this.live = new Hears(); this.one = one; this.Hears = Hears; this.then = null; let words = '', fault = '', said, began = 0, loudest = 0;
    // After a stop, late results of this recognition are ignored.
    const mine = () => this.live === live, hears = state => { if (mine() && this.stopping !== live && state !== said) this.hearing(one, said = state); };
    this.ends = why => {
      if (!mine()) return;
      // Words that are not complete are not sent.
      if (why) this.then = null;
      this.leaves(); live.abort();
      this.tell(one, `heard ${JSON.stringify({text: words, last: true})}`); if (why) this.says(one, why);
    };
    Object.assign(live, {lang: navigator.language, interimResults: true, continuous: true,
      // Apple's recognition reports no levels, so the word stands in place of the wave.
      onaudiostart: () => { if (!Hears.levels) hears('listening'); },
      onlevel: loud => {
        if (!mine() || this.stopping === live) return;
        one.wave.add(height(loud)); began ||= performance.now(); loudest = Math.max(loudest, loud);
        hears(loudest < SILENT && performance.now() - began > SILENT_MS ? 'silent' : 'loud');
      },
      onresult: ({results}) => { if (!mine()) return; words = [...results].map(one => one[0].transcript.trim()).filter(Boolean).join(' '); this.tell(one, `heard ${JSON.stringify({text: words})}`); },
      onerror: ({error}) => { if (!/^(no-speech|aborted)$/.test(error)) fault = `speech recognition failed: ${FAULTS[error] ?? error}`; if (fault) this.ends(fault); },
      onend: () => this.ends(fault)});
    this.tell(one, `talk ${JSON.stringify(place())}`);
    try { live.start(); } catch (error) { this.ends(`speech recognition failed: ${error.message}`); }
  }
  /** Stops after the last words have arrived. Once these words are in the window, `then` runs, in place of an earlier one. */
  stop(then) {
    const {live, one, Hears} = this;
    if (then && this.hears(one)) this.then = then;
    if (!live || this.stopping === live) return;
    this.stopping = live; one.wave.clear(); this.hearing(one, 'writing'); live.stop();
    // Safari does not always report the end.
    this.late = setTimeout(() => { if (this.live !== live) return; Hears.resets?.(); this.ends(Hears.last ? 'the last words did not arrive in time' : ''); }, Hears.last ?? LAST_MS);
  }
  leaves() { clearTimeout(this.late); this.one.wave.clear(); this.live = null; CSS.highlights?.delete('spoken'); }
  /** The last words are in the window. */
  said() { const {then} = this; this.then = null; then?.(); }
  /** Stops immediately and discards words that are still to come. If the window is still there, `there` is true, and its program is told. */
  quit(there = true) {
    const {live, one} = this; this.then = null;
    if (live) { this.leaves(); live.abort(); }
    if (one && there) this.tell(one, 'quiet');
  }
}
