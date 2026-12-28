// An address means the same lines in a window that is rendered and in one that is not.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const lit = () => page.evaluate(() => ['held', 'marked'].map(name => [...CSS.highlights.get(name) ?? []].map(String)));
  await page.goto(url); await page.waitForSelector('.body h1'); await page.locator('.window .tag').first().evaluate(it => { it.textContent = it.textContent.replace(' |', ' Note |'); it.dispatchEvent(new Event('input')); }); await page.waitForTimeout(200);
  const source = require('fs').readFileSync(__dirname + '/../static/home/home.md', 'utf8').split('\n');
  // Each block of the page: select its first and last word, make a note, and compare with the source.
  const all = await page.evaluate(() => [...document.querySelectorAll('.body > *, .body li')].map(one => one.innerText.trim().split('\n').at(-1)));
  await page.evaluate(() => { window.items = [...document.querySelectorAll('.body > *, .body li')]; });
  for (let n = 0; n < all.length; n++) {
    await page.evaluate(n => { const it = items[n], walk = document.createTreeWalker(it, NodeFilter.SHOW_TEXT); let last; for (let node; (node = walk.nextNode());) if (/[A-Za-z0-9]/.test(node.data)) last = node; const range = new Range(); range.selectNodeContents(last); getSelection().removeAllRanges(); getSelection().addRange(range); }, n);
    await page.waitForTimeout(25); await page.evaluate(() => {}); await page.evaluate(() => document.querySelector('.window .body').focus());
    await hit('Note'); await page.waitForTimeout(120);
  }
  await page.waitForTimeout(400);
  const notes = await page.evaluate(() => [...[...document.querySelectorAll('.window')].at(-1).querySelectorAll('.body > blockquote')].map(one => [one.previousElementSibling.innerText, one.innerText]));
  let wrong = 0; const bare = one => one.replace(/[^A-Za-z0-9]/g, '');
  for (let k = 0, m = 0; k < all.length && process.env.SHOW; k++) if (bare(all[k]).includes(bare(notes[m]?.[1] ?? '').slice(-12))) m++; else console.log('SKIPPED', k, all[k].slice(0, 60), '<>', notes[m]); notes.forEach(([address, quote], n) => { if (!/:\d+(,\d+)?$/.test(address)) { console.log('NOT an address', JSON.stringify(address), quote, '|', all[n]); return; } const [, from, to = from] = address.match(/:(\d+)(?:,(\d+))?$/), lines = bare(source.slice(from - 1, to).join(' ').replace(/\]\([^)]*\)/g, '')); if (!lines.includes(bare(quote.replace(/\]\([^)]*\)/g, ''))) || !lines.includes(bare(all[n]).slice(0, 25))) { wrong++; console.log('WRONG', address, quote, '|', all[n]); } });
  console.log(notes.length, 'notes of', all.length, 'wrong', wrong);
  // The same address, rendered and not.
  await page.locator('.tag', {hasText: '+Notes'}).evaluate(it => it.focus()); 
  const press = () => page.locator('a:text-is("home.md:9")').first().click().then(() => page.waitForTimeout(200));
  await press(); console.log('rendered', (await lit())[0]);
  await hit('Edit', 0); await page.waitForTimeout(300); await press(); console.log('raw', (await lit())[0]);
});
