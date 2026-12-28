// Columns change places by a drag, also those that were out of view.
require('./try.cjs')(async (page, url, {hit}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  for (const n of [1, 2, 3, 4]) { await hit('Newcol'); await page.waitForFunction(n => document.querySelectorAll('.column').length === n + 1, n); await wait(700); }
  // Each column gets a name.
  await page.evaluate(() => document.querySelectorAll('.column > .line .tag').forEach((it, n) => { it.textContent = `c${n} |`; it.dispatchEvent(new Event('input')); })); await wait(300);
  const names = () => page.evaluate(() => [...document.querySelectorAll('.column > .line .tag')].map(it => it.textContent.slice(0, 2)).join());
  const drag = async (n, x, hold = 0) => { const one = await page.locator('.column').nth(n).boundingBox(); await page.mouse.move(500, 400); await page.mouse.move(one.x + 60, 37); await wait(300); const box = await page.locator('.column > .line .handle').nth(n).boundingBox(); await page.mouse.move(box.x + 7, box.y + 7); await page.mouse.down(); await page.mouse.move(x, 300, {steps: 8}); await new Promise(done => setTimeout(done, hold)); await page.mouse.up(); await wait(400); };
  const go = async n => { await page.locator(`.numbers > [data-n="${n}"]`).click(); await wait(900); };
  await go(1); await go(2); same('before', await names(), 'c0,c1,c2,c3,c4');
  await drag(0, 800); same('home to the right', await names(), 'c1,c0,c2,c3,c4');
  for (const n of [3, 4, 5]) await go(n); await drag(4, 200); same('the last one, scrolled', await names(), 'c1,c0,c2,c4,c3');
  await go(1); await go(2); await drag(0, 990, 1500); const kept = await names(), others = kept.split(',').filter(it => it !== 'c1').join(); same('beyond the side', [kept.startsWith('c1,c0'), 'c0,c2,c4,c3,c0,c2,c4,c3'.includes(others)], [false, true]);
  await page.reload(); await page.waitForSelector('.body h1'); await wait(700); same('it is kept', await names(), kept);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
