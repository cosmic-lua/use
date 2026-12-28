// The browser's find (Cmd+F) in the source of a text: it finds each match once, and the colored text and the field stay at the same place.
require('./try.cjs')(async (page, url) => {
  let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1'); await page.waitForTimeout(600);
  const home = page.locator('.window').first(); await home.locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Edit') + 1); }); await page.keyboard.press('Enter');
  await home.locator('.colored .typed').waitFor(); await page.waitForTimeout(500);
  const tops = () => home.evaluate(it => [it.querySelector('.typed').scrollTop, it.querySelector('.under').scrollTop]);
  same('the colored text is not found', await home.evaluate(it => { getSelection().removeAllRanges(); const found = window.find('To see what differs', false, false, true); return found && it.querySelector('.under').contains(getSelection().anchorNode); }), false);
  const [field, colored] = await tops(); same('at the same place', field, colored);
  await home.evaluate(it => { it.querySelector('.under').scrollTop = 1234; }); await page.waitForTimeout(200); same('the field follows', await tops(), [1234, 1234]);
  await home.evaluate(it => { it.querySelector('.typed').scrollTop = 1e6; }); await page.waitForTimeout(200); const [end, under] = await tops(); same('at the end', [end > 1234, end - under], [true, 0]);
  await home.evaluate(it => { it.querySelector('.typed').scrollTop = 300; }); await page.waitForTimeout(200); same('and the other way', await tops(), [300, 300]);
  process.exitCode = bad ? 1 : 0;
});
