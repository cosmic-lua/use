// Sections of Markdown collapse at their headings, in the rendered text and in the source.
require('./try.cjs')(async (page, url, {hit}) => {
  const wait = ms => page.waitForTimeout(ms); let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})}).first();
  const run = async (name, words) => { await win(name).locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); await wait(700); };
  const word = async (name, what) => { await win(name).locator('.tag').evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); await wait(500); };
  const TEXT = '# Plan\n\nBegin.\n\n## One\n\nfirst words\n\n### Deep\n\ndeep words\n\n## Two\n\nsecond `code`\n\n## Three\n\nlast words\n';
  await page.goto(url); await page.waitForSelector('.body h1'); await wait(500);
  await run('home.md', `echo ${Buffer.from(TEXT).toString('base64')} | base64 -d > p.md; win plumb p.md`); await win('p.md').waitFor(); await wait(400);
  const seen = () => win('p.md').locator('.body').evaluate(it => it.innerText.split('\n').filter(Boolean)), sign = async (words, how = {}) => { const box = await win('p.md').locator('.body').getByRole('heading', {name: words, exact: true}).evaluate(it => { const words = new Range(); words.selectNodeContents(it); const {right, top} = words.getBoundingClientRect(); return {right, top}; }); if (how.alt) await page.keyboard.down('Alt'); await page.mouse.click(box.right + 14, box.top + 10); if (how.alt) await page.keyboard.up('Alt'); await wait(300); };
  await sign('One'); same('a section collapses, with the sections in it', await seen(), ['Plan', 'Begin.', 'One', 'Two', 'second code', 'Three', 'last words']);
  if (process.env.SHOT) await win('p.md').screenshot({path: process.env.SHOT + '1.png'});
  await page.reload(); await page.waitForSelector('.body h1'); await wait(900); same('it stays so after a reload', (await seen()).includes('first words'), false);
  await run('home.md', "win write p.md/ctl 'edit ,s/Begin/Starting/'"); same('and after a change of the text', await seen(), ['Plan', 'Starting.', 'One', 'Two', 'second code', 'Three', 'last words']);

  await page.reload(); await page.waitForSelector('.body h1'); await wait(900); same('and after another reload', (await seen()).includes('first words'), false);

  // The source.
  await word('p.md', 'Edit'); const field = win('p.md').locator('textarea'), NOW = TEXT.replace('Begin', 'Starting');
  const shows = () => field.inputValue(), body = async () => { await run('home.md', 'win cat p.md/body | base64 -w0'); return Buffer.from((await win('+win').locator('textarea').inputValue()).trim(), 'base64').toString(); };
  const SHORT = NOW.replace('\n\nfirst words\n\n### Deep\n\ndeep words\n', ''); same('collapsed in the source too', await shows(), SHORT);
  same('the text has all of it', await body(), NOW);
  const signs = win('p.md').locator('.sign'); same('a sign for each heading', await signs.count(), 4);
  same('each at its line', await win('p.md').evaluate(it => { const top = it.querySelector('.plain').getBoundingClientRect().top; return [...it.querySelectorAll('.sign')].map(one => Math.round((one.getBoundingClientRect().top - top - 14) / 19.6)); }), [0, 4, 5, 9]);
  const type = async (at, how) => { await field.evaluate((it, at) => { it.focus(); it.setSelectionRange(...at); }, at); await how(); await wait(200); };
  // Below the collapsed section, and at the end of its heading.
  let at = SHORT.indexOf('second'); await type([at, at + 6], () => page.keyboard.type('other')); same('typed below it', [await shows(), await body()], [SHORT.replace('second', 'other'), NOW.replace('second', 'other')]);
  at = SHORT.indexOf('One') + 3; await type([at, at], () => page.keyboard.type(' more')); same('typed in its heading', [(await shows()).includes('first words'), (await body()).includes('## One more\n\nfirst words')], [false, true]);
  // What a person selects by the mouse has its position in the whole text.
  await field.evaluate(it => { const at = it.value.indexOf('last'); it.focus(); it.setSelectionRange(at, at + 4); it.dispatchEvent(new Event('select')); }); await run('home.md', 'win cat p.md/where'); 
  await field.evaluate(it => { it.focus(); const at = it.value.indexOf('last'); it.setSelectionRange(at, at + 4); it.dispatchEvent(new Event('select')); }); await page.keyboard.press('ControlOrMeta+Enter'); await wait(700);
  same('a note has the right address', (await win('+Notes').locator('.body').innerText().catch(() => '')).includes('p.md:19'), true);
  await win('+Notes').locator('.tag').evaluate(it => { it.focus(); }); await word('+Notes', 'Del');
  // A line break at the end of the heading opens the section, so that nothing disappears.
  at = (await shows()).indexOf('One more') + 8; await type([at, at], () => page.keyboard.press('Enter')); same('Enter opens it', [(await shows()).includes('One more\n\n\nfirst words'), (await shows()) === await body()], [true, true]);
  // The sign, and Option for all sections of the level.
  await signs.nth(1).click(); await wait(200); same('collapsed by its sign', (await shows()).includes('first words'), false);
  await signs.nth(1).click(); await wait(200); same('and open', (await shows()).includes('first words'), true);
  await signs.nth(1).click({modifiers: ['Alt']}); await wait(200); same('all of the level', (await shows()).trim().split('\n'), ['# Plan', '', 'Starting.', '', '## One more', '## Two', '## Three']);
  if (process.env.SHOT) await win('p.md').screenshot({path: process.env.SHOT + '2.png'});
  // A copy over a collapsed section has its text, and deleting over it deletes it.
  const whole = await body(); await type([0, (await shows()).length], async () => { same('a copy has all', await field.evaluate(it => { const data = new DataTransfer(); it.dispatchEvent(new ClipboardEvent('copy', {clipboardData: data, cancelable: true})); return data.getData('text/plain'); }), whole); });
  // A search opens the section of its match.
  await field.evaluate(it => { it.setSelectionRange(0, 0); it.dispatchEvent(new Event('select')); }); await run('p.md', 'Look deep words'); same('a search opens the section', (await shows()).includes('deep words'), true);
  await word('p.md', 'View'); same('the rest stays collapsed', [(await seen()).includes('deep words'), (await seen()).includes('last words')], [true, false]);
  await run('home.md', 'win plumb p.md:19'); same('a jump opens it', (await seen()).includes('last words') || (await seen()).includes('other code'), true);
  // Other line breaks, a selection up to the end, a drag, and another file in the window.
  await run('home.md', `printf 'one\\r\\ntwo\\r\\nthree' > r.txt; win plumb r.txt`); const other = win('r.txt').locator('textarea'); await other.evaluate(it => { it.focus(); it.setSelectionRange(3, 3); }); await page.keyboard.type('X'); await wait(300);
  await run('home.md', 'win cat r.txt/body | base64 -w0'); same('line breaks of Windows', Buffer.from((await win('+win').locator('textarea').inputValue()).trim(), 'base64').toString(), 'oneX\ntwo\nthree');
  await run('home.md', `printf '# A\\nx\\n## B\\nlast' > q.md; printf '# Other\\nhere' > o.md; win plumb q.md`); await word('q.md', 'Edit'); const q = win('q.md').locator('textarea'); await win('q.md').locator('.sign').nth(1).click(); await wait(200); same('no line break at the end', await q.inputValue(), '# A\nx\n## B');
  same('a drag over it does not begin', await q.evaluate(it => { it.focus(); it.select(); return it.dispatchEvent(new DragEvent('dragstart', {cancelable: true, bubbles: true})); }), false);
  await q.evaluate(it => { const end = it.value.length; it.setSelectionRange(end, end); }); await page.keyboard.press('Backspace'); await wait(300); same('Backspace there', await q.inputValue(), '# A\nx\n## '); await run('home.md', 'win cat q.md/body | base64 -w0'); same('keeps the section', Buffer.from((await win('+win').locator('textarea').inputValue()).trim(), 'base64').toString(), '# A\nx\n## \nlast'); await q.evaluate(it => { it.focus(); it.setSelectionRange(it.value.length, it.value.length); });
  await page.keyboard.type('B'); await wait(200); await win('q.md').locator('.sign').nth(0).click(); await wait(200); same('all collapsed', await q.inputValue(), '# A'); await q.evaluate(it => { it.focus(); it.select(); }); await page.keyboard.press('Backspace'); await wait(300); same('all deleted', await q.inputValue(), '');
  // The section of a last heading without a line break after it stays when only words of the heading change, also with an input method.
  const put = async (name, n = 1) => {
    await run('home.md', `printf '# A\\nz\\n## B\\nlast' > ${name}; win plumb ${name}`); await word(name, 'Edit'); await win(name).locator('.sign').nth(n).click(); await wait(200);
    return win(name).locator('textarea');
  };
  const body_of = async name => { await run('home.md', `win cat ${name}/body | base64 -w0`); return Buffer.from((await win('+win').locator('textarea').inputValue()).trim(), 'base64').toString(); };
  const put_at = (field, from, to) => field.evaluate((it, [from, to]) => { it.focus(); it.setSelectionRange(from, to); }, [from, to]);
  await put_at(await put('s1.md'), 9, 10); await page.keyboard.type('C'); await wait(200); same('another word in the last heading', await body_of('s1.md'), '# A\nz\n## C\nlast');
  await put_at(await put('s2.md'), 6, 10); await page.keyboard.type('## New'); await wait(200); same('another last heading', await body_of('s2.md'), '# A\nz\n## New\nlast');
  const cdp = await page.context().newCDPSession(page), compose = text => cdp.send('Input.imeSetComposition', {text, selectionStart: text.length, selectionEnd: text.length});
  await put_at(await put('s3.md'), 10, 10); await compose('k'); await compose('ka'); await wait(200); same('the words of an input method are visible', await win('s3.md').locator('.under').textContent(), '# A\nz\n## Bka');
  await cdp.send('Input.insertText', {text: 'か'}); await wait(300); same('the words of an input method', await body_of('s3.md'), '# A\nz\n## Bか\nlast');
  const s7 = await put('s7.md'); await put_at(s7, 0, 10); await s7.evaluate(it => { for (const type of ['compositionstart', 'compositionend']) it.dispatchEvent(new CompositionEvent(type)); }); await wait(200); same('an input method that changes nothing', await body_of('s7.md'), '# A\nz\n## B\nlast');
  // A program changes the level of the heading, or the text under a new name.
  const s4 = await put('s4.md'); await run('home.md', `win write s4.md/ctl 'edit ,s/## B/### B/'`); same('another level of the heading', await s4.inputValue(), '# A\nz\n### B');
  await put('s5.md'); await win('s5.md').locator('.tag').evaluate(it => { it.textContent = it.textContent.replace('s5.md', 's6.md'); it.dispatchEvent(new Event('input')); }); await wait(500);
  await run('home.md', `win write s6.md/ctl 'edit ,s/z/zz/'`); same('another name', await win('s6.md').locator('textarea').inputValue(), '# A\nzz\n## B');
  console.log(bad ? `FAILED ${bad}` : 'all ok');
});
