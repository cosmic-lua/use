// A bridge that an app starts for its own machine, without a page and without a sign-in ("An app in place of the page" in cmd/bridge/README.md). This
// test is the app: it starts the bridge and `cosmic machine` with the program of the windows, and types into a window of each agent.
const {spawn} = require('child_process'), fs = require('fs'), net = require('net'), os = require('os'), path = require('path'), readline = require('readline'), {PassThrough} = require('stream');
const root = path.join(__dirname, '..'), folder = fs.mkdtempSync(path.join(os.tmpdir(), 'bridge-app-')), home = `${folder}/home`, cosmic = `${root}/bin/cosmic`, slow = Number(process.env.SLOW ?? 1);
const wait = ms => new Promise(done => setTimeout(done, ms * slow));
const until = async (what, is) => { for (let n = 0; n < 400; n++) { if (await is()) return console.log('ok ', what); await wait(100); } console.log('NOT', what); process.exitCode = 1; };
const alive = pid => { try { process.kill(pid, 0); return !/^State:\s+Z/m.test(fs.readFileSync(`/proc/${pid}/status`, 'utf8')); } catch { return false; } };
/** The processes of the stand-in `name` whose home folder is that of this test. */
const agents = name => fs.readdirSync('/proc').filter(pid => { try { return fs.readFileSync(`/proc/${pid}/cmdline`, 'utf8').includes(`${__dirname}/data/${name}`) && fs.readFileSync(`/proc/${pid}/environ`, 'utf8').includes(`HOME=${folder}\0`); } catch { return false; } });
(async () => {
  const port = await new Promise(done => { const one = net.createServer().listen(0, '127.0.0.1', () => { const {port} = one.address(); one.close(() => done(port)); }); });
  const BRIDGE = `http://localhost:${port}`, BRIDGE_SESSION = require('crypto').randomBytes(32).toString('hex');
  const env = {...process.env, XDG_CACHE_HOME: process.env.XDG_CACHE_HOME ?? path.join(os.homedir(), '.cache')};
  const bridge = spawn(cosmic, [`${root}/cmd/bridge/main.tl`, String(port)], {env: {...env, HOME: folder, PATH: `${__dirname}/data:${process.env.PATH}`, BRIDGE_SESSION}, stdio: ['pipe', 'pipe', 'inherit']});
  let machine;
  try {
    await new Promise((done, fail) => { bridge.stdout.once('data', done); bridge.once('exit', code => fail(new Error(`the bridge ended with ${code}`))); });
    const status = authorization => fetch(`${BRIDGE}/agents`, {headers: {authorization}}).then(got => got.status);
    const got = [await status('Bearer '), await status('Bearer x'), await status(`Bearer ${BRIDGE_SESSION}`)];
    await until('only the secret opens it', () => got.join() === '401,401,200');
    fs.cpSync(`${root}/static/home`, home, {recursive: true}); fs.symlinkSync('../../lib', `${home}/apps/windows/lib`); fs.mkdirSync(`${folder}/docs`); fs.writeFileSync(`${folder}/docs/names.tsv`, '');
    machine = spawn(cosmic, ['machine'], {cwd: home, env: {...env, HOME: home, CAME: `${root}/static/home`, DOCS: `${folder}/docs`, COSMIC_MEASURE: `${folder}/measures.db`, BRIDGE, BRIDGE_SESSION}, stdio: ['pipe', 'pipe', 'inherit']});
    const ask = request => machine.stdin.write(JSON.stringify({id: 'windows', ...request}) + '\n'), lines = new PassThrough(); 
    // As boot.tl does for the page. The program of the windows waits for its input beside its other tasks only if the pipe does not block.
    fs.writeFileSync(`${home}/first.tl`, 'local Env = require("cosmic.env")\nlocal Proc = require("cosmic.proc")\nlocal sys = require("cosmic.sys")\nassert(sys.set_nonblocking(0, true))\nerror(tostring(Proc.exec({ assert(Proc.executable()), "main.tl" }, { env = Env.all() })))\n');
    ask({start: {words: [`${home}/first.tl`], cwd: `${home}/apps/windows`}});
    readline.createInterface({input: machine.stdout}).on('line', line => { const {output, fd, error} = JSON.parse(line); if (error) console.log('NOT', error); if (fd === 2) process.stderr.write(Buffer.from(output, 'base64')); if (fd === 1) lines.write(Buffer.from(output, 'base64')); });
    const tags = {}, bodies = {}; let ready = false, n = 0;
    readline.createInterface({input: lines}).on('line', line => { const {path = '', data = '', add, ...said} = JSON.parse(line), [, id, file] = path.match(/^(.+)\/(\w+)$/) ?? []; ready ||= said.ready; if (said.error) console.log('NOT', said.error); if (path === 'page/layout') room(JSON.parse(data)); if (file === 'tag') tags[id] = data; if (file === 'body') bodies[id] = add === undefined ? data : (bodies[id] ?? '') + add; });
    const write = (path, data) => ask({input: Buffer.from(JSON.stringify({n: ++n, path, data}) + '\n').toString('base64')}), id = name => Object.keys(tags).find(id => tags[id].trim().split(/[\s|]/)[0] === name);
    // The page tells the sizes of the parts after each change of the layout.
    const room = columns => { write('page/room', JSON.stringify({width: 1000, zone: 'UTC', parts: [...columns.map(({id}) => ({id, height: 650})), ...columns.flatMap(({windows}) => windows.map(({id}) => ({id, tag: 24, text: 200})))]})); write('page/view', JSON.stringify({first: columns.at(-2)?.id ?? columns[0]?.id ?? '', fits: Math.min(2, columns.length), shares: '{}'})); };
    const type = (name, words) => { const it = id(name), tag = `${tags[it].split('|')[0].trim()} | ${words}`; tags[it] = tag; write(`${it}/tag`, tag); write(`${it}/ctl`, `held {}\nenter ${JSON.stringify({from: tag.length, to: tag.length, note: false, fresh: true})}`); };
    const says = (name, text) => until(`${name}: ${text}`, () => (bodies[id(name)] ?? '').includes(text));
    await until('the windows are there', () => ready && id('home.md'));
    for (const [name, words, by] of [['+Claude', 'Claude sonnet low', 'Claude Code'], ['+Antigravity', 'Antigravity helium low', 'Antigravity']]) {
      type('home.md', words); await says(name, `answers here by ${by}`); await wait(500);
      type(name, 'run echo $((6*7))'); await says(name, 'It printed 42.');
    }
    // The app crashes during a turn.
    type('+Claude', 'wait'); await until('an agent works', () => agents('claude').length === 1);
    const [agent] = agents('claude'); machine.kill('SIGKILL'); bridge.stdin.end();
    await until('the bridge ends with the app', () => bridge.exitCode !== null || bridge.signalCode !== null); await until('and its agent too', () => !alive(agent));
    if (bridge.exitCode !== 0) { console.log('NOT the bridge ended well', bridge.exitCode, bridge.signalCode); process.exitCode = 1; }
  } finally { machine?.kill('SIGKILL'); bridge.kill('SIGKILL'); await wait(300); fs.rmSync(folder, {recursive: true, force: true}); }
})().catch(error => { console.log('FAILED', error); process.exitCode = 1; });
