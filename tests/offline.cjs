// An app on a home screen: its manifest, and a start without a network.
require('./try.cjs')(async (page, url, {down, up}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  const seen = await page.context().newCDPSession(page);
  await page.goto(url); await page.waitForSelector('.body h1');
  const {errors, data} = await seen.send('Page.getAppManifest'); const {name, start_url} = JSON.parse(data); same('the manifest', [errors, name, start_url], [[], 'cosmic', '/?app']); const {installabilityErrors} = await seen.send('Page.getInstallabilityErrors'); console.log('to install:', JSON.stringify(installabilityErrors));
  const type = async words => { await page.locator('.window .tag').first().evaluate(it => { it.focus(); it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); await wait(1200); };
  await type('echo one'); const began = Date.now(); await page.evaluate(() => navigator.serviceWorker.ready.then(() => {})); console.log(`the files are kept after ${Date.now() - began} ms`);
  await down(); let asked = 0; page.context().on('requestfailed', () => asked++);
  for (const name of ['reload', 'again']) { const from = Date.now(); await page.reload(); await page.waitForSelector('.body h1', {timeout: 15000}); console.log(`${name} without a network: ${Date.now() - from} ms`); }
  await type("cosmic -e 'print(6 * 7)'"); same('a program that was never loaded runs', (await page.locator('.window .typed').evaluateAll(all => all.map(one => one.value).join())).includes('42'), true);
  same('the bar has the color of the tag', await page.evaluate(() => document.querySelector('meta[name=theme-color]').content), 'rgb(16, 16, 16)');
  await up(); await page.reload(); await page.waitForSelector('.body h1'); same('and with one again', (await page.locator('.tag').first().textContent()).startsWith('Back'), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
}, {app: true});
