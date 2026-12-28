// Each window works in the folder of its name.
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const wait = ms => page.waitForTimeout(ms);
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})});
  const text = async name => { const it = win(name).first(); return (await it.locator('.body').isVisible()) ? it.locator('.body').innerText() : it.locator('.typed').inputValue(); };
  const line = async (name, words) => { await win(name).first().locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  const pick = async (name, word) => { await win(name).locator('.body').evaluate((it, word) => { const walk = document.createTreeWalker(it, NodeFilter.SHOW_TEXT); for (let node; (node = walk.nextNode());) { const at = node.data.indexOf(word); if (at < 0) continue; const range = new Range(); range.setStart(node, at); range.setEnd(node, at + word.length); getSelection().removeAllRanges(); getSelection().addRange(range); it.focus(); return; } }, word); await wait(80); };
  const held = () => page.evaluate(() => [...CSS.highlights.get('held') ?? []].map(String));
  await page.goto(url); await page.waitForSelector('.body h1');
  await line('home.md', 'mkdir -p proj/sub; printf "# Plan\\n\\nSee [b](b.md), and sub/c.md:3 too.\\n" > proj/plan.md; echo other > proj/b.md; printf "one\\ntwo\\nthree words here\\n" > proj/sub/c.md; echo made; pwd'); await wait(900); console.log(await tags());
  await line('home.md', ''); await page.evaluate(() => {}); await win('home.md').locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| win plumb proj/'; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.press('Enter'); await win('proj/').first().waitFor(); await wait(300);
  await line('proj/', 'pwd; ls'); await win('proj/+pwd').waitFor(); await wait(700); console.log('in proj:', JSON.stringify(await text('proj/+pwd')));
  await win('proj/').first().locator('a:text-is("plan.md")').click(); await win('proj/plan.md').waitFor(); await wait(300);
  await win('proj/plan.md').locator('a:text-is("b")').click(); await win('proj/b.md').waitFor();
  await win('proj/plan.md').locator('a:text-is("sub/c.md:3")').click(); await win('proj/sub/c.md').waitFor(); await wait(300); console.log('address from proj:', await held());
  await pick('proj/plan.md', 'too'); await page.keyboard.type('why'); await page.keyboard.press('Enter'); await win('proj/+Notes').waitFor(); await wait(200); console.log('note:', JSON.stringify(await text('proj/+Notes')));
  await win('proj/+Notes').locator('a').first().click(); await wait(300); console.log('to it:', await held());
  await pick('proj/sub/c.md', 'three'); await page.keyboard.type('below'); await page.keyboard.press('Enter'); await win('proj/sub/+Notes').waitFor();
  // Any program: one that lists the windows with notes, and one that waits for the next note and takes it.
  await line('proj/', "win ls | grep Notes; win follow page | while read -r one; do case $one in *'\"kind\":\"body\"'*Notes*) win take +Notes/body; echo TOOK; break;; esac; done"); await wait(1500); console.log(await tags()); console.log('found:', JSON.stringify(await text('proj/+win')));
  await pick('proj/plan.md', 'Plan'); await page.keyboard.type('hello'); await page.keyboard.press('Enter'); await page.waitForFunction(() => [...document.querySelectorAll('.typed')].some(one => one.value.includes('TOOK'))); console.log('took:', await text('proj/+win'), 'left:', JSON.stringify(await text('proj/+Notes')));
  await line('proj/plan.md', 'Claude'); await win('proj/+Claude').waitFor(); await page.waitForSelector('input.secret'); console.log('asks:', await text('proj/+Claude'));
  await line('proj/b.md', 'nosuch'); await wait(900); await win('proj/b.md').locator('.tag').evaluate(it => { it.textContent = 'proj/gone.md Get | '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, 14); }); await page.keyboard.press('Enter'); await win('proj/+Errors').waitFor(); await wait(200); console.log('error:', JSON.stringify(await text('proj/+Errors')));
  // A folder is rendered, also if its name has no slash.
  await line('home.md', 'win plumb views'); await win('views/').waitFor(); await wait(300); const kept = await win('views/').locator('.body').isVisible() && await win('views/').locator('a:text-is("chart.tl")').count(); console.log(kept === 1 ? 'ok' : 'NOT', 'a folder without a slash is rendered');
  // `ls` marks folders, not links and programs, and it still fails for a missing file.
  await line('home.md', 'ln -s views vv; echo made'); await wait(900); await line('home.md', 'ls'); await wait(900); const names = (await text('+ls')).split('\n'); console.log(names.includes('views/') && names.includes('vv') && names.includes('home.md') ? 'ok' : 'NOT', 'ls marks folders', names.join());
  console.log(await tags());
});
