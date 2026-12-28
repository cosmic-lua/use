require('./try.cjs')(async (page, url, {hit, tags}) => {
  await page.goto(url); await page.waitForSelector('.body h1', {timeout: 20000});
  await page.click('a[href^="!win"]'); await page.waitForFunction(() => [...document.querySelectorAll('textarea')].some(one => one.value.includes('home.md')), null, {timeout: 9000});
  await page.click('a:text-is("Counter")'); await page.waitForFunction(() => [...document.querySelectorAll('.tag')].some(one => one.textContent.startsWith('apps/Counter/main.tl')));
  console.log(await tags());
  // A drag to a new column, a sort, and both kept over a reload.
  await hit('Newcol'); await page.waitForFunction(() => document.querySelectorAll('.column').length === 3);
  const box = async n => page.locator('.window .handle').nth(n).boundingBox(), from = await box(1);
  await page.mouse.move(from.x + 5, from.y + 5); await page.mouse.down(); await page.mouse.move(700, 300, {steps: 8}); await page.mouse.up(); await page.waitForTimeout(700);
  const all = () => page.evaluate(() => [...document.querySelectorAll('.column')].map(one => [one.offsetWidth, ...[...one.querySelectorAll('.window')].map(w => w.querySelector('.tag').textContent.split(' ')[0] + ':' + w.offsetHeight)].join(' ')));
  console.log(await all()); await page.reload(); await page.waitForSelector('.body h1', {timeout: 20000}); await page.waitForTimeout(300); console.log(await all());
  // Another program changes a window: focus and tag. An error of Get.
  await hit('New', 1); await page.waitForTimeout(200); await page.keyboard.type('win write home.md/ctl edit');
  await page.keyboard.press('Control+Enter'); await page.waitForTimeout(900); console.log(await tags());
  await hit('Del', 0); await page.waitForTimeout(200); await hit('Delcol', 1); await page.waitForTimeout(300); console.log(await all());
});
