// The person's files in the home folder: a theme that the page takes at once, themes, commands, settings, the move of the old keys.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const color = () => page.evaluate(() => [getComputedStyle(document.documentElement).backgroundColor, getComputedStyle(document.querySelector('.window .line')).backgroundColor]);
  const said = async words => { await line('home.md', words); await wait(1200); return (await page.locator('textarea.typed').evaluateAll(all => all.map(one => one.value))).join('\n---\n'); };
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  const first = await color(); same('the first theme', first, ['rgb(10, 10, 10)', 'rgb(23, 23, 23)']);
  const listed = await said('ls -a; ls themes'); console.log(listed); same('the files are there', ['home.md', 'theme.tl', 'start.sh', 'settings.txt', 'agent.md', 'apps', 'acme.tl', 'day-night.tl'].every(one => listed.includes(one)), true);
  await win('home.md').locator('a', {hasText: /^Your page$/}).click(); await win('guide/11-your-page.md').waitFor(); await win('guide/11-your-page.md').locator('a', {hasText: /^Acme$/}).click(); await wait(1000); same('Acme', await color(), ['rgb(255, 255, 234)', 'rgb(234, 255, 255)']);
  await page.reload({waitUntil: 'commit'}); await page.waitForSelector('.page > .line'); same('after a reload, before the program runs', await page.evaluate(() => getComputedStyle(document.documentElement).backgroundColor), 'rgb(255, 255, 234)');
  await page.waitForSelector('.body h1'); await wait(700); same('it stays', (await color())[0], 'rgb(255, 255, 234)');
  await win('guide/11-your-page.md').locator('a', {hasText: /^Day and night$/}).click(); await wait(1000); same('Day and night', (await color())[0], 'rgb(255, 255, 244)'); await page.emulateMedia({colorScheme: 'dark'}); same('by night', (await color())[0], 'rgb(17, 17, 17)');
  // By hand, in a window.
  await win('guide/11-your-page.md').locator('a', {hasText: /^theme\.tl$/}).first().click(); await win('theme.tl').waitFor(); await wait(300);
  await win('theme.tl').locator('textarea').fill('local Host = require("lib.host")\nlocal theme: Host.Theme = { colors = { paper = "#123456" }, sizes = { size = 22, mono_size = 18 } }\nreturn theme\n'); await wait(200);
  await win('theme.tl').locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Put') + 1); }); await page.keyboard.press('Enter'); await wait(600);
  same('Put', (await color())[0], 'rgb(18, 52, 86)'); same('sizes', await page.evaluate(() => [getComputedStyle(document.querySelector('.body')).fontSize, getComputedStyle(document.querySelector('.tag')).fontSize]), ['22px', '18px']);
  await page.goto(url + '?plain'); await page.waitForSelector('.body h1'); await wait(500); same('?plain', (await color())[0], 'rgb(10, 10, 10)');
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(600); same('and back', (await color())[0], 'rgb(18, 52, 86)');
  // Commands, also in a script; settings.
  same('a command', (await said(`mkdir -p apps/Hi; echo 'print("hello-" .. (arg[1] or ""))' > apps/Hi/main.tl; echo 'Hi two; win ls | head -1' > s.sh`)).includes('exit'), false);
  same('of the person', (await said('Hi one')).includes('hello-one'), true); const script = await said('sh s.sh'); same('and in a script', script.includes('hello-two') && !script.includes('not found'), true);
  await said("sed -i 's/New Sort Delcol/New Hi/' settings.txt"); await page.locator('.page > .line .tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, 7); }); await page.keyboard.press('Enter'); await wait(500);
  same('a new column', await page.locator('.column > .line .tag').last().textContent().then(it => it.trim()), 'New Hi |');
  // What was kept before, and a file that is gone.
  await said(`mkdir -p .config/cosmic; echo '{"anthropic":"x"}' > .config/cosmic/agent-keys.json; echo 'agent: model haiku' > .config/cosmic/settings; echo 'agent: model opus   # cheap' >> settings.txt; echo 'agent: model sonnet' >> settings.txt; rm -r apps/plumb; echo old > .made/agent.md; echo old > agent.md; echo mine > themes/day-night.tl; mv words.txt words; cp words .made/words; rm .made/words.txt; echo 'foo: bar' >> words; cp kinds.txt kinds; mv .made/kinds.txt .made/kinds; rm kinds.txt`);
  await page.locator(".page > .line .tag").first().evaluate(it => { it.focus(); it.textContent = it.textContent.split("|")[0] + "| "; it.dispatchEvent(new Event("input")); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type("Restart"); await page.keyboard.press("Enter"); await page.waitForEvent("load"); await page.waitForSelector(".body h1"); await wait(700);
  const now = await said('tail -1 words.txt; cat keys.json settings.txt themes/day-night.tl; head -c 20 agent.md; ls apps/plumb .config/cosmic'); console.log(now.slice(-900)); const names = (await said('ls')).split('\n');
  same('moved', ['{"anthropic":"key:api.anthropic.com"}', 'agent: model haiku   # cheap', 'New Hi', 'mine', 'foo: bar', 'You work with', 'main.tl'].every(one => now.includes(one)), true);
  same('names', ['kinds.txt', 'words.txt', 'views/', 'kinds', 'words', 'views'].map(one => names.includes(one)), [true, true, true, false, false, false]);
  same('ls in a pipe', (await said('ls | grep vie')).split('\n').includes('views'), true);
  same('one line for a setting', now.includes('sonnet'), false);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
