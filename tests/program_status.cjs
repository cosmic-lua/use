// The Program Status Protocol (OSC 7501): what a program prints about its work shows in its tag, on the number of its column, in `win ls` and in `ID/state`.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})}).first();
  const run = async (name, words) => { await win(name).locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const until = (name, words) => page.waitForFunction(([name, words]) => [...document.querySelectorAll('.window')].some(it => it.querySelector('.tag').textContent.startsWith(name + ' ') && it.querySelector('.says').textContent === words), [name, words], {timeout: 9000}).then(() => console.log('ok', name, 'shows', words), async () => { bad++; console.log('NOT', name, 'shows', words, '\n   is    ', await win(name).locator('.says').textContent().catch(() => 'no window')); });
  const number = n => page.evaluate(n => { const it = document.querySelectorAll('.numbers > *')[n - 1]; return [it.dataset.state, it.offsetWidth, it.ariaLabel]; }, n);
  const file = async (name, text) => { await run('home.md', `echo ${Buffer.from(text).toString('base64')} | base64 -d > ${name}; echo ${name} is there`); await page.waitForFunction(name => [...document.querySelectorAll('textarea')].some(one => one.value.includes(`${name} is there`)), name); await wait(300); };
  const body = name => win(name).locator('textarea').inputValue(), b64 = text => Buffer.from(text).toString('base64');
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);

  same('the page has loaded, so its sign of work is away', await page.locator('.page > .orbit').isVisible(), false);
  // A script waits for a file before each step, so that the test sees each state.
  const step = n => `while [ ! -e go${n} ]; do sleep 0.1; done`;
  await file('job.sh', ['echo begins', 'win state working 40% "Pushing <b>image</b>"', step(1), 'win state blocked "Which one?"', step(2), 'win state error "No room"', step(3), 'win state idle', step(4), 'win state done "Pushed"', 'echo ends'].join('\n'));
  await run('home.md', 'win run --column 3 sh job.sh'); await until('+sh', 'working 40%: Pushing <b>image</b>');
  same('the report is not output', await body('+sh'), 'begins\n'); same('the number shows it', await number(3), ['working', 22, 'Column 3, working']); same('its tag shows it', await win('+sh').locator('.line > .orbit').evaluate(it => it.checkVisibility()), true);
  const go = n => run('home.md', `echo > go${n}`);
  await go(1); await until('+sh', 'blocked: Which one?'); same('blocked', await number(3), ['blocked', 22, 'Column 3, blocked']); await page.keyboard.press('Control+.'); await page.waitForFunction(() => document.querySelectorAll('.numbers > *')[2].classList.contains('seen')); same('the sign stays in view', (await number(3)).slice(0, 2), ['blocked', 22]); await page.keyboard.press('Control+,'); await wait(300);
  await go(2); await until('+sh', 'error: No room'); same('error', (await number(3)).slice(0, 2), ['error', 22]);
  await go(3); await until('+sh', 'idle'); same('idle has no sign', (await number(3)).slice(0, 2), ['', 22]);
  await go(4); await until('+sh', 'done: Pushed'); await wait(500); same('a result stays when the program has ended', [await number(3), await body('+sh')], [['done', 22, 'Column 3, done'], 'begins\nends\n']);
  await page.locator('.numbers > *').nth(2).click(); await wait(400); await win('+sh').locator('textarea').click(); await until('+sh', '');

  // What the protocol says about odd reports. `say` prints bytes as they stand.
  const osc = (body, end = '\\033\\\\') => `\\033]7501;${body}${end}`;
  const plain = one => Object.entries(one).sort();
  const state = async (what, parts, wanted, shown = '') => {
    await file('odd.sh', parts.map(one => `printf '${one}'`).join('\nsleep 0.2\n') + '\nsleep 0.3\nwin cat $WINDOWID/state > odd.json\n');
    await run('home.md', 'rm -f odd.json; win run --column 2 sh odd.sh; while [ ! -s odd.json ]; do sleep 0.1; done; cat odd.json; echo read'); await page.waitForFunction(() => [...document.querySelectorAll('textarea')].some(one => /^\[.*\]\nread/.test(one.value)), null, {timeout: 15000});
    const said = await page.evaluate(() => [...document.querySelectorAll('textarea')].map(one => one.value).find(one => /^\[.*\]\nread/.test(one)).split('\n')[0]);
    const its = await page.evaluate(() => [...document.querySelectorAll('.window')].filter(it => /^\+sh\d* /.test(it.querySelector('.tag').textContent)).map(it => it.querySelector('textarea')?.value ?? ''));
    same(what, [JSON.parse(said).map(plain), shown === '' || its.includes(shown)], [wanted.map(plain), true]);
    for (const one of await page.locator('.window').filter({has: page.locator('.tag', {hasText: /^\+(sh|rm)\d* /})}).all().then(all => all.reverse())) { await one.locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| Del'; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter'); await wait(150); }
  };
  await state('a report in three parts', ['one\\033', ']7501;state=wor', `king:msg=${b64('é')}\\033`, '\\\\two'], [{state: 'working', msg: 'é'}], 'onetwo');
  await state('BEL ends it, and spaces and unknown keys do not matter', [osc(' state = working : new=1 : progress=101', '\\007')], [{state: 'working'}]);
  await state('a wrong report changes nothing', [osc('state=working'), osc('state=busy'), osc('state=done:msg=A'), osc(`state=done:msg=${b64('a\nb')}`), osc('state=done:id=a//b')], [{state: 'working'}]);
  await state('a report replaces the one before', [osc(`state=blocked:kind=auth:msg=${b64('Sign in')}`), osc('state=working:kind=auth')], [{state: 'working'}]);
  await state('tasks', [osc('state=done:id=a/1'), osc('state=working:id=a'), osc(`state=blocked:id=b:kind=question:title=${b64('Tests')}`)], [{state: 'blocked', id: 'b', kind: 'question', title: 'Tests'}, {state: 'done', id: 'a/1'}, {state: 'working', id: 'a'}]);
  await state('clear takes the tasks below too', [osc('state=working:id=a'), osc('state=working:id=a/1'), osc('state=working:id=ab'), osc('state=clear:id=a')], [{state: 'working', id: 'ab'}]);
  await state('a wrong id does not change the program itself', [osc('state=working'), osc('state=done:id=a b')], [{state: 'working'}]);
  await state('a reset removes all', ['x\\033cy', osc('state=working:id=a'), '\\033c', osc('state=idle')], [{state: 'idle'}], 'xy');
  await state('another sequence is output', ['x\\033]7502;a\\007y', osc('state=idle')], [{state: 'idle'}]);
  // A report before the first output, from inside a pipe, and a result that the person sees and leaves.
  await run('home.md', 'List'); await page.waitForFunction(() => [...document.querySelectorAll('.tag')].some(one => one.textContent.startsWith('+List')));
  const listed = words => page.waitForFunction(words => [...document.querySelectorAll('.window')].find(it => it.querySelector('.tag').textContent.startsWith('+List')).querySelector('.body').textContent.includes(words), words, {timeout: 9000}).then(() => console.log('ok List shows', words), () => { bad++; console.log('NOT List shows', words); });
  await file('early.sh', ['x=$(win state working 5% early; echo out)', 'sleep 0.5', 'echo $x', step(5), 'win state done ready', 'sleep 30'].join('\n')); await run('home.md', 'sh early.sh'); await until('+sh', 'working 5%: early');
  await wait(900); same('the report is not in the pipe', await body('+sh'), 'out\n'); await go(5); await until('+sh', 'done: ready'); await listed('done: ready');
  await win('+sh').locator('textarea').click(); await until('+sh', 'idle'); await listed('idle');
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
