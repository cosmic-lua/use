// The microphone. It gives the words that a person says, as they come, to the program of the windows, which puts them where typed words would go.
// On an iPhone Apple hears. A computer hears by its graphics chip (voice.js), and its sound goes to nobody.
import {Recognition, load, missing} from './voice.js';

const IOS = /iP(hone|ad|od)/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const Apple = self.SpeechRecognition ?? self.webkitSpeechRecognition, MOST_MS = 150_000, LAST_MS = 1500;
/** Why there are no words, by the names that a recognition has for it. */
const FAULTS = {
  'not-allowed': IOS ? 'allow the microphone and speech recognition for this page in Settings' : 'allow the microphone for this page, beside its address',
  'service-not-allowed': 'iOS does not hear for an app on the home screen: use the microphone of the keyboard, or Safari',
};

/** `tell(one, line)` gives a line of `ctl` to the window `one`. */
export class Talk {
  live = null; one = null; loads = false;
  constructor(tell) { this.tell = tell; }
  says(one, text) { this.tell(one, `talks ${text}`); }
  /** Begins to listen for the window `one`, or ends that. `place()` says where typing would go. */
  press(one, place) {
    if (this.live) return this.stop();
    // Apple must be asked in the press itself.
    if (IOS) return Apple ? this.listen(one, place, Apple) : this.says(one, 'this browser does not hear');
    missing().then(size => {
      if (size === null) this.says(one, 'this browser has no graphics chip to hear with');
      else if (size) this.says(one, `[load what hears, ${Math.ceil(size / 1e6)} MB, once](!Load_speech)`);
      else if (!this.live) this.listen(one, place, Recognition);
    }).catch(error => this.says(one, `it does not hear: ${error.message}`));
  }
  async load(one) {
    if (this.loads) return;
    this.loads = true; let last = -1;
    try { await load(part => { const now = Math.floor(part * 100); if (now !== last) this.says(one, `loading ${last = now}%`); }); this.says(one, 'ready: press Talk, and speak'); }
    catch (error) { this.says(one, `it did not load: ${error.message}. [Load again](!Load_speech)`); }
    this.loads = false;
  }
  listen(one, place, Hears) {
    const live = this.live = new Hears(); this.one = one; this.Hears = Hears; let words = '', fault = '';
    // Who types, or has sent it, goes on alone: then `live` is another one.
    const mine = () => this.live === live;
    this.ends = why => {
      if (!mine()) return;
      clearTimeout(this.most); clearTimeout(this.late); this.live = null; live.abort();
      this.tell(one, `heard ${JSON.stringify({text: words, last: true})}`); if (why) this.says(one, why);
    };
    Object.assign(live, {lang: navigator.language, interimResults: true, continuous: true,
      onresult: ({results}) => { if (!mine()) return; words = [...results].map(one => one[0].transcript.trim()).filter(Boolean).join(' '); this.tell(one, `heard ${JSON.stringify({text: words})}`); },
      onerror: ({error}) => { if (!/^(no-speech|aborted)$/.test(error)) fault = `it does not hear: ${FAULTS[error] ?? error}`; if (fault) this.ends(fault); },
      onend: () => this.ends(fault)});
    this.tell(one, `talk ${JSON.stringify(place())}`);
    this.most = setTimeout(() => this.stop(), MOST_MS);
    try { live.start(); } catch (error) { this.ends(`it does not hear: ${error.message}`); }
  }
  /** Ends it, once the last words are there. */
  stop() {
    const {live, one, Hears} = this;
    if (!live || this.stopping === live) return;
    this.stopping = live; this.says(one, 'writing'); live.stop();
    // Safari does not always tell of the end.
    this.late = setTimeout(() => { if (this.live !== live) return; Hears.resets?.(); this.ends(Hears.last ? 'the last words did not come in time' : ''); }, Hears.last ?? LAST_MS);
  }
  /** Ends it at once: what is still to come is not wanted. */
  quit() { const {live} = this; if (!live) return; clearTimeout(this.most); clearTimeout(this.late); this.live = null; live.abort(); }
}
