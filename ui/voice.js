// Recognizes speech on this computer while the person speaks, so that no company receives the sound. voice-worker.js does it on the graphics chip.
// The model is not part of the page: the page loads it after the person agrees, and the browser stores it.
export const KEEP = 'voice';
const RUNTIME = 'https://cdn.jsdelivr.net/npm/onnxruntime-web@1.31.1/dist/', MODEL = 'https://huggingface.co/rjwittams/cohere-transcribe-2-nano-onnx-q4/resolve/9cc0018099d977756fb517f2f03c118a7661b661/',
  TOKENS = 'https://raw.githubusercontent.com/rjwittams/earshot/1bbe47eaa50618d6bcc0599a164a4c35a00ba17f/app/assets/tokenizer.json';
const file = (url, size, sum) => ({url, size, sum});
const FILES = {
  runtime: file(RUNTIME + 'ort.webgpu.bundle.min.mjs', 122_491, 'c90275ffcd0e74e8929f527840ce9339399bfd45f11a74887e4b81a893907b70'),
  wasm: file(RUNTIME + 'ort-wasm-simd-threaded.asyncify.wasm', 28_747_738, 'ca319e9539cd0f1e291cf56074760121eaf39650f5dbf84b6e52c07f4b2944ec'),
  tokens: file(TOKENS, 174_739, '7f70ce599e9f1d768ad1bc2fade074711718893584993d1e947ac4417694d3e9'),
  decoder: file(MODEL + 'decoder.onnx', 36_711, 'f08f34ae80458cd74e5a5eae16947b8eeb0f3a569c5df50ce80955e72d35748e'),
  decoder_data: file(MODEL + 'decoder.onnx.data', 54_906_880, '2de24f541f534126dbda64d8d4eb2aa6dac2bcd8f210143736a7383e36d5405e'),
};
/** The encoder that prepares sound for the decoder: with 16-bit numbers, or with 32-bit numbers for a chip that does not support 16 bits. */
const ENCODERS = {
  half: {encoder: file(MODEL + 'encoder-fp16.onnx', 728_663, '6cedf12c12bf5105f14f8ce2c8147cb3b3ea50bd3279c280c15daea279fe8a70'), encoder_data: file(MODEL + 'encoder-fp16.onnx.data', 213_176_832, 'cf98a431871280f6ebd481d92f6f43577186950a5318e548567c0dea9f36152b')},
  full: {encoder: file(MODEL + 'encoder.onnx', 863_923, '54c4b2730e5ab9d4aa07fe8fe5f2c12d6119be672cfe2fab8a3dab5e4caff162'), encoder_data: file(MODEL + 'encoder.onnx.data', 237_529_088, 'e16816f27c11cfb0eb1f18ea5b74cf679a46cbea73710607368637e0b7ef63ff')},
};
export const RATE = 16_000;
/**
 * In order:
 * - the amount of new sound that starts another read of the current piece
 * - the maximum share of the chip's time
 * - the length at which a piece is cut at its quietest point
 * - the sound on each side of a cut that decides its punctuation
 * - the maximum duration of speech that waits to be read
 * - the time after which an unused engine frees its memory
 */
const STEP = 0.3 * RATE, SHARE = 0.6, PIECE = 12 * RATE, AROUND = 3 * RATE, MOST = 150 * RATE, REST_MS = 300_000;

/** Returns the files for this computer by their role in voice-worker.js, or null if the browser gives no access to a graphics chip. */
export async function files() {
  const adapter = await navigator.gpu?.requestAdapter().catch(() => null);
  // A software adapter is far too slow.
  if (!adapter || adapter.info?.isFallbackAdapter) return null;
  return {...FILES, ...adapter.features.has('shader-f16') ? ENCODERS.half : ENCODERS.full};
}
/** Returns the number of bytes to load before speech works: 0 if all files are stored, and null if this computer cannot recognize speech. */
export async function missing() {
  // A model that did not fit on the disk still works until the engine stops.
  if (engine?.ready) return 0;
  const all = self.caches && self.AudioWorkletNode && navigator.mediaDevices ? await files() : null;
  if (!all) return null;
  const cache = await caches.open(KEEP), left = await Promise.all(Object.values(all).map(async ({url, size}) => await cache.match(url) ? 0 : size));
  return left.reduce((sum, size) => sum + size, 0);
}

