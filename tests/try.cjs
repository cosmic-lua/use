// run.mjs: no test
// Gives a test the page of the laid site in Chromium: require('./try.cjs')(async (page, url, tools) => {...}). A line of output that begins with `NOT`,
// `FAILED` or `PAGE` fails the test (run.mjs).
const {chromium} = require('playwright'), os = require('os'), path = require('path');
const {serve} = require('./serve.cjs');
/** How much longer the times are than a test gives them. A test gives those of a fast computer. */
const SLOW = Number(process.env.SLOW ?? 1);
/** Makes the times that a test gives to `page` and its locators longer, except the short ones, which give the speed of a finger or of the mouse. */
function slower(page) {
  const longer = how => how?.timeout ? {...how, timeout: how.timeout * SLOW} : how, its = Object.getPrototypeOf(page), locator = Object.getPrototypeOf(page.locator('html'));
  if (its.slower) return;
  its.slower = true;
  const change = (it, name, given) => { const real = it[name]; it[name] = function (...all) { return real.apply(this, given(all)); }; };
  change(its, 'waitForTimeout', ([ms]) => [ms < 40 ? ms : ms * SLOW]); change(its, 'setDefaultTimeout', ([ms]) => [ms * SLOW]);
  change(its, 'waitForFunction', ([does, arg, how]) => [does, arg, longer(how)]); change(its, 'waitForSelector', ([what, how]) => [what, longer(how)]);
  change(locator, 'waitFor', ([how]) => [longer(how)]);
}
module.exports = async does => {
  const server = serve();
  await new Promise(done => server.listen(0, '127.0.0.1', done));
  const browser = await chromium.launch(), page = await browser.newPage({viewport: {width: 1000, height: 700}});
  slower(page); page.setDefaultTimeout(20000); page.on('pageerror', error => console.log('PAGE', error.message)); page.on('console', said => console.log('SAID', said.text()));
  const url = `http://localhost:${server.address().port}/`;
  /** Presses the command `word` in the tag number `n` that has it. */
  const hit = async (word, n = 0) => {
    const at = await page.evaluate(([word, n]) => { const box = [...CSS.highlights.get('command'), ...CSS.highlights.get('quiet')].sort((a, b) => a.compareBoundaryPoints(Range.START_TO_START, b)).filter(one => one.toString() === word)[n].getBoundingClientRect(); return [box.left + box.width / 2, box.top + box.height / 2]; }, [word, n]);
    // The tag of a column appears while the mouse is on its strip.
    const strip = await page.evaluate(([word, n]) => { const range = [...CSS.highlights.get('command'), ...CSS.highlights.get('quiet')].sort((a, b) => a.compareBoundaryPoints(Range.START_TO_START, b)).filter(one => one.toString() === word)[n], line = range.startContainer.parentElement.closest('.column > .line'); return line && getComputedStyle(line).position === 'absolute' ? [range.getBoundingClientRect().x + 5, line.getBoundingClientRect().bottom - 3] : null; }, [word, n]);
    if (strip) { await page.mouse.move(...strip); await page.waitForTimeout(250); await page.mouse.move(...at); }
    await page.mouse.click(...at);
  };
  const port = server.address().port, down = () => new Promise(done => { server.close(done); server.closeAllConnections(); }), up = () => new Promise(done => server.listen(port, '127.0.0.1', done));
  const tags = () => page.evaluate(() => [...document.querySelectorAll('.tag')].map(one => one.textContent));
  try { await does(page, url, {hit, tags, down, up}); } catch (error) { console.log('FAILED', error.message.slice(0, 1500)); await page.screenshot({path: path.join(process.env.PICTURES ?? os.tmpdir(), path.basename(require.main.filename, '.cjs') + '.png')}); process.exitCode = 1; }
  await browser.close(); server.close();
};
