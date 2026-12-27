// Drives the page of a machine in a browser, for one in the page and for one of this computer: `node machine/check.cjs COSMIC`.
const {chromium} = require('playwright'), {spawn} = require('child_process'), fs = require('fs'), os = require('os'), path = require('path');
const home = fs.mkdtempSync(path.join(os.tmpdir(), 'machine-check-'));
const server = spawn(path.resolve(process.argv[2]), [path.join(__dirname, 'serve.tl'), '0'], {cwd: home, env: {...process.env, HOME: home, PWD: home, PATH: '/usr/bin:/bin'}, stdio: ['ignore', 'pipe', 'inherit']});
const ready = new Promise((done, failed) => { server.on('exit', code => failed(new Error(`serve.tl ended with ${code}`))); let said = ''; server.stdout.on('data', more => { const found = /localhost:(\d+)/.exec(said += more); if (found) done(found[1]); }); });
const main = async (browser, where) => {
  const page = await (await browser.newContext()).newPage(), PROMPT = /~ \$ $/;
  // The line that was typed last, or '' for the whole text: what is awaited comes after it.
  let typed = '';
  page.on('pageerror', error => console.log(error.message));
  page.on('console', said => console.log(said.text()));
  const all = () => page.textContent('#text');
  const until = async what => {
  for (const end = Date.now() + 20000; ;) {
    const text = await all(), at = typed ? text.lastIndexOf(typed) : 0;
    if (at >= 0 && what.test(text.slice(at + typed.length))) return;
    if (Date.now() > end) throw new Error(`no ${what} in:\n${(await all()).slice(-300)}`);
    await page.waitForTimeout(10);
  }
  };
  const type = async line => { typed = `$ ${line}\n`; await page.fill('#typed', line); await page.press('#typed', 'Enter'); };
  const run = async (line, ...wanted) => { await type(line); for (const one of [...wanted, PROMPT]) await until(one); };
  const url = `http://localhost:${await ready}/${where}`;
  console.log(url);
  let at = Date.now();
  await page.goto(url); await until(PROMPT);
  console.log(`the first prompt after ${Date.now() - at} ms`);
  await run(`echo 'print("hello " .. tostring(6 * 7))' > hello.tl; cosmic check hello.tl`, /, 0 to fix/);
  await run('cosmic hello.tl', /hello 42\n/);
  await run(`echo 'local x: integer = "a"' > bad.tl; cosmic check bad.tl; echo is $?`, /not_assignable/, /is 1\n/);
  await run(`mkdir -p p/cmd/built; echo 'return function(argv: {string}): integer print("built, " .. argv[1]!) return 0 end' > p/cmd/built/main.tl`);
  await run('cd p; cosmic build cmd/built -o . ; ./built word; cd ..', /built, word\n/);
  await type('sleep 100'); await page.waitForTimeout(200); await page.press('#typed', 'Control+c'); await until(PROMPT);
  await run('echo is $?', /is 130\n/);
  await type(`cosmic -e 'print("begun") while true do end'`); await until(/begun\n/); await page.press('#typed', 'Control+c'); await until(PROMPT);
  await run('echo is $?', /is 130\n/);
  await type('yes'); typed = ''; await page.waitForTimeout(500); await page.press('#typed', 'Control+c'); await until(PROMPT);
  await run('echo is $?', /is 130\n/);
  if (!where) {
    const other = await page.context().newPage();
    await other.goto(url); await other.waitForFunction(() => /are open in another tab/.test(document.querySelector('#text').textContent), null, {timeout: 10000}); await other.close();
  }
  at = Date.now(); typed = '';
  await page.reload(); await until(PROMPT);
  console.log(`the prompt after a reload, ${Date.now() - at} ms`);
  await run('cosmic hello.tl', /hello 42\n/);
  await run('p/built again', /built, again\n/);
  await page.press('#typed', 'Control+d'); typed = ''; await until(/ended with 0/);
  await page.context().close();
};
(async () => {
  const browser = await chromium.launch();
  try {
  for (const where of ['', '?at=/machine']) await main(browser, where);
  console.log('PASS');
  } finally { await browser.close(); server.kill(); }
})().catch(error => { console.error(error); process.exitCode = 1; }).finally(() => fs.rmSync(home, {recursive: true, force: true}));
