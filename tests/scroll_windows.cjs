// Cmd and a scroll go through the windows of a column and through the columns.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const top = page.locator('.page > .line .tag'), run = async words => { await top.evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); await wait(500); };
  const active = () => page.evaluate(() => document.querySelector('.current .tag').textContent.split(' ')[0]), share = () => page.evaluate(() => { const it = document.querySelector('.current'); return Math.round(it.offsetHeight / it.parentElement.clientHeight * 10) / 10; });
  const until = async (what, does, wanted) => { for (let n = 0; n < 40 && JSON.stringify(await does()) !== JSON.stringify(wanted); n++) await wait(50); same(what, await does(), wanted); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  for (const name of ['a.txt', 'b.txt', 'c.txt']) await run(`New ${name}`);
  const order = await page.evaluate(() => [...document.querySelectorAll('.window .tag')].map(it => it.textContent.split(' ')[0])), at = order.indexOf(await active()), box = await page.locator('.column').first().boundingBox();
  same('four windows', order.length, 4); await page.mouse.move(box.x + 200, box.y + 300); await page.keyboard.down('Meta');
  const scroll = async (x, y) => { await page.mouse.wheel(x, y); await wait(200); };
  for (let n = at; n > 0; n--) await scroll(0, -100);
  await until('up to the first', active, order[0]); same('it has half of the column or more', await share() >= .5, true); await scroll(0, -100); same('nothing is above it', await active(), order[0]);
  const scrolled = await page.evaluate(() => document.querySelector('.current .body, .current .typed').scrollTop);
  for (const y of [5, 20, 60, 90, 60, 30, 10, 3]) await page.mouse.wheel(0, y);
  await until('one swipe goes to the next one', active, order[1]); await wait(200); same('it has two thirds of the column', await share(), .7); same('the text does not scroll', scrolled, 0);
  await page.keyboard.up('Meta'); await page.keyboard.down('Alt'); await scroll(0, 100); await until('Option does the same', active, order[2]); await page.keyboard.up('Alt');
  // A scroll goes on as it began, whatever happens to the key.
  const was = await active(); await page.mouse.wheel(0, 30); await page.keyboard.down('Meta'); for (const y of [-60, -50, -40]) await page.mouse.wheel(0, y); await wait(300); same('a key during a plain scroll', await active(), was);
  const tops = () => page.evaluate(() => [...document.querySelectorAll('.body')].map(it => it.scrollTop)), before = await tops();
  await page.mouse.wheel(0, -60); await page.keyboard.up('Meta'); for (const y of [-50, -40, -20]) await page.mouse.wheel(0, y); await until('no key during one with a key', active, order[1]); same('and the text stays', await tops(), before);
  // A new swipe in the tail of another one has a mode of its own.
  const at_now = await active(); for (const y of [60, 90, 50, 20, 8]) await page.mouse.wheel(0, y); await page.keyboard.down('Meta'); await page.mouse.wheel(0, 80); await until('a swipe with a key after one without', active, order[order.indexOf(at_now) + 1]);
  for (const y of [40, 20, 8]) await page.mouse.wheel(0, y); await page.keyboard.up('Meta'); await page.mouse.wheel(0, 80); await wait(300); same('and one without after it', await active(), order[order.indexOf(at_now) + 1]);
  // On a narrow page, the next window comes into view.
  await page.setViewportSize({width: 500, height: 700}); await wait(500); await page.keyboard.down('Meta'); await page.mouse.move(200, 400); const from = await page.evaluate(() => Math.round(document.querySelector('.column > .parts').scrollTop / document.querySelector('.column > .parts').clientHeight));
  await page.mouse.wheel(0, from ? -100 : 100); await until('on a narrow page', active, order[from ? from - 1 : 1]); await wait(800); same('it is in view', await page.evaluate(() => Math.abs(document.querySelector('.current').getBoundingClientRect().top - document.querySelector('.column > .parts').getBoundingClientRect().top) < 3), true); await page.keyboard.up('Meta');
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
