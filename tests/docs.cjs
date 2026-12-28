// The documentation of cosmic: the app Docs, its search, its pages in /docs in one window, and Back.
require('./try.cjs')(async (page, url, {tags}) => {
  let bad = 0; const wait = ms => page.waitForTimeout(ms);
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const until = async (what, f) => { let v; for (let i = 0; i < 100; i++) { try { v = await f(); } catch (e) { v = undefined; } if (v) break; await wait(100); } same(what, !!v, true); if (!v) console.log(await tags(), (await page.locator('.window').last().innerText()).slice(0, 500)); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const win = name => page.locator('.window', {has: page.locator(`.tag:text-matches("^${name.replace(/[+.]/g, '[$&]')}")`)}).first();
  const line = async (name, words) => { await win(name).locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.data.length); }, words); await page.keyboard.press('Enter'); };
  const at = async (name, words) => await win(name).count() && win(name).evaluate((it, words) => { const box = it.querySelector('.body'), top = box.getBoundingClientRect(); const h = [...box.querySelectorAll('h2,h3')].find(h => h.textContent.trim() == words); if (!h) return null; const r = h.getBoundingClientRect(); return r.top >= top.top - 5 && r.top < top.bottom; }, words);
  let t = Date.now(); await line('home.md', 'Docs'); await until('the guides', () => win('+Docs').locator('a:text-is("Modules")').count()); console.log('Docs shown after', Date.now() - t);
  await wait(300); same('the cursor is in its tag', await page.evaluate(() => document.activeElement.textContent.startsWith('+Docs')), true);
  t = Date.now(); await page.keyboard.type('read a file'); await until('results while typing', () => win('+Docs').locator('li a[href*="cosmic.fs.md"]').count()); console.log('search', Date.now() - t);
  await page.keyboard.press('Meta+a'); await page.keyboard.type('Fs.read'); await wait(1200); await page.keyboard.press('Enter');
  await until('Enter opens the page at the name', () => at('/docs/cosmic.fs.md', 'Fs.read')); console.log('ERR0', await win('+Errors').count() ? await win('+Errors').evaluate(it => it.innerText + (it.querySelector('textarea')?.value ?? '')) : '');
  // Another page takes the same window, and Back returns.
  const count = () => page.locator('.window').count(), before = await count();
  await win('+Docs').locator('.tag').click(); await line('+Docs', 'sql'); await until('another page', () => win('/docs/guides/sql.md').count()); if (bad) console.log('ERRORS', await win('+Errors').evaluate(it => it.innerText + (it.querySelector('textarea')?.value ?? '')).catch(String)); same('in the same window', await count(), before);
  await until('a result of Docs is a jump', () => page.evaluate(() => history.state?.step === 2));
  // Links.
  const link = win('/docs/guides/sql.md').locator('.body a[href^="/docs/cosmic"]').first(); console.log(await link.getAttribute('href'));
  await link.click(); await until('a link', () => win('/docs/cosmic').count()); same('in the same window too', await count(), before); await wait(500);
  const h = async s => console.log(s, page.url(), JSON.stringify(await page.evaluate(() => [history.length, history.state]))); await h('H1'); await page.evaluate(() => history.back()); await wait(1500); await h('H2'); console.log(await tags()); await until('Back shows the earlier page', () => win('/docs/guides/sql.md').count()); await page.goForward(); await until('Forward', () => win('/docs/cosmic').count()); await page.goBack(); await until('Back again', () => win('/docs/guides/sql.md').count()); await wait(300);
  await link.click({modifiers: ['Meta']}); await until('Cmd and a click opens a window', async () => await count() == before + 1);
  process.exitCode = bad ? 1 : 0;
});
