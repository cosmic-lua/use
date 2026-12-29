// Cmd+F searches in the window, and an image that is pasted or dropped opens in a new window.
require('./try.cjs')(async (page, url, {tags}) => {
  let bad = 0; const wait = ms => page.waitForTimeout(ms);
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const win = name => page.locator('.window', {has: page.locator(`.tag:text-matches("^${name.replace(/[+.]/g, '[$&]')} ")`)}).first();
  const line = async (name, words, ms = 1200) => { await win(name).locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.data.length); }, words); await page.keyboard.press('Enter'); await wait(ms); };
  const lit = name => page.evaluate(name => [...CSS.highlights.get(name) ?? []].map(String), name), status = name => win(name).locator('.status').textContent(), after = async name => (await win(name).locator('.tag').textContent()).split('|')[1].trim();
  await line('home.md', 'Show 9 Windows', 3000);
  await line('home.md', `mkdir -p box; printf 'One **cat** here.\\n\\nTwo Cats there.\\n\\nA cat\\nagain, a [dog](cat.md).\\n' > box/c.md; echo ok`); await line('home.md', 'box/c.md');
  await win('box/c.md').locator('.body').click({position: {x: 5, y: 5}}); await page.keyboard.press('Control+f'); await wait(200);
  same('Look is in the tag', await after('box/c.md'), 'Look'); await page.keyboard.type('cat', {delay: 40}); await wait(500);
  same('all matches', await lit('found'), ['cat', 'Cat', 'cat']); same('the number', await status('box/c.md'), '1 of 3'); same('the first is selected', await lit('held'), ['cat']);
  same('the cursor stays', await page.evaluate(() => document.activeElement.className), 'tag');
  await page.keyboard.press('Enter'); await wait(300); same('Enter', [await status('box/c.md'), await lit('held')], ['2 of 3', ['Cat']]);
  await page.keyboard.press('Control+g'); await wait(300); same('Cmd+G', await status('box/c.md'), '3 of 3'); await page.keyboard.press('Enter'); await wait(300); same('around', await status('box/c.md'), '1 of 3');
  await page.keyboard.press('Shift+Enter'); await wait(300); same('back', await status('box/c.md'), '3 of 3');
  await page.keyboard.type(' again', {delay: 40}); await wait(400); same('over a line break', [await lit('found'), await status('box/c.md')], [['cat\nagain'], '1 of 1']);
  await page.keyboard.press('Control+f'); await wait(200); same('the words are selected', await page.evaluate(() => String(getSelection())), 'cat again'); await page.keyboard.type('one cat', {delay: 30}); await wait(400); same('over a sign of Markdown', await lit('found'), ['One cat']);
  await page.keyboard.press('Control+f'); await page.keyboard.type('Cat', {delay: 30}); await wait(400); same('a capital letter counts', await lit('found'), ['Cat']);
  await page.keyboard.type('zz', {delay: 30}); await wait(400); same('no match', [await status('box/c.md'), await lit('found')], ['no match', []]);
  await page.keyboard.press('Escape'); await wait(300); same('Escape', [await after('box/c.md'), await status('box/c.md'), await page.evaluate(() => document.activeElement.className)], ['', '', 'body']);
  // In the source.
  await win('box/c.md').locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Edit') + 1); }); await page.keyboard.press('Enter'); await wait(500);
  const area = win('box/c.md').locator('textarea'); await area.evaluate(it => { it.focus(); it.setSelectionRange(20, 20); }); await page.keyboard.press('Control+f'); await page.keyboard.type('cat', {delay: 40}); await wait(400);
  same('in the source', [await lit('found'), await status('box/c.md')], [['cat', 'Cat', 'cat', 'cat'], '2 of 4']); await page.keyboard.press('Escape'); await wait(300); same('the match stays', await area.evaluate(it => [document.activeElement === it, it.value.slice(it.selectionStart, it.selectionEnd)]), [true, 'Cat']);
  await page.keyboard.press('Control+f'); await wait(300); same('begins with the selection', await after('box/c.md'), 'Look Cat'); await win('box/c.md').locator('textarea').click(); await wait(300); same('a click elsewhere ends it', [await lit('found'), await status('box/c.md')], [[], '']);
  // Images.
  const give = (type, files, text) => page.evaluate(async ([type, files, text]) => {
    const all = new DataTransfer(); if (text) all.setData('text/plain', text);
    for (const [name, size, kind] of files) { let blob; if (kind) blob = new Blob([kind === 'application/zip' ? new Uint8Array([0, 255]) : size], {type: kind}); else { const it = document.createElement('canvas'); it.width = size; it.height = 40; const on = it.getContext('2d'); on.fillStyle = 'teal'; on.fillRect(0, 0, size, 40); blob = await new Promise(done => it.toBlob(done)); } all.items.add(new File([blob], name, {type: kind ?? 'image/png'})); }
    const at = type === 'paste' ? document.activeElement : [...document.querySelectorAll('.window')].find(it => it.querySelector('.tag').textContent.startsWith('box/c.md')), event = type === 'paste' ? new ClipboardEvent('paste', {clipboardData: all, bubbles: true, cancelable: true}) : new DragEvent('drop', {dataTransfer: all, bubbles: true, cancelable: true});
    at.dispatchEvent(event); return event.defaultPrevented;
  }, [type, files, text]);
  const shown = name => win(name).locator('.body img').evaluate(async it => { await it.decode(); return [it.naturalWidth, it.clientWidth > 0, it.src.startsWith('blob:')]; });
  same('a paste is taken', await give('paste', [['image.png', 60]]), true); await wait(1200); same('the image is there', await shown('box/image.png'), [60, true, true]);
  await win('box/c.md').locator('.tag').click(); await give('paste', [['image.png', 70]]); await wait(1200); same('the next one', await shown('box/image-2.png'), [70, true, true]);
  same('text goes first', await give('paste', [['image.png', 60]], 'a\tb'), false);
  same('a drop is taken', await give('drop', [['Screenshot 2026 at 8.53\u202fPM.png', 80], ['note.txt', 'hello', 'text/plain'], ['x.bin', '\u0000\u0001', 'application/zip']]), true); await wait(2000);
  same('another file is not shown', (await win('box/+Errors').locator('textarea').inputValue()).includes('box/x.bin: the file is not text'), true);
  same('the image', await shown('box/Screenshot-2026-at-8.53-PM.png'), [80, true, true]); same('a text', await win('box/note.txt').locator('textarea').inputValue(), 'hello');
  await line('home.md', 'printf "Here:\\n\\n![a shot](box/image.png) and ![none](box/none.png)\\n" > pic.md; ls -l box; echo ok'); await line('home.md', 'pic.md'); same('in a text', await shown('pic.md'), [60, true, true]);
  // A new version of the file shows after Get.
  await line('home.md', 'cp box/image-2.png box/image.png; echo ok'); await line('box/image.png', 'Get'); same('Get', await shown('box/image.png'), [70, true, true]); same('in the other window too', await win('pic.md').locator('.body img').evaluate(it => it.naturalWidth), 70);
  await wait(400); await page.reload(); await page.waitForSelector('.body img[src]'); await wait(1500); same('after a reload', await shown('box/image.png'), [70, true, true]);
  console.log((await tags()).join('\n'));
  // A large file.
  const began = Date.now(); await win('box/c.md').locator('.tag').click(); await give('paste', [['big.txt', 'x'.repeat(100) + '\n'.repeat(3e7), 'text/plain']]); await win('box/big.txt').waitFor({timeout: 30000}).catch(() => {}); console.log('30 MB', Date.now() - began, 'ms', await win('box/big.txt').count());
  process.exitCode = bad ? 1 : 0;
});
