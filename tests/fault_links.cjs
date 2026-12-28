// A fault that an app prints is a link to its line, from any folder.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const said = async (words, name, ms = 1300) => { await line('home.md', words); await wait(ms); return win(name).first().locator('textarea').inputValue(); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const file = text => `echo ${Buffer.from(text).toString('base64')} | base64 -d`;
  const CLOCK = `local Clock = require("cosmic.clock")\nlocal Link = require("lib.link")\nprint(Clock.ms(1), arg[1] or "")\nassert(Link.write("page/status", "14:46 · **b** [Stop](<!echo pressed>)"))\n`;
  await said(`mkdir -p apps/Bad proj; ${file('local y = 1\nlocal x: integer = "a"\nprint(x, y)\n')} > apps/Bad/main.tl; echo k`, '+mkdir');
  await line('home.md', 'cd proj; Bad'); await wait(1500); 
  console.log('  ', (await win('+cd').locator('textarea').inputValue()).split('\n')[0]);
  await win('+cd').locator('textarea').click({position: {x: 40, y: 8}, modifiers: ['ControlOrMeta']}); await win('apps/Bad/main.tl').waitFor(); await wait(400);
  same('its line', await win('apps/Bad/main.tl').locator('textarea').evaluate(it => it.value.slice(it.selectionStart, it.selectionEnd)).then(text => text.trim() || 'none'), 'local x: integer = "a"');
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
