// Back and Forward: into a window that was closed, to its place in the text, also after a reload. And a text that grows keeps its links and times.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const top = name => win(name).evaluate(it => Math.round(it.querySelector('.body').hidden ? it.querySelector('textarea').scrollTop : it.querySelector('.body').scrollTop));
  await page.goto(url); await page.waitForSelector('.body h1');
  await line('home.md', 'seq 1 500 > a.txt'); await wait(1200);
  await line('home.md', 'a.txt:300'); await win('a.txt').waitFor().catch(() => {}); await wait(400);
  if (!await win('a.txt').count()) { await line('home.md', 'win plumb a.txt:300'); await win('a.txt').waitFor(); await wait(400); }
  const place = await top('a.txt'); same('it shows line 300', place > 3000, true);
  await page.keyboard.press('Escape'); await page.goBack(); await wait(400); same('back', await page.evaluate(() => document.querySelector('.window.current .tag').textContent.split(' ')[0]), 'home.md');
  await win('a.txt').locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Del') + 1); }); await page.keyboard.press('Enter'); await wait(400); same('it is closed', await win('a.txt').count(), 0);
  await page.goForward(); await win('a.txt').waitFor(); await wait(400); same('forward opens it at the same place', await top('a.txt'), place);
  await page.reload(); await win('a.txt').waitFor(); await wait(700); same('after a reload', await top('a.txt'), place);
  await page.goBack(); await wait(500); same('back after a reload', await page.evaluate(() => document.querySelector('.window.current .tag').textContent.split(' ')[0]), 'home.md');
  await line('home.md', 'Counter'); await win('+Counter').waitFor(); await wait(500);
  await line('home.md', 'win write +Counter/body "# T"; for i in 1 2 3; do win write +Counter/add " see home.md:$i, or a.txt:$i,9. $(date -u +%Y-%m-%dT%H:%M:%SZ)"; done; echo end'); await wait(3000);
  same('links and times', await win('+Counter').locator('.body').evaluate(it => [[...it.querySelectorAll('a')].map(one => one.dataset.open), [...it.querySelectorAll('time')].map(one => one.dataset.short)]), [['home.md:1', 'a.txt:1,9', 'home.md:2', 'a.txt:2,9', 'home.md:3', 'a.txt:3,9'], ['now', 'now', 'now']]);
  const zone = await win('+Counter').locator('time').first().getAttribute('title'); console.log('   ', zone); await win('+Counter').locator('time').first().dispatchEvent('click'); await wait(200); same('a click shows all of it', await win('+Counter').locator('time').first().getAttribute('data-short'), zone);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
