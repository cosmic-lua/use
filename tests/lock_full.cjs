// A lock that finds no room says so, and the machine starts again with all files.
require('./try.cjs')(async (page, url) => {
  const cdp = await page.context().newCDPSession(page); await cdp.send('WebAuthn.enable');
  await cdp.send('WebAuthn.addVirtualAuthenticator', {options: {protocol: 'ctap2', ctap2Version: 'ctap2_1', transport: 'internal', hasResidentKey: true, hasUserVerification: true, isUserVerified: true, hasPrf: true, automaticPresenceSimulation: true}});
  await page.goto(url); await page.waitForSelector('.body h1'); await page.waitForTimeout(1000);
  const used = await page.evaluate(async () => (await navigator.storage.estimate()).usage);
  await cdp.send('Storage.overrideQuotaForOrigin', {origin: url.slice(0, -1), quotaSize: used + 2e6});
  await page.locator('.page > .line .tag').first().evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| Lock'; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter');
  await page.waitForFunction(() => /not locked/.test(document.body.innerText)); const text = await page.evaluate(() => document.body.innerText); console.log(/no space for the copy/.test(text) ? 'ok ' : 'NOT', text.slice(0, 300));
  await cdp.send('Storage.overrideQuotaForOrigin', {origin: url.slice(0, -1)});
  await page.click('a:has-text("Reload the page")'); await page.waitForSelector('.body h1'); console.log('ok  it starts again');
});
