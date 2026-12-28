// The colors of a text that is edited, and of code in a rendered text.
require('./try.cjs')(async (page, url) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0;
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  const words = kind => page.evaluate(kind => [...CSS.highlights.get('c-' + kind)].map(String), kind);
  await page.goto(url); await page.waitForSelector('.body h1');
  await line('home.md', `printf 'local x = "a€😀b" -- é😀 note\\nlocal function f(n: integer): string return x end\\n' > a.tl; win plumb a.tl`); await win('a.tl').waitFor(); await wait(400);
  const text = win('a.tl').locator('textarea');
  same('keywords', await words('keyword'), ['local', 'local', 'function', 'return', 'end']); same('strings past letters of several units', await words('string'), ['"a€😀b"']); same('comment', await words('comment'), ['-- é😀 note']); console.log('  ', await words('type'), await words('function'));
  await text.evaluate(it => { it.focus(); it.setSelectionRange(0, 0); }); await page.keyboard.type('-- new\nreturn '); await wait(200); same('typed', [await words('comment'), (await words('keyword')).slice(0, 2)], [['-- new', '-- é😀 note'], ['return', 'local']]);
  same('no colors for a text without a language', [await line('home.md', 'echo local > b.txt; win plumb b.txt'), await win('b.txt').waitFor(), await win('b.txt').locator('.colored').count()].at(-1), 0);
  await line('home.md', `printf '# T\\n\\n\`\`\`tl\\nlocal a = "<b>" -- c & d\\n\`\`\`\\n' > m.md; win plumb m.md`); await win('m.md').waitFor(); await wait(400);
  same('code in a rendered text', await win('m.md').locator('pre').evaluate(it => [it.innerText, [...it.querySelectorAll('span')].map(one => [one.className, one.textContent])]), ['local a = "<b>" -- c & d\n', [['c-keyword', 'local'], ['c-operator', '='], ['c-string', '"<b>"'], ['c-comment', '-- c & d']]]);
  // How long a key takes in the largest program here, until its colors are there.
  await line('home.md', 'win plumb apps/windows/main.tl'); await win('apps/windows/main.tl').waitFor(); await wait(1500); const big = win('apps/windows/main.tl').locator('textarea'); console.log('  ', await big.evaluate(it => it.value.length), 'letters,', (await words('keyword')).length, 'keywords');
  await big.evaluate(it => { it.focus(); it.setSelectionRange(0, 0); });
  const took = await page.evaluate(async () => { const all = [], frames = [], it = document.activeElement; for (let n = 0; n < 12; n++) { const old = [...CSS.highlights.get('c-comment')]; const from = performance.now(); document.execCommand('insertText', false, 'x'); frames.push(performance.now() - from); while ([...CSS.highlights.get('c-comment')].at(-1) === old.at(-1)) await new Promise(done => setTimeout(done, 1)); all.push(performance.now() - from); await new Promise(done => setTimeout(done, 60)); } const mid = all => Math.round(all.sort((a, b) => a - b)[6]); return [mid(frames), mid(all)]; }); console.log('   a key holds the page (ms), colors there after (ms):', took);
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
