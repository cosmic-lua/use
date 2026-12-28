// Select All in a tag: first the side of the bar with the cursor, then the whole tag.
require('./try.cjs')(async (page, url) => {
  let bad = 0; const wait = ms => page.waitForTimeout(ms);
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const put = (place, text, at) => page.locator(place).first().evaluate((it, [text, at]) => { if (text !== null) { it.textContent = it.textContent.split('|')[0] + '| ' + text; it.dispatchEvent(new Event('input')); } it.focus(); const n = it.firstChild; getSelection().collapse(n, at < 0 ? n.data.length : at); }, [text, at]);
  const all = async () => { await page.keyboard.press('Control+a'); await wait(60); return page.evaluate(() => getSelection().toString()); };
  for (const place of ['.window .tag', '.column > .line .tag', '.page > .line .tag']) {
    await put(place, 'echo a | cat', -1); const text = await page.locator(place).first().textContent(), left = text.split('|')[0].trimEnd();
    same('after the bar ' + place, [await all(), await all(), await all()], ['echo a | cat', text, text]);
    await put(place, null, 2); same('before the bar', [await all(), await all()], [left, text]);
    await put(place, null, 2); await all(); await page.keyboard.press('ArrowRight'); same('from the end of the left side', await all(), left);
  }
  await put('.window .tag', '', -1); const text = await page.locator('.window .tag').first().textContent(); same('nothing after the bar', await all(), text);
  await put('.window .tag', 'one two', -1); await all(); await page.keyboard.type('new'); same('typing replaces one side', (await page.locator('.window .tag').first().textContent()).split('|')[1], ' new');
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
