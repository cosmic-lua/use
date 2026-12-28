// An agent that watches +Notes gets a new note by itself, and Undo works after a reload. The test plays the model.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms), asked = [], call = (name, args) => ({functionCall: {id: `c${asked.length}`, name, args}, thoughtSignature: 'c2ln'});
  await page.context().route('https://generativelanguage.googleapis.com/**', async route => {
    const request = route.request(), cors = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*'};
    if (request.method() === 'OPTIONS') return route.fulfill({status: 204, headers: cors});
    if (request.method() === 'GET') return route.fulfill({status: 200, headers: {...cors, 'content-type': 'application/json'}, body: JSON.stringify({name: 'models/gemini-helium', inputTokenLimit: 1000000, outputTokenLimit: 65536})});
    asked.push(JSON.parse(request.postData()).contents);
    const part = [call('watch', {name: '+notes'}), {text: 'I watch.'}, call('change', {name: 'home.md', old: 'A tag is text.', new: 'A tag is only text.'}), {text: 'Changed.'}][asked.length - 1] ?? {text: 'More.'};
    return route.fulfill({status: 200, headers: {...cors, 'content-type': 'text/event-stream'}, body: `data: ${JSON.stringify({candidates: [{content: {role: 'model', parts: [part]}, finishReason: 'STOP', index: 0}], usageMetadata: {promptTokenCount: 10, candidatesTokenCount: 5, totalTokenCount: 15}, modelVersion: 'gemini-helium'})}\r\n\r\n`});
  });
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  const word = async (name, what) => { await win(name).first().locator('.tag').evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); };
  await page.goto(url); await page.waitForSelector('.body h1');
  await line('home.md', 'Gemini'); await page.waitForSelector('input.secret'); await page.locator('input.secret').fill('AIzaSyA0123456789abcdefghijk'); await page.keyboard.press('Enter');
  await page.waitForSelector('text=answers here'); await line('+Gemini', 'watch my notes'); await page.waitForSelector('text=I watch.');
  await win('home.md').locator('.body p').nth(2).dblclick({position: {x: 30, y: 8}}); await wait(80); await page.keyboard.type('say only'); await page.keyboard.press('Enter');
  await page.waitForSelector('text=Changed.'); await wait(400); console.log('came by itself:', JSON.stringify(asked[2].at(-1)));
  const has = () => win('home.md').locator('.body').innerText().then(text => text.includes('A tag is only text.')); console.log('changed', await has(), await tags());
  await page.reload(); await page.waitForSelector('text=Changed.'); await wait(300); await word('home.md', 'Undo'); await wait(500); console.log('undone after a reload', !(await has()), await tags());
  // Read leaves the notes there, and Take empties the window.
  const said = () => JSON.stringify(asked.at(-1).at(-1)).slice(0, 330);
  await word('+Gemini', 'Read'); await page.waitForSelector('text=which is empty'); console.log('nothing is asked for no notes:', asked.length);
  await win('home.md').locator('.body p').nth(1).dblclick({position: {x: 30, y: 8}}); await wait(80); await page.keyboard.type('is it so'); await page.keyboard.press('Enter'); await wait(4000); console.log('asked', asked.length, said());
  // Times: whole in the text, short in what shows.
  await win('+Gemini').locator('.tag').first().click({position: {x: 5, y: 5}}).catch(() => {}); const times = () => win('+Gemini').locator('time').evaluateAll(all => all.map(one => [one.textContent, one.dataset.short, one.title, getComputedStyle(one, '::after').content])); const all = await times(); console.log('times', all.length, JSON.stringify(all.at(-1)));
  await win('home.md').locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(`printf '${[40, 300, 7500, 200000, 1000000, 40000000, -400].map(n => `x ${new Date(Date.now() - n * 1000).toISOString().replace(/\.\d+/, '')} y home.md:5 z`).join('\\n\\n')}' > t.md; win plumb t.md`); await page.keyboard.press('Enter'); await win('t.md').waitFor({timeout: 15000}); await wait(600);
  console.log('short', await win('t.md').locator('time').evaluateAll(all => all.map(one => one.dataset.short)), 'links', await win('t.md').locator('a').count());
  await win('t.md').locator('time').nth(1).evaluate(it => { const range = new Range(); range.setStartBefore(it); range.setEndAfter(it.nextSibling); getSelection().removeAllRanges(); getSelection().addRange(range); }); console.log('a selection has', await page.evaluate(() => getSelection().toString()));
  await page.evaluate(() => getSelection().removeAllRanges()); await win('t.md').locator('time').nth(2).evaluate(it => it.click()); console.log('after a click', await win('t.md').locator('time').nth(2).getAttribute('data-short'));
});
