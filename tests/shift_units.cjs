// A selection by whole units with Shift, Cmd-Enter to the notes and back, and buttons in a tag.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const line = async (place, words) => { await page.locator(place).first().evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().selectAllChildren(it); getSelection().collapseToEnd(); }, words); await page.keyboard.press('Enter'); await wait(1500); };
  await line('.window .tag', `printf 'One a. Two b. Three c. Four d.\\n\\nFive e. Six f.\\n' > s.md; printf 'let a = 1\\nlet b = 2\\nlet c = 3\\nlet d = 4\\n' > s.lua; echo ok`); await line('.window .tag', 's.md');
  const where = words => page.evaluate(words => { for (const body of document.querySelectorAll('.window .body:not([hidden])')) { const walk = document.createTreeWalker(body, NodeFilter.SHOW_TEXT); for (let n; (n = walk.nextNode());) { const at = n.data.indexOf(words); if (at >= 0 && body.textContent.startsWith('One')) { const r = new Range(); r.setStart(n, at); r.setEnd(n, at + words.length); const b = r.getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; } } } }, words);
  const picked = () => page.evaluate(() => getSelection().toString()), click = async (words, options) => { await page.mouse.click(...await where(words), options); await wait(450); };
  const shift = async words => { await page.keyboard.down('Shift'); await click(words); await page.keyboard.up('Shift'); };
  await click('Two', {clickCount: 3}); same('a sentence', (await picked()).trim(), 'Two b.'); same('the cursor stays', await page.evaluate(() => document.activeElement.className), 'body');
  await shift('Four'); same('to a later one', (await picked()).trim(), 'Two b. Three c. Four d.');
  await shift('Three'); same('less again', (await picked()).trim(), 'Two b. Three c.');
  await shift('One'); same('before it', (await picked()).trim(), 'One a. Two b.');
  await shift('Six'); same('in the next paragraph', (await picked()).replace(/\s+/g, ' ').trim(), 'Two b. Three c. Four d. Five e. Six f.');
  await click('Two', {clickCount: 2}); await shift('Three'); same('words', (await picked()).trim(), 'Two b. Three');
  await click('Two', {clickCount: 3}); await page.keyboard.press('Control+Enter'); await wait(800);
  const at = () => page.evaluate(() => { const it = document.activeElement; return [it.className, it.closest('.window')?.querySelector('.tag').textContent.split(' ')[0], it.value ?? '', it.selectionStart === it.value?.length, it.closest('.window')?.querySelector('.status').textContent]; });
  let now = await at(); same('in the notes', [now[0], now[1], now[3], now[4]], ['typed', '+Notes', true, 'Cmd+Enter: back']); same('the quote', /> Two b\.\n\n$/.test(now[2]), true);
  await page.keyboard.type('why b?'); await wait(300); await page.keyboard.press('Control+Enter'); await wait(800);
  now = await at(); same('back', now.slice(0, 2), ['body', 's.md']); same('nothing chosen there', await page.evaluate(() => [...document.querySelectorAll('.window')].find(one => one.querySelector('.tag').textContent.startsWith('+Notes')).querySelector('.status').textContent), '');
  await line('.window .tag', 'win cat +Notes/body'); same('the note', /> Two b\.\n\nwhy b\?/.test(await page.locator('textarea').evaluateAll(all => all.map(one => one.value).join('@'))), true);
  // In a text that is edited.
  await line('.window .tag', 's.lua'); const box = await page.evaluate(() => { const one = [...document.querySelectorAll('.window')].find(one => one.querySelector('.tag').textContent.startsWith('s.lua')).querySelector('textarea'), r = one.getBoundingClientRect(), s = getComputedStyle(one); return [r.x + parseFloat(s.paddingLeft) + 20, r.y + parseFloat(s.paddingTop), parseFloat(s.lineHeight)]; });
  const row = n => [box[0], box[1] + box[2] * (n + .5)], chosen = () => page.evaluate(() => { const it = document.activeElement; return it.value?.slice(it.selectionStart, it.selectionEnd); });
  await page.mouse.click(...row(1), {clickCount: 3}); await wait(400); same('a line', (await chosen())?.trim(), 'let b = 2');
  await page.keyboard.down('Shift'); await page.mouse.click(...row(3)); await page.keyboard.up('Shift'); await wait(500); same('up to a line', (await chosen())?.trim(), 'let b = 2\nlet c = 3\nlet d = 4');
  await page.keyboard.press('Control+Enter'); await wait(800); now = await at(); same('its quote', [now[1], /> let b = 2\n> let c = 3\n> let d = 4\n\n$/.test(now[2])], ['+Notes', true]);
  // Leaving in another way ends that too: then Cmd-Enter sends.
  await page.mouse.click(...await where('One')); await wait(500); await page.keyboard.press('Control+Enter'); await wait(700); now = await at(); same('with nothing selected it goes to the notes', [now[1], now[4]], ['+Notes', '']);
  // Buttons at the right of a tag.
  const high = () => page.evaluate(() => document.querySelector('.page > .line').getBoundingClientRect().height); const was = await high(); await line('.window .tag', `win write page/status '[Enter](!Enter)'`); same('a button does not make the tag higher', await high(), was); same('it is there', await page.locator('.page > .line .status a').count(), 1);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
