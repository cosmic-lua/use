// Drives the page of a machine in a browser: `node machine/check.cjs FOLDER`, where FOLDER is what `cosmic pack --page FOLDER` wrote.
const {chromium} = require('playwright'), http = require('http'), fs = require('fs'), path = require('path');
const folders = [__dirname, path.resolve(process.argv[2])];
const types = {'.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm'};
const server = http.createServer((request, response) => {
  const name = request.url === '/' ? 'index.html' : path.basename(request.url), file = folders.map(one => path.join(one, name)).find(one => fs.existsSync(one));
  if (!file) return response.writeHead(404).end();
  response.writeHead(200, {'content-type': types[path.extname(file)] ?? 'application/octet-stream'});
  fs.createReadStream(file).pipe(response);
});
const main = async () => {
  await new Promise(done => server.listen(0, '127.0.0.1', done));
  const browser = await chromium.launch(), page = await (await browser.newContext()).newPage(), PROMPT = /~ \$ $/;
  let from = 0;
  page.on('pageerror', error => console.log(error.message));
  page.on('console', said => console.log(said.text()));
  const all = () => page.textContent('#text');
  const until = async what => {
    for (const end = Date.now() + 20000; ;) {
      const found = what.exec((await all()).slice(from));
      if (found) { from += found.index + found[0].length; return; }
      if (Date.now() > end) throw new Error(`no ${what} in:\n${await all()}`);
      await page.waitForTimeout(10);
    }
  };
  const type = async line => { await page.fill('#typed', line); await page.press('#typed', 'Enter'); };
  const run = async (line, ...wanted) => { await type(line); for (const one of [...wanted, PROMPT]) await until(one); };
  const url = `http://127.0.0.1:${server.address().port}/`;
  try {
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
    from = 0; await type('yes'); await page.waitForTimeout(500); await page.press('#typed', 'Control+c'); await until(PROMPT);
    from = 0; await run('echo is $?', /is 130\n/);
    const other = await browser.contexts()[0].newPage();
    await other.goto(url); await other.waitForFunction(() => /are open in another tab/.test(document.querySelector('#text').textContent), null, {timeout: 10000}); await other.close();
    at = Date.now(); from = 0;
    await page.reload(); await until(PROMPT);
    console.log(`the prompt after a reload, ${Date.now() - at} ms`);
    await run('cosmic hello.tl', /hello 42\n/);
    await run('p/built again', /built, again\n/);
    await page.press('#typed', 'Control+d'); await until(/ended with 0/);
    console.log('PASS');
  } finally { await browser.close(); server.close(); }
};
main().catch(error => { console.error(error); process.exitCode = 1; });
