// Map on a desktop, and a page with more columns than it shows.
require('./try.cjs')(async (page, url, {hit}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const type = async words => { await page.locator('.window .tag').first().evaluate(it => { it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); await wait(900); };
  const inside = () => page.evaluate(() => [...document.querySelectorAll('.window')].map(it => { const {left, right} = it.getBoundingClientRect(); return left > -3 && right < innerWidth + 3; }));
  await type('echo hi'); same('two columns fit', await page.evaluate(() => { const it = document.querySelector('.page > .parts'); return it.scrollWidth <= it.clientWidth; }), true);
  await hit('Newcol'); await wait(300); await hit('Newcol'); await wait(300); await hit('Newcol'); await wait(500);
  const widths = await page.evaluate(() => [...document.querySelectorAll('.column')].map(it => Math.round(it.getBoundingClientRect().width))); console.log(widths.join()); same('columns stay readable', widths.every(one => one >= 319), true);
  same('the page scrolls', await page.evaluate(() => { const it = document.querySelector('.page > .parts'); return it.scrollWidth > it.clientWidth + 300; }), true);
  same('the new column is in sight', await page.evaluate(() => { const {left, right} = [...document.querySelectorAll('.column')].at(-1).getBoundingClientRect(); return left > -1 && right < innerWidth + 1; }), true);
  await page.locator('.page > .parts').evaluate(it => { it.scrollLeft = 9999; }); await wait(200); same('home is out of sight', (await inside())[0], false); const was = await page.locator('.page > .parts').evaluate(it => it.scrollLeft);
  await hit('Map'); await wait(500); same('all in the map', [(await inside()).every(Boolean), await page.locator('html.map').count()], [true, 1]);
  await page.keyboard.press('Escape'); await wait(500); same('Escape goes back', [await page.locator('html.map').count(), await page.locator('.page > .parts').evaluate(it => it.scrollLeft)], [0, was]);
  await hit('Map'); await wait(500); await page.locator('.window[data-name="home.md"]').click(); await wait(600); same('into home.md', [await page.locator('html.map').count(), (await inside())[0], await page.evaluate(() => document.querySelector('.current .tag').textContent.split(' ')[0])], [0, true, 'home.md']);
  await type('win write page/ctl map'); same('a program does it', await page.locator('html.map').count(), 1); await page.keyboard.press('Escape'); await wait(400);
  await type('Map'); same('and a window', await page.locator('html.map').count(), 1); await hit('Map'); await wait(400); same('Map again goes back', await page.locator('html.map').count(), 0);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
