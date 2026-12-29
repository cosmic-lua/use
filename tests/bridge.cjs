// The page from a bridge (cmd/bridge): the sign-in with a passkey of a stand-in device, and agents whose turns are processes of stand-ins for
// Claude Code and Antigravity (data/claude, data/agy). BRIDGE names another bridge to test, such as `python3 FILE`.
const {spawn, execFileSync} = require('child_process'), fs = require('fs'), net = require('net'), os = require('os'), path = require('path');
require('./try.cjs')(async (page, site) => {
  const same = (what, is, wanted) => console.log(JSON.stringify(is) === JSON.stringify(wanted) ? 'ok ' : 'NOT', what, JSON.stringify(is)), wait = ms => page.waitForTimeout(ms);
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'bridge-')), port = await new Promise(done => { const one = net.createServer().listen(0, '127.0.0.1', () => { const {port} = one.address(); one.close(() => done(port)); }); });
  const [program, ...words] = process.env.BRIDGE?.split(' ') ?? [path.join(__dirname, '../bin/cosmic'), path.join(__dirname, '../cmd/bridge/main.tl')];
  let bridge;
  const start = async () => {
    bridge = spawn(program, [...words, String(port), site.slice(0, -1)], {env: {...process.env, XDG_CACHE_HOME: process.env.XDG_CACHE_HOME ?? path.join(os.homedir(), '.cache'), HOME: home, PATH: `${__dirname}/data:${process.env.PATH}`}, stdio: ['ignore', 'pipe', 'inherit']});
    return new Promise((done, fail) => { let all = ''; bridge.stdout.on('data', part => { all += part; if (all.includes('\n')) done(all.trim()); }); bridge.on('exit', code => fail(new Error(`the bridge ended with ${code}`))); });
  };
  const end = () => new Promise(done => { bridge.removeAllListeners('exit'); bridge.on('exit', done); bridge.kill(); });
  /** The number of processes of the stand-in that run in the folder of this test. */
  const running = (which = 'claude') => execFileSync('ps', ['-eo', 'pid,args']).toString().split('\n').filter(line => line.includes(`${__dirname}/data/${which}`) && fs.existsSync(`/proc/${line.trim().split(' ')[0]}/cwd`) && fs.readlinkSync(`/proc/${line.trim().split(' ')[0]}/cwd`).startsWith(home)).length;
  const until = async (what, does) => { for (let n = 0; n < 100; n++) { if (await does()) return console.log('ok ', what); await wait(100); } console.log('NOT', what); };
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})}).first();
  const line = async (name, words) => { await win(name).locator('.tag').evaluate(it => { it.textContent = it.textContent.split('|')[0] + '| '; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }); await page.keyboard.type(words); await page.keyboard.press('Enter'); };
  const word = async (name, what) => { await win(name).locator('.tag').evaluate((it, what) => { it.focus(); getSelection().collapse(it.firstChild, it.textContent.indexOf(what) + 1); }, what); await page.keyboard.press('Enter'); };
  const says = (name, text) => win(name).locator('.body', {hasText: text}).waitFor({state: 'attached'});
  // The commands last as many times longer as the waits of this test (try.cjs).
  const slow = Number(process.env.SLOW ?? 1);
  try {
    const cdp = await page.context().newCDPSession(page); await cdp.send('WebAuthn.enable');
    await cdp.send('WebAuthn.addVirtualAuthenticator', {options: {protocol: 'ctap2', ctap2Version: 'ctap2_1', transport: 'internal', hasResidentKey: true, hasUserVerification: true, isUserVerified: true, hasPrf: true, automaticPresenceSimulation: true}});
    const first = await start(), url = `http://localhost:${port}/`;
    same('the first address has a code', /^http:\/\/localhost:\d+\/sign-in#.{16,}$/.test(first), true);
    const status = (path, how) => fetch(url + path, how).then(got => got.status);
    same('no agent without the sign-in', await Promise.all([status('agents'), status('agents', {method: 'POST', body: '{}'}), status('sign-in', {method: 'POST', body: '{"key":"x","code":"y"}'})]), [401, 401, 403]);
    // A window of Claude says where to sign in, and does not ask for a key.
    await page.goto(url); await page.waitForSelector('.body h1'); await line('home.md', 'Show 9 Windows'); await wait(3000); await line('home.md', 'Claude sonnet low'); await says('+Claude', 'sonnet answers here by Claude Code, with low effort'); await line('+Claude', 'early'); await says('+Claude', `Sign in at ${url}sign-in`);
    await page.goto(first); await page.click('button'); await page.waitForURL(url); await page.waitForSelector('.body h1');
    same('the bridge keeps only a hash', /^[0-9a-f]{64}$/.test(fs.readFileSync(path.join(home, '.use-bridge/key'), 'utf8')), true);
    await line('+Claude', 'who are you'); await says('+Claude', 'sonnet with low, told agent.md.');
    await line('+Claude', 'run echo $((6*7)) > six; cat six'); await says('+Claude', 'It printed 42.');
    await until('each turn ends its process', () => running() === 0);
    await line('+Claude', `run sleep ${2 * slow}; echo slept`); await wait(1200); await line('+Claude', 'and this'); await says('+Claude', 'It printed slept. Also heard: and this.');
    await line('+Claude', 'recall'); await says('+Claude', `I know who are you, run echo \$((6*7)) > six; cat six, run sleep ${2 * slow}; echo slept, and this, recall.`);
    // Two calls that the agent makes together run at the same time.
    await line('+Claude', 'run sleep 2; cat second beside echo met > second'); await says('+Claude', 'It printed met.');
    same('each call is in the transcript once', await win('+Claude').locator('.body .stack').last().locator('span').allTextContents(), ['ran sleep 2; cat second', 'ran echo met > second']);
    // Stop ends the turn, and the conversation goes on.
    await line('+Claude', 'wait'); await until('it works', () => running() === 1); await wait(500); await word('+Claude', 'Stop'); await says('+Claude', 'stopped'); await line('+Claude', 'back'); await says('+Claude', 'You said back.');
    // A line that would start a program on the computer does not reach Claude Code.
    same('only some lines pass', await page.evaluate(async () => { const {id} = await (await fetch('/agents', {method: 'POST', body: '{}'})).json(), sent = line => fetch(`/agents/${id}`, {method: 'POST', body: line}).then(({status}) => status), all = []; for (const line of ['{"type":"control_request","request_id":"x","request":{"subtype":"mcp_set_servers","servers":{}}}', '{"type":"control_request","request_id":"x","request":{"subtype":"initialize"}}', 'words', '{"type":"user",\n"message":{"role":"user","content":"hello"}}']) all.push(await sent(line)); await fetch(`/agents/${id}`, {method: 'DELETE'}); return all; }), [400, 400, 400, 204]);
    same('no conversation from a file', await page.evaluate(async () => { const {id} = await (await fetch('/agents', {method: 'POST', body: '{"resume":"/tmp/t.jsonl"}'})).json(); await new Promise(done => setTimeout(done, 1000)); const {ended} = (await (await fetch(`/agents?${id}=0`)).json())[id]; await fetch(`/agents/${id}`, {method: 'DELETE'}); return ended; }), false);
    // More agents at once than a browser has connections to a server.
    for (let n = 2; n < 10; n++) { await line('home.md', 'Claude'); await says(`+Claude${n}`, 'answers here'); }
    for (let n = 2; n < 10; n++) { await line(`+Claude${n}`, `run sleep 3; echo ${n}${n}`); }
    for (let n = 2; n < 10; n++) await says(`+Claude${n}`, `It printed ${n}${n}.`);
    console.log('ok  eight at once');
    // An agent that asks another one waits for the answer.
    await line('+Claude', 'ask +Claude3 hello'); await says('+Claude', 'It says: You said'); console.log('ok  an agent asks another one');
    // Antigravity, for the bridges that have it.
    if (!process.env.BRIDGE) {
      const [name] = ['+Antigravity']; await line('home.md', 'Antigravity helium low'); await says(name, 'antigravity/helium answers here by Antigravity, with low effort');
      await line(name, 'who are you'); await says(name, 'gemini-helium-low, told agent.md.');
      await line(name, 'run sleep 2; cat third beside echo met > third'); await says(name, 'It printed met.');
      await line(name, `run sleep ${2 * slow}; echo slept`); await wait(1200); await line(name, 'and this'); await says(name, 'It printed slept. Also heard: and this.');
      await line(name, 'wait'); await until('it works', () => running('agy') === 1); await wait(1000); await word(name, 'Stop'); await says(name, 'stopped'); await line(name, 'recall'); await says(name, `I know who are you, run sleep 2; cat third beside echo met > third, run sleep ${2 * slow}; echo slept, wait, recall.`);
      await line(name, 'ask +Claude3 hello'); await says(name, 'It says: You said'); await until('its process ends too', () => running('agy') === 0);
      for (const file of fs.readdirSync(path.join(home, '.use-bridge/antigravity')).filter(file => file.endsWith('.json'))) fs.rmSync(path.join(home, '.use-bridge/antigravity', file)); await line(name, 'anew'); await says(name, 'no longer has the earlier conversation'); await says(name, 'You said anew.');
      same('only some lines pass to it', await page.evaluate(async () => { const {id} = await (await fetch('/agents', {method: 'POST', body: '{"program":"antigravity"}'})).json(), all = []; for (const method of ['session/load', 'session/fork', 'initialize']) all.push((await fetch(`/agents/${id}`, {method: 'POST', body: JSON.stringify({jsonrpc: '2.0', id: 1, method, params: {}})})).status); await fetch(`/agents/${id}`, {method: 'DELETE'}); return all; }), [400, 400, 204]); await wait(300);
      // One window changes from Claude Code to Antigravity and back.
      await word('+Claude4', 'Model'); await says('+Claude4', 'Which model?'); await line('+Claude4', 'antigravity/neon'); await says('+Claude4', 'antigravity/neon answers here by Antigravity'); await line('+Claude4', 'hello neon'); await says('+Claude4', 'You said hello neon.');
      await word('+Claude4', 'Model'); await wait(500); await line('+Claude4', 'haiku'); await says('+Claude4', 'haiku answers here by Claude Code'); await line('+Claude4', 'recall'); await says('+Claude4', 'I know recall.');
      same('no file of an agent stays', fs.readdirSync(path.join(home, '.use-bridge/antigravity/.agents/agents')), []);
    }
    // The page loads again in the middle of a turn.
    await line('+Claude', `run sleep ${3 * slow}; echo later`); await wait(1000); await page.reload(); await page.waitForSelector('.body h1'); await says('+Claude', 'It printed later.');
    console.log('ok  a turn goes on after a reload');
    // A window that closes ends its turn.
    await line('+Claude2', 'wait'); await until('it works', () => running() === 1); await wait(500); await word('+Claude2', 'Del'); await until('its process ends with its window', () => running() === 0);
    // The bridge starts again: the person signs in with the same passkey, and the conversation is there.
    await end(); same('the next address has no code', await start(), `${url}sign-in`); await line('+Claude', 'hello'); await until('it says where to sign in', async () => (await win('+Claude').locator('.body').textContent()).split('Sign in at').length === 3); await page.goto(`${url}sign-in`); await page.click('button'); await page.waitForURL(url); await page.waitForSelector('.body h1'); await line('+Claude', 'recall'); await says('+Claude', `run sleep ${3 * slow}; echo later, recall.`);
    // Claude Code deleted the conversation.
    for (const file of fs.readdirSync(path.join(home, '.use-bridge/work'))) fs.rmSync(path.join(home, '.use-bridge/work', file)); await line('+Claude', 'anew'); await says('+Claude', 'no longer has the earlier conversation'); await says('+Claude', 'You said anew.');
  } finally { bridge?.removeAllListeners('exit'); bridge?.kill(); await wait(300); fs.rmSync(home, {recursive: true, force: true}); }
});
