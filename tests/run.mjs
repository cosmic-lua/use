// Runs the tests of the page in Chromium: `node tests/run.mjs [NAME...]`, after `cd site && ../bin/cosmic main.tl make && ../bin/cosmic main.tl lay ../site-out`.
// It needs Playwright. CHROME names another browser than that of Playwright. Without a name it runs each file here, except those whose first line
// is `// run.mjs: no test`. PART=1/3 runs the first of three parts of them. Each test serves the site itself, at a port of its own (serve.cjs).
import {spawn} from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';

const here = import.meta.dirname, AT_ONCE = Math.min(4, Math.max(1, Math.floor(os.availableParallelism() / (process.env.CI ? 1 : 2)))), MOST_MS = 300_000;
const [part, of] = (process.env.PART ?? '1/1').split('/').map(Number);
const names = process.argv.length > 2 ? process.argv.slice(2) : fs.readdirSync(here).filter(file => file.endsWith('.cjs') && !fs.readFileSync(path.join(here, file), 'utf8').startsWith('// run.mjs: no test')).map(file => file.slice(0, -4)).filter((_, n) => n % of === part - 1);
const pictures = process.env.PICTURES = fs.mkdtempSync(path.join(os.tmpdir(), 'pictures-'));
/** How much longer the times are than a test gives them (try.cjs). */
let slow = 2;
const failed = [];
async function one(name) {
  const began = Date.now(), out = [];
  const status = await new Promise(done => {
    const child = spawn('node', [`${here}/${name}.cjs`], {env: {...process.env, SLOW: slow, ...(process.env.CHROME ? {NODE_OPTIONS: `--require ${here}/chrome.cjs`} : {})}, timeout: MOST_MS});
    child.stdout.on('data', part => out.push(part)); child.stderr.on('data', part => out.push(part)); child.on('close', (code, signal) => done(signal ?? code));
  });
  const said = Buffer.concat(out).toString(), wrong = said.split('\n').filter(line => /^NOT|FAILED|^PAGE/.test(line)), ok = status === 0 && !wrong.length;
  if (!ok) { failed.push(name); console.log(wrong.join('\n').slice(0, 3000) || said.slice(-3000)); const at = said.indexOf('FAILED '); if (at >= 0) console.log(said.slice(at, at + 1800)); }
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}, ${Math.round((Date.now() - began) / 1000)} s${status === 0 ? '' : `: ${status}`}`);
}
const left = [...names];
await Promise.all(Array.from({length: AT_ONCE}, async () => { while (left.length) await one(left.shift()); }));
// Browsers that run together can slow one another down. A test that failed runs once more, alone, and has to pass then.
const again = failed.splice(0);
slow = 3;
if (again.length) console.log(`once more, alone: ${again.join(', ')}`);
for (const name of again) await one(name);
console.log(failed.length ? `${failed.length} of ${names.length} failed: ${failed.join(', ')}. Their pictures are in ${pictures}` : `${names.length} passed${again.length ? `, ${again.length} of them at the second try: ${again.join(', ')}` : ''}`);
process.exit(failed.length ? 1 : 0);
