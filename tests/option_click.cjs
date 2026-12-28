// Option and a click select a sentence, with Cmd a paragraph; a drag and Shift extend by whole units; links are not followed.
require('./try.cjs')(async (page, url) => {
  let bad = 0; const wait = ms => page.waitForTimeout(ms);
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const win = name => page.locator('.window', {has: page.locator(`.tag:text-matches("^${name.replace(/[+.]/g, '[$&]')} ")`)}).first();
  const line = async (words, ms = 1000) => { await win('home.md').locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.data.length); }, words); await page.keyboard.press('Enter'); await wait(ms); };
  await line(`printf '# T\\n\\nOne two three. Four [five six](home.md) seven. Eight nine.\\n\\nTen eleven. Twelve.\\n' > a.md; printf 'local a = 1\\nif a == 1 then\\n  print(a)\\nend\\n' > a.tl; echo ok`); await line('a.md'); await line('a.tl');
  const spot = (word) => win('a.md').locator('.body').evaluate((it, word) => { const w = document.createTreeWalker(it, 4); for (let n; n = w.nextNode();) { const at = n.data.indexOf(word); if (at >= 0) { const r = new Range(); r.setStart(n, at); r.setEnd(n, at + word.length); const b = r.getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; } } }, word);
  const hit = async (word, ...modifiers) => { for (const m of modifiers) await page.keyboard.down(m); await page.mouse.click(...await spot(word)); for (const m of modifiers) await page.keyboard.up(m); await wait(700); return page.evaluate(() => getSelection().toString().trim()); };
  const count = await page.locator('.window').count();
  same('Option', await hit('two', 'Alt'), 'One two three.');
  same('Shift extends by sentences', await hit('Eight', 'Shift'), 'One two three. Four five six seven. Eight nine.');
  same('Option on a link', await hit('five', 'Alt'), 'Four five six seven.'); same('and no window', await page.locator('.window').count(), count);
  same('Cmd and Option', await hit('nine', 'Alt', 'Meta'), 'One two three. Four five six seven. Eight nine.');
  const [a, b] = [await spot('two'), await spot('seven')]; await page.keyboard.down('Alt'); await page.mouse.move(...a); await page.mouse.down(); await page.mouse.move(...b, {steps: 4}); await wait(500); await page.mouse.up(); await page.keyboard.up('Alt'); await wait(500);
  same('a drag', await page.evaluate(() => getSelection().toString().trim()), 'One two three. Four five six seven.');
  const field = win('a.tl').locator('textarea'), box = await field.boundingBox(), s = await field.evaluate(it => { const c = getComputedStyle(it); return [parseFloat(c.lineHeight), parseFloat(c.paddingTop), parseFloat(c.paddingLeft)]; });
  const code = async (...modifiers) => { await wait(600); for (const m of modifiers) await page.keyboard.down(m); await page.mouse.click(box.x + s[2] + 30, box.y + s[1] + s[0] * 1.5); for (const m of modifiers) await page.keyboard.up(m); await wait(700); return field.evaluate(it => it.value.slice(it.selectionStart, it.selectionEnd).trim()); };
  same('a line of code', await code('Alt'), 'if a == 1 then'); same('a statement', await code('Alt', 'Meta'), 'if a == 1 then\n  print(a)\nend');
  process.exitCode = bad ? 1 : 0;
});
