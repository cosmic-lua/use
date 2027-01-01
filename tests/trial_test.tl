--- A trial, not for main: the time from an act of a drag to the layout that answers it.
local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 400, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local SETUP <const> = [=[async () => {
  const {write} = await import('/app.js'), T = globalThis.T = {last: undefined, acts: new Map(), done: []};
  const painted = () => new Promise(done => requestAnimationFrame(() => { const c = new MessageChannel(); c.port1.onmessage = () => done(performance.now()); c.port2.postMessage(0); }));
  const sleep = ms => new Promise(done => setTimeout(done, ms));
  const rank = (all, p) => { const s = all.toSorted((a, b) => a - b); return s.length ? Math.round(s[Math.min(s.length - 1, Math.floor(p * s.length))] * 10) / 10 : null; };
  const told = ({data}) => {
    const now = performance.now();
    if (data?.kind === 'layout') { T.last = data; T.came = now; }
    if (data?.kind === 'did' && T.acts.has(data.n)) { const act = T.acts.get(data.n); T.acts.delete(data.n); act.took = data.took; act.error = data.error; act.layout = T.came >= act.at ? T.came - act.at : NaN; act.end(); }
  };
  its.hears = told;
  T.put = (path, data) => { const act = {at: performance.now()}; act.over = Promise.race([new Promise(end => { act.end = end; }), sleep(15000).then(() => { if (act.took === undefined) act.lost = true; })]); T.acts.set(write(path, data), act); T.done.push(act); return act; };
  T.sum = (name, late) => { const all = T.done.splice(0), ms = all.map(it => it.layout).filter(it => !Number.isNaN(it)), took = all.map(it => it.took).filter(it => it !== undefined);
    return {name, n: all.length, none: all.length - ms.length, errors: all.filter(it => it.error).length, lost: all.filter(it => it.lost).length, p50: rank(ms, .5), p95: rank(ms, .95), max: rank(ms, 1), over8: ms.filter(it => it > 8.3).length, over16: ms.filter(it => it > 16.7).length, took50: rank(took, .5), took95: rank(took, .95), paint50: late && rank(late, .5), paint95: late && rank(late, .95)}; };
  /** The acts: the line between the first two windows in view of the first column, the line between two columns, and a window that changes its column. */
  const box = id => T.last.columns.find(it => it.id === id);
  T.make = {
    rows() { const c = T.last.columns.find(it => it.seen && it.windows.filter(w => w.seen).length > 1), w = c.windows.filter(w => w.seen)[1]; return n => [`${w.id}/ctl`, `divide ${150 + n % 100}`]; },
    columns() { const c = T.last.columns.filter(it => it.seen)[1]; return n => [`${c.id}/ctl`, `divide ${400 + n % 100}`]; },
    drop() { const [a, b] = T.last.columns.filter(it => it.seen), w = a.windows.filter(w => w.seen)[0]; return n => [`${w.id}/ctl`, `drop ${[a, b][n % 2].id} ${100 + n % 300}`]; },
  };
  /** One act at a time, and then a pause. */
  T.single = async (kind, count) => { const make = T.make[kind](), late = []; for (let n = 1; n <= count; n++) { const act = T.put(...make(n)); await act.over; late.push(await painted() - act.at); await sleep(40); } return T.sum(`${kind}, one at a time`, late); };
  /** `per` acts in each frame, whether or not the last ones are answered, as a browser reports a mouse. `missed` counts frames that no new layout reached. */
  T.steady = async (kind, per, count) => { const make = T.make[kind](), all = [], late = []; let n = 0, missed = 0, came = T.came, last = performance.now(), long = 0;
    for (let k = 0; k < count; k++) { await new Promise(done => requestAnimationFrame(done)); const now = performance.now(); if (now - last > 25) long++; last = now; if (k && T.came === came) missed++; came = T.came;
      for (let j = 0; j < per; j++) { const act = T.put(...make(++n)); all.push(act.over); if (j === per - 1) all.push(act.over.then(painted).then(at => late.push(at - act.at))); } }
    await Promise.all(all); return {...T.sum(`${kind}, ${per} each frame`, late), frames: count, missed, long}; };
  /** What a drag does today: the page follows the mouse itself. */
  T.watch = () => { T.moves = []; addEventListener('pointermove', event => { if (!(event.buttons & 1)) return; const at = performance.now(); setTimeout(() => {}); painted().then(end => T.moves.push(end - at)); }, true); };
  T.wide = () => its.all('.column, .window').filter(e => e.checkVisibility()).map(e => e.getBoundingClientRect()).map(r => `${Math.round(r.width)}x${Math.round(r.height)}`).join(' ');
  T.local = name => { const all = T.moves.splice(0); return {name, n: all.length, paint50: rank(all, .5), paint95: rank(all, .95)}; };
}]=]

