// The node of the tailnet, without a tailnet: it starts only if it is needed, says why it cannot join, tries again after a reload, and leaves public
// sites to the browser. A test with other machines needs a control server, so it is by hand: `Tailnet join --login-server URL --control-key KEY`.
require('./try.cjs')(async (page, url) => {
  const same = (what, is, wanted) => console.log(JSON.stringify(is) === JSON.stringify(wanted) ? 'ok ' : 'NOT', what, JSON.stringify(is));
  let count = 0, nodes = 0;
  page.context().on('request', asked => { if (asked.url().endsWith('/tailnet.tl')) nodes++; });
  const run = async line => {
    const end = `over${++count}.`;
    await page.locator('.window', {has: page.locator('.tag', {hasText: /^home\.md /})}).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, `(${line}) 2>&1; echo over''${count}.`);
    await page.keyboard.press('Enter');
    return (await (await page.waitForFunction(end => [...document.querySelectorAll('textarea')].map(one => one.value).find(one => one.includes(end)), end)).jsonValue()).replace(end, '').trim();
  };
  const ready = () => page.waitForSelector('.body h1'), shows = words => page.waitForFunction(words => [...document.querySelectorAll('.window')].some(one => /^\+Tailnet /.test(one.querySelector('.tag').textContent) && one.querySelector('.body').innerText.includes(words)), words);
  await page.context().route('https://public.example/**', r => r.fulfill({status: 200, headers: {'access-control-allow-origin': '*'}, body: 'public'}));
  await page.goto(url); await ready();
  same('a public site', await run('cosmic fetch https://public.example/'), 'public');
  same('a machine', /Connection refused/.test(await run('cosmic fetch http://machine/')), true);
  same('no node yet', nodes, 0);
  same('the state', await run('Tailnet status'), 'not on a tailnet'); same('of tailscaled too', (await run('cosmic tailscale status')).split('\n')[0], 'Stopped');
  same('one node', nodes, 1);
  await run('win run Tailnet'); await shows('not on a tailnet');
  same('no server', /^joining\. The last try failed: ./.test(await run(`Tailnet join --login-server http://127.0.0.1:9 --control-key mkey:${'9'.repeat(64)}`)), true);
  await shows('The last try failed');
  same('a public site goes by the browser', await run('cosmic fetch https://public.example/'), 'public');
  same('the keys are not in the machine', await run("grep -rl 'page[.]control' ~ /disk 2>/dev/null | wc -l"), '0');
  // A connection to an address that is none ends no other one, and does not end the node.
  same('no address', await run(`cosmic -e 'local Net = require("cosmic.net"); for _, one in ipairs({ Net.tcp("a b", 80), Net.tcp("machine", 0) }) do print(Net.connect(one) == nil) end'`), 'true\ntrue');
  same('the node runs on', nodes, 1);
  await run('win write +Tailnet/ctl del');
  // Nothing in the page asks for the node now, so it starts by itself. A resumed page would show its old text in a window.
  await page.waitForTimeout(500); const starts = page.waitForRequest(asked => asked.url().endsWith('/tailnet.tl')); await page.reload(); await ready(); await starts; console.log('ok  it starts again with the page');
  await run('win run Tailnet'); await shows('The last try failed');
  await page.locator('.window', {has: page.locator('.tag', {hasText: /^\+Tailnet /})}).locator('.body').getByText('Leave', {exact: true}).click(); await shows('not on a tailnet');
  same('it left', await run('Tailnet status'), 'not on a tailnet');
  await page.waitForTimeout(500); await page.reload(); await ready();
  same('and does not start again', await run('Tailnet status'), 'not on a tailnet');
});
