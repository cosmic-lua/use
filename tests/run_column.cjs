// `win run --column N`: the window of a program opens in that column at once, and the view and the active window of the person stay.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const run = async (name, words) => { await page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name} `)})}).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const layout = () => page.evaluate(() => [...document.querySelectorAll('.column')].map(it => [...it.querySelectorAll('.window .tag')].map(it => it.textContent.split(' ')[0]).join('+')).join('/')), seen = () => page.evaluate(() => [...document.querySelectorAll('.numbers > .seen')].map(it => it.textContent).join());
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const program = 'while true; do echo tick; sleep 1; done';
  await run('home\\.md', `echo ${Buffer.from(program).toString('base64')} | base64 -d > one.sh; cp one.sh two.sh; cp one.sh three.sh; echo ready`); await page.waitForFunction(() => [...document.querySelectorAll('textarea')].some(one => one.value.includes('ready'))); await wait(400);
  same('before', [await layout(), await seen()], ['home.md/+echo', '1,2']);
  // Every layout that the page shows from now on.
  await page.evaluate(() => { window.shown = []; new MutationObserver(() => { const now = [...document.querySelectorAll('.column')].map(it => [...it.querySelectorAll('.window .tag')].map(it => it.textContent.split('|')[0].trim().split(' ')[0]).join('+')).join('/') + ' ' + [...document.querySelectorAll('.numbers > .seen')].map(it => it.textContent).join(); if (window.shown.at(-1) !== now) window.shown.push(now); }).observe(document.querySelector('.page'), {subtree: true, childList: true, attributes: true, attributeFilter: ['class']}); });
  await run('home\\.md', 'for name in one two three; do win run -i --column 3 sh $name.sh; done > ids');
  await page.waitForFunction(() => document.querySelectorAll('.column')[2]?.querySelectorAll('.window').length === 3, null, {timeout: 20000}); await wait(1500);
  same('a stack in column 3', [await layout(), await seen()], ['home.md/+echo/+sh++sh2++sh3', '1,2']);
  const high = await page.evaluate(() => [...document.querySelectorAll('.column')[2].querySelectorAll('.window')].map(it => it.offsetHeight)); same('of the same height, in whole lines', Math.max(...high) - Math.min(...high) < 25, true);
  same('never in another column, and the view stays', (await page.evaluate(() => window.shown)).filter(it => !it.endsWith(' 1,2') || /\+(sh|win)/.test(it.split('/').slice(0, 2).join())), []);
  same('the person stays where they were', await page.evaluate(() => document.querySelector('.current .tag').textContent.split(' ')[0]), 'home.md');
  await run('home\\.md', 'win run --column 4 sleep 2; sleep 1'); await wait(3500); same('a silent program leaves no window and no column', await layout(), 'home.md/+echo/+sh++sh2++sh3');
  await page.locator('.numbers > *').nth(2).click(); await wait(900); same('3 shows 2 and 3', await seen(), '2,3'); await page.locator('.numbers > *').nth(0).click(); await wait(900); same('1 shows 1 and 2', await seen(), '1,2');
  await run('home\\.md', 'win run --column x sh one.sh'); await page.waitForFunction(() => [...document.querySelectorAll('textarea')].some(one => one.value.includes('--column needs the number')), null, {timeout: 9000}); console.log('ok a wrong number');
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
