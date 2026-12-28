// The demo beside work that is there: an agent, its outline and a changed file, all of which stay.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  await page.goto(url); await page.waitForSelector('.body h1'); page.setDefaultTimeout(20000);
  await page.locator('.body p').nth(1).dblclick({position: {x: 30, y: 8}}); await page.waitForTimeout(80); await page.keyboard.type('foo'); await page.keyboard.press('Enter'); await page.waitForSelector('text=foo'); await page.waitForTimeout(300);
  const text = () => page.evaluate(() => [...document.querySelectorAll('.window')].map(one => one.querySelector('.tag').textContent + one.querySelector('.body').textContent.length).join('\n')), was = await text(), size = await page.evaluate(() => [...document.querySelectorAll('.column')].map(one => one.offsetWidth).join());
  await page.click('text=Show me, step by step'); await page.waitForSelector('text=Press Next for each');
  for (const n of [1, 2, 3]) { await page.click('a:text-is("Next")'); await page.waitForSelector(`text=${n} of 3`); await page.waitForSelector('em:text("Watch …")', {state: 'detached'}); await page.waitForTimeout(300); }
  await page.click('text=Close the demo'); await page.waitForTimeout(1200); const now = await text(); console.log(now === was, size === await page.evaluate(() => [...document.querySelectorAll('.column')].map(one => one.offsetWidth).join()), '\n' + was + '\n--\n' + now);
});
