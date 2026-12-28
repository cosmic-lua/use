// `Lock` with a passkey of a stand-in device: the files move, the old store goes, a load asks, a lock that was cut short is taken back.
require('./try.cjs')(async (page, url) => {
  const same = (what, is, wanted) => console.log(JSON.stringify(is) === JSON.stringify(wanted) ? 'ok ' : 'NOT', what, JSON.stringify(is));
  const cdp = await page.context().newCDPSession(page); await cdp.send('WebAuthn.enable');
  await cdp.send('WebAuthn.addVirtualAuthenticator', {options: {protocol: 'ctap2', ctap2Version: 'ctap2_1', transport: 'internal', hasResidentKey: true, hasUserVerification: true, isUserVerified: true, hasPrf: true, automaticPresenceSimulation: true}});
  // A person who ends the ask, as the stand-in cannot be refused and then asked again.
  await page.addInitScript(() => { for (const name of ['create', 'get']) { const real = navigator.credentials[name].bind(navigator.credentials); navigator.credentials[name] = how => (localStorage.asks = (localStorage.asks ?? '') + name + ' ', localStorage.refuses) ? Promise.reject(new DOMException('The operation was not allowed.', 'NotAllowedError')) : real(how); } });
  const verified = ok => page.evaluate(ok => { if (ok) delete localStorage.refuses; else localStorage.refuses = 'yes'; }, ok);
  const names = () => page.evaluate(async () => { const all = []; for await (const [name] of (await navigator.storage.getDirectory()).entries()) all.push(name); return all.sort(); });
  const size = name => page.evaluate(async name => { let all = 0; try { for await (const [, one] of (await (await navigator.storage.getDirectory()).getDirectoryHandle(name)).entries()) all += (await one.getFile()).size; } catch { return -1; } return all; }, name);
  let count = 0;
  const run = async line => {
    const end = `over${++count}.`;
    await page.locator('.window', {has: page.locator('.tag', {hasText: /^home\.md /})}).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, `(${line}); echo over''${count}.`);
    await page.keyboard.press('Enter');
    return (await page.waitForFunction(end => [...document.querySelectorAll('textarea')].map(one => one.value).find(one => one.includes(end)), end)).jsonValue();
  };
  const press = async () => { await page.locator('.page > .line .tag').first().evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| Lock'; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter'); };
  const ready = () => page.waitForSelector('.body h1');
  const signed = []; await page.context().route('https://api.anthropic.com/**', r => { signed.push(r.request().headers()['x-api-key']); r.fulfill({status: 200, headers: {'access-control-allow-origin': '*', 'access-control-allow-headers': '*'}, body: 'fine'}); });
  const kept = () => page.evaluate(async () => (await (await (await navigator.storage.getDirectory()).getFileHandle('keys.json')).getFile()).text()), uses = () => run(`cosmic -e 'print(assert(require("cosmic.http").request("GET", "https://api.anthropic.com/v1/x", { timeout_ns = 10000000000, headers = { ["x-api-key"] = "key:api.anthropic.com" } })).status)'`);
  await page.goto(url); await page.evaluate(async () => { const f = await (await navigator.storage.getDirectory()).getFileHandle('keys.json', {create: true}), w = await f.createWritable(); await w.write('{"api.anthropic.com":"sk-ant-REAL"}'); await w.close(); });
  await page.reload(); await ready(); await uses(); same('a key of before is used', signed, ['sk-ant-REAL']);
  await run(`echo mine > kept; cosmic -e 'assert(require("cosmic.fs").write("big", string.rep("\\0\\1\\255x", 5000000)))'`);
  const sum = (await run('sha256sum big kept')).split('\n').slice(0, 2);
  // The person ends the ask.
  await verified(false); await press(); await page.waitForFunction(() => /Not locked/.test(document.body.innerText)); same('nothing changed', await names(), ['keys.json', 'machine']);
  await verified(true);
  // Cut short while it copies.
  await press(); for (let n = 0; n < 1000 && await size('locked') < 1e6; n++) await page.waitForTimeout(2);
  same('it was cut within the copy', await names(), ['keys.json', 'locked', 'machine']); await page.reload(); await ready();
  same('a cut lock is taken back', await names(), ['keys.json', 'machine']); same('its files', (await run('sha256sum big kept')).split('\n').slice(0, 2), sum);
  await page.evaluate(async () => { await (await navigator.storage.getDirectory()).getDirectoryHandle('ui', {create: true}); });
  await run('win run "while true; do echo tick; sleep 1; done"'); 
  const asks = () => page.evaluate(() => { const all = localStorage.asks; delete localStorage.asks; return all; }); await asks();
  let at = Date.now(), load, loads = 0; page.on('load', () => loads++); await press(); await page.waitForFunction(() => document.querySelector('.page > .line .tag').textContent.trim() === 'Locking'); await ready(); console.log('locked and opened in', Date.now() - at, 'ms');
  same('the first lock asks twice and does not reload', [await asks(), loads], ['create get ', 0]);
  const comes = page.context().waitForEvent('page'); await page.evaluate(url => { open(url, '_blank'); }, url); const second = await comes; await second.waitForFunction(() => /open in another tab/.test(document.body.innerText)); console.log('ok  a second tab says why'); await second.close();
  same('only the locked store', await names(), ['keys.json', 'locked', 'locked.json']); same('its files', (await run('sha256sum big kept')).split('\n').slice(0, 2), sum);
  const text = await kept(); same('the keys are sealed', [text.startsWith('cosmic keys 1'), text.includes('REAL')], [true, false]); await uses(); same('and used', signed.length, 2);
  await page.waitForTimeout(500); at = Date.now(); await page.reload(); await ready(); console.log('loaded and opened in', Date.now() - at, 'ms'); same('a load asks once', await asks(), 'get ');
  // Deletion that was cut short.
  await page.evaluate(async () => { await (await navigator.storage.getDirectory()).getDirectoryHandle('machine', {create: true}); });
  await verified(false); await page.waitForTimeout(500); load = page.waitForEvent('load'); await press(); await load; await page.waitForSelector('button:not([data-n])');
  same('what was left is gone', await names(), ['keys.json', 'locked', 'locked.json']); same('it says', await page.evaluate(() => document.body.innerText.split('\n').filter(Boolean).slice(0, 2)), ['Locked', 'Unlock']);
  await verified(true); await page.click('button:not([data-n])'); await ready(); same('its files', (await run('sha256sum big kept')).split('\n').slice(0, 2), sum);
});
