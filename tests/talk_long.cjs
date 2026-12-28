// Long speech: voice.js cuts the sound into pieces, reads each once, and corrects the text at the cuts. The microphone and the model are played.
const WORKER = `self.onmessage = ({data: {id, sound}}) => postMessage({id, words: sound ? 'from' + Math.round(sound[0] * 1e4) + ' to' + Math.round(sound.at(-1) * 1e4) + '.' : ''});`;
require('./try.cjs')(async (page, url) => {
  let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.route('**/voice-worker.js', route => route.fulfill({contentType: 'text/javascript', headers: {'cross-origin-embedder-policy': 'require-corp'}, body: WORKER}));
  await page.goto(url); await page.waitForSelector('.body h1');
  const at = await page.evaluate(() => performance.getEntriesByType('resource').map(({name}) => name).find(name => name.endsWith('/voice.js')));
  const joins = await page.evaluate(async at => {
    const {joined, begun} = await import(at), both = (one, middle, two) => { const {text, next} = joined(one, middle); return `${text} | ${begun(two, next)}`; };
    return [
      both('and roast beef looming before us.', 'roast beef looming before us, similes drawn from eating.', 'Similes drawn from eating.'),
      both('whether his work is really.', 'his work is really Greek after all.', 'Greek after all.'),
      both('are as national as a poem', 'national as a poem. Mr. Burke', 'mr. Burke smiles.'),
      both('the end of the.', 'of the end of the day.', 'Day.'),
      both('words that are.', 'something else', 'Not there.'),
      both('one two.', 'two and two are four.', 'Three.'),
    ];
  }, at);
  same('the text at a cut', joins, ['and roast beef looming before us, | similes drawn from eating.', 'whether his work is really | Greek after all.', 'are as national as a poem. | Mr. Burke smiles.', 'the end of the | day.', 'words that are. | Not there.', 'one two. | Three.']);
  // 400 seconds of speech, more than twice the space for sound. Each sample holds the number of its second, from 101.
  const heard = await page.evaluate(async at => {
    const {Recognition} = await import(at), RATE = 16000; let ear;
    navigator.mediaDevices.getUserMedia = async () => new MediaStream();
    self.AudioContext = class { audioWorklet = {addModule: async () => {}}; createMediaStreamSource() { return {connect() {}}; } async close() {} };
    self.AudioWorkletNode = class { port = {}; constructor() { ear = this.port; } };
    const one = new Recognition(); let last, levels = 0; const ended = new Promise((done, fail) => { one.onend = done; one.onerror = ({error}) => fail(new Error(error)); });
    one.onresult = ({results}) => { last = results.map(one => one[0].transcript); }; one.onlevel = () => { levels++; }; one.start();
    while (!ear?.onmessage) await new Promise(done => setTimeout(done, 5));
    for (let second = 0; second < 400; second++) {
      for (let n = 0; n < 20; n++) ear.onmessage({data: new Float32Array(RATE / 20).fill((second + 101) / 1e4)});
      if (second % 20 === 19) await new Promise(done => setTimeout(done, 30));
    }
    const open = !one.stopped; one.stop(); await ended;
    return {open, levels, last};
  }, at);
  same('it still listens after 400 s', heard.open, true); same('levels', heard.levels, 8000);
  const spans = heard.last.map(text => /from(\d+) to(\d+)/i.exec(text).slice(1).map(Number));
  same('from the first second to the last', [spans[0][0], spans.at(-1)[1]], [101, 500]);
  same('no gap between two pieces', spans.every(([from], n) => !n || from - spans[n - 1][1] === 0 || from - spans[n - 1][1] === 1), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
