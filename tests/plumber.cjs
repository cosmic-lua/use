// The plumber as a program, notes whose text moved, jumps and the way back.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const held = () => page.evaluate(() => [...CSS.highlights.get('held') ?? []].map(String));
  const at = () => page.evaluate(() => { const it = document.activeElement.closest('.window'); return it ? `${it.querySelector('.tag').textContent.split(' ')[0]} ${Math.round(it.querySelector('.body').scrollTop)}` : document.activeElement.className; });
  const body = name => page.locator('.window', {has: page.locator('.tag', {hasText: name})}).locator('.body');
  const put = (name, text) => page.locator('.window', {has: page.locator('.tag', {hasText: name})}).locator('.typed').fill(text);
  await page.goto(url); await page.waitForSelector('.body h1'); const wait = ms => page.waitForTimeout(ms);
  // A note near the end, then lines above it.
  await body('home.md').locator('li', {hasText: 'Drag it to change'}).evaluate(it => { it.scrollIntoView(); const range = new Range(); range.setStart(it.firstChild, 0); range.setEnd(it.firstChild, 26); getSelection().removeAllRanges(); getSelection().addRange(range); });
  await wait(80); await body('home.md').evaluate(it => it.focus()); await page.keyboard.type('hm'); await page.keyboard.press('Enter'); await page.waitForSelector('text=hm');
  const first = await body('+Notes').innerText();
  await hit('Edit', 0); await wait(200); const text = await page.locator('.typed').first().inputValue(); await put('home.md', 'one\n\ntwo\n\nDrag it now\n\n' + text); await wait(200); await hit('View', 0); await wait(300);
  await body('home.md').evaluate(it => { it.scrollTop = 0; });
  await body('+Notes').locator('a').first().click(); await wait(500); console.log('moved', first.split('\n')[0], await held(), await at());
  // The words were changed.
  await hit('Edit', 0); await wait(200); await put('home.md', 'one\n\ntwo\n\n' + text.replace('Drag it to change the size', 'Drag it to alter the size')); await wait(200); await hit('View', 0); await wait(300);
  await body('+Notes').locator('a').first().click(); await wait(500); console.log('changed', await held(), await at());
  // Back and forward.
  await hit('Back'); await wait(400); console.log('back', await at()); await page.goForward(); await wait(400); console.log('forward', await at());
  // A file that opens, and closes again.
  await body('home.md').evaluate(it => { it.scrollTop = 300; it.focus(); }); await wait(50);
  await body('home.md').evaluate(it => [...it.querySelectorAll('a')].find(one => one.textContent === 'plumb').click()); const t = Date.now(); await page.waitForFunction(() => document.activeElement.closest('.window')?.querySelector('.tag').textContent.startsWith('apps/plumb/main.tl')); console.log('opened after', Date.now() - t, await at());
  const mine = await page.locator('.window', {has: page.locator('.tag', {hasText: 'apps/plumb/main.tl'})}).locator('.typed').inputValue();
  // The person's own plumber, by the next press.
  await put('apps/plumb/main.tl', mine.replace('  local number =', '  if text == "win" then return "run echo my own plumber" end\n  local number =')); await wait(200); await hit('Put', 1); await wait(400);
  await page.evaluate(() => { const it = [...document.querySelectorAll('.window')].find(one => one.querySelector('.tag').textContent.startsWith('apps/plumb/main.tl')); const tag = it.querySelector('.tag'); tag.focus(); getSelection().collapse(tag.firstChild, tag.textContent.indexOf('Del') + 1); }); await page.keyboard.press('Enter'); await wait(400); console.log('closed', await at());
  const press = async word => { const box = await body('home.md').evaluate((it, word) => { const one = [...it.querySelectorAll('code')].find(one => one.textContent === word); one.scrollIntoView({block: 'center'}); const {left, top, width, height} = one.getBoundingClientRect(); return [left + width / 2, top + height / 2]; }, word); await page.keyboard.down('Control'); await page.mouse.click(...box); await page.keyboard.up('Control'); };
  await press('win'); await page.waitForFunction(() => [...document.querySelectorAll('.typed')].some(one => one.value.includes('my own plumber'))).catch(() => page.evaluate(() => [...document.querySelectorAll('.typed')].map(one => one.value).find(one => /plumb|win/.test(one) && one.length < 3000)).then(said => console.log('NO OWN', said))); console.log(await tags());
  // One that does not compile: told, and the first one goes on.
  await page.evaluate(() => {}); await body('home.md').evaluate(it => [...it.querySelectorAll('a')].find(one => one.textContent === 'plumb').click()); await page.waitForFunction(() => document.activeElement.closest('.window')?.querySelector('.tag').textContent.startsWith('apps/plumb/main.tl')); await put('apps/plumb/main.tl', 'local x = = 1\n'); await wait(200); await hit('Put', 1); await wait(300);
  await body('+Notes').locator('a').first().click(); await page.waitForFunction(() => [...document.querySelectorAll('.typed')].some(one => one.value.includes('plumb/main.tl:1'))); await wait(300); console.log('broken', await at(), (await page.evaluate(() => [...document.querySelectorAll('.typed')].map(one => one.value).find(one => one.includes('instead of yours')))).slice(0, 200));
  const was = await at(); await page.reload(); await page.waitForSelector('text=hm'); await wait(500); console.log('reloaded', was, await body('home.md').evaluate(it => Math.round(it.scrollTop)));
});
