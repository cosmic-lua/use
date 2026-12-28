// `New NAME` begins a file that is not there yet, from any tag.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const type = async (place, words) => { await page.locator(place).evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().selectAllChildren(it); getSelection().collapseToEnd(); }, words); await page.keyboard.press('Enter'); await wait(1300); };
  const home = '.window:has(h1) .tag', has = async name => (await tags()).find(one => one.startsWith(name + ' '));
  await type(home, 'New notes.md'); same('its tag', await has('notes.md'), 'notes.md View Get Put Del | ');
  await page.keyboard.type('hello'); await wait(300); await hit('Put'); await wait(600); same('saved', /Put/.test(await has('notes.md')), false);
  await type(home, 'cat notes.md'); same('the file', await page.locator('textarea').last().inputValue(), 'hello');
  await type('.page > .line .tag', 'New deep/er/a.tl b.txt'); same('two from the page, one in a new folder', [!!await has('deep/er/a.tl'), !!await has('b.txt')], [true, true]);
  await type('.window:has(.tag:text("a.tl")) .tag', 'New beside.tl'); same('in the folder of the window', !!await has('deep/er/beside.tl'), true);
  await type(home, 'New lib/app.tl'); same('one that is there', [!!await has('lib/app.tl'), /Put/.test(await has('lib/app.tl')), await page.evaluate(() => [...document.querySelectorAll('.window')].find(one => one.querySelector('.tag').textContent.startsWith('lib/app.tl ')).querySelector('textarea').value.startsWith('---'))], [true, false, true]);
  const n = (await tags()).length; await type(home, 'New'); same('without a name', (await tags()).length, n + 1);
  await type(home, 'win write page/ctl new by-win.md'); same('by a program', !!await has('by-win.md'), true);
  await type(home, 'win plumb none.md'); await wait(500); same('what is not there says how', (await page.evaluate(() => [...document.querySelectorAll('textarea')].map(one => one.value).join())).includes('none.md: there is no such file. To create it, run the line: New none.md'), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
