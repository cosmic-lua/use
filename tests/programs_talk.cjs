// Programs that talk to one another: win say, ask, wait, and names and statuses.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const said = async (words, name, ms = 1300) => { await line('home.md', words); await wait(ms); return page.locator('.window').filter({has: page.locator('.tag').filter({hasText: words.slice(0, 60)})}).filter({hasNot: page.locator('.tag', {hasText: /^home/})}).last().locator('textarea').inputValue(); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const file = text => `echo ${Buffer.from(text).toString('base64')} | base64 -d`;
  const CLOCK = `local Clock = require("cosmic.clock")\nlocal Link = require("lib.link")\nprint(Clock.ms(1), arg[1] or "")\nassert(Link.write("page/status", "14:46 · **b** [Stop](<!echo pressed>)"))\n`;
  const ECHO = `local Clock = require("cosmic.clock")\nlocal Json = require("cosmic.json")\nlocal Link = require("lib.link")\nlocal own = Link.own\nlocal events = assert(Link.follow(own))\nassert(Link.write(own .. "/ctl", "input"))\nassert(Link.write(own .. "/status", "idle"))\nfor event in events do\n  if event["kind"] == "line" then\n    assert(Link.write(own .. "/status", "working"))\n    local text = Json.string_of(event["text"]) or ""\n    assert(Clock.sleep(Clock.ms(700)))\n    if text == "die" then os.exit(3) end\n    assert(Link.write(own .. "/add", (Json.string_of(event["from"]) or "you") .. ": " .. text .. "\\n"))\n    local ask = Json.string_of(event["ask"])\n    if ask ~= nil then assert(Link.answer(ask, "you said " .. text)) end\n    assert(Link.write(own .. "/status", "idle"))\n  end\nend\n`.replace('if text == "die" then os.exit(3) end', 'if text == "die" then require("cosmic.proc").exit(3) end');
  same('starts', /^[a-z0-9]{5}\n[a-z0-9]{5}\n$/.test(await said(`mkdir -p apps/Echo; ${file(ECHO)} > apps/Echo/main.tl; win run -i Echo; sleep 1; win run -i Echo`, '+mkdir', 3500)), true);
  same('ls', (await said('win ls | cut -c7-', '+win', 2500)).split('\n').filter(one => one.startsWith('+Echo')), ['+Echo idle', '+Echo2 idle']);
  same('ask', await said('win ask +Echo hello there', '+win', 2500), 'you said hello there\n');
  same('it says who', (await win('+Echo').locator('textarea').inputValue()).trim(), '+win: hello there');
  same('say, then wait', await said('win say +Echo2 hi; sleep 0.2; win cat +Echo2/status; echo; win wait +Echo2; tail -c 3 /dev/null; win cat +Echo2/body', '+win', 3500), 'working\nidle\n+win: hi\n');
  same('two at once', (await said('win ask +Echo a & win ask +Echo2 b & wait', '+win', 3500)).trim().split('\n').sort(), ['you said a', 'you said b']);
  same('lines of the person', await line('+Echo2', 'mine').then(() => wait(1200)).then(() => win('+Echo2').locator('textarea').inputValue()), '+win: hi\n+win: b\nyou: mine\n');
  same('it ends', await said('win ask +Echo die', '+win', 2500), 'win: +Echo: the program ended without an answer\nexit 1\n');
  same('it begins again', await said('win ask +Echo back', '+win', 4000), 'you said back\n');
  same('none there', await said('win say home.md x', '+win', 2000), 'win: home.md/say: the program of that window does not take lines\nexit 1\n');
  same('a plain program', await said('win run "sleep 1; echo x"; win wait +sleep; echo done', '+win', 4000).then(it => it), '\ndone\n');
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