/** The worker with the model, if one runs. `asks` contains the requests that wait for an answer. */
let engine = null, count = 0, resting;
const told = new Set();
/** Returns the words in `sound`. Without `sound`, returns '' once the model is ready. */
function read(sound) {
  clearTimeout(resting);
  if (!engine) {
    const mine = engine = {worker: new Worker(new URL('voice-worker.js', import.meta.url), {type: 'module'}), asks: new Map()};
    // A failed engine is not used again. The next press starts another one.
    mine.ends = why => { mine.worker.terminate(); if (engine === mine) engine = null; for (const {fail} of mine.asks.values()) fail(new Error(why)); mine.asks.clear(); };
    mine.worker.onerror = event => mine.ends(event.message ?? 'the speech program did not load');
    mine.worker.onmessage = ({data: {part, id, words, error}}) => {
      if (part != null) { for (const one of told) one(part); return; }
      if (error != null) return mine.ends(error);
      mine.ready = true; mine.asks.get(id)?.done(words); mine.asks.delete(id);
      clearTimeout(resting); if (!mine.asks.size) resting = setTimeout(() => mine.ends('the engine stopped after a pause'), REST_MS);
    };
  }
  const id = ++count, {worker, asks} = engine;
  return new Promise((done, fail) => { asks.set(id, {done, fail}); worker.postMessage({id, sound}); });
}
/** Loads the missing files. Calls `tells(part)` with the loaded fraction, from 0 to 1. */
export async function load(tells) { told.add(tells); try { await read(); } finally { told.delete(tells); } }

/**
 * Returns the position at which to cut `sound`: the quietest tenth of a second in its second half. The end is excluded, because it can be the middle
 * of a word.
 */
function quietest(sound) {
  const wide = RATE / 10;
  let best = Infinity, cut = sound.length >> 1;
  for (let at = cut; at + wide < sound.length - RATE; at += wide / 2) {
    let loud = 0;
    for (let i = at; i < at + wide; i++) loud += sound[i] ** 2;
    if (loud < best) { best = loud; cut = at + wide / 2; }
  }
  return cut;
}

const key = word => word.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
/**
 * Corrects the end of a piece. The model ends the text of each piece with a full stop, even if the cut is inside a sentence. `middle` is the text of
 * the sound on both sides of the cut, so it has the right punctuation there. Returns the corrected text, and the word after it as `middle` has it.
 */
export function joined(text, middle) {
  const words = text.split(' ').map(key), around = middle.split(' '), keys = around.map(key);
  /** The number of words before and at the word `n` that are the last words of `text`. */
  const same = n => { let count = 0; while (count < words.length && count <= n && words.at(-1 - count) === keys[n - count]) count++; return count; };
  const counts = keys.map((_, n) => words.at(-1) ? same(n) : 0), most = Math.max(...counts), at = counts.indexOf(most);
  // One word alone must be the only match.
  if (!most || (most === 1 && counts.filter(Boolean).length > 1) || at === around.length - 1) return {text, next: ''};
  const end = /[^\p{L}\p{N}]*$/u.exec(around[at])[0];
  return {text: text.replace(/[^\p{L}\p{N}]*$/u, '') + end, next: around[at + 1]};
}
/** Returns `text` with the capital letters of `next` in its first word, if that is the same word. */
export function begun(text, next) {
  const [first] = text.split(' ', 1);
  return next && key(first) === key(next) ? first.replace(/^\P{L}*\p{L}/u, () => /^\P{L}*\p{L}/u.exec(next)?.[0] ?? '') + text.slice(first.length) : text;
}

