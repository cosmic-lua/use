// Two programs of a pipe that both need win.tl do not stop the machine (cosmic PR 7099).
require('./try.cjs')(async (page, url) => {
  await page.goto(url); await page.waitForSelector('.body h1');
  const tag = page.locator('.window .tag').first();
  await tag.evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| win cat page/tag | win cat page/tag'; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter');
  await page.waitForFunction(() => [...document.querySelectorAll('textarea')].some(one => one.value.startsWith('Back Newcol')), null, {timeout: 9000}); console.log('all ok');
});
