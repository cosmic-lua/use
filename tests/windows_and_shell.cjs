require('./try.cjs')(async (page, url, {hit, tags}) => {
  let at = Date.now();
  await page.goto(url); await page.waitForSelector('.body h1', {timeout: 20000}); console.log('first', Date.now() - at, await tags());
  await hit('New'); await page.waitForFunction(() => document.querySelectorAll('.window').length === 2);
  await page.keyboard.type('# note'); await page.waitForTimeout(200); console.log(await tags());
  // Name it, Put it.
  const tag = page.locator('.window .tag').nth(1);
  await tag.click({position: {x: 2, y: 10}}); await page.keyboard.press('Home'); await page.keyboard.type('a.md'); await page.waitForTimeout(100);
  await hit('Put'); await page.waitForTimeout(300); console.log(await tags());
  // A line for the shell.
  await tag.click(); await page.keyboard.press('End'); await page.keyboard.type('cat a.md; echo; win ls; for i in 1 2 3; do echo $i; sleep 0.3; done; false'); await page.keyboard.press('Enter');
  await page.waitForFunction(() => [...document.querySelectorAll('textarea')].some(one => one.value.includes('exit 1')), null, {timeout: 9000});
  console.log(await tags(), JSON.stringify(await page.evaluate(() => [...document.querySelectorAll('textarea')].map(one => one.value))));
  await page.waitForTimeout(700); at = Date.now();
  await page.reload(); await page.waitForSelector('.body h1', {timeout: 20000}); await page.waitForTimeout(200); console.log('again', Date.now() - at, await tags());
  // The counter.
  const third = page.locator('.window .tag').nth(1);
  await third.click(); await page.keyboard.press('Control+a'); await page.keyboard.type('a.md Edit Get Del | Counter'); await page.keyboard.press('Enter');
  await page.waitForSelector('a[href="!more"]', {timeout: 15000});
  for (let n = 0; n < 3; n++) { at = Date.now(); await page.click('a[href="!more"]'); await page.waitForFunction(n => [...document.querySelectorAll('h1')].some(one => one.textContent === `Count: ${n + 1}`), n); console.log('press', Date.now() - at); }
  console.log(await tags());
  await hit('Stop'); await page.waitForTimeout(500); console.log(await tags());
});
