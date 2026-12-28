// Talk: words that are said go where typed ones would, with a recognition that is played.
const {devices} = require('playwright');
const VOICE = `export const load = async tells => { tells(.5); await new Promise(done => setTimeout(done, ${300 * (process.env.SLOW ?? 1)})); self.need = 0; }; export const missing = async () => self.need ?? 0;
export class Recognition { static last = 3000; static levels = true; static resets() {} start() { self.ear = this; } stop() { setTimeout(() => this.onend(), 50); } abort() { this.gone = true; } }`;
require('./try.cjs')(async (page, url) => {
  let wait = ms => page.waitForTimeout(ms), bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const loud = (at, ...all) => at.evaluate(all => { for (const one of all) ear.onlevel(one); }, all), wave = (n = 0) => page.locator('.window .wave').nth(n);
  const browser = page.context().browser(), says = async (at, ...all) => { for (const one of all) { await at.evaluate(one => ear.onresult({results: one.map(transcript => [{transcript}])}), one); await at.waitForTimeout(120); } };
  const tags = at => at.evaluate(() => [...document.querySelectorAll('.window .tag')].map(it => it.textContent)), status = at => at.evaluate(() => document.querySelector('.current .status').textContent);
  await page.route('**/voice.js', route => route.fulfill({contentType: 'text/javascript', body: VOICE}));
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const word = async what => { const box = await page.evaluate(what => { const box = [...CSS.highlights.get('command'), ...CSS.highlights.get('quiet')].find(one => one.toString() === what).getBoundingClientRect(); return [box.x + 4, box.y + 6]; }, what); await page.mouse.click(...box); await wait(300); };
  const cursor = async (at = 0, put) => page.locator('.window .tag').nth(at).evaluate((it, put) => { it.focus(); if (put !== undefined) { it.textContent = it.textContent.split('|')[0] + '| ' + put; it.dispatchEvent(new Event('input')); } getSelection().collapse(it.firstChild, it.firstChild.length); }, put);
  // A line of the shell.
  await cursor(0, ''); await word('Talk'); same('it starts', await status(page), 'starting Stop Run'); same('no wave without sound', await wave().isVisible(), false);
  await loud(page, .1, .05, .2); await page.waitForFunction(() => document.querySelector('.current .status').textContent === 'Stop Run'); same('it listens', await status(page), 'Stop Run'); same('a wave', await wave().isVisible(), true);
  same('the wave has color', await wave().evaluate(it => it.getContext('2d').getImageData(0, 0, it.width, it.height).data.some(one => one > 0)), true); await says(page, ['Echo'], ['Echo hello'], ['Echo hello world.']); same('words as they come', (await tags(page))[0].split('| ')[1], 'echo hello world'); same('they are marked', await page.evaluate(() => [...CSS.highlights.get('spoken')].map(String)), ['echo hello world']);
  await word('Talk'); await wait(300); same('it ended', await status(page), 'Run'); same('no wave, no mark', [await wave().isVisible(), await page.evaluate(() => CSS.highlights.has('spoken'))], [false, false]); await page.keyboard.press('Enter'); await wait(900); same('Enter runs it', await page.locator('.window .typed').evaluateAll(all => all.some(one => one.value.trim() === 'hello world')), true); same('the status is gone', await page.evaluate(() => document.querySelector('.status + *, .window .status').textContent), '');
  // The button at the right waits for the last words, and then runs the line. So does Enter.
  for (const how of ['Run', 'Enter']) {
    await cursor(0, ''); await word('Talk'); await says(page, ['Echo']); await page.evaluate(how => { ear.stop = () => setTimeout(() => { ear.onresult({results: [[{transcript: `Echo late ${how}.`}]]}); ear.onend(); }, 200); }, how);
    const lines = () => page.locator('.window .typed').evaluateAll((all, how) => all.map(one => one.value).join('').split('late ' + how).length - 1, how), before = await lines();
    if (how === 'Run') await page.locator('.window .status a', {hasText: 'Run'}).first().click(); else await page.keyboard.press('Enter');
    await wait(1200); same(`${how} sends the last words too`, await lines() - before, 1);
  }
  // Escape stops, and the words stay.
  await cursor(0, ''); await word('Talk'); await says(page, ['Echo kept']); await page.keyboard.press('Escape'); await wait(300); same('Escape stops', [await status(page), (await tags(page))[0].split('| ')[1]], ['Run', 'echo kept']);
  // A correction by hand, and then Enter: the line runs as it is.
  await cursor(0, ''); await word('Talk'); await says(page, ['Echo hand']); await page.keyboard.type('made'); await page.keyboard.press('Enter'); await wait(900);
  const shown = part => page.locator('.window .typed').evaluateAll((all, part) => all.map(one => one.value).join('').split(part).length - 1, part);
  same('Enter after a correction', await shown('handmade'), 1);
  // Enter, and again after the last words but before the program has them: the line runs once.
  await cursor(0, ''); await word('Talk'); await says(page, ['Echo x >> twice dot txt']); await page.evaluate(() => { ear.stop = () => setTimeout(() => { ear.onresult({results: [[{transcript: 'echo x >> twice.txt'}]]}); ear.onend(); document.activeElement.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', code: 'Enter', bubbles: true, cancelable: true})); }, 50); });
  await page.keyboard.press('Enter'); await wait(900); await cursor(0, 'wc -l twice.txt'); await page.keyboard.press('Enter'); await wait(900); same('two presses of Enter run once', await shown('1 twice.txt'), 1);
  // A window that closes stops the microphone.
  await cursor(0, '+Gone'); await page.keyboard.press('Enter'); await wait(800); const gone = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+Gone/})}); await gone.locator('textarea').first().focus(); await page.keyboard.press('Alt+Space'); await wait(200); await says(page, ['lost']);
  await cursor(0, 'win write +Gone/ctl del'); await page.keyboard.press('Enter'); await gone.waitFor({state: 'detached'}); same('Del stops the microphone', [await gone.count(), await page.evaluate(() => ear.gone)], [0, true]);
  // A microphone without sound.
  await cursor(0, ''); await word('Talk'); await loud(page, 0); await page.evaluate(() => { const real = performance.now.bind(performance); performance.now = () => real() + 4000; }); await loud(page, 0); await wait(150); same('no sound', await status(page), 'no sound from the microphone Stop Run');
  await loud(page, .1); await wait(150); same('sound', await status(page), 'Stop Run'); await word('Talk'); await wait(300); await cursor(0, '');
  // A program moves the wave of any window.
  await cursor(0, 'win write home.md/ctl "level 0.2 0.9 1"'); await page.keyboard.press('Enter'); await wave().waitFor({state: 'visible'}); await wave().waitFor({state: 'hidden'}); same('the wave of a program goes away', true, true);
  // What is selected gets a note.
  await page.evaluate(() => { const it = document.querySelector('.window .body p').firstChild, range = new Range(); range.setStart(it, 0); range.setEnd(it, 9); document.querySelector('.window .body').focus(); getSelection().removeAllRanges(); getSelection().addRange(range); }); await wait(200);
  await word('Talk'); same('a note is offered', await status(page), 'starting Stop Note'); await page.evaluate(() => { ear.stop = () => setTimeout(() => { ear.onresult({results: [[{transcript: 'This is nice, see home dot md.'}]]}); ear.onend(); }, 200); }); await page.locator('.current .status a', {hasText: 'Note'}).click(); await wait(1000);
  const notes = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+Notes/})}); same('a note', (await notes.locator('.body').innerText()).includes('This page\n\nThis is nice, see home.md.'), true);
  // Cmd+Enter before the first words adds the note with its words.
  await page.evaluate(() => { const it = document.querySelector('.window .body p').firstChild, range = new Range(); range.setStart(it, 0); range.setEnd(it, 9); document.querySelector('.window .body').focus(); getSelection().removeAllRanges(); getSelection().addRange(range); }); await wait(200);
  await word('Talk'); await page.evaluate(() => { ear.stop = () => setTimeout(() => { ear.onresult({results: [[{transcript: 'Late remark.'}]]}); ear.onend(); }, 200); }); await page.keyboard.press('Control+Enter'); await wait(1200); same('Cmd+Enter waits for the words of a note', (await notes.locator('.body').innerText()).includes('Late remark.') || (await notes.locator('textarea').first().inputValue()).includes('Late remark.'), true);
  // A text of one's own: at the cursor, with a gap, as one change.
  await cursor(0, "printf 'one two' > b.txt; win plumb b.txt"); await page.keyboard.press('Enter'); await wait(1000); const b = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^b\.txt/})}), area = b.locator('textarea').first(); await area.evaluate(it => { it.focus(); it.setSelectionRange(3, 3); });
  await page.keyboard.press('Alt+Space'); await wait(200); await says(page, ['and'], ['and a half']); await page.keyboard.press('Alt+Space'); await wait(400); same('at the cursor', await area.inputValue(), 'one and a half two'); same('the cursor is behind it', await area.evaluate(it => it.selectionStart), 14);
  await page.keyboard.press('Control+z'); await wait(400); same('Undo takes back all of it', await area.inputValue(), 'one two');
  // Speech without words leaves the selection. Undo restores what the speech replaced, also if the person goes on by hand.
  await area.evaluate(it => { it.focus(); it.setSelectionRange(0, 3); }); await page.keyboard.press('Alt+Space'); await wait(200); await page.keyboard.press('Alt+Space'); await wait(400); same('no words change nothing', await area.inputValue(), 'one two');
  await area.evaluate(it => it.setSelectionRange(0, 3)); await page.keyboard.press('Alt+Space'); await wait(200); await says(page, ['Half']); await page.keyboard.type('s'); await wait(400); const typed = await area.inputValue();
  for (let n = 0; n < 2 && await area.inputValue() !== 'one two'; n++) { await page.keyboard.press('Control+z'); await wait(400); } same('Undo after speech and typing', [/^halfs two$/i.test(typed), await area.inputValue()], [true, 'one two']);
  // Who types goes on alone.
  await page.keyboard.press('Alt+Space'); await wait(200); await says(page, ['wrong']); await page.keyboard.type('X'); await wait(200); await says(page, ['wrong again']); await wait(300); same('typing ends it, and its status', await b.locator('.status').textContent(), ''); same('typing ends it', [(await area.inputValue()).includes('again'), (await area.inputValue()).includes('X')], [false, true]); await wait(400);
  // A program can start it. A fault shows.
  await cursor(0, 'win write home.md/ctl talk'); await page.keyboard.press('Enter'); await wait(1200); same('a program starts it', await page.evaluate(() => document.querySelector('.window .status').textContent), 'starting Stop Run');
  await page.evaluate(() => { ear.onerror({error: 'not-allowed'}); }); await wait(300); same('a fault', /allow the microphone/.test(await page.evaluate(() => document.querySelector('.window .status').textContent)), true);
  // What hears is to be loaded first.
  await page.evaluate(() => { self.need = 3e8; }); await cursor(0, ''); await word('Talk'); const its = page.locator('.window .status').first(); same('an offer', await its.textContent(), 'Load 300 MB for speech'); await its.locator('a').click(); await wait(150); same('it loads', await its.textContent(), 'loading 50%'); await wait(500); same('it is there', await its.textContent(), 'ready: press Talk and speak');
  // Speech at the end of a long text stays in view. Send in a text for an agent sends the last words too.
  await page.evaluate(() => { self.need = 0; }); await cursor(0, '+Plan'); await page.keyboard.press('Enter'); await wait(1000);
  const plan = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+Plan/})}), text = plan.locator('textarea').first(); await text.focus(); await text.evaluate(it => { it.value = 'line\n'.repeat(100); it.dispatchEvent(new Event('input')); it.setSelectionRange(it.value.length, it.value.length); it.scrollTop = 0; }); await wait(300);
  await page.keyboard.press('Alt+Space'); await wait(200); same('Send is offered', await plan.locator('.status').textContent(), 'starting Stop Send'); await says(page, ['The last line']); same('the words are in view', await text.evaluate(it => it.scrollTop + it.clientHeight > it.scrollHeight - 60), true);
  await page.keyboard.press('Escape'); await wait(300);
  await text.evaluate(it => { it.focus(); it.setSelectionRange(0, 4); it.dispatchEvent(new Event('select')); }); await page.keyboard.press('Alt+Space'); await wait(200); await says(page, ['First']);
  await page.evaluate(() => { ear.stop = () => setTimeout(() => { ear.onresult({results: [[{transcript: 'First of all'}]]}); ear.onend(); }, 200); }); await page.evaluate(() => { self.posted = []; const real = Worker.prototype.postMessage; Worker.prototype.postMessage = function (data, ...all) { posted.push(data); return real.call(this, data, ...all); }; });
  await plan.locator('.status a', {hasText: 'Send'}).click(); await wait(800); same('Send takes the whole text and the last words', await page.evaluate(() => { const all = posted.map(one => JSON.stringify(one)); return [all.some(one => /First of all/.test(one)), all.some(one => /ctl.*"send"/.test(one)), all.some(one => /send \{/.test(one))]; }), [true, true, false]);
  // The phone.
  const phone = await browser.newContext({...devices['iPhone 15']}), small = await phone.newPage(); small.on('pageerror', error => { bad++; console.log('PAGE', error.message); });
  await small.addInitScript(`self.webkitSpeechRecognition = self.SpeechRecognition = class { start() { self.ear = this; self.asked = navigator.userActivation.isActive; } stop() {} abort() {} }`);
  await small.goto(url); await small.waitForSelector('.body h1'); await wait(600);
  const tap = async what => { const box = await small.evaluate(what => { const box = [...CSS.highlights.get('command'), ...CSS.highlights.get('quiet')].find(one => one.toString() === what).getBoundingClientRect(); return [box.x + 4, box.y + 6]; }, what); await small.touchscreen.tap(...box); await wait(300); };
  await tap('Talk'); await small.evaluate(() => ear.onaudiostart()); await wait(150); same('the phone has a word for the wave', await status(small), 'listening Stop Run'); await says(small, ['Echo from my phone']); same('no keyboard', await small.evaluate(() => document.activeElement.className !== 'tag'), true); await tap('Talk'); await wait(1800); same('the end comes by itself', await status(small), 'Run');
  await small.locator('.current .status a').tap(); await wait(1200); same('a press on Run runs it', await small.locator('.window .typed').evaluateAll(all => all.some(one => one.value.trim() === 'from my phone')), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
