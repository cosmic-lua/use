// The microphone. It sends recognized words to the window program, which puts them in the place of typed words. On an iPhone, Apple recognizes the
// speech. On a computer, the graphics chip does (voice.js), and the sound does not leave the computer.
import {Recognition, load, missing} from './voice.js';

const IOS = /iP(hone|ad|od)/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const Apple = self.SpeechRecognition ?? self.webkitSpeechRecognition, MOST_MS = 150_000, LAST_MS = 1500;
/** The message for each error of a recognition. */
const FAULTS = {
  'not-allowed': IOS ? 'allow the microphone and speech recognition for this page in Settings' : 'allow the microphone for this page, with the button beside its address',
  'service-not-allowed': 'iOS has no speech recognition for an app on the home screen. Use the microphone key of the keyboard, or open this page in Safari',
};

/** `tell(one, line)` sends a line of `ctl` to the window `one`. */
export class Talk {
  live = null; one = null; loads = false;
  constructor(tell) { this.tell = tell; }
  says(one, text) { this.tell(one, `talks ${text}`); }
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
  listen(one, place, Hears) {
    const live = this.live = new Hears(); this.one = one; this.Hears = Hears; let words = '', fault = '';
    // If the person types or sends the text, they continue without speech, and `live` is then a different object.
    const mine = () => this.live === live;
    this.ends = why => {
      if (!mine()) return;
      clearTimeout(this.most); clearTimeout(this.late); this.live = null; live.abort();
      this.tell(one, `heard ${JSON.stringify({text: words, last: true})}`); if (why) this.says(one, why);
    };
    Object.assign(live, {lang: navigator.language, interimResults: true, continuous: true,
      onresult: ({results}) => { if (!mine()) return; words = [...results].map(one => one[0].transcript.trim()).filter(Boolean).join(' '); this.tell(one, `heard ${JSON.stringify({text: words})}`); },
      onerror: ({error}) => { if (!/^(no-speech|aborted)$/.test(error)) fault = `speech recognition failed: ${FAULTS[error] ?? error}`; if (fault) this.ends(fault); },
      onend: () => this.ends(fault)});
    this.tell(one, `talk ${JSON.stringify(place())}`);
    this.most = setTimeout(() => this.stop(), MOST_MS);
    try { live.start(); } catch (error) { this.ends(`speech recognition failed: ${error.message}`); }
  }
  /** Stops after the last words have arrived. */
  stop() {
    const {live, one, Hears} = this;
    if (!live || this.stopping === live) return;
    this.stopping = live; this.says(one, 'writing'); live.stop();
    // Safari does not always report the end.
    this.late = setTimeout(() => { if (this.live !== live) return; Hears.resets?.(); this.ends(Hears.last ? 'the last words did not arrive in time' : ''); }, Hears.last ?? LAST_MS);
  }
  /** Stops immediately and discards words that are still to come. */
  quit() { const {live} = this; if (!live) return; clearTimeout(this.most); clearTimeout(this.late); this.live = null; live.abort(); }
}
