// An agent shows the steps of its task in its transcript, and the person changes one. The model is a script here, everything else is real.
const fs = require('fs');
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms), MODEL = process.env.MODEL ?? 'google/gemini-helium';
  const cors = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*'};
  const ends = fs.readFileSync(__dirname + '/data/endpoints.got', 'utf8').replace(/\n200 .*$/s, '');
  const say = text => ({content: text}), call = (name, args) => ({content: null, tool_calls: [{index: 0, id: 'c' + Math.random().toString(36).slice(2), type: 'function', function: {name, arguments: JSON.stringify(args)}}]});
  /** What the script says: the coordinator starts three agents, asks each of them, and then reports. */
  const calls = all => ({content: null, tool_calls: all.map(([name, args], index) => ({index, id: 'c' + Math.random().toString(36).slice(2), type: 'function', function: {name, arguments: JSON.stringify(args)}}))});
  const words = one => (typeof one.content === 'string' ? one.content : (one.content ?? []).map(it => it.text ?? '').join('\n')).split('\n\n(The time')[0];
  const told = [], todo = steps => call('todo', {steps});
  const think = async (message, messages) => {
    const it = words(message); told.push(it); const turn = messages.slice(messages.findLastIndex(one => one.role === 'user')), n = turn.filter(one => one.role === 'tool').length;
    await new Promise(done => setTimeout(done, 1200 * (process.env.SLOW ?? 1)));
    if (/The person changed your todo list/.test(it)) return say('I see your change.');
    if (/^A second/.test(words(turn[0]))) return n === 0 ? todo('[~] Other') : say('Second.');
    if (!/^Do it/.test(words(turn[0]))) return say('Understood.');
    return [() => todo('[~] Read `a/b\\c`\n[ ] Add the view\n[ ] Test it'), () => call('run', {line: 'echo hi'}), () => todo('- [x] Read `a/b\\c`\n- [~] Add the view\n- [ ] Test it'), () => call('run', {line: 'sleep 2'}), () => todo('[x] Read `a/b\\c`\n[x] Add the view\n[~] Test it'), () => say('All done.')][n]?.() ?? say('More.');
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
  const says = () => win('+OpenRouter').locator('.says').textContent();
  const steps = (n = 0) => win('+OpenRouter').locator('.body form[data-view=todo]').nth(n).locator('.step').evaluateAll(all => all.map(it => `${it.dataset.state} ${it.textContent}`));
  const until = async (what, does, wanted) => { for (let n = 0; n < 150 && JSON.stringify(await does()) !== JSON.stringify(wanted); n++) await wait(60); same(what, await does(), wanted); };
  await line('home.md', `OpenRouter ${MODEL}`); await page.waitForSelector('input.secret'); await page.locator('input.secret').fill('sk-or-v1-0123456789abcdef'); await page.keyboard.press('Enter'); await page.waitForSelector('text=answers here');
  await line('+OpenRouter', 'Do it');
  await until('the list', steps, ['working Read a/b\\c', 'waiting Add the view', 'waiting Test it']); await until('the present step at the tag', says, 'working 0%: Read `a/b\\c`');
  await until('changes in its place', steps, ['done Read a/b\\c', 'working Add the view', 'waiting Test it']); await until('and at the tag', says, 'working 33%: Add the view');
  // The person sets the last step to done, while the agent works on the second one.
  await win('+OpenRouter').locator('.step input').nth(2).click(); await until('a click', steps, ['done Read a/b\\c', 'working Add the view', 'done Test it']);
  await until('the agent hears it', () => told.some(it => /The person changed your todo list[^]*\[x\] Test it/.test(it)), true); await until('its answer', () => win('+OpenRouter').locator('.body').evaluate(it => it.textContent.includes('I see your change.')), true);
  await until('nothing is in progress after the turn', steps, ['done Read a/b\\c', 'waiting Add the view', 'done Test it']); same('one list', await win('+OpenRouter').locator('form[data-view=todo]').count(), 1);
  await line('+OpenRouter', 'A second task'); await until('a new list for a new task', () => steps(1), ['working Other']); same('the first one stays', await steps(), ['done Read a/b\\c', 'waiting Add the view', 'done Test it']);
  if (process.env.SHOT) { await page.screenshot({path: process.env.SHOT}); }
  // A script.
  await line('home.md', "for n in 1 2; do win todo '[x] Build' \"[~] Push $n\" Test; sleep 1; done"); await page.waitForFunction(() => /Push 2/.test([...document.querySelectorAll('.window')].at(-1).textContent + document.querySelector('.page').textContent)); await wait(500);
  same('win todo', await page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+for/})}).locator('.step').evaluateAll(all => all.map(it => `${it.dataset.state} ${it.textContent}`)), ['done Build', 'working Push 2', 'waiting Test']);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
