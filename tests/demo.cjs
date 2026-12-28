require('./try.cjs')(async (page, url, {hit, tags}) => {
  await page.goto(url); await page.waitForSelector('.body h1'); page.setDefaultTimeout(20000);
  await page.click('text=Show me, step by step'); await page.waitForSelector('text=Press Next for each'); await page.waitForTimeout(300); console.log(await tags());
  for (const n of [1, 2, 3, 4]) { await page.click('a:text-is("Next")'); await page.waitForSelector(`text=${n} of 4`); if (n === 1) { await page.waitForTimeout(2300); } await page.waitForSelector('text=Watch', {state: 'detached'}); await page.waitForTimeout(300); }
  await page.click('text=Close the demo'); await page.waitForTimeout(1200); console.log(await tags(), await page.evaluate(() => [...document.querySelectorAll('.column')].map(one => one.offsetWidth)));
});
