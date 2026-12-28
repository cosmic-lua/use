// The file `kinds.txt`: an SVG as an image, with Edit and View, and a kind of file that a view draws.
require('./try.cjs')(async (page, url, {tags}) => {
  let bad = 0; const wait = ms => page.waitForTimeout(ms);
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const win = name => page.locator('.window', {has: page.locator(`.tag:text-matches("^${name.replace(/[+.]/g, '[$&]')} ")`)}).first();
  const line = async (name, words, ms = 1000) => { await win(name).locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.data.length); }, words); await page.keyboard.press('Enter'); await wait(ms); };
  const press = async (name, word) => { await win(name).locator('.tag').evaluate((it, word) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(word) + 1); }, word); await page.keyboard.press('Enter'); await wait(500); };
  const wide = name => win(name).locator('.body img').evaluate(async it => { await it.decode(); return it.naturalWidth; }), words = async name => (await win(name).locator('.tag').textContent()).split(' |')[0];
  await line('home.md', `printf '<svg xmlns="http://www.w3.org/2000/svg" width="90" height="40"><circle cx="20" cy="20" r="15" fill="teal"/></svg>\\n' > a.svg; printf 'tests 3/4\\n' > b.meter; echo ok`); await line('home.md', 'a.svg');
  same('an SVG is an image', await wide('a.svg'), 90); same('its commands', await words('a.svg'), 'a.svg Edit Get Del');
  await press('a.svg', 'Edit'); const source = win('a.svg').locator('textarea'); same('its source', (await source.inputValue()).startsWith('<svg'), true); same('and View', await words('a.svg'), 'a.svg View Get Del');
  await source.evaluate(it => { it.value = it.value.replace('90', '120'); it.dispatchEvent(new Event('input')); }); await wait(200); await press('a.svg', 'View'); same('with changes that are not saved', await wide('a.svg'), 120); same('Put is there', await words('a.svg'), 'a.svg Edit Get Undo Put Del');
  await press('a.svg', 'Put'); await line('home.md', 'grep -c 120 a.svg'); same('Put saves the source', (await win('+grep').locator('textarea').inputValue()).trim(), '1');
  await line('home.md', `win write a.svg/ctl 'edit ,s/120/150/'; echo done`); for (let n = 0; n < 50 && await wide('a.svg') !== 150; n++) await wait(100); same('a program changes it', await wide('a.svg'), 150);
  // Another kind.
  await line('home.md', 'b.meter'); same('no kind', [await win('b.meter').locator('.plain').isVisible(), await words('b.meter')], [true, 'b.meter Get Del']);
  await line('home.md', `echo '.meter meter' >> kinds.txt; echo ok`); same('the kind applies at once', await words('b.meter'), 'b.meter View Get Del'); await press('b.meter', 'View'); same('a view draws it', await win('b.meter').locator('.body progress').evaluate(it => it.value / it.max), 0.75);
  await line('home.md', `echo '.x nothing' >> kinds.txt; echo ok`); same('a fault', (await win('+Errors').locator('textarea').inputValue()).trim(), 'kinds.txt:9: there is no view nothing. Write markdown, image or the name of a file in views/');
  await wait(400); await page.reload(); await page.waitForSelector('.body img[src]'); await wait(1500); same('after a reload', [await wide('a.svg'), await win('b.meter').locator('.body progress').count()], [150, 1]);
  process.exitCode = bad ? 1 : 0;
});