/** Recognizes speech on this computer, with the parts of the browser's SpeechRecognition that talk.js uses. */
export class Recognition {
  static by = 'This computer';
  static missing = missing;
  /** The maximum time for the last words. The model may first have to start. */
  static last = 60_000;
  /** Calls `onlevel(loud)` 20 times per second, with the loudness of the sound. */
  static levels = true;
  start() {
    this.sound = new Float32Array(MOST); this.size = 0;
    // The model starts during the first words. If it fails, there is no reason to wait for words.
    Promise.race([this.runs(), read().then(() => new Promise(() => {}))])
      .catch(error => { if (!this.over) this.onerror({error: error.name === 'NotAllowedError' ? 'not-allowed' : error.message}); })
      .finally(() => { const {over} = this; this.over = true; this.ends(); if (!over) this.onend(); });
  }
  // The end of the last word is still in the audio pipeline.
  stop() { setTimeout(() => this.ends(), 150); }
  abort() { this.over = true; this.ends(); }
  ends() { this.stopped = true; this.leaves(); this.wakes?.(); }
  /** Stops an engine that did not answer. The next press starts another one. */
  static resets() { engine?.ends('the engine did not answer'); }
  leaves() { for (const track of this.stream?.getTracks() ?? []) track.stop(); this.context?.close().catch(() => {}); this.stream = this.context = null; }
  async runs() {
    this.stream = await navigator.mediaDevices.getUserMedia({audio: {channelCount: 1}});
    if (this.stopped) return this.leaves();
    // The microphone was unplugged.
    for (const track of this.stream.getTracks()) track.onended = () => this.ends();
    const context = this.context = new AudioContext({sampleRate: RATE});
    try { await context.audioWorklet.addModule(new URL('voice-ear.js', import.meta.url)); } catch (error) { if (!this.stopped) throw error; }
    if (this.stopped) return;
    const ear = new AudioWorkletNode(context, 'ear', {numberOfOutputs: 0});
    ear.port.onmessage = ({data}) => { if (this.stopped) return; this.onlevel?.(Math.sqrt(data.reduce((sum, one) => sum + one * one, 0) / data.length)); const room = data.subarray(0, MOST - this.size); this.sound.set(room, this.size); this.size += room.length; if (this.size === MOST) this.ends(); this.wakes?.(); };
    context.createMediaStreamSource(this.stream).connect(ear);
    const heard = [], shows = last => { if (!this.over) this.onresult({results: [...heard, last].filter(Boolean).map(transcript => [{transcript}])}); };
    let seen = 0, next = '';
    const more = enough => new Promise(done => { const looks = () => { if (this.stopped || enough()) { this.wakes = null; done(); } }; this.wakes = looks; looks(); });
    while (!this.over) {
      await more(() => this.size - seen >= STEP);
      if (this.over) return;
      const last = this.stopped, piece = this.sound.subarray(0, seen = this.size), began = performance.now();
      if (piece.length > PIECE) {
        const cut = quietest(piece.subarray(0, PIECE)), text = begun(await words(piece.slice(0, cut)), next);
        if (text) { const its = joined(text, await words(piece.slice(cut - AROUND, cut + AROUND))); heard.push(its.text); next = its.next; }
        // The sound that came during these reads stays.
        this.sound.copyWithin(0, cut, this.size); this.size -= cut; seen = 0; continue;
      }
      const got = begun(await words(piece.slice()), next);
      // The model ends each text with a full stop, even if the person continues to speak.
      shows(last ? got : got.replace(/[.,。]+$/, ''));
      if (last) return;
      const until = performance.now() + (performance.now() - began) * (1 / SHARE - 1), timer = setTimeout(() => this.wakes?.(), until - performance.now());
      await more(() => performance.now() >= until);
      clearTimeout(timer);
    }
  }
}
/** Returns the words in `sound`, or '' if it is silent or too short for a word. */
const words = sound => sound.length < RATE / 4 || sound.every(one => Math.abs(one) < 0.002) ? '' : read(sound);
