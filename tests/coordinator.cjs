// One agent starts three others in column 3, which is out of view, and works through them. The model is a script here, everything else is real.
const fs = require('fs');
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms), MODEL = process.env.MODEL ?? 'google/gemini-helium';
  const cors = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*'};
  const ends = fs.readFileSync(__dirname + '/data/endpoints.got', 'utf8').replace(/\n200 .*$/s, '');
  const say = text => ({content: text}), call = (name, args) => ({content: null, tool_calls: [{index: 0, id: 'c' + Math.random().toString(36).slice(2), type: 'function', function: {name, arguments: JSON.stringify(args)}}]});
  /** What the script says: the coordinator starts three agents, asks each of them, and then reports. */
  const calls = all => ({content: null, tool_calls: all.map(([name, args], index) => ({index, id: 'c' + Math.random().toString(36).slice(2), type: 'function', function: {name, arguments: JSON.stringify(args)}}))});
  const words = one => (typeof one.content === 'string' ? one.content : (one.content ?? []).map(it => it.text ?? '').join('\n')).split('\n\n(The time')[0];
  const think = async (message, messages) => {
    const it = words(message);
    if (message.role === 'tool') {
      const ids = it.match(/^[a-z0-9]{5}$/gm) ?? [];
      if (ids.length === 3) return calls(ids.map((id, n) => ['ask', {name: id, words: `Subtask ${n + 1}`}]));
      return say(`Summary: ${messages.slice(messages.findLastIndex(one => one.role === 'assistant') + 1).map(words).join(', ')}`);
    }
    if (/Subtask (\d)/.test(it)) { await new Promise(done => setTimeout(done, 1500 * (process.env.SLOW ?? 1))); return say(`Result ${it.match(/Subtask (\d)/)[1]}`); }
    if (/three agents/.test(it)) return calls([['run', {line: `for n in 1 2 3; do win run -i --column 3 OpenRouter ${MODEL}; done; sleep 3`}]]);
    return say('Understood.');
  };
  await page.context().route('https://openrouter.ai/**', async route => {
    const request = route.request(); if (request.method() === 'OPTIONS') return route.fulfill({status: 204, headers: cors});
    if (!request.postData()) return route.fulfill({status: 200, headers: {...cors, 'content-type': 'application/json'}, body: ends});
    const asks = JSON.parse(request.postData()), messages = asks.messages; let last = messages.at(-1);
    const delta = await think(last, messages), chunk = more => `data: ${JSON.stringify({id: 'g', object: 'chat.completion.chunk', model: asks.model, ...more})}\n\n`, reason = delta.tool_calls ? 'tool_calls' : 'stop';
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
  await line('home.md', `OpenRouter ${MODEL}`); await page.waitForSelector('input.secret'); await page.locator('input.secret').fill('sk-or-v1-0123456789abcdef'); await page.keyboard.press('Enter'); await page.waitForSelector('text=answers here');
  const layout = () => page.evaluate(() => [...document.querySelectorAll('.column')].map(it => [...it.querySelectorAll('.window .tag')].map(it => it.textContent.split(' ')[0]).sort().join(' ')).join(' / ')), seen = () => page.evaluate(() => [...document.querySelectorAll('.numbers > .seen')].map(it => it.textContent).join());
  await line('+OpenRouter', 'Use three agents for this.'); await page.waitForFunction(() => document.body.textContent.includes('Summary:'), null, {timeout: 40000}); await wait(800);
  same('the agents stand in column 3', await layout(), 'home.md / +OpenRouter / +OpenRouter2 +OpenRouter3 +OpenRouter4'); same('which stays out of view', await seen(), '1,2');
  same('the coordinator has all results', (await end('+OpenRouter', 1))[0], 'Summary: Result 1, Result 2, Result 3'); same('the result waits for the person, and the others are idle', await doing(), ['done', 'idle', 'idle', 'idle']);
  await page.keyboard.press('Control+3'); await wait(900); same('the person looks at them', await seen(), '2,3');
  await win('+OpenRouter3').locator('.tag').click(); await line('+OpenRouter3', 'Do it another way.'); await wait(2500); same('and tells one what to do', await end('+OpenRouter3', 2), ['Do it another way.', 'Understood.']);
  await page.screenshot({path: `${process.env.PICTURES ?? '/tmp'}/coordinator_done.png`});
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
