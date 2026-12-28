// On a Mac Ctrl+A goes to where the row begins, also in a line that wraps, Ctrl+E to its end, and Cmd+A takes all.
require('./try.cjs')(async (page, url) => {
  let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.addInitScript(() => Object.defineProperty(navigator, 'platform', {get: () => 'MacIntel'}));
  await page.goto(url); await page.waitForSelector('.body h1'); await page.waitForTimeout(600);
  const tag = page.locator('.window .tag').first(), at = () => page.evaluate(() => getSelection().focusOffset), text = () => tag.textContent();
  await tag.evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type('cho hi');
  await page.keyboard.press('Control+a'); await page.keyboard.type('e'); same('after the bar', (await text()).split('| ')[1], 'echo hi');
  await page.keyboard.press('Control+a'); await page.keyboard.press('Control+a'); same('then the tag', await at(), 0);
  same('nothing is selected', await page.evaluate(() => [CSS.highlights.get('held')?.size ?? 0, getSelection().isCollapsed]), [0, true]);
  // A tag that wraps.
  await page.keyboard.press('Control+End'); await page.keyboard.type(' ' + 'word '.repeat(60)); const bar = (await text()).indexOf('| ') + 2, whole = await at();
  const top = () => page.evaluate(() => { const at = getSelection(), one = new Range(); one.setStart(at.focusNode, at.focusOffset); one.setEnd(at.focusNode, Math.min(at.focusOffset + 1, at.focusNode.length)); return Math.round([...one.getClientRects()].at(-1).top); });
  const last = await page.evaluate(() => { const at = getSelection(), one = new Range(); one.setStart(at.focusNode, at.focusOffset - 2); one.setEnd(at.focusNode, at.focusOffset - 1); return Math.round(one.getBoundingClientRect().top); });
  await page.keyboard.press('Control+a'); const row = await at(); same('the row of a tag', [row > bar, row < whole, await top()], [true, true, last]);
  await page.keyboard.press('Control+e'); same('and its end', await at() > row, true); await page.keyboard.press('Control+a'); same('back', await at(), row);
  await page.keyboard.press('Control+a'); same('again: the bar', await at(), bar); await page.keyboard.press('Control+a'); same('again: the tag', await at(), 0);
  // A text that wraps.
  await page.locator('.page .tag').first().evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type('+Plan'); await page.keyboard.press('Enter'); const plan = page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+Plan /})}).locator('textarea'); await plan.waitFor(); await plan.click();
  await page.keyboard.type('one\n' + 'word '.repeat(80)); const place = () => plan.evaluate(it => it.selectionStart), length = await place();
  await page.keyboard.press('Control+a'); const begin = await place(); same('the row of a text', begin > 4 && begin < length, true); await page.keyboard.press('Control+a'); same('stays there', await place(), begin);
  await page.keyboard.press('Control+e'); same('its end', await place() >= length - 1, true);
  await page.locator('.body p').first().click(); await page.keyboard.press('Meta+a'); await page.waitForTimeout(300); same('Cmd+A takes all', await page.evaluate(() => CSS.highlights.get('held').size), 1);
  process.exitCode = bad ? 1 : 0;
});
