// Talk: words that are said go where typed ones would, with a recognition that is played.
const {devices} = require('playwright');
const VOICE = `export const load = async tells => { tells(.5); await new Promise(done => setTimeout(done, ${300 * (process.env.SLOW ?? 1)})); self.need = 0; }; export const missing = async () => self.need ?? 0;
export class Recognition { static last = 3000; static resets() {} start() { self.ear = this; } stop() { setTimeout(() => this.onend(), 50); } abort() { this.gone = true; } }`;
require('./try.cjs')(async (page, url) => {
  let wait = ms => page.waitForTimeout(ms), bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const browser = page.context().browser(), says = async (at, ...all) => { for (const one of all) { await at.evaluate(one => ear.onresult({results: one.map(transcript => [{transcript}])}), one); await at.waitForTimeout(120); } };
  const tags = at => at.evaluate(() => [...document.querySelectorAll('.window .tag')].map(it => it.textContent)), status = at => at.evaluate(() => document.querySelector('.current .status').textContent);
  await page.route('**/voice.js', route => route.fulfill({contentType: 'text/javascript', body: VOICE}));
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const word = async what => { const box = await page.evaluate(what => { const box = [...CSS.highlights.get('command'), ...CSS.highlights.get('quiet')].find(one => one.toString() === what).getBoundingClientRect(); return [box.x + 4, box.y + 6]; }, what); await page.mouse.click(...box); await wait(300); };
  const cursor = async (at = 0, put) => page.locator('.window .tag').nth(at).evaluate((it, put) => { it.focus(); if (put !== undefined) { it.textContent = it.textContent.split('|')[0] + '| ' + put; it.dispatchEvent(new Event('input')); } getSelection().collapse(it.firstChild, it.firstChild.length); }, put);
  // A line of the shell.
  await cursor(0, ''); await word('Talk'); same('it listens', await status(page), 'listening'); await says(page, ['Echo'], ['Echo hello'], ['Echo hello world.']); same('words as they come', (await tags(page))[0].split('| ')[1], 'echo hello world');
  await word('Talk'); await wait(300); same('it ended', await status(page), 'Enter'); await page.keyboard.press('Enter'); await wait(900); same('Enter runs it', await page.locator('.window .typed').evaluateAll(all => all.some(one => one.value.trim() === 'hello world')), true); same('the status is gone', await page.evaluate(() => document.querySelector('.status + *, .window .status').textContent), '');
  // What is selected gets a note.
  await page.evaluate(() => { const it = document.querySelector('.window .body p').firstChild, range = new Range(); range.setStart(it, 0); range.setEnd(it, 9); document.querySelector('.window .body').focus(); getSelection().removeAllRanges(); getSelection().addRange(range); }); await wait(200);
  await word('Talk'); await says(page, ['This is nice, see home dot md.']); await word('Talk'); await wait(300); await page.keyboard.press('Enter'); await wait(1000);
  const notes = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+Notes/})}); same('a note', (await notes.locator('.body').innerText()).includes('This page\n\nThis is nice, see home.md.'), true);
  // A text of one's own: at the cursor, with a gap, as one change.
  await cursor(0, "printf 'one two' > b.txt; win plumb b.txt"); await page.keyboard.press('Enter'); await wait(1000); const b = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^b\.txt/})}), area = b.locator('textarea').first(); await area.evaluate(it => { it.focus(); it.setSelectionRange(3, 3); });
  await page.keyboard.press('Alt+Space'); await wait(200); await says(page, ['and'], ['and a half']); await page.keyboard.press('Alt+Space'); await wait(400); same('at the cursor', await area.inputValue(), 'one and a half two'); same('the cursor is behind it', await area.evaluate(it => it.selectionStart), 14);
  await page.keyboard.press('Control+z'); await wait(400); same('Undo takes back all of it', await area.inputValue(), 'one two');
  // Who types goes on alone.
  await page.keyboard.press('Alt+Space'); await wait(200); await says(page, ['wrong']); await page.keyboard.type('X'); await wait(200); await says(page, ['wrong again']); await wait(300); same('typing ends it', [(await area.inputValue()).includes('again'), (await area.inputValue()).includes('X')], [false, true]); await wait(400);
  // A program can start it. A fault shows.
  await cursor(0, 'win write home.md/ctl talk'); await page.keyboard.press('Enter'); await wait(1200); same('a program starts it', await page.evaluate(() => document.querySelector('.window .status').textContent), 'listening');
  await page.evaluate(() => { ear.onerror({error: 'not-allowed'}); }); await wait(300); same('a fault', /allow the microphone/.test(await page.evaluate(() => document.querySelector('.window .status').textContent)), true);
  // What hears is to be loaded first.
  await page.evaluate(() => { self.need = 3e8; }); await cursor(0, ''); await word('Talk'); const its = page.locator('.window .status').first(); same('an offer', await its.textContent(), 'Load 300 MB for speech'); await its.locator('a').click(); await wait(150); same('it loads', await its.textContent(), 'loading 50%'); await wait(500); same('it is there', await its.textContent(), 'ready: press Talk and speak');
  // The phone.
  const phone = await browser.newContext({...devices['iPhone 15']}), small = await phone.newPage(); small.on('pageerror', error => { bad++; console.log('PAGE', error.message); });
  await small.addInitScript(`self.webkitSpeechRecognition = self.SpeechRecognition = class { start() { self.ear = this; self.asked = navigator.userActivation.isActive; } stop() {} abort() {} }`);
  await small.goto(url); await small.waitForSelector('.body h1'); await wait(600);
  const tap = async what => { const box = await small.evaluate(what => { const box = [...CSS.highlights.get('command'), ...CSS.highlights.get('quiet')].find(one => one.toString() === what).getBoundingClientRect(); return [box.x + 4, box.y + 6]; }, what); await small.touchscreen.tap(...box); await wait(300); };
  await tap('Talk'); await says(small, ['Echo from my phone']); same('no keyboard', await small.evaluate(() => document.activeElement.className !== 'tag'), true); await tap('Talk'); await wait(1800); same('the end comes by itself', await status(small), 'Enter');
  await small.locator('.current .status a').tap(); await wait(1200); same('a press on Enter runs it', await small.locator('.window .typed').evaluateAll(all => all.some(one => one.value.trim() === 'from my phone')), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
