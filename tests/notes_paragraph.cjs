// A note begins a new paragraph after words that somebody wrote in +Notes.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const said = async (words, name, ms = 1300) => { await line('home.md', words); await wait(ms); return page.locator('.window').filter({has: page.locator('.tag').filter({hasText: words.slice(0, 60)})}).filter({hasNot: page.locator('.tag', {hasText: /^home/})}).last().locator('textarea').inputValue(); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const file = text => `echo ${Buffer.from(text).toString('base64')} | base64 -d`;
  const CLOCK = `local Clock = require("cosmic.clock")\nlocal Link = require("lib.link")\nprint(Clock.ms(1), arg[1] or "")\nassert(Link.write("page/status", "14:46 · **b** [Stop](<!echo pressed>)"))\n`;
  const notes = () => win('+Notes').first().locator('textarea').inputValue();
  const give = async words => { await win('home.md').locator('.body p').first().click({clickCount: 2}); await wait(200); await page.keyboard.type(words); await page.keyboard.press('Enter'); await wait(400); };
  await give('one'); await win('+Notes').waitFor();
  for (const [what, old] of [['no line end', 'foo bar'], ['a line end', 'foo bar\n'], ['an empty line', 'foo bar\n\n']]) {
    await win('+Notes').locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Edit') + 1); }).catch(() => {}); if (await win('+Notes').locator('.body').isVisible()) await page.keyboard.press('Enter'); await wait(300);
    await win('+Notes').locator('textarea').fill(old); await wait(200); await give('two'); same(what, (await notes()).slice(0, 18), 'foo bar\n\n[home.md:');
  }
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
