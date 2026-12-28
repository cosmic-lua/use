// The addresses of the site: an example of the documentation that opens in the page and runs, an address of the earlier desktop, and its caches.
require('./try.cjs')(async (page, url) => {
  const same = (what, is, wanted) => console.log(JSON.stringify(is) === JSON.stringify(wanted) ? 'ok ' : 'NOT', what, JSON.stringify(is));
  await page.goto(url + 'try/cosmic.csv.decode'); await page.waitForSelector('.body h1');
  await page.waitForFunction(() => [...document.querySelectorAll('.window .tag')].some(one => /try\/.*csv.*decode/i.test(one.textContent)), null, {timeout: 20000});
  same('the address says no more than the page', new URL(page.url()).pathname + new URL(page.url()).search, '/');
  await page.goto(url + 'your/desk'); await page.waitForSelector('.body h1'); same('an address of the earlier desktop', new URL(page.url()).pathname, '/');
  for (const old of ['your/desk', 'invite']) same(`${old} is no redirect`, (await page.request.get(url + old, {maxRedirects: 0})).status(), 200);
  same('a name that is not there', (await page.request.get(url + 'nothing')).status(), 404);
  // The service worker of an app replaces the one of the earlier desktop, which had the same address, and its caches go.
  await page.evaluate(async () => { await (await caches.open('desk-0123456789')).put('/', new Response('the earlier desktop')); });
  await page.goto(url + '?app'); await page.waitForSelector('.body h1');
  await page.waitForFunction(async () => (await caches.keys()).join().startsWith('use-'), null, {timeout: 40000}); same('caches', (await page.evaluate(() => caches.keys())).length, 1);
});
