// The words that any program puts in its tag, and who gets a line: a program, the shell, or the notes.
require('./try.cjs')(async (page, url, {tags}) => {
  const wait = ms => page.waitForTimeout(ms), same = (what, got, want) => console.log(JSON.stringify(got) === JSON.stringify(want) ? 'ok  ' : 'NOT ', what, JSON.stringify(got));
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})}).first();
  const line = async (name, words) => { await win(name).locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  const word = async (name, what) => { const box = await win(name).locator('.tag').evaluate((it, what) => { const range = new Range(), at = it.textContent.indexOf(what); range.setStart(it.firstChild, at); range.setEnd(it.firstChild, at + what.length); const {x, y, width, height} = range.getBoundingClientRect(); return {x: x + width / 2, y: y + height / 2}; }, what); await page.mouse.click(box.x, box.y); };
  const text = async name => { const it = win(name); return (await it.locator('.body').isVisible()) ? it.locator('.body').innerText() : it.locator('.typed').inputValue(); };
  const has = async (name, what) => { for (let n = 0; n < 40; n++) { if ((await text(name)).includes(what)) return true; await wait(100); } return false; };
  await page.goto(url); await page.waitForSelector('.body h1');
  // A program that writes two words in its tag, and is without `input`.
  await line('home.md', `printf 'win write tag "+two Stop Start Del Reset |"\\nwin follow\\n' > two.sh; echo made`); await win('+printf').waitFor(); await wait(300);
  await line('home.md', '. ./two.sh'); await wait(1500);
  const its = (await tags()).find(one => one.startsWith('+two')), name = its.split(' ')[0]; same('its words are in the tag', its.split(' |')[0].split(' ').slice(1), ['Stop', 'Start', 'Del', 'Reset']);
  await word(name, 'Start'); same('a press comes to it', await has(name, '"press"') && await has(name, '"Start"'), true);
  // The word is for the program also with something selected.
  await page.mouse.move(5, 5); await win(name).locator('.typed').evaluate(it => { it.focus(); it.setSelectionRange(0, 5); it.dispatchEvent(new Event('select')); }); await wait(100); await word(name, 'Reset'); same('also with text selected', await has(name, '"Reset"'), true); same('no note of it', await win('+Notes').count(), 0);
  await win(name).locator('.typed').click(); await line(name, 'x'); await wait(700); same('its own words stay when the window changes others', (await tags()).find(one => one.startsWith('+two')).split(' | ')[0], '+two Start Del Reset');
  // A line there is the shell's: it takes the place of the program, and its words go.
  await win(name).locator('.typed').click(); await line(name, 'echo shell'); same('a line is for the shell', await has(name, 'shell\n'), true); await wait(400); await word(name, 'Start'); same('without a program a word is for the shell', await has(name, 'exit 127'), true);
  // A button that a person writes in a tag: also for home.md, whose words change at an edit.
  await line('home.md', `mkdir -p b; printf '#!/bin/sh\\necho built\\n' > hello.sh; cp hello.sh b/x`); await wait(500); await win('home.md').locator('.tag').evaluate(it => { it.focus(); const at = it.textContent.indexOf('Del'); getSelection().collapse(it.firstChild, at); }); await page.keyboard.type('ls '); await wait(200); await word('home.md', 'ls'); same('a word of a person is a button', await has('+ls', 'hello.sh'), true);
  await word('home.md', 'Edit'); await wait(500); await win('home.md').locator('.typed').click(); await page.keyboard.type('x'); await wait(500); same('and stays', (await tags()).find(one => one.startsWith('home.md')).split(' | ')[0], 'home.md View Get Undo Put ls Del');
  // Who only looks at a window takes nothing away.
  await line('home.md', 'win follow home.md'); await wait(1500); await line('home.md', 'echo seen'); same('one that looks takes no line', await has('+echo', 'seen'), true); same('and hears it', await has('+win', '"line"'), true);
  // A program that takes lines, begins again and gets what was typed meanwhile.
  await line('home.md', `printf 'win write ctl input\\nwin follow\\n' > in.sh; echo made`); await wait(800);
  await line('home.md', 'cat in.sh >/dev/null; . ./in.sh'); await wait(1500); await line('+cat', 'Stop'); same('a line is for it, also one that is a word', await has('+cat', '"Stop"'), true);
  await win('+cat').locator('.tag').evaluate(it => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf('Stop') + 1); }); await page.keyboard.press('Enter'); await wait(800); same('Stop in the tag ends it', (await tags()).find(one => one.startsWith('+cat')).includes('Stop Del'), false); await line('+cat', 'second'); same('it begins again for a line', await has('+cat', '"second"'), true); same('and its text stays', await has('+cat', '"Stop"'), true);
  // What is typed about a selection is a note there too.
  await win('+cat').locator('.typed').evaluate(it => { it.focus(); it.setSelectionRange(1, 7); it.dispatchEvent(new Event('select')); }); await wait(100); await line('+cat', 'about this'); await win('+Notes').waitFor(); same('a note', await has('+Notes', 'about this'), true); same('that the program did not get', (await text('+cat')).includes('about this'), false);
  console.log(await tags());
});
