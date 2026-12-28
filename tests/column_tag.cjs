// The tag of a column: its commands, a drag of its box, and `Delcol`.
require('./try.cjs')(async (page, url, {hit}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  await page.goto(url); await page.waitForSelector('.body h1');
  await page.locator('.window .tag').first().evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type('echo one'); await page.keyboard.press('Enter'); await wait(900);
  const top = async () => (await page.locator('.window').first().boundingBox()).y, seen = () => page.locator('.column > .line .tag').first().evaluate(it => +getComputedStyle(it).opacity), before = await top();
  const tag = await page.locator('.column > .line').first().boundingBox(); same('it stands between the tag of the page and the windows', [await seen(), tag.height > 20, Math.abs(tag.y + tag.height - before) < 2, tag.y >= await page.locator('.page > .line').evaluate(it => it.getBoundingClientRect().bottom) - 1], [1, true, true, true]);
  await hit('New'); await wait(500); same('New', await page.locator('.window').count(), 3);
  // Short output stands at the top of its window, not scrolled.
  await page.locator('.window .tag').first().evaluate(it => { it.textContent = 'home.md | seq 7'; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter'); await wait(1200); same('output is not scrolled', await page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+seq/})}).locator('.typed').evaluate(it => [it.value, it.scrollTop, it.scrollHeight <= it.clientHeight]), ['1\n2\n3\n4\n5\n6\n7\n', 0, true]);
  // Empty lines at the end count too, so that no scrollbar appears.
  await page.locator('.window .tag').first().evaluate(it => { it.textContent = 'home.md | printf "a\\n\\n\\n"'; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter'); await wait(1200); same('empty lines', await page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+printf/})}).locator('.typed').evaluate(it => [it.value, it.scrollTop, it.scrollHeight <= it.clientHeight]), ['a\n\n\n', 0, true]);
  // The box is dragged from there.
  const at = await page.locator('.column > .line .handle').last().boundingBox(); await page.mouse.move(at.x + 7, at.y + 7); await page.mouse.down(); await page.mouse.move(400, at.y + 60, {steps: 6}); await page.mouse.up(); await wait(400); const order = () => page.locator('.column').evaluateAll(all => all.map(one => one.innerText.includes('home.md'))); same('a drag', await order(), [false, true]);
  const to = await page.locator('.column > .line .handle').last().boundingBox(); await page.mouse.move(to.x + 7, to.y + 7); await page.mouse.down(); await page.mouse.move(300, to.y + 60, {steps: 6}); await page.mouse.up(); await wait(400); same('and back', await order(), [true, false]);
  // Delcol moves the windows, and what runs there goes on.
  const word = async (n, what) => { await page.locator('.column > .line .tag').nth(n).evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); await wait(400); };
  await page.locator('.window .tag').first().evaluate(it => { it.focus(); it.textContent = "home.md | win run 'for i in 1 2 3 4 5 6 7 8 9; do echo n$i; sleep 0.4; done'" ; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter'); await page.waitForFunction(() => [...document.querySelectorAll('.window .typed')].some(one => one.value.includes('n2')));
  const names = () => page.locator('.window .tag').evaluateAll(all => all.map(one => one.textContent.split(' ')[0]).sort()), had = await names();
  await word(1, 'Delcol'); same('Delcol keeps the windows', [await page.locator('.column').count(), await names()], [1, had]); console.log(had.join());
  await page.waitForFunction(() => [...document.querySelectorAll('.window .typed')].some(one => one.value.includes('n9')), null, {timeout: 9000}).catch(() => {}); same('it went on', (await page.locator('.window .typed').evaluateAll(all => all.map(one => one.value).join())).includes('n9'), true);
  process.exitCode = bad ? 1 : 0;
});
