// Notes that the person writes and sends to an agent, and the scrolling of its window. The model is a script here, everything else is real.
const fs = require('fs');
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms), MODEL = process.env.MODEL ?? 'google/gemini-helium';
  let asked = 0;
  const cors = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*'}, told = [];
  const ends = fs.readFileSync(__dirname + '/data/endpoints.got', 'utf8').replace(/\n200 .*$/s, '');
  const say = text => ({content: text}), call = (name, args) => ({content: null, tool_calls: [{index: 0, id: 'c' + Math.random().toString(36).slice(2), type: 'function', function: {name, arguments: JSON.stringify(args)}}]});
  /** What the script says to the last message. */
  const think = async message => {
    const text = typeof message.content === 'string' ? message.content : message.content.map(one => one.text ?? '').join('\n'); told.push(`${message.role}: ${text.split('\n\n(The time')[0]}`);
    const it = text.split('\n\n(The time')[0];
    if (message.role === 'tool') return /^No answer yet/.test(it) ? say('It asks me first.') : say(`It says: ${it}`);
    if (/answers your message/.test(it)) return say(`Late: ${it.split('\n\n')[1]}`);
    if (/^From the program/.test(it)) {
      const words = it.split('\n\n').slice(1).join('\n\n');
      if (/secret/.test(words)) { await new Promise(done => setTimeout(done, 1500 * (process.env.SLOW ?? 1))); return say('heron'); }
      if (/crossed/.test(words)) return call('ask', {name: '+OpenRouter', words: 'who are you?'});
      if (/who are you/.test(words)) return say('I am the first.');
    }
    if (/long/.test(it)) return say(Array.from({length: 40}, (_, n) => `Line ${n} of a long answer.`).join('\n\n'));
    if (/slow/.test(it)) { await new Promise(done => setTimeout(done, 2500 * (process.env.SLOW ?? 1))); return call('run', {line: 'echo x'}); }
    if (/ask it/.test(it)) return call('ask', {name: '+OpenRouter2', words: 'What is the secret word?'});
    if (/cross/.test(it)) return call('ask', {name: '+OpenRouter2', words: 'crossed'});
    return say('ok');
  };
  await page.context().route('https://openrouter.ai/**', async route => {
    const request = route.request(); if (request.method() === 'OPTIONS') return route.fulfill({status: 204, headers: cors});
    if (!request.postData()) return route.fulfill({status: 200, headers: {...cors, 'content-type': 'application/json'}, body: ends});
    const asks = JSON.parse(request.postData()), messages = asks.messages; let last = messages.at(-1); asked++;
    const delta = await think(last), chunk = more => `data: ${JSON.stringify({id: 'g', object: 'chat.completion.chunk', model: asks.model, ...more})}\n\n`, reason = delta.tool_calls ? 'tool_calls' : 'stop';
    return route.fulfill({status: 200, headers: {...cors, 'content-type': 'text/event-stream'}, body: chunk({choices: [{index: 0, delta: {role: 'assistant', ...delta}, finish_reason: null}]}) + chunk({choices: [{index: 0, delta: {}, finish_reason: reason}], usage: {prompt_tokens: 10, completion_tokens: 5, total_tokens: 15}}) + 'data: [DONE]\n\n'});
  });
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const text = async name => { const it = win(name).first(); return (await it.locator('.body').isVisible()) ? it.locator('.body').innerText() : it.locator('.typed').inputValue(); };
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  const pick = async (name, word) => { await win(name).locator('.body').evaluate((it, word) => { const walk = document.createTreeWalker(it, NodeFilter.SHOW_TEXT); for (let node; (node = walk.nextNode());) { const at = node.data.indexOf(word); if (at < 0) continue; const range = new Range(); range.setStart(node, at); range.setEnd(node, at + word.length); getSelection().removeAllRanges(); getSelection().addRange(range); it.focus(); return; } }, word); await wait(80); };
  /** Waits until nothing more comes in the transcript. */
  const quiet = async (who = '+OpenRouter') => { let old = '', same = 0; for (let n = 0; n < 200 && same < 12; n++) { await wait(300); const now = await text(who); same = now === old && !busy() ? same + 1 : 0; old = now; } return old; };
  let open = 0; page.context().on('request', one => { if (one.url().includes('openrouter')) open++; }); page.context().on('requestfinished', one => { if (one.url().includes('openrouter')) open--; }); page.context().on('requestfailed', one => { if (one.url().includes('openrouter')) open--; });
  const busy = () => open > 0;
  const word = async (name, what) => { await win(name).first().locator('.tag').evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); };
  await page.goto(url); await page.waitForSelector('.body h1');
  let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const doing = async () => (await page.locator('.window :is(.says, .status)').allInnerTexts()).filter(one => one);
  const end = async (name, count) => (await text(name)).split('\n').filter(one => one.trim() && !/ago$|^\d{4}-|^now$/.test(one)).slice(-count);
  await line('home.md', `OpenRouter ${MODEL}`); await page.waitForSelector('input.secret'); await wait(300); same('it needs a key', await doing(), ['blocked: needs a key']);
  await page.locator('input.secret').fill('sk-or-v1-0123456789abcdef'); await page.keyboard.press('Enter'); await page.waitForSelector('text=answers here');
  const Send = 'ControlOrMeta+Enter', notes = () => win('+Notes').locator('textarea').inputValue(), last = name => win(name).locator('.body').evaluate(it => Math.round(it.scrollHeight - it.scrollTop - it.clientHeight));
  await line('home.md', '+Notes'); await win('+Notes').waitFor(); await wait(400); same('where it goes', await win('+Notes').locator('.status').innerText(), 'to +OpenRouter');
  await win('+Notes').locator('textarea').click(); await page.keyboard.type('first thing, long'); await wait(300); same('typed', await notes(), 'first thing, long');
  await page.keyboard.press(Send); await page.keyboard.type('second'); await wait(1200); same('goes on', await notes(), 'second'); same('sent', told.at(-1).split('\n\n')[1], 'first thing, long');
  same('a long answer is followed', await last('+OpenRouter') <= 1, true);
  await win('+OpenRouter').locator('.body').hover(); await page.mouse.wheel(0, -600); await wait(300); const from = await win('+OpenRouter').locator('.body').evaluate(it => it.scrollTop);
  await page.evaluate(() => 0); await line('home.md', 'win say +OpenRouter hello'); await wait(1500); same('not when away from the end', await win('+OpenRouter').locator('.body').evaluate(it => it.scrollTop), from);
  await win('+Notes').locator('textarea').click(); await page.keyboard.press('Control+End'); await page.keyboard.type(' slow'); await page.keyboard.press(Send); await page.keyboard.type('third'); await wait(700); same('it goes to the end for what I send', await last('+OpenRouter') <= 1, true); same('works', await doing(), ['working', 'to +OpenRouter'].sort().reverse());
  await page.keyboard.press(Send); await page.keyboard.type('fourth'); await wait(300); same('waits', (await doing()).includes('working: 1 waiting'), true); await wait(4000); same('all heard', (await doing()).includes('done'), true); same('third came', told.some(one => /\n\nthird$/.test(one)), true); same('fourth stays', await notes(), 'fourth');
  await page.keyboard.press('Control+z'); await wait(300); await page.keyboard.press('Control+z'); await wait(300); same('Undo brings back what was sent', await notes(), 'third'); await page.keyboard.press('Control+a'); await page.keyboard.press('Delete'); await wait(200);
  await win('home.md').locator('.body p').first().click({clickCount: 2}); await wait(250); await page.keyboard.type('explain'); await page.keyboard.press(Send); await wait(1500); console.log(JSON.stringify(told.at(-1))); same('a note goes at once', /explain/.test(told.at(-1)) && await notes() === '', true); same('the tag', await win('home.md').locator('.tag').innerText().then(it => it.split('|')[1].trim().slice(0, 7)), 'win say');
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
