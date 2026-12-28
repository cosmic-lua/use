// Drags in the map.
require('./try.cjs')(async (page, url, {hit}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const type = async words => { await page.locator('.window .tag').first().evaluate(it => { it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); await wait(900); };
  await type('echo hi'); await type('+Notes'); for (const n of [1, 2, 3]) { await hit('Newcol'); await wait(300); }
  const order = () => page.evaluate(() => [...document.querySelectorAll('.column')].map(it => [...it.querySelectorAll('.window .tag')].map(it => it.textContent.split(' ')[0]).join('+')).join('/')), on = () => page.locator('html.map').count();
  const box = async name => { const it = await page.locator(`.window[data-name="${name}"]`).boundingBox(); return [it.x + it.width / 2, it.y + it.height / 2, it.height]; }, col = async n => page.locator('.column').nth(n).boundingBox();
  const drag = async (from, to) => { await page.mouse.move(...from); await page.mouse.down(); await page.mouse.move(...to, {steps: 6}); await page.mouse.up(); await wait(400); };
  console.log(await order()); const start = await order();
  await hit('Map'); await wait(400); let one = await box('home.md'), to = await col(3);
  await drag(one.slice(0, 2), [to.x + to.width / 2, to.y + 60]); same('a window to an empty column', [await order(), await on()], [start.replace(/^home.md\//, '/').replace(/\/$/, '').replace(/\/$/, '/home.md/'), 1]);
  one = await box('+echo'); let other = await box('home.md'); await drag(one.slice(0, 2), [other[0], other[1] + other[2] / 4]); console.log(await order()); same('and below another', (await order()).includes('home.md++echo'), true); const last = await order();
  one = await box('home.md'); other = await box('+echo'); await drag(one.slice(0, 2), [other[0], other[1] + other[2] / 4]); same('and two change places', (await order()).includes('+echo+home.md'), true);
  const n = (await order()).split('/').findIndex(it => it.includes('echo')), c = await col(n), first = await col(0); await drag([c.x + 40, c.y - 10], [first.x + 5, first.y + 100]); same('a column by its bar', (await order()).startsWith('+echo+home.md/'), true); same('no room is blank', await page.evaluate(() => { const it = document.querySelector('.column'); return Math.abs(it.getBoundingClientRect().bottom - it.querySelector('.window:last-child').getBoundingClientRect().bottom) < 3; }), true);
  const now = await order(); one = await box('home.md'); await page.mouse.move(one[0], one[1]); await page.mouse.down(); await page.mouse.move(700, 300, {steps: 4}); await page.keyboard.press('Escape'); await page.mouse.up(); await wait(500); same('Escape ends only the drag', [await order(), await on()], [now, 1]);
  await page.mouse.click(one[0], one[1]); await wait(600); same('a press still goes in', [await on(), await page.evaluate(() => document.querySelector('.current .tag').textContent.split(' ')[0])], [0, 'home.md']);
  await page.reload(); await page.waitForSelector('.body h1'); await wait(700); same('it is kept', await order(), now);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
