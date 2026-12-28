// The documentation of cosmic: names in any text, `Docs NAME`, examples that run, and a reload.
require('./try.cjs')(async (page, url, {tags}) => {
  let bad = 0; const wait = ms => page.waitForTimeout(ms);
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const until = async (what, f) => { let v; for (let i = 0; i < 100; i++) { try { v = await f(); } catch (e) { v = undefined; } if (v) break; await wait(100); } same(what, !!v, true); if (!v) { console.log(await tags()); }; };
  await page.goto(url); await page.waitForSelector('.body h1');
  const win = name => page.locator('.window', {has: page.locator(`.tag:text-matches("^${name.replace(/[+.]/g, '[$&]')}")`)}).first();
  const line = async (name, words) => { await win(name).locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.data.length); }, words); await page.keyboard.press('Enter'); };
  const at = async (name, words) => await win(name).count() && win(name).evaluate((it, words) => { const box = it.querySelector('.body'), top = box.getBoundingClientRect(); const h = [...box.querySelectorAll('h2,h3')].find(h => h.textContent.trim() == words); if (!h) return null; const r = h.getBoundingClientRect(); return r.top >= top.top - 5 && r.top < top.bottom; }, words);
  await wait(10000);
  // A name in a program.
  await line('home.md', `printf 'local Fs = require("cosmic.fs")\\nprint(assert(Fs.read("a.txt")))\\n' > a.tl; echo ok`); await wait(800); await line('home.md', 'a.tl'); await win('a.tl').waitFor(); await wait(500);
  const field = win('a.tl').locator('textarea'), box = await field.boundingBox(), style = await field.evaluate(it => ({l: parseFloat(getComputedStyle(it).lineHeight), p: parseFloat(getComputedStyle(it).paddingTop), x: parseFloat(getComputedStyle(it).paddingLeft)}));
  await page.keyboard.down('Meta'); await page.mouse.click(box.x + style.x + 135, box.y + style.p + style.l * 1.5); await page.keyboard.up('Meta'); await until('a name in a program', () => at('/docs/cosmic.fs.md', 'Fs.read'));
  await line('home.md', 'Docs Clock.sleep'); await until('Docs and a name', () => at('/docs/cosmic.clock.md', 'Clock.sleep'));
  await line('home.md', 'Docs String.trim'); await until('page with an example', () => at('/docs/cosmic.string.md', 'String.trim'));
  const example = win('/docs/cosmic.string.md').locator('.body a[href^="!Docs --try"]').first(); console.log(await example.getAttribute('href'), await example.innerText()); await example.click();
  await until('an example opens and runs', () => win('try/+cosmic').count()); console.log(await tags()); await wait(2500); console.log(await win('try/+cosmic').locator('textarea').inputValue());
  await wait(500); await page.reload(); await until('after a reload the page is there', () => win('/docs/cosmic.string.md').locator('h1').count());
  process.exitCode = bad ? 1 : 0;
});
