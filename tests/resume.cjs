// A reload keeps what runs, and `Restart` and a changed program of the windows start anew. By try.cjs of desktop-trial.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  const line = async words => { await page.locator('.window .tag').first().evaluate(it => { it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); await wait(1200); };
  const names = () => page.evaluate(() => [...document.querySelectorAll('.window .tag')].map(it => it.textContent)), counts = () => page.evaluate(() => [...document.querySelectorAll('.window')].find(it => /^\+sh /.test(it.querySelector('.tag').textContent))?.innerText.match(/n\d+/g)?.length ?? 0);
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  await line('sh -c "for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40; do echo n\\$i; sleep 0.5; done"');
  const before = await names(), some = await counts(); await page.reload(); await page.waitForSelector('.window'); await wait(300);
  same('the windows', await names(), before); await wait(2000); const more = await counts(); same('it goes on', [some > 0, more > some + 2], [true, true]); console.log('  ', some, more);
  await page.locator('.page > .line .tag').first().evaluate(it => { it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type('Restart'); await page.keyboard.press('Enter');
  await wait(3000); const now = await counts(); await wait(1500); same('Restart ends it', await counts(), now);
  await line("sh -c \"sed -i 's/began with Talk/began with Talk/; 1i -- changed' apps/windows/main.tl\""); let loads = 0; page.on('load', () => loads++); await page.reload();
  for (let i = 0; i < 200 && !(loads > 1 && await page.locator('.body h1').count().catch(() => 0)); i++) await wait(100);
  await wait(1000); same('a changed program of the windows starts', [loads, await page.locator('.body h1').count() > 0], [2, true]);
  // A reload while the documentation is written, about 6 s after a start, shows no error.
  await wait(5500); await page.reload(); await page.waitForSelector('.window'); await wait(2500);
  same('no error of the documentation', await page.evaluate(() => [...document.querySelectorAll('.window')].map(it => it.innerText).filter(it => /^\+Errors/.test(it))), []);
  process.exitCode = bad ? 1 : 0;
});
