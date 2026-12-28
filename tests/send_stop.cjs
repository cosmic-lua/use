// Send and Now from any window, and Stop that ends only a turn. The model is a script here, everything else is real.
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
    if (/sleep/.test(it)) return call('run', {line: 'echo begun; sleep 20; echo over'});
    if (/hang/.test(it)) { await new Promise(done => setTimeout(done, 15000 * (process.env.SLOW ?? 1))); return say('too late'); }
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
  const doing = async () => (await page.locator('.window .says').allInnerTexts()).filter(one => one);
  const end = async (name, count) => (await text(name)).split('\n').filter(one => one.trim() && !/ago$|^\d{4}-|^now$/.test(one)).slice(-count);
  await line('home.md', `OpenRouter ${MODEL}`); await page.waitForSelector('input.secret'); await wait(300); same('it needs a key', await doing(), ['blocked: needs a key']);
  await page.locator('input.secret').fill('sk-or-v1-0123456789abcdef'); await page.keyboard.press('Enter'); await page.waitForSelector('text=answers here');
  const Send = 'ControlOrMeta+Enter', Now = 'ControlOrMeta+Shift+Enter', plan = () => win('+Plan').locator('textarea').inputValue(), heard = () => told.filter(one => one.startsWith('user')).at(-1);
  await line('home.md', '+Plan'); await win('+Plan').waitFor(); await wait(400); same('any name with a plus', await win('+Plan').locator('.status').innerText(), 'to +OpenRouter');
  same('the cursor is there', await page.evaluate(() => document.activeElement.className), 'typed'); await win('+Plan').locator('textarea').click(); await page.keyboard.type('sleep please'); await wait(200); await page.keyboard.press(Send); await wait(1200); same('works', (await doing()).includes('working'), true);
  let from = Date.now(); await page.keyboard.type('do this now'); await page.keyboard.press(Now); await page.keyboard.type('next'); while (!/do this now/.test(heard()) && Date.now() - from < 9000) await wait(50); console.log('   a command, ms', Date.now() - from); same('Now stops a command', Date.now() - from < 2500, true); same('goes on typing', await plan(), 'next'); await wait(400); console.log('  ', told.slice(-3).join('\n   '));
  await page.keyboard.press('Control+a'); await page.keyboard.type('hang'); await page.keyboard.press(Send); await wait(800); from = Date.now(); await page.keyboard.type('and now this'); await page.keyboard.press(Now); while (!/and now this/.test(heard()) && Date.now() - from < 9000) await wait(50); console.log('   a request, ms', Date.now() - from); same('Now stops the model', Date.now() - from < 2500, true); await wait(400);
  await page.keyboard.type('sleep again'); await page.keyboard.press(Send); await wait(900); await word('+OpenRouter', 'Stop'); await wait(1000); same('Stop ends the turn', (await doing()).includes('idle'), true); same('says so', (await end('+OpenRouter', 1))[0], 'stopped'); console.log((await text('+OpenRouter')).slice(-300));
  await line('+OpenRouter', 'are you there'); await wait(900); same('it goes on', /are you there/.test(heard()), true);
  await win('+Plan').locator('textarea').fill('one two three'); await win('+Plan').locator('textarea').evaluate(it => { it.focus(); it.setSelectionRange(4, 7); it.dispatchEvent(new Event('select')); }); await wait(100); await page.keyboard.press(Send); await wait(900); same('what is selected', [/\n\ntwo$/.test(heard()), await plan()], [true, 'one  three']);
  await win('home.md').locator('.body p').first().click({clickCount: 2}); await wait(250); await page.keyboard.press('ControlOrMeta+Shift+Enter'); await wait(900); console.log('  ', JSON.stringify(heard()));
  await word('+OpenRouter', 'Stop'); await wait(700); same('Stop ends an idle agent', (await doing()).includes('idle'), false); await line('+OpenRouter', 'back again'); await wait(2500); same('and it begins again', /back again/.test(heard()), true);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
