// Where new windows go, by the rules of Acme; the name of a file in a tag opens it; Read quotes the notes in the transcript.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms), asked = [];
  await page.context().route('https://generativelanguage.googleapis.com/**', async route => {
    const request = route.request(), cors = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*'};
    if (request.method() === 'OPTIONS') return route.fulfill({status: 204, headers: cors});
    if (request.method() === 'GET') return route.fulfill({status: 200, headers: {...cors, 'content-type': 'application/json'}, body: JSON.stringify({name: 'models/gemini-helium', inputTokenLimit: 1000000, outputTokenLimit: 65536})});
    asked.push(JSON.parse(request.postData()));
    return route.fulfill({status: 200, headers: {...cors, 'content-type': 'text/event-stream'}, body: `data: ${JSON.stringify({candidates: [{content: {role: 'model', parts: [{text: 'I read them.'}]}, finishReason: 'STOP', index: 0}], usageMetadata: {promptTokenCount: 10, candidatesTokenCount: 5, totalTokenCount: 15}, modelVersion: 'gemini-helium'})}\r\n\r\n`});
  });
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  const word = async (name, what) => { await win(name).first().locator('.tag').evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); };
  const where = async what => { await wait(500); console.log(what + '\n' + (await page.evaluate(() => [...document.querySelectorAll('.column')].map((column, n) => [...column.querySelectorAll('.window')].map(one => { const r = one.getBoundingClientRect(); return `   ${n + 1} ${one.querySelector('.tag').textContent.split(' ')[0]} y ${Math.round(r.top)} h ${Math.round(r.height)}`; }).join('\n')).join('\n')))); };
  await page.goto(url); await page.waitForSelector('.body h1'); await where('start');
  await line('home.md', 'echo one > a.md; echo two > b.md; seq 1 200 > long.txt; echo done'); await win('+echo').waitFor(); await where('output: a new column');
  await line('home.md', 'nosuch'); await where('errors: below the short output');
  await line('home.md', 'win plumb long.txt'); await where('long.txt: splits home.md');
  await line('long.txt', 'win plumb a.md'); await where('a.md: from long.txt');
  await line('a.md', 'win plumb b.md'); await where('b.md: into the blank space of a.md');
  await word('b.md', 'Del'); await where('b.md closed');
  await word('home.md', 'Del'); await where('home.md closed: the one below gets it');
  const top = page.locator('.page > .line > .tag'); await top.evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('|')); }); await page.keyboard.type('home.md nofile '); await wait(300);
  const at = async what => { await top.evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.lastIndexOf(what) + 1); }, what); await page.keyboard.press('Enter'); };
  await at('home.md'); await win('home.md').waitFor(); await where('the word home.md in the tag of the page');
  await line('home.md', 'Gemini'); await page.locator('input.secret').waitFor(); await page.locator('input.secret').fill('AIzaSyA0123456789abcdefghijk'); await page.keyboard.press('Enter'); await page.waitForSelector('text=answers here'); await where('an agent');
  await win('home.md').locator('.body p').nth(1).dblclick({position: {x: 30, y: 8}}); await wait(100); await page.keyboard.type('say **more**'); await page.keyboard.press('Enter'); await win('+Notes').waitFor(); await wait(300);
  await word('+Gemini', 'Read'); await page.waitForSelector('text=I read them.', {timeout: 8000}).catch(() => console.log('NO ANSWER')); await wait(400);
  console.log(await win('+Gemini').locator('.body').innerHTML()); console.log(JSON.stringify(asked.at(-1)?.contents.at(-1)));
});
