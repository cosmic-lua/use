require('./try.cjs')(async (page, url, {hit, tags}) => {
  await page.goto(url); await page.waitForSelector('.body h1');
  await hit('Delcol'); await page.waitForTimeout(200); console.log(await tags());
  await page.locator('.page > .line .tag').click(); await page.keyboard.press('End'); await page.keyboard.type('whoami; ls /use'); await page.keyboard.press('Enter'); await page.waitForTimeout(900); console.log(await tags());
  await page.locator('.page > .line > .tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type('win plumb home.md'); await page.keyboard.press('Enter'); await page.waitForSelector('.body h1'); console.log(await tags());
  await hit('Delcol'); await page.waitForTimeout(800); await page.reload(); await page.waitForSelector('.body h1'); await page.waitForTimeout(200); console.log(await tags());
});
