// Apps in the home folder: a new one, a changed one, an update that leaves what is changed, ids, status, start.sh, a broken program of the windows.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const said = async (words, name, ms = 1300) => { await line('home.md', words); await wait(ms); return win(name).first().locator('textarea').inputValue(); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const file = text => `echo ${Buffer.from(text).toString('base64')} | base64 -d`;
  const CLOCK = `local Clock = require("cosmic.clock")\nlocal Link = require("lib.link")\nprint(Clock.ms(1), arg[1] or "")\nassert(Link.write("page/status", "14:46 · **b** [Stop](<!echo pressed>)"))\n`;
  same('a new app', await said(`mkdir -p apps/Clock2 proj; ${file(CLOCK)} > apps/Clock2/main.tl; echo made`, '+mkdir'), 'made\n');
  same('it runs from another folder', await said('cd proj; Clock2 x; pwd', 'proj/+Clock2', 1800), '1000000\tx\n/machine/proj\n');
  same('the status', await page.locator('.page > .line .status').innerText(), '14:46 · b Stop');
  await page.locator('.page > .line .status a').click(); await win('+echo').first().waitFor(); await wait(300); same('a button there', await win('+echo').first().locator('textarea').inputValue(), 'pressed\n');
  same('in a script', await said(`printf 'win ls | head -1; Clock2 y' > proj/s.sh; cd proj; sh s.sh | tail -1`, '+printf', 3000), '1000000\ty\n');
  const ids = (await said('win ls', '+win')).trim().split('\n').map(one => one.split(' ')[0]); same('ids', ids.every(one => /^[a-z][a-z0-9]{4}$/.test(one) && /\d/.test(one)), true); console.log('  ', ids.join(' '));
  same('a window by its id', await said(`win write ${ids[0]}/status '*hi*'; win cat ${ids[0]}/status`, '+win'), '*hi*');
  // A plain program in the home folder has the module, too.
  // The first program there compiles all modules of the folder.
  await line('home.md', `${file('local Link = require("lib.link")\nprint(#assert(Link.read("page/tag")) > 0)\n')} > c.tl; cosmic c.tl`); const linked = () => win('+echo').first().locator('textarea').inputValue().catch(() => '');
  for (let n = 0; n < 45 && !(await linked()).includes('true'); n++) await wait(1000);
  same('lib.link from a file', (await linked()).includes('true'), true); console.log(await linked());
  // A changed app stays, and one that was not changed becomes the present one.
  await said(`sed -i 's/# Count/# MINE/' apps/Counter/main.tl; echo old > apps/win/x.tl; echo old > .made/apps/win/x.tl; echo -n old > lib/app.tl; echo -n old > .made/lib/app.tl; echo 'win write page/status started' > start.sh; echo k`, '+sed').catch(() => ''); await wait(500);
  await page.locator(".page > .line .tag").first().evaluate(it => { it.focus(); it.textContent = it.textContent.split("|")[0] + "| "; it.dispatchEvent(new Event("input")); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type("Restart"); await page.keyboard.press("Enter"); await page.waitForEvent("load"); await page.waitForSelector(".body h1"); await wait(2500); same('start.sh', await page.locator('.page > .line .status').innerText(), 'started');
  same('updates', await said('head -c 3 lib/app.tl; ls apps/win', '+head'), '---lib\nmain.tl\n');
  await line('home.md', 'Counter'); await win('+Counter').waitFor(); await page.waitForSelector('text=MINE'); console.log('ok the changed Counter runs');
  // The program of the windows itself.
  await said(`sed -i 's/"Newcol Back/"Newcol Mine Back/' apps/windows/main.tl; echo 'x (' >> apps/windows/main.tl; echo k`, '+sed').catch(() => ''); await page.reload(); await page.waitForSelector('text=ended with'); await wait(300); console.log('  ', (await page.locator('.page').innerText()).slice(0, 300));
  await page.click('text=Start with the original files'); await page.waitForSelector('.body h1'); await wait(800); same('?plain starts', page.url().endsWith('?plain'), true);
  await said("sed -i '$d' apps/windows/main.tl; echo k", '+sed').catch(() => ''); await wait(500); await page.goto(url); await page.waitForSelector('.body h1'); console.log('ok mended');
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
