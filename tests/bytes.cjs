// Places after letters of several bytes.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const type = async words => { await page.locator('.window .tag').first().evaluate(it => { it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); await wait(1000); };
  await type("printf 'né 😀 echo done\\n' > a.txt; win plumb a.txt"); const at = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^a\.txt/})}), area = at.locator('textarea').first();
  // Cmd-Enter runs what is selected: it must be these words, from the first letter to the last.
  await area.evaluate(it => { it.focus(); const from = it.value.indexOf('echo'); it.setSelectionRange(from, from + 9); }); await wait(200); await page.keyboard.press('Alt+Enter'); await wait(1200);
  const all = await page.locator('.window .typed').evaluateAll(all => all.map(one => one.value)); same('what is selected runs', all.some(one => one.trim() === 'done'), true);
  await area.evaluate(it => { it.focus(); it.setSelectionRange(0, 2); }); await wait(200); await at.locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type('nice'); await page.keyboard.press('Enter'); await wait(1200);
  const note = await page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+Notes/})}).first().evaluate(it => it.querySelector('.body').innerText); console.log(JSON.stringify(note)); same('a note has the whole letter', note.includes('\nné\n') && !note.includes('\ufffd'), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
