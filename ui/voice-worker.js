// Recognizes speech on the graphics chip of this computer for voice.js, outside the page's own thread. It uses Cohere Transcribe 2 Nano and ONNX
// Runtime. Neither is part of the page. Each file is loaded once from the address in voice.js, and is stored only if its checksum matches the one
// there.
import {KEEP, RATE, files} from './voice.js';
const HOP = 160, WINDOW = 400, SIZE = 512, BINS = SIZE / 2 + 1, MELS = 128;
const BEGIN = 13764, END = 3, WORDS_MOST = 512, HEADS = 4, HEAD = 128;

/** Returns the bytes of the file `one`, from the store or from the network. Calls `told(count)` with the number of new bytes from the network. */
async function bytes({url, size, sum}, cache, told) {
  const {host} = new URL(url), kept = await cache.match(url), other = () => new Error(`${host} sent an unexpected file: its checksum does not match`);
  const answer = kept ?? await fetch(url, {referrerPolicy: 'no-referrer', credentials: 'omit'}).catch(() => { throw new Error(`${host} was not reached`); });
  if (!answer.ok) throw new Error(`${host} answered ${answer.status}`);
  const all = new Uint8Array(size), reader = answer.body.getReader();
  let at = 0;
  for (let part; !(part = await reader.read()).done; at += part.value.length) {
    if (at + part.value.length > size) throw other();
    all.set(part.value, at); if (!kept) told(part.value.length);
  }
  const hash = [...new Uint8Array(await crypto.subtle.digest('SHA-256', all))].map(byte => byte.toString(16).padStart(2, '0')).join('');
  if (hash !== sum) { await cache.delete(url); throw other(); }
  // If there is no space to store the file, use it only this time.
  if (!kept) await cache.put(url, new Response(all)).catch(() => {});
  return all;
}

/** The weights of the BINS frequencies in each of the MELS bands, by Slaney's scale: `{from, weights}`. */
const bands = (() => {
  const step = 200 / 3, knee = 1000 / step, log = Math.log(6.4) / 27, mel = 8000, top = knee + Math.log(mel / 1000) / log;
  const hertz = mels => mels < knee ? mels * step : 1000 * Math.exp(log * (mels - knee));
  const edges = Array.from({length: MELS + 2}, (_, i) => hertz(top * i / (MELS + 1)));
  return Array.from({length: MELS}, (_, i) => {
    const [low, mid, high] = edges.slice(i, i + 3), all = Array.from({length: BINS}, (_, k) => Math.max(0, Math.min((k * RATE / SIZE - low) / (mid - low), (high - k * RATE / SIZE) / (high - mid))) * 2 / (high - low));
    const from = all.findIndex(one => one > 0);
    return from < 0 ? {from: 0, weights: []} : {from, weights: all.slice(from, all.findLastIndex(one => one > 0) + 1)};
  });
})();
const turns = Array.from({length: SIZE / 2}, (_, i) => [Math.cos(2 * Math.PI * i / SIZE), -Math.sin(2 * Math.PI * i / SIZE)]);
/** Computes the Fourier transform of `re` and `im` in place. */
function transform(re, im) {
  for (let i = 1, j = 0; i < SIZE; i++) {
    let bit = SIZE >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) { [re[i], re[j]] = [re[j], re[i]]; [im[i], im[j]] = [im[j], im[i]]; }
  }
  for (let half = 1; half < SIZE; half *= 2) for (let start = 0; start < SIZE; start += 2 * half) for (let k = 0; k < half; k++) {
    const [c, s] = turns[k * SIZE / half / 2], a = start + k, b = a + half, x = re[b] * c - im[b] * s, y = re[b] * s + im[b] * c;
    re[b] = re[a] - x; im[b] = im[a] - y; re[a] += x; im[a] += y;
  }
}
/** Returns the loudness of each band in each hundredth of a second of `sound`, in the form that the model was trained on. */
function heard(sound) {
  const count = Math.floor(sound.length / HOP), all = new Float32Array(count * MELS), re = new Float64Array(SIZE), im = new Float64Array(SIZE), power = new Float64Array(BINS);
  for (let f = 0; f < count; f++) {
    re.fill(0); im.fill(0);
    for (let k = 0; k < WINDOW; k++) {
      const at = f * HOP - WINDOW / 2 + k;
      if (at >= 0 && at < sound.length) re[(SIZE - WINDOW) / 2 + k] = (sound[at] - (at ? 0.97 * sound[at - 1] : 0)) * (0.5 - 0.5 * Math.cos(2 * Math.PI * k / (WINDOW - 1)));
    }
    transform(re, im);
    for (let k = 0; k < BINS; k++) power[k] = re[k] ** 2 + im[k] ** 2;
    bands.forEach(({from, weights}, band) => { all[f * MELS + band] = Math.log(weights.reduce((sum, one, k) => sum + one * power[from + k], 2 ** -24)); });
  }
  for (let band = 0; band < MELS; band++) {
    let mean = 0, spread = 0;
    for (let f = 0; f < count; f++) mean += all[f * MELS + band] / count;
    for (let f = 0; f < count; f++) spread += (all[f * MELS + band] - mean) ** 2;
    const scale = 1 / (Math.sqrt(spread / (count - 1)) + 1e-5);
    for (let f = 0; f < count; f++) all[f * MELS + band] = (all[f * MELS + band] - mean) * scale;
  }
  return {all, count};
}

