// `|`, `<` and `>`, `Edit` with a command, and a search by a click.
require('./try.cjs')(async (page, url, {tags}) => {
  let bad = 0; const wait = ms => page.waitForTimeout(ms);
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const win = name => page.locator('.window', {has: page.locator(`.tag:text-matches("^${name.replace(/[+.]/g, '[$&]')} ")`)}).first();
  const line = async (name, words, ms = 1200) => { await win(name).locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.data.length); }, words); await page.keyboard.press('Enter'); await wait(ms); };
  const text = name => win(name).locator('textarea').inputValue(), all = () => page.locator('textarea').evaluateAll(all => all.map(one => one.value).join('\n@\n'));
  const select = async (name, words) => { await win(name).locator('textarea').evaluate((it, words) => { it.focus(); const at = it.value.indexOf(words); it.setSelectionRange(at, at + words.length); document.dispatchEvent(new Event('selectionchange')); }, words); await wait(150); };
  const chosen = name => win(name).locator('textarea').evaluate(it => it.value.slice(it.selectionStart, it.selectionEnd));
  await line('home.md', `printf 'pear\\napple\\nfig two\\napple pie\\n' > l.txt; echo ok`); await line('home.md', 'l.txt');
  await line('l.txt', '|sort'); same('sorts all', await text('l.txt'), 'apple\napple pie\nfig two\npear\n');
  same('Put and Undo are there', /Undo.* Put/.test(await win('l.txt').locator('.tag').textContent()), true);
  await page.keyboard.press('Control+z'); await wait(300); if ((await text('l.txt')).startsWith('apple')) await line('l.txt', 'Undo', 400); same('Undo', await text('l.txt'), 'pear\napple\nfig two\napple pie\n');
  await select('l.txt', 'two'); await line('l.txt', '|tr a-z A-Z'); same('a part of a line', await text('l.txt'), 'pear\napple\nfig TWO\napple pie\n'); same('the result is selected', await chosen('l.txt'), 'TWO');
  await line('l.txt', '<echo 2'); same('< replaces the selection', await text('l.txt'), 'pear\napple\nfig 2\napple pie\n');
  await select('l.txt', 'apple\n'); await line('l.txt', '>wc -l', 1800); same('> shows the output', (await win('+wc').locator('textarea').inputValue()).trim(), '1'); same('> leaves the text', await text('l.txt'), 'pear\napple\nfig 2\napple pie\n');
  await line('l.txt', '|false'); same('a failure leaves the text', await text('l.txt'), 'pear\napple\nfig 2\napple pie\n'); same('and says so', (await all()).includes('|false: exit 1'), true);
  await win('l.txt').locator('textarea').evaluate(it => { it.focus(); it.setSelectionRange(0, 0); }); await wait(150);
  await line('l.txt', 'Edit s/apple/kiwi/g'); same('Edit', await text('l.txt'), 'pear\nkiwi\nfig 2\nkiwi pie\n');
  await line('l.txt', 'Edit 2d'); same('Edit a line', await text('l.txt'), 'pear\nfig 2\nkiwi pie\n');
  await line('l.txt', 'Edit x/^./ s/./[&]/'); same('Edit each', await text('l.txt'), '[p]ear\n[f]ig 2\n[k]iwi pie\n');
  await line('l.txt', 'Edit /ig/'); same('an address selects', await chosen('l.txt'), 'ig');
  await line('l.txt', 'Edit nonsense'); same('a fault', (await all()).includes('Edit: there is no command `nonsense`'), true);
  // By a program.
  await line('home.md', `win write l.txt/ctl 'edit ,s/[][]//g'; echo done`); same('a program edits', await text('l.txt'), 'pear\nfig 2\nkiwi pie\n');
  await select('l.txt', 'fig'); await line('home.md', `win write l.txt/ctl 'edit s/^/- /g'; echo done`); same('a program does not use the selection', (await text('l.txt')).startsWith('- pear\n- fig 2\n- kiwi pie\n'), true);
  // In a rendered text: a selection, then a typed command, and a note that begins with Edit.
  await line('home.md', `printf 'One cat here.\\n\\nTwo cats there.\\n\\nA cat again.\\n' > c.md; echo ok`); await line('home.md', 'c.md');
  const spot = (words, n = 0) => page.evaluate(([words, n]) => { for (const body of document.querySelectorAll('.window .body:not([hidden])')) { if (!body.textContent.startsWith('One')) continue; const walk = document.createTreeWalker(body, NodeFilter.SHOW_TEXT); for (let t; (t = walk.nextNode());) { const at = t.data.indexOf(words); if (at >= 0 && n-- === 0) { const r = new Range(); r.setStart(t, at); r.setEnd(t, at + words.length); const b = r.getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; } } } }, [words, n]);
  await page.mouse.click(...await spot('here'), {clickCount: 2}); await wait(300); await page.keyboard.type('|tr a-z A-Z'); await wait(100); await page.keyboard.press('Enter'); await wait(1200);
  same('typed after a selection', (await win('c.md').locator('.body').innerText()).split('\n')[0], 'One cat HERE.'); same('no note', (await tags()).some(one => one.includes('+Notes')), false);
  await page.mouse.click(...await spot('there'), {clickCount: 2}); await wait(300); await page.keyboard.type('Edit the second'); await page.keyboard.press('Enter'); await wait(800); same('a note can begin with Edit', (await tags()).some(one => one.includes('+Notes')), true);
  // Search.
  const held = () => page.evaluate(() => [...CSS.highlights.get('held') ?? []].map(range => [range.toString(), range.startContainer.data?.slice(0, 5)]));
  await page.keyboard.down('Control'); await page.mouse.click(...await spot('cat', 0)); await page.keyboard.up('Control'); await wait(900); same('the next one', await held(), [['cat', 'Two c']]);
  await page.keyboard.press('Control+g'); await wait(500); same('and the next', await held(), [['cat', 'A cat']]);
  await page.keyboard.press('Control+g'); await wait(500); same('and around', await held(), [['cat', 'One c']]);
  const again = async (n, gap) => { for (let k = 0; k < n; k++) { await page.mouse.down({clickCount: gap ? 1 : k + 2}); await page.mouse.up({clickCount: gap ? 1 : k + 2}); await wait(gap || 250); } };
  const cat = await spot('cat', 0); await page.keyboard.down('Control'); await page.mouse.click(...cat); await wait(900); const seen = [await held()]; for (const gap of [0, 700, 0]) { await again(1, gap); await wait(400); seen.push(await held()); } await page.keyboard.up('Control');
  same('clicks at one spot cycle', seen.map(([one]) => one?.[1]), ['Two c', 'A cat', 'One c', 'Two c']);
  const there = await spot('there', 0); await page.keyboard.down('Control'); await page.mouse.click(...await spot('again', 0)); await wait(900); await page.keyboard.up('Control'); same('another spot is another word', await held(), [['again', 'A cat']]);
  // In a plain text.
  await line('c.md', 'Edit s/$/ cat/', 600); await win('c.md').locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Edit') + 1); }); await page.keyboard.press('Enter'); await wait(500);
  const area = await win('c.md').locator('textarea').boundingBox(), where = () => win('c.md').locator('textarea').evaluate(it => [it.value.slice(it.selectionStart, it.selectionEnd), it.value.slice(0, it.selectionStart).split('cat').length - 1]);
  const row = await win('c.md').locator('textarea').evaluate(it => parseFloat(getComputedStyle(it).lineHeight)), pad = await win('c.md').locator('textarea').evaluate(it => [parseFloat(getComputedStyle(it).paddingLeft), parseFloat(getComputedStyle(it).paddingTop)]);
  await page.keyboard.down('Control'); await page.mouse.click(area.x + pad[0] + 45, area.y + pad[1] + row / 2); await wait(900); const plain = [await where()]; for (const gap of [0, 700, 0]) { await again(1, gap); await wait(400); plain.push(await where()); } await page.keyboard.up('Control');
  const total = (await text('c.md')).split('cat').length - 1; same('in a plain text too', plain, [1, 2, 3, 4].map(n => ['cat', n % total])); await win('c.md').locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('View') + 1); }); await page.keyboard.press('Enter'); await wait(500);
  await line('c.md', 'Look again', 500); same('Look', await held(), [['again', 'A cat']]);
  await line('c.md', 'Look zebra', 500); same('Look says so', /no match for zebra/.test(await page.evaluate(() => document.body.innerText) + await all()), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
