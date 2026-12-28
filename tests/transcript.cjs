// Notes that the person writes and sends to an agent, and the scrolling of its window. The model is a script here, everything else is real.
const fs = require('fs');
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms), MODEL = process.env.MODEL ?? 'google/gemini-helium';
  let asked = 0;
  const cors = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*'}, told = [];
  const ends = fs.readFileSync(__dirname + '/data/endpoints.got', 'utf8').replace(/\n200 .*$/s, '');
  const say = text => ({content: text}), call = (name, args) => ({content: null, tool_calls: [{index: 0, id: 'c' + Math.random().toString(36).slice(2), type: 'function', function: {name, arguments: JSON.stringify(args)}}]});
  let n = 0; const steps = [call('run', {line: 'echo one'}), call('run', {line: 'echo two'}), call('read', {name: 'home.md', first: 1, last: 9}), call('read', {name: 'none.md'}), call('run', {line: 'sleep 1; echo `x`'}), say('Here is **what** I did.')];
  const think = async message => { told.push(1); const text = typeof message.content === 'string' ? message.content : message.content.map(one => one.text ?? '').join('\n'); if (/^go/.test(text)) n = 0; else if (/^single/.test(text)) n = 2; else if (/^slow/.test(text)) return call('run', {line: 'sleep 9'}); if (/^single/.test(text)) { n = 5; return call('run', {line: 'echo a long line that goes on and on and on, so that it does not fit in one row of the window at all, not even nearly'}); } await new Promise(done => setTimeout(done, 400 * (process.env.SLOW ?? 1))); return steps[n++] ?? say('ok'); };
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
  await line('home.md', `printf 'column: tag New\\nagent: tag Read Take Model Effort Key\\nagent: model opus\\n' > settings.txt`); await wait(700);
  await line('home.md', `OpenRouter ${MODEL}`); await page.waitForSelector('input.secret'); await wait(300); same('it needs a key', await doing(), ['blocked: needs a key']);
  await page.locator('input.secret').fill('sk-or-v1-0123456789abcdef'); await page.keyboard.press('Enter'); await page.waitForSelector('text=answers here');
  const agent = win('+OpenRouter').first(), folds = agent.locator('details.fold');
  await page.setViewportSize({width: 1500, height: 900});
  await line('+OpenRouter', 'go');  await folds.first().locator('.now').filter({hasText: 'sleep'}).waitFor();
  same('it works', [await agent.evaluate(it => it.classList.contains('works')), await agent.locator('.body').evaluate(it => getComputedStyle(it, '::after').content), await folds.first().locator('.all').isVisible()], [true, '"…"', false]);
  await folds.first().locator('summary').click();
  await agent.locator('text=Here is what').waitFor(); await wait(400); same('open stays open', await folds.first().evaluate(it => it.open), true);
  same('all lines', (await folds.first().locator('.stack').innerText()).split('\n').map(it => it.trim()).filter(Boolean).length, 5);
  same('the line', await folds.first().locator('summary').innerText(), 'ran 3 commands, read home.md:1,9, 1 failed'); same('it is over', await agent.locator('.body').evaluate(it => getComputedStyle(it, '::after').content), 'none');
  await folds.first().locator('summary').click(); same('closed', await folds.first().evaluate(it => it.open), false);
  await line('+OpenRouter', 'single'); await folds.nth(1).waitFor(); await wait(1500); same('one long step opens too', [await folds.count(), await agent.locator('div.fold').count()], [2, 0]);
  await line('+OpenRouter', 'slow'); await wait(2500); await agent.locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Stop') + 1); }); await page.keyboard.press('Enter'); await page.locator('em:text("stopped")').waitFor(); 
  same('a short one has nothing to open', await agent.locator('div.fold').count(), 1); same('a word for notes', /\+Notes Read Take/.test(await agent.locator('.tag').innerText()), true); same('none yet', await win('+Notes').count(), 0); const asks = told.length;
  await word('+OpenRouter', '+Notes'); await win('+Notes').waitFor(); await wait(500); same('it is no line for the model', told.length, asks); await word('+OpenRouter', '+Notes'); await wait(400); same('only one', await win('+Notes').count(), 1);
  same('one time, no rules', await agent.locator('.body').evaluate(it => [it.querySelectorAll('time').length, it.querySelectorAll('hr').length]), [1, 0]);
  await wait(300); console.log(bad ? `FAILED ${bad}` : 'all ok');
});
