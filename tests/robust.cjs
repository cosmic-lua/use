// What a person can do at a bad time: leave during the first start, a page without height, and links with unusual names.
require('./try.cjs')(async (page, url, {hit}) => {
  const wait = ms => page.waitForTimeout(ms), same = (what, is, wanted) => console.log(JSON.stringify(is) === JSON.stringify(wanted) ? 'ok ' : 'NOT', what, JSON.stringify(is));
  const wrong = () => page.evaluate(() => /ended with status|Start with the original/.test(document.body.textContent));
  for (const ms of [1200, 1900, 2600]) {
    const context = await page.context().browser().newContext(), other = await context.newPage();
    await other.goto(url); await wait(ms); await other.reload(); await other.waitForSelector('.body h1');
    same(`left after ${ms} ms`, await other.evaluate(() => /ended with status/.test(document.body.textContent)), false); await context.close();
  }
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  await page.setViewportSize({width: 1000, height: 30}); await wait(400);
  await page.keyboard.press('Escape'); await page.evaluate(() => { const it = document.querySelector('.window .tag'); it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); });
  await page.keyboard.type("printf '# links\\n\\n[one](foo%%0Arun%%20touch%%20gone)\\n\\n[two](100%%.md)\\n' > links.md; echo percent > 100%.md; win plumb links.md"); await page.keyboard.press('Enter'); await wait(1500);
  await page.setViewportSize({width: 1000, height: 700}); await page.waitForSelector('a:text-is("one")'); same('a very low page', await wrong(), false);
  await page.click('a:text-is("one")'); await wait(1200);
  await page.click('a:text-is("two")'); await page.waitForFunction(() => [...document.querySelectorAll('.window .tag')].some(one => one.textContent.startsWith('100%.md')));
  // The new window takes the focus after its tag shows, and would end the typing below.
  await page.waitForFunction(() => document.activeElement.closest('.window')?.querySelector('.tag').textContent.startsWith('100%.md'));
  await page.evaluate(() => { const it = document.querySelector('.window .tag'); it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); });
  await page.keyboard.type('mkdir odd; echo inside > odd/50%.md; win plumb odd/'); await page.keyboard.press('Enter'); await page.click('a:text-is("50%.md")'); await page.waitForSelector('text=inside'); same('a name with % in a folder', true, true);
  same('a link runs no command', await page.evaluate(() => [...document.querySelectorAll('.tag')].some(one => one.textContent.startsWith('+touch'))), false);
});
