// Notes: made in two windows, kept over a reload, their addresses as links, read and emptied by an agent and by `win take`.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const lit = () => page.evaluate(() => ['held', 'marked'].map(name => [...CSS.highlights.get(name) ?? []].map(String)));
  const end = name => page.evaluate(name => { const it = [...document.querySelectorAll('.tag')].find(one => one.textContent.startsWith(name)); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, name);
  const text = name => page.evaluate(name => { const it = [...document.querySelectorAll('.window')].find(one => one.querySelector('.tag').textContent.startsWith(name)); return it.querySelector('.body').innerText; }, name);
  await page.goto(url); await page.waitForSelector('.body h1'); await page.locator('.window .tag').first().evaluate(it => { it.textContent = it.textContent.replace(' |', ' Note |'); it.dispatchEvent(new Event('input')); }); await page.waitForTimeout(200);
  const p = n => page.locator('.body').first().locator('p').nth(n).dblclick({position: {x: 30, y: 8}}).then(() => page.waitForTimeout(80));
  await p(1); await page.keyboard.type('first'); await page.keyboard.press('Enter'); await page.waitForSelector('text=first');
  await p(2); await hit('Note'); await page.waitForTimeout(300);
  await page.locator('.body').first().evaluate(it => { it.scrollTop = it.scrollHeight; }); await page.waitForTimeout(50);
  const last = page.locator('.body').first().locator('li').last(); await last.dblclick({position: {x: 30, y: 8}}); await page.waitForTimeout(80); await page.keyboard.type('third'); await page.keyboard.press('Enter'); await page.waitForTimeout(300);
  console.log(await lit(), await tags(), '\n' + await text('+Notes'));
  await page.reload(); await page.waitForSelector('text=third'); await page.waitForTimeout(300); console.log('reloaded', await lit());
  await page.locator('.body').nth(1).locator('a:text-is("home.md:5")').click(); await page.waitForTimeout(400); console.log('address', await lit());
  await end('home.md'); await page.keyboard.type('Script'); await page.keyboard.press('Enter'); await page.waitForSelector('text=A scripted agent'); await page.waitForTimeout(300);
  await end('+Script'); await page.keyboard.type('read +Notes'); await page.keyboard.press('Enter'); await page.waitForSelector('text=work through the notes here'); console.log('read', await lit(), JSON.stringify(await text('+Notes')), '\n' + await text('+Script'));
  await end('+Script'); await page.keyboard.type('read +Notes'); await page.keyboard.press('Enter'); await page.waitForSelector('text=+Notes is empty');
  await p(1); await page.keyboard.type('again'); await page.keyboard.press('Enter'); await page.waitForTimeout(300); await page.locator('.window .tag').first().evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); }); await end('home.md'); await page.keyboard.type('win take +Notes/body; echo done'); await page.keyboard.press('Enter'); await page.waitForFunction(() => [...document.querySelectorAll('.typed')].some(one => one.value.includes('done')));
  console.log('taken', JSON.stringify(await text('+Notes')), JSON.stringify(await page.evaluate(() => [...document.querySelectorAll('.typed')].map(one => one.value).find(one => one.includes('done')))));
});
