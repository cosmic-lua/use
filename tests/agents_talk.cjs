// Two agents that ask one another. The model is a script here, everything else is real.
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
  const doing = async () => (await page.locator('.window .says').allInnerTexts()).filter(one => one);
  const end = async (name, count) => (await text(name)).split('\n').filter(one => one.trim() && !/ago$|^\d{4}-|^now$/.test(one)).slice(-count);
  await line('home.md', `OpenRouter ${MODEL}`); await page.waitForSelector('input.secret'); await wait(300); same('it needs a key', await doing(), ['blocked: needs a key']);
  await page.locator('input.secret').fill('sk-or-v1-0123456789abcdef'); await page.keyboard.press('Enter'); await page.waitForSelector('text=answers here');
  await line('home.md', `win run OpenRouter ${MODEL}`); await win('+OpenRouter2').waitFor(); await wait(2000); same('two of them', await doing(), ['idle', 'idle']);
  await line('+OpenRouter', 'ask it'); await wait(1300); same('both work', await doing(), ['working', 'working']); await wait(2500);
  same('the answer', await end('+OpenRouter', 2), ['asked +OpenRouter2: What is the secret word?', 'It says: heron']); same('who asked', await end('+OpenRouter2', 2), ['+OpenRouter: What is the secret word?', 'heron']);
  await line('+OpenRouter', 'cross'); await wait(5000);
  console.log((await text('+OpenRouter')).slice(-700)); console.log('--- 2\n' + (await text('+OpenRouter2')).slice(-500)); same('nothing hangs', await doing(), ['done', 'idle']);
  same('its answer comes later', (await end('+OpenRouter', 1))[0], 'Late: It says: I am the first.');
  console.log(told.join('\n')); console.log(bad ? `FAILED ${bad}` : 'all ok');
});
