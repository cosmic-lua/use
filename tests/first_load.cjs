// What a first visit waits for. The programs of a start come compiled (site/builds.tl), and the parts of cosmic that they use come first and all at
// once (`FIRST` in site/made.tl). A program waits for each other part that it reads, for one after the other. This counts those.
require('./try.cjs')(async (page, url) => {
  let bad = 0; const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : JSON.stringify(is)); };
  const context = page.context(), late = [], warnings = []; let start = 0, drawn = false;
  page.on('console', message => { if (message.type() === 'warning') warnings.push(message.text()); });
  await context.route('**/cosmic/program/index.json', async route => { const answer = await route.fetch(); ({start} = await answer.json()); await route.fulfill({response: answer}); });
  // The worker loads the parts by fetch, and a program that waits for one uses an XMLHttpRequest. The parts after the start wait here, so that a fast
  // line does not hide that a program needs them.
  await context.route(/\/cosmic\/program\/\d+\.wasm/, async route => {
    const number = Number(/(\d+)\.wasm/.exec(route.request().url())[1]);
    if (route.request().resourceType() === 'xhr') late.push(number);
    else while (number >= start && !drawn) await new Promise(done => setTimeout(done, 50));
    await route.continue();
  });
  await page.goto(url); await page.waitForSelector('.body h1'); drawn = true;
  console.log(`a start loads ${start} parts, and waits for the parts ${late.join(' ')}`);
  same('a start loads parts before the machine starts', start > 1, true);
  same('the programs wait for few parts', late.length <= 6 ? 'few' : late.length, 'few');
  same('no warnings', warnings, []);
  console.log(bad ? `FAILED ${bad}` : 'all ok'); process.exitCode = bad ? 1 : 0;
});
