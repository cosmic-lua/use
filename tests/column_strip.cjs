// The tag of a column is a strip until the pointer rests there.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1');
  await page.locator('.window .tag').first().evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type('echo one'); await page.keyboard.press('Enter'); await wait(900);
  const top = async () => (await page.locator('.window').first().boundingBox()).y, seen = () => page.locator('.column > .line .tag').first().evaluate(it => +getComputedStyle(it).opacity), before = await top();
  same('hidden', await seen(), 0);
  // On the way from the window to the tag of the page it does not open.
  await page.mouse.move(40, before + 12); await page.mouse.move(40, before - 3); await page.mouse.move(30, 15, {steps: 3}); await wait(250); same('a quick way over it', await seen(), 0);
  await page.mouse.move(60, before - 3); await wait(300); same('shows', [await seen(), await top() - before], [1, 0]);
  const box = await page.evaluate(() => { const box = [...CSS.highlights.get('command')].find(one => one.toString() === 'New').getBoundingClientRect(); return [box.x + 5, box.y + 8]; }); await page.mouse.move(...box, {steps: 5}); await page.mouse.click(...box); await wait(500); same('New', await page.locator('.window').count(), 3);
  await page.mouse.move(400, 400); await wait(200); same('hidden again', await seen(), 0);
  // The box is dragged from there.
  await page.mouse.move(800, before - 3); await wait(300); await page.mouse.move(620, before - 20, {steps: 4}); const at = await page.locator('.column > .line .handle').last().boundingBox(); await page.mouse.move(at.x + 7, at.y + 7); await page.mouse.down(); await page.mouse.move(400, at.y + 60, {steps: 6}); await page.mouse.up(); await wait(400); const order = () => page.locator('.column').evaluateAll(all => all.map(one => one.innerText.includes('home.md'))); same('a drag', await order(), [false, true]);
  await page.mouse.move(400, 400); await wait(200); await page.mouse.move(800, before - 3); await wait(300); const to = await page.locator('.column > .line .handle').last().boundingBox(); await page.mouse.move(to.x + 7, to.y + 7); await page.mouse.down(); await page.mouse.move(300, to.y + 60, {steps: 6}); await page.mouse.up(); await wait(400); same('and back', await order(), [true, false]);
  // Delcol moves the windows, and what runs there goes on.
  const word = async (n, what) => { await page.locator('.column > .line .tag').nth(n).evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); await wait(400); };
  await page.locator('.window .tag').first().evaluate(it => { it.focus(); it.textContent = "home.md | win run 'for i in 1 2 3 4 5 6 7 8 9; do echo n$i; sleep 0.4; done'" ; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter'); await wait(800);
  const names = () => page.locator('.window .tag').evaluateAll(all => all.map(one => one.textContent.split(' ')[0]).sort()), had = await names();
  await word(1, 'Delcol'); same('Delcol keeps the windows', [await page.locator('.column').count(), await names()], [1, had]); console.log(had.join());
  await page.waitForFunction(() => [...document.querySelectorAll('.window .typed')].some(one => one.value.includes('n9')), null, {timeout: 9000}).catch(() => {}); same('it went on', (await page.locator('.window .typed').evaluateAll(all => all.map(one => one.value).join())).includes('n9'), true);
  process.exitCode = bad ? 1 : 0;
});
