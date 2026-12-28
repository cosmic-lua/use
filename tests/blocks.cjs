// Blocks that a view draws: form, meter and chart, their state in the text, values in a press, a view of the person.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms);
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.\/]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const put = (name, text) => line('home.md', `echo '${Buffer.from(text).toString('base64')}' | base64 -d > ${name}`);
  const source = `# Run\n\n\`\`\`form\ntask: fix flakes\nmodel: (x) opus ( ) haiku\nkeep: [ ]\n\`\`\`\n\n\`\`\`meter\ntests 3/4\n\`\`\`\n\n\`\`\`chart\na 1\nb 3\n\`\`\`\n\n\`\`\`text\nplain\n\`\`\`\n\n[Go](<!echo "$task/$model/$keep">)\n`;
  await put('f.md', source); await wait(600); await line('home.md', 'f.md'); let from = Date.now();
  const f = win('f.md'); await f.locator('.block input').first().waitFor(); console.log('   first drawing, ms', Date.now() - from); await wait(200);
  same('three blocks', await f.locator('.block').count(), 3); same('code stays code', await f.locator('pre').innerText().then(it => it.trim()), 'plain'); same('bars', await f.locator('.chart .bar').count(), 2);
  const field = f.locator('.block input:not([type])');
  await field.click(); await page.keyboard.press('End'); from = Date.now(); await page.keyboard.type(' and more words here', {delay: 15});
  same('typed', await field.inputValue(), 'fix flakes and more words here'); same('keeps the focus', await field.evaluate(it => it === document.activeElement), true);
  await f.locator('input[type=radio]').nth(1).click(); await f.locator('input[type=checkbox]').click(); await wait(300);
  same('chosen', [await f.locator('input[type=radio]').nth(1).isChecked(), await f.locator('input[type=radio]').nth(0).isChecked(), await f.locator('input[type=checkbox]').isChecked()], [true, false, true]);
  await field.click(); await page.keyboard.press('End'); await page.keyboard.type('!'); await f.locator('a', {hasText: 'Go'}).click(); await wait(900);
  same('a line has the values', (await page.locator('.window').allInnerTexts()).some(one => one.includes('fix flakes and more words here!/haiku/true')), true);
  // There and back again, faster than the program draws, and then once more with a text that it has drawn before.
  const radio = n => f.locator('input[type=radio]').nth(n); await radio(0).click(); await radio(1).click(); await wait(900); await radio(0).click(); await wait(900); await radio(1).click(); await wait(300); await f.locator('a', {hasText: 'Go'}).click(); await wait(900);
  same('the last choice counts', [await radio(1).isChecked(), (await win('+echo').first().innerText()).includes('/haiku/')], [true, true]);
  await line('f.md', 'Edit'); await wait(400);
  same('the text has it', await f.locator('textarea').inputValue().catch(() => ''), source.replace('fix flakes', 'fix flakes and more words here!').replace('(x) opus ( ) haiku', '( ) opus (x) haiku').replace('[ ]', '[x]'));
  await f.locator('textarea').evaluate(it => it.focus()); await line('f.md', 'Undo'); await wait(300); console.log('   after an undo:', JSON.stringify((await f.locator('textarea').inputValue()).split('\n')[3])); await line('f.md', 'View'); await wait(500);
  // Counter: the values come with the press.
  await line('home.md', 'Counter'); const c = page.locator('.window').filter({hasText: 'Count: '}); await c.locator('.block input').first().waitFor();
  await c.locator('input[type=radio]').nth(2).click(); await wait(150); await c.locator('a', {hasText: 'More'}).click(); await wait(500); await c.locator('a', {hasText: 'More'}).click(); await wait(500);
  same('Counter', [await c.locator('h1').innerText(), await c.locator('progress').getAttribute('value')], ['Count: 10', '0.5']);
  // A program that writes fast.
  await put('fast.sh', "win write ctl view\nfor i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do printf '```meter\\nn %s/20\\n```\\n' $i | win write body; done\nsleep 30\n"); await wait(400); await line('home.md', 'win run sh fast.sh'); await win('+sh').locator('progress[value="1"]').waitFor({timeout: 30_000}).catch(() => {});
  same('the last one shows', await win('+sh').locator('progress').getAttribute('value').catch(() => null), '1');
  // A view of the person, with a fault and then without.
  await put('views/big.tl', 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text + 1 }\nend\n'); await put('g.md', '```big\nhello\n```\n\n```meter\nx 1/2\n```\n'); await wait(900); await line('home.md', 'g.md'); await wait(1800);
  same('a fault shows, the others go on', [/views\/big\.tl/.test(await win('g.md').locator('.fault').innerText().catch(() => '')), await win('g.md').locator('progress').count()], [true, 1]);
  await put('views/big.tl', 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text:upper() }\nend\n'); await wait(2500);
  same('right again', (await win('g.md').locator('.block').first().innerText()).trim(), 'HELLO');
  // The clock.
  await line('home.md', 'win run Clock'); await wait(1800); const status = () => page.locator('.status').first().innerText(); console.log('   the clock:', JSON.stringify(await page.locator('.status').allInnerTexts()));
  await line('home.md', 'List'); await win('+List').locator('li', {hasText: 'Clock'}).locator('a', {hasText: 'Show'}).click(); await wait(700); const k = page.locator('.window').filter({has: page.locator('.block input[value="America/Los_Angeles"]')}); await k.locator('input[type=radio]').nth(1).click(); await k.locator('input[type=checkbox]').click(); await wait(1000);
  same('the clock as the form says', (await page.locator('.status').allInnerTexts()).some(one => /\d\d:\d\d:\d\d$/.test(one)), true);
  process.exitCode = bad ? 1 : 0;
});
