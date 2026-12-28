// The records of the page, the machine and its programs: the report of `Measure`, a query, and an idle page that writes nothing.
const assert = require('node:assert/strict');
require('./try.cjs')(async (page, url, {hit, tags}) => {
  const text = name => page.evaluate(name => { const it = [...document.querySelectorAll('.window')].find(one => one.querySelector('.tag').textContent.startsWith(name)); return it && (it.querySelector('.body').innerText || it.querySelector('.typed').value); }, name);
  const run = async line => { await page.locator('.window .tag').first().evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, line); await page.keyboard.press('Enter'); };
  await page.goto(url); await page.waitForSelector('.body h1'); await page.waitForTimeout(1000);
  await run('ls | wc -l'); await page.waitForTimeout(500); await run('false'); await page.waitForTimeout(500); await hit('Edit'); await page.waitForTimeout(6500);
  const began = Date.now(); await run('Measure'); await page.waitForSelector('h2:text-is("The last start")'); console.log('report', Date.now() - began, 'ms'); await page.waitForTimeout(400);
  const report = await text('+Measure'); console.log(report);
  for (const kind of ['round', 'act', 'command', 'load', 'program', 'commit', 'span']) assert(report.includes(`\n${kind}: `), kind);
  assert(/page: [\d.]+ ms \(.*html/.test(report) && /machine: [\d.]+ ms \(.*files/.test(report));
  await run(`Measure "SELECT kind, name, count, failed FROM summary WHERE kind IN ('command', 'program')"; echo e''nd61`); await page.waitForFunction(() => [...document.querySelectorAll('.typed')].some(one => one.value.includes('\nend61')), null, {timeout: 20000});
  const rows = await page.evaluate(() => [...document.querySelectorAll('.typed')].find(one => one.value.includes('\nend61')).value); console.log(rows);
  assert(rows.includes('command\tfalse\t1\t1') && rows.includes('command\tls\t1\t0') && /program\tapps\/plumb|program\tsh/.test(rows));
  await run(`Measure nonsense`); await page.waitForTimeout(1500); assert(/syntax error/.test(await page.evaluate(() => [...document.querySelectorAll('.typed')].map(one => one.value).join())));
  console.log('ok');
});
