// The file `shortcuts.tl`: what came with it, a change that the page takes at once, and a file with an error, after which the last shortcuts stay.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const picked = () => page.evaluate(() => { const [one] = CSS.highlights.get('held') ?? []; return one ? one.toString().length : getSelection().toString().length; });
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  await line('home.md', `printf 'one\\necho two-$((1+1))\\n' > a.txt; win plumb a.txt`); await win('a.txt').waitFor(); await wait(500); const text = win('a.txt').locator('textarea');
  await text.click(); await page.keyboard.press('Control+End'); await page.keyboard.type('x'); await wait(1200); await page.keyboard.press('Control+z'); await wait(300); same('Undo', await text.inputValue(), 'one\necho two-$((1+1))\n'); await page.keyboard.press('Meta+Shift+Z'); await wait(300); same('Redo', await text.inputValue(), 'one\necho two-$((1+1))\nx'); await page.keyboard.press('Meta+z'); await wait(300); same('Undo with Cmd', await text.inputValue(), 'one\necho two-$((1+1))\n');
  await text.evaluate(it => it.setSelectionRange(6, 6)); await page.keyboard.press('Control+Enter'); await win('+echo').waitFor(); await wait(400); same('Run', await win('+echo').locator('textarea').inputValue(), 'two-2\n');
  await text.evaluate(it => { it.focus(); it.setSelectionRange(1, 1); }); await page.keyboard.press('Alt+ArrowUp'); await wait(300); same('More', await text.evaluate(it => [it.selectionStart, it.selectionEnd]), [0, 3]); await page.keyboard.press('Control+a'); await wait(100); same('All', await text.evaluate(it => it.selectionEnd), 22);
  await win('home.md').locator('.body p').first().click(); await page.keyboard.press('Control+a'); await wait(300); same('All in a rendered text', (await picked()) > 1000, true);
  await line('home.md', ''); await win('home.md').locator('.tag').click({position: {x: 300, y: 10}}); await page.keyboard.type('abc'); await page.keyboard.press('Control+z'); await wait(300); console.log('   undo in a tag:', await win('home.md').locator('.tag').textContent());
  // A change of the file.
  await line('+echo', `printf 'local a: T = {\\n["Cmd+S"] = "Put", ["Alt+N"] = "New",\\n["Ctrl+Shift+L"] = "echo hi-$((3+4))", F2 = "Back",\\n}\\nreturn a\\n' > shortcuts.tl`); await wait(1200);
  await line('+echo', `printf 'local a: T = { foo = "Put",\\n["a+b"] = "Put" }\\nreturn a\\n' > shortcuts.tl`); await wait(1200); same('an error', (await win('+Errors').locator('textarea').inputValue()).includes('shortcuts.tl:2:'), true);
  await text.click(); await page.keyboard.press('Control+End'); await page.keyboard.type('kept'); await wait(200); const dim = () => page.evaluate(() => [...CSS.highlights.get('dim')].some(it => it.toString() === 'Put' && it.startContainer.data.startsWith('a.txt'))); same('changed', await dim(), false); await page.keyboard.press('Control+s'); await wait(400); same('Put', await dim(), true);
  await page.keyboard.press('Control+z'); await wait(200); await page.keyboard.press('Control+Shift+L'); await wait(1200); const echo = await win('+echo').locator('textarea').evaluateAll(all => all.map(one => one.value)); console.log('  ', echo); same('a line of the shell', echo.some(one => one.includes('hi-7')), true);
  const before = await page.locator('.window').count(); await text.click(); await page.keyboard.press('Alt+n'); await wait(500); console.log('   Alt+N New:', before, await page.locator('.window').count());
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