/** Loads the missing files and returns `read(sound)`, which returns the words. */
async function open(told) {
  const all = await files();
  if (!all) throw new Error('this browser gives no access to a graphics chip');
  const named = Object.entries(all), cache = await caches.open(KEEP), whole = named.reduce((sum, [, {size}]) => sum + size, 0), got = {};
  for (const old of await cache.keys()) if (!named.some(([, {url}]) => url === old.url)) await cache.delete(old);
  let came = 0;
  for (const [name, one] of named) got[name] = await bytes(one, cache, count => { came += count; told(came / whole); });
  // The checksum above proves that this is the expected script.
  const script = URL.createObjectURL(new Blob([got.runtime], {type: 'text/javascript'}));
  const ort = await import(script), tokens = JSON.parse(new TextDecoder().decode(got.tokens)), special = new Set(tokens.special);
  URL.revokeObjectURL(script);
  Object.assign(ort.env.wasm, {wasmBinary: got.wasm.buffer, numThreads: 1});
  const layers = [0, 1, 2, 3], caches_of = way => layers.flatMap(i => [`${way}_k_${i}`, `${way}_v_${i}`]);
  // The results that the next run needs stay on the chip.
  const session = (name, stays) => ort.InferenceSession.create(got[name], {
    executionProviders: ['webgpu'], logSeverityLevel: 3, preferredOutputLocation: Object.fromEntries(stays.map(one => [one, 'gpu-buffer'])),
    externalData: [{path: all[name + '_data'].url.split('/').pop(), data: got[name + '_data']}],
  });
  const encoder = await session('encoder', ['cross_k', 'cross_v']);
  const decoder = await session('decoder', caches_of('present'));
  // The data is now on the chip, so free the copy here.
  for (const name in got) delete got[name];
  // The model detects the language and returns it as the first word.
  const prompt = [BEGIN, ...['<|startofcontext|>', '<|startoftranscript|>', '<|pnc|>', '<|verbatim|>'].map(name => tokens.ids[name])];
  const text = ids => {
    const bytes = ids.filter(id => !special.has(id)).flatMap(id => { const piece = tokens.vocab[id], byte = /^<0x(..)>$/.exec(piece); return byte ? [parseInt(byte[1], 16)] : [...new TextEncoder().encode(piece.replaceAll('\u2581', ' '))]; });
    return new TextDecoder().decode(new Uint8Array(bytes)).trim();
  };
  return async sound => {
    const {all, count} = heard(sound), out = [];
    const {cross_k, cross_v} = await encoder.run({features: new ort.Tensor('float32', all, [1, count, MELS])}, ['cross_k', 'cross_v']);
    let held = Object.fromEntries(caches_of('past').map(name => [name, new ort.Tensor('float32', new Float32Array(0), [1, HEADS, 0, HEAD])]));
    const frees = () => { for (const one of Object.values(held)) one.dispose(); };
    // No person speaks faster than this. A model that continues longer repeats itself.
    const most = Math.min(WORDS_MOST - prompt.length, 10 + Math.ceil(count / 100 * 15));
    try {
      for (let ids = prompt, past = 0; out.length < most;) {
        past += ids.length;
        const {logits, ...next} = await decoder.run({
          input_ids: new ort.Tensor('int64', BigInt64Array.from(ids, BigInt), [1, ids.length]), cross_k, cross_v, ...held,
          seqlens_k: new ort.Tensor('int32', Int32Array.of(past - 1), [1]), total_seq_len: new ort.Tensor('int32', Int32Array.of(past), []),
        });
        frees(); held = Object.fromEntries(Object.entries(next).map(([name, one]) => [name.replace('present', 'past'), one]));
        const best = logits.data.reduce((best, one, i, all) => one > all[best] ? i : best, 0);
        if (best === END) break;
        out.push(best); ids = [best];
      }
    } finally { frees(); cross_k.dispose(); cross_v.dispose(); }
    return text(out);
  };
}

let reads, turn = Promise.resolve();
// The chip has space for only one input at a time.
self.onmessage = ({data: {id, sound}}) => { turn = turn.then(async () => {
  try {
    reads ??= open(part => postMessage({part}));
    const read = await reads;
    postMessage({id, words: sound ? await read(sound) : ''});
  } catch (error) { postMessage({id, error: error.message}); }
}); };