local function say(it: Page, script: string, ...: Json.Value)
  print("TRIAL " .. tostring(assert(Json.encode(it:get(script, ...)))))
end

local function test_drag()
  Page.run({ width = 1400, height = 900, timeout_ns = 120000000000 }, function(it: Page)
    it:js(SETUP)
    it:js("() => T.watch()")
    it:line("home.md", "New a1.txt")
    it:window("a1.txt")
    it:hit("Newcol")
    it:is("two columns", "its.all('.column').length", 2)
    it:line("column 2", "New b1.txt")
    it:window("b1.txt")
    it:line("b1.txt", "New b2.txt")
    it:window("b2.txt")
    local function all(name: string)
      it:still()
      it:pause()
      say(it, "name => ({setup: name, columns: T.last.columns.length, windows: T.last.columns.flatMap(c => c.windows).length, seen: T.last.columns.filter(c => c.seen).flatMap(c => c.windows.filter(w => w.seen)).length, bytes: JSON.stringify(T.last).length})", name)
      for _, kind in ipairs({ "rows", "columns", "drop" }) do
        say(it, "kind => T.single(kind, 60)", kind)
        say(it, "kind => T.steady(kind, 1, 240)", kind)
      end
      for _, kind in ipairs({ "rows", "columns" }) do
        local at = it:at("kind => { const id = T.make[kind]()(1)[0].split('/')[0], all = its.all('.edge').filter(e => e.checkVisibility()).map(e => e.getBoundingClientRect()).filter(r => r.width && r.x >= 0 && r.x + r.width / 2 < innerWidth && r.y < innerHeight && document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2)?.matches('.edge') && (kind === 'rows') === (r.width > r.height)); return {x: all[0].x + all[0].width / 2, y: all[0].y + all[0].height / 2}; }", kind)
        print("TRIAL before " .. tostring(it:get('T.wide()')))
        assert(it.page:move(at.x, at.y))
        assert(it.page:hold())
        for n = 1, 70 do
          local far = (n % 20) * 3
          assert(it.page:move(at.x + (if kind == "columns" then far else 0 end), at.y + (if kind == "rows" then far else 0 end)))
          assert(Clock.sleep(Clock.ms(40)))
        end
        print("TRIAL held " .. tostring(it:get('T.wide()')))
        assert(it.page:release())
        say(it, "name => T.local(name)", kind .. ", today, by the page itself")
      end
    end
    for n = 3, 8 do
      it:hit("Newcol")
      it:is("a new column", "its.all('.column').length", n)
    end
    it:sh("for c in 1 2 3 4 5 6 7 8; do for n in 1 2 3 4 5; do printf 'column '$c'\\nrun seq 200\\n' > /mnt/acme/new/ctl; done; done; sleep 12")
    all("many")
    it:starts("for n in $(seq 1000); do echo line $n; sleep 0.05; done")
    it:pause()
    all("many, and a program that prints")
    it:starts("while true; do seq 20; sleep 0.05; done")
    it:pause()
    print("TRIAL heavy")
    for _ = 1, 3 do
      say(it, "kind => T.steady(kind, 1, 60)", "rows")
      say(it, "() => ({longest: Math.max(...its.all('textarea').map(e => e.value.length))})")
    end
  end)
end

