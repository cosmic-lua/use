// Short notes on a word that is there several times, and the command under the mouse.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms), held = () => page.evaluate(() => { const [range] = CSS.highlights.get('held') ?? []; return range ? `${range} in "${range.startContainer.parentElement.closest('p, li, h1, h2').textContent.slice(0, 42)}"` : 'none'; });
  await page.goto(url); await page.waitForSelector('.body h1'); await page.locator('.window .tag').first().evaluate(it => { it.textContent = it.textContent.replace(' |', ' Note |'); it.dispatchEvent(new Event('input')); }); await page.waitForTimeout(200);
  // Each place of the word "window": a note on it, in the rendered page.
  const count = await page.evaluate(() => { const walk = document.createTreeWalker(document.querySelector('.body'), NodeFilter.SHOW_TEXT); window.found = []; for (let node; (node = walk.nextNode());) for (const {index} of node.data.matchAll(/\bwindow\b/g)) found.push([node, index]); return found.length; });
  const want = [];
  for (let n = 0; n < count; n++) {
    want.push(await page.evaluate(n => { const [node, at] = found[n], range = new Range(); range.setStart(node, at); range.setEnd(node, at + 6); getSelection().removeAllRanges(); getSelection().addRange(range); document.querySelector('.body').focus(); return [node.parentElement.closest('p, li').textContent, at]; }, n));
    await wait(30); await hit('Note'); await wait(150);
  }
  await wait(300);
  // Lines come above, and one more of the same word.
  await hit('Edit', 0); await wait(150); const text = await page.locator('.typed').first().inputValue(); await page.locator('.typed').first().fill('A window here.\n\n'.repeat(6) + text); await wait(150); await hit('View', 0); await wait(300);
  const links = page.locator('.body').nth(1).locator('a'); let right = 0;
  for (let n = 0; n < count; n++) {
    await links.nth(n).evaluate(it => it.click()); await wait(140);
    const got = await page.evaluate(() => { const [range] = CSS.highlights.get('held') ?? []; return range ? [range.startContainer.parentElement.closest('p, li').textContent, range.startOffset, String(range)] : []; });
    if (got[0] === want[n][0] && got[1] === want[n][1] && got[2] === 'window') right++; else console.log('WRONG', n, want[n], got);
  }
  console.log(right, 'right of', count, await tags());
  const box = await page.evaluate(() => { const {left, top, width, height} = [...CSS.highlights.get('command'), ...CSS.highlights.get('quiet')].sort((a, b) => a.compareBoundaryPoints(Range.START_TO_START, b)).find(one => one.toString() === 'Note').getBoundingClientRect(); return [left + width / 2, top + height / 2]; });
  await page.mouse.move(...box); await wait(50); console.log('hover', await page.evaluate(() => [document.querySelector('.button').hidden, document.querySelector('.button').getBoundingClientRect().toJSON()]));
  await page.mouse.move(300, 400); await wait(50); console.log('away', await page.evaluate(() => document.querySelector('.button').hidden));
});
