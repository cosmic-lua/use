// Columns change places by a drag, also on a page that is scrolled to the side.
require('./try.cjs')(async (page, url, {hit}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  for (const n of [1, 2, 3, 4]) { await hit('Newcol'); await wait(300); }
  // Each column gets a name.
  await page.evaluate(() => document.querySelectorAll('.column > .line .tag').forEach((it, n) => { it.textContent = `c${n} |`; it.dispatchEvent(new Event('input')); })); await wait(300);
  const names = () => page.evaluate(() => [...document.querySelectorAll('.column > .line .tag')].map(it => it.textContent.slice(0, 2)).join()), strip = page.locator('.page > .parts');
  const drag = async (n, x, hold = 0) => { const one = await page.locator('.column').nth(n).boundingBox(); await page.mouse.move(500, 400); await page.mouse.move(one.x + 60, 37); await wait(300); const box = await page.locator('.column > .line .handle').nth(n).boundingBox(); await page.mouse.move(box.x + 7, box.y + 7); await page.mouse.down(); await page.mouse.move(x, 300, {steps: 8}); await wait(hold); await page.mouse.up(); await wait(400); };
  await strip.evaluate(it => { it.scrollLeft = 0; }); same('before', await names(), 'c0,c1,c2,c3,c4');
  await drag(0, 500); same('home to the right', await names(), 'c1,c0,c2,c3,c4');
  await strip.evaluate(it => { it.scrollLeft = 9999; }); await wait(200); await drag(4, 200); console.log(await names(), await strip.evaluate(it => it.scrollLeft)); same('the last one, scrolled', await names(), 'c1,c0,c2,c4,c3');
  await strip.evaluate(it => { it.scrollLeft = 0; }); await wait(200); await drag(0, 990, 1500); console.log(await strip.evaluate(it => it.scrollLeft)); same('beyond the side', await names(), 'c0,c2,c4,c3,c1');
  await page.reload(); await page.waitForSelector('.body h1'); await wait(700); same('it is kept', await names(), 'c0,c2,c4,c3,c1');
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
