// Selecting by clicks, by a drag after them, and by Option and the arrows, in a rendered text, in code and in data.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const held = () => page.evaluate(() => [...CSS.highlights.get('held') ?? []].filter(range => document.querySelector('.window.current').contains(range.startContainer)).map(range => range.toString()).join('|'));
  const box = (name, words, more = 0) => win(name).evaluate((it, [words, more]) => { const root = it.querySelector('.body').hidden ? it.querySelector('.under') : it.querySelector('.body'), walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT); let all = ''; const nodes = []; for (let node; (node = walk.nextNode());) { nodes.push([node, all.length]); all += node.data; } { const at = all.indexOf(words); if (at < 0) return undefined; const [node, from] = nodes.findLast(([, from]) => from <= at + more), range = new Range(); range.setStart(node, at + more - from); range.setEnd(node, at + more - from + 1); const {left, width, top, height} = range.getBoundingClientRect(); return {x: left + width * .4, y: top + height / 2}; } }, [words, more]);
  const click = async (name, words, n, more) => { const {x, y} = await box(name, words, more); await wait(550); await page.mouse.click(x, y, {clickCount: n}); await wait(60); return held(); };
  await page.goto(url); await page.waitForSelector('.body h1');
  const md = '# One\n\nThe file all_of/it.x is here, e.g. for you (see the last part). A second one, with `two words`. Third.\n\n- first item. More of it.\n  - nested one\n- second\n\n```lua\nlocal x = f(a, 1)\nreturn x\n```\n\n## Two\n\nEnd here.\n';
  const tl = '--- Adds one.\nlocal function add(a: integer): integer\n  local x = 1\n  if a > 1 then\n    x = Foo.bar(a, {1, 2})\n  end\n\n  return x\nend\n\nreturn add\n', json = '{\n  "name": "a b",\n  "deps": {"x": [1, 2], "y": null}\n}\n';
  const put = (file, text) => `printf '%s' '${Buffer.from(text).toString('base64')}' | base64 -d > ${file}`;
  await line('home.md', `${put('a.md', md)}; ${put('a.tl', tl)}; ${put('a.json', json)}; for i in a.md a.tl a.json; do win plumb $i; sleep 0.3; done`); await win('a.json').waitFor(); await wait(600);
  await win('a.md').locator('.handle').first().click(); await wait(200);
  same('2 clicks: a name', await click('a.md', 'all_of', 2), 'all_of/it.x');
  same('the cursor stays in the body', await page.evaluate(() => document.activeElement.className), 'body');
  same('3 clicks: a sentence, over an abbreviation', await click('a.md', 'all_of', 3), 'The file all_of/it.x is here, e.g. for you (see the last part).');
  same('over marks', await click('a.md', 'second one', 3), 'A second one, with two words.');
  same('4 clicks: the paragraph', (await click('a.md', 'all_of', 4)).slice(-30), 'A second one, with two words. Third.'.slice(-30));
  same('5 clicks: the section', (await click('a.md', 'all_of', 5)).endsWith('End here.'), true);
  same('a bracket: what is in it', await click('a.md', '(see', 2), 'see the last part');
  same('an item', [await click('a.md', 'More', 2), await click('a.md', 'More', 3), await click('a.md', 'More', 4)], ['More', 'More of it.', 'first item. More of it.\n  '.trim()]);
  same('code in it', [await click('a.md', 'local x', 2, 6), await click('a.md', 'local x', 3, 6), await click('a.md', 'local x', 4, 6)], ['x', 'local x = f(a, 1)', 'local x = f(a, 1)\nreturn x']);
  await click('a.md', 'two words', 2); const seen = [await held()]; for (const key of ['Up', 'Up', 'Up', 'Down', 'Down', 'Down']) { await page.keyboard.press(`Alt+Arrow${key}`); await wait(40); seen.push(await held()); }
  same('Option and the arrows, from the tag', seen.map(one => one.slice(0, 14)), ['two', 'two words', 'A second one, ', 'The file all_o', 'A second one, ', 'two words', 'two']);
  await page.keyboard.type('hm'); await page.keyboard.press('Alt+ArrowUp'); await wait(60); same('what is typed stays', [await held(), (await win('a.md').locator('.tag').textContent()).split('| ')[1]], ['two words', 'hm']);
  await page.keyboard.press('Enter'); await win('+Notes').waitFor(); await wait(400); same('the note', (await win('+Notes').locator('.body').innerText()).includes('two words'), true);
  await win('a.md').locator('.handle').first().click(); await wait(550);
  { const from = await box('a.md', 'second one'), to = await box('a.md', 'all_of'); await page.mouse.move(from.x, from.y); await page.mouse.down(); await page.mouse.up(); await page.mouse.down({clickCount: 2}); await page.mouse.move(to.x, to.y, {steps: 5}); await page.mouse.up({clickCount: 2}); await wait(60); const now = await held(); same('a drag after 2 clicks takes whole words', [now.slice(0, 11), now.slice(-8)], ['all_of/it.x', 'A second']); }
  await win('a.tl').locator('.handle').first().click(); await wait(250);
  same('code: name, line, statement', [await click('a.tl', 'bar', 2), await click('a.tl', 'bar', 3), await click('a.tl', 'bar', 4)], ['bar', 'x = Foo.bar(a, {1, 2})', 'if a > 1 then\n    x = Foo.bar(a, {1, 2})\n  end']);
  same('code: a function', await click('a.tl', 'function', 4), tl.slice(tl.indexOf('local f'), tl.indexOf('\n\nreturn add')));
  same('code: a brace', await click('a.tl', '{1', 2), '1, 2');
  same('the field has it too', await win('a.tl').locator('textarea').evaluate(it => it.value.slice(it.selectionStart, it.selectionEnd)), '1, 2');
  await click('a.tl', 'bar', 2); const code = []; for (let n = 0; n < 4; n++) { await page.keyboard.press('Alt+ArrowUp'); await wait(40); code.push(await held()); } same('code grows', code.map(one => one.slice(0, 22)), ['Foo.bar', 'x = Foo.bar(a, {1, 2})', 'if a > 1 then\n    x = ', 'local x = 1\n  if a > 1']);
  await win('a.json').locator('.handle').first().click(); await wait(250);
  same('data: word, item', [await click('a.json', 'a b', 2), await click('a.json', 'a b', 3), await click('a.json', 'null', 3), await click('a.json', '[1', 2)], ['a', '"name": "a b"', '"y": null', '1, 2']);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
