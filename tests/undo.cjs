// Undo and Redo of a window, for changes of the person and of programs, and how a change of somebody else lights up.
require('./try.cjs')(async (page, url, {tags}) => {
  const wait = ms => page.waitForTimeout(ms), same = (what, got, want) => console.log(JSON.stringify(got) === JSON.stringify(want) ? 'ok  ' : 'NOT ', what, JSON.stringify(got));
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})}).first();
  const line = async (name, words) => { await win(name).locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  const word = async (name, what) => { await win(name).locator('.tag').evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); await wait(350); };
  const value = name => win(name).locator('.typed').inputValue(), words = async name => (await tags()).find(one => one.startsWith(name)).split(' |')[0];
  const lights = () => page.evaluate(() => [[...CSS.highlights.get('new') ?? []].map(range => range.toString()), document.querySelectorAll('.gone').length]);
  await page.goto(url); await page.waitForSelector('.body h1');
  await line('home.md', `printf 'one é two\\nthree\\n' > a.txt; win plumb a.txt`); await win('a.txt').waitFor(); await wait(400); same('nothing to take back', await words('a.txt'), 'a.txt Get Del');
  // What is typed without a pause is one change.
  await win('a.txt').locator('.typed').evaluate(it => { it.focus(); it.setSelectionRange(5, 5); }); await page.keyboard.type('and ab'); await page.keyboard.press('Backspace'); await wait(1100); await page.keyboard.type('X'); await wait(300);
  same('typed', await value('a.txt'), 'one éand aX two\nthree\n'); same('its words', await words('a.txt'), 'a.txt Get Undo Put Del');
  await word('a.txt', 'Undo'); same('one back', await value('a.txt'), 'one éand a two\nthree\n'); await win('a.txt').locator('.typed').focus(); await page.keyboard.press('Control+z'); await wait(350);
  same('all back', await value('a.txt'), 'one é two\nthree\n'); same('as it is saved', await words('a.txt'), 'a.txt Get Redo Del');
  await page.keyboard.press('Control+Shift+z'); await wait(350); same('again', await value('a.txt'), 'one éand a two\nthree\n');
  // A program changes it: the new words light up, and then not.
  await line('home.md', `win cat a.txt/body > x; sed 's/three/four five/' x > y; win write a.txt/body < y`); for (let n = 0; n < 40 && !(await value('a.txt')).includes('four'); n++) await wait(50);
  await wait(60); same('lights up', await lights(), [['four five'], 0]); same('nothing is selected', await page.evaluate(() => [...CSS.highlights.get('held') ?? []].length), 0); await wait(2200); same('and goes', await lights(), [[], 0]);
  await line('home.md', `win cat a.txt/body > x; sed '/four/d' x > y; win write a.txt/body < y`); for (let n = 0; n < 40 && (await value('a.txt')).includes('four'); n++) await wait(50);
  await wait(60); same('a line where a text is gone', await lights(), [[], 1]); await wait(2200); same('and goes', await lights(), [[], 0]);
  await page.reload(); await page.waitForSelector('.body h1'); await wait(500); await word('a.txt', 'Undo'); await word('a.txt', 'Undo'); same('also after a reload', await value('a.txt'), 'one éand a two\nthree\n');
  await word('a.txt', 'Redo'); same('redo', await value('a.txt'), 'one éand a two\nfour five\n');
  // Rendered, and Get, which loses what is not saved.
  await line('home.md', 'win cat home.md/body > x; sed "s/its windows:/its paints:/" x > y; win write home.md/body < y'); for (let n = 0; n < 60 && !(await lights())[0].includes('paints:'); n++) await wait(50); same('in a rendered text', (await lights())[0].includes('paints:'), true);
  await word('a.txt', 'Get'); same('Get', await value('a.txt'), 'one é two\nthree\n'); await word('a.txt', 'Undo'); same('and back', await value('a.txt'), 'one éand a two\nfour five\n');
  // Notes that a program took come back.
  await win('a.txt').locator('.typed').evaluate(it => { it.focus(); it.setSelectionRange(0, 3); it.dispatchEvent(new Event('select')); }); await wait(100); await line('a.txt', 'why'); await win('+Notes').waitFor(); await wait(300);
  await line('home.md', 'win take +Notes/body'); await wait(900); const text = () => win('+Notes').locator('.body').innerText(); same('taken', (await text()).trim(), ''); await word('+Notes', 'Undo'); same('the notes are back', (await text()).includes('why'), true);
  // Its own program draws the counter, which has nothing to take back.
  await line('home.md', 'Counter'); await wait(1500); await win('+Counter').locator('a:text-is("More")').click(); await wait(300); same('a program that draws', await words('+Counter'), '+Counter Stop Del');
});
