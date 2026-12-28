// The addresses of the site: an example of the documentation that opens in the page and runs, an address of the earlier desktop, and its caches.
require('./try.cjs')(async (page, url) => {
  const same = (what, is, wanted) => console.log(JSON.stringify(is) === JSON.stringify(wanted) ? 'ok ' : 'NOT', what, JSON.stringify(is));
  await page.goto(url + 'try/cosmic.csv.decode'); await page.waitForSelector('.body h1');
  await page.waitForFunction(() => [...document.querySelectorAll('.window .tag')].some(one => /try\/.*csv.*decode/i.test(one.textContent)), null, {timeout: 20000});
  same('the address says no more than the page', new URL(page.url()).pathname + new URL(page.url()).search, '/');
  await page.goto(url + 'your/desk'); await page.waitForSelector('.body h1'); same('an address of the earlier desktop', new URL(page.url()).pathname, '/');
  for (const old of ['your/desk', 'invite']) same(`${old} is no redirect`, (await page.request.get(url + old, {maxRedirects: 0})).status(), 200);
  same('a name that is not there', (await page.request.get(url + 'nothing')).status(), 404);
  // The service worker takes the place of the earlier ones, which had the same scope, and what they kept goes.
  await page.evaluate(async () => { for (const name of ['desk-0123456789', 'use-0123456789']) await (await caches.open(name)).put('/', new Response('an earlier page')); });
  await page.reload(); await page.waitForSelector('.body h1'); let names, until = Date.now() + 40000;
  do { await page.waitForTimeout(200); names = await page.evaluate(() => caches.keys()); } while (names.some(name => !name.startsWith('offline ')) && Date.now() < until);
  same('caches', names.map(name => name.split(' ')[0]), ['offline']);
}, {app: true});
