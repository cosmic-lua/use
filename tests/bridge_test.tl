local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Page = require("tests.page")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER", "BRIDGE", "XDG_CACHE_HOME" }, requires = { "env:COSMIC_BROWSER" } }

--- A bridge (cmd/bridge/main.tl, or the command in the variable BRIDGE) in a home folder of its own, whose Claude Code and Antigravity are the stand-ins of the folder `bridge`.
local class Bridge
  home: string
  port: integer
  --- The site that it gives.
  site: string
  mut process?: Child.Handle

  --- Starts the bridge, and returns the address that it prints.
  function start(self): string
    local here = assert(Fs.absolute("."))
    local cosmic = here .. "/bin/cosmic"
    local words: mut {string} = { cosmic, here .. "/cmd/bridge/main.tl" }
    local other = Env.get("BRIDGE")
    if other ~= nil then
      words = { table.unpack(String.split(other, " ")) }
      words[1] = assert(Proc.find(words[1]!))
    end
    words[#words + 1] = tostring(self.port)
    words[#words + 1] = self.site
    local process = assert(Child.start(words, {
      env = { HOME = self.home, XDG_CACHE_HOME = Env.get("XDG_CACHE_HOME") or ((Env.get("HOME") or "") .. "/.cache"), COSMIC = cosmic, PATH = here .. "/tests/bridge:" .. (Env.get("PATH") or "") },
      stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
    }))
    self.process = process
    for line in Stream.lines(assert(process.stdout_stream)):each() do
      return line
    end
    error("the bridge ended")
  end
end

--- Returns the number of processes of the stand-in `name` that this bridge runs.
local function running(bridge: Bridge, name: string): integer
  local out = 0
  for _, id in ipairs(assert(Fs.list("/proc"))) do
    if id:find("^%d+$") ~= nil then
      local words, _ = Fs.read("/proc/" .. id .. "/cmdline")
      local folder, _ = Fs.readlink("/proc/" .. id .. "/cwd")
      if words ~= nil and folder ~= nil and words:find("/bridge/" .. name .. ".tl\0", 1, true) ~= nil and folder:sub(1, #bridge.home) == bridge.home then
        out = out + 1
      end
    end
  end
  return out
end

--- Waits until this bridge runs `wanted` processes of the stand-in `name`. If a program ends between two requests for the lines of its agent, the
--- page ends the agent only after a minute (static/bridge.js).
local function runs(bridge: Bridge, name: string, wanted: integer)
  local until_ns = Clock.monotonic_ns() + Clock.seconds(80)
  while running(bridge, name) ~= wanted do
    if Clock.monotonic_ns() > until_ns then
      error(tostring(running(bridge, name)) .. " processes of " .. name .. " and not " .. tostring(wanted), 2)
    end
    assert(Clock.sleep(Clock.ms(20)))
  end
end

--- Removes the conversations that a stand-in keeps in `folder`.
local function forget(folder: string)
  for _, name in ipairs(assert(Fs.list(folder))) do
    if name:find("%.json$") ~= nil then assert(Fs.remove(folder .. "/" .. name)) end
  end
end

--- Runs `does` with a page that comes from a bridge, and the address that the bridge printed first. The page is at no address yet.
local function with(does: function(it: Page, bridge: Bridge, first: string))
  Page.run({}, function(it: Page)
    it:passkeys()
    local home <const> = assert(Fs.mkdtemp("bridge-"))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local bridge: Bridge = { home = home, port = port, site = it.url:sub(1, -2), process = nil }
    local first = bridge:start()
    it.url = "http://localhost:" .. tostring(port) .. "/"
    does(it, bridge, first)
    assert(bridge.process!:stop())
  end, true)
end

--- Goes to the address `at` of the sign-in, uses the passkey there, and waits for the page.
local function sign_in(it: Page, at: string)
  assert(it.page:go(at))
  it:click("button")
  it:is("the page after the sign-in", "location.pathname", "/")
  it:ready()
end

--- Types `words` for the agent `name`, and waits for `answer` in its window.
local function say(it: Page, name: string, words: string, answer: string)
  it:line(name, words)
  it:text(name, answer)
end

--- Types `wait` for the agent `name`, and waits until its stand-in has the word, in a conversation in `folder`. Then it works until something ends
--- its turn. Words that come before that go to the agent together with the next ones.
local function busy(it: Page, name: string, folder: string)
  it:line(name, "wait")
  local until_ns = Clock.monotonic_ns() + Clock.seconds(40)
  while true do
    for _, file in ipairs(assert(Fs.list(folder))) do
      local kept, _ = Fs.read(folder .. "/" .. file)
      if kept ~= nil and kept:find('"wait"]', 1, true) ~= nil then return end
    end
    assert(Clock.monotonic_ns() < until_ns, name .. " did not get the word")
    assert(Clock.sleep(Clock.ms(20)))
  end
end

--- Sends `lines` to a new agent with `options` by the page itself, and returns the status of each answer.
local function sent(it: Page, options: Json.Value, lines: {string}): Json.Value
  return it:get([[async (options, lines) => {
    const {id} = await (await fetch('/agents', {method: 'POST', body: JSON.stringify(options)})).json(), all = [];
    for (const line of lines) all.push((await fetch(`/agents/${id}`, {method: 'POST', body: line})).status);
    await fetch(`/agents/${id}`, {method: 'DELETE'});
    return all.join();
  }]], options, Json.array(lines))
end

--- The sign-in with a passkey, and the turns of Claude Code.
local function test_claude_code_by_the_bridge()
  with(function(it: Page, bridge: Bridge, first: string)
    assert(first:find("^http://localhost:%d+/sign%-in#" .. ("."):rep(16)) ~= nil, first)
    local function status(method: string, path: string, body?: string): integer
      return assert(Http.request(method, "http://127.0.0.1:" .. tostring(bridge.port) .. path, { headers = { Host = "localhost:" .. tostring(bridge.port) }, body = body, timeout_ns = Clock.seconds(20) })).status
    end
    assert(status("GET", "/agents") == 401 and status("POST", "/agents", "{}") == 401 and status("POST", "/sign-in", '{"key":"x","code":"y"}') == 403, "no agent without the sign-in")
    -- A window of Claude says where to sign in, and does not ask for a key.
    it:go()
    it:line("home.md", "Claude sonnet low")
    it:text("+Claude", "sonnet answers here by Claude Code, with low effort")
    say(it, "+Claude", "early", "Sign in at " .. it.url .. "sign-in")
    sign_in(it, first)
    local key = assert(Fs.read(bridge.home .. "/.use-bridge/key"))
    assert(#key == 64 and key:find("[^0-9a-f]") == nil, "the bridge keeps only a hash")
    say(it, "+Claude", "who are you", "sonnet with low, told agent.md.")
    say(it, "+Claude", "run echo $((6*7)) > six; cat six", "It printed 42.")
    runs(bridge, "claude", 0)
    -- What the person types during a turn goes to the model with the result of the tool.
    it:line("+Claude", "run while [ ! -e go ]; do sleep 0.1; done; echo slept")
    it:text("+Claude", "ran while")
    it:line("+Claude", "and this")
    it:line("home.md", "echo > go")
    it:text("+Claude", "It printed slept. Also heard: and this.")
    say(it, "+Claude", "recall", "echo slept, and this, recall.")
    -- Two calls run at the same time, and each is in the transcript once.
    say(it, "+Claude", "run while [ ! -s second ]; do sleep 0.1; done; cat second beside echo met > second", "It printed met.")
    it:is("the calls", "[...[...its.window('+Claude').querySelectorAll('.body .stack')].at(-1).querySelectorAll('span')].map(it => it.textContent)", { "ran while [ ! -s second ]; do sleep 0.1; done; cat second", "ran echo met > second" })
    -- Stop ends the turn, and the conversation goes on.
    busy(it, "+Claude", bridge.home .. "/.use-bridge/work")
    runs(bridge, "claude", 1)
    it:command("+Claude", "Stop")
    it:text("+Claude", "stopped")
    say(it, "+Claude", "back", "You said back.")
    -- A line that would start a program on the computer does not reach Claude Code, and it reads no file as a conversation.
    local none: {string: Json.Value} = {}
    local got = sent(it, none, { '{"type":"control_request","request_id":"x","request":{"subtype":"mcp_set_servers","servers":{}}}', '{"type":"control_request","request_id":"x","request":{"subtype":"initialize"}}', "words", '{"type":"user",\n"message":{"role":"user","content":"hello"}}' })
    assert(got == "400,400,400,204", tostring(got))
    assert(sent(it, { resume = "/tmp/t.jsonl" }, { '{"type":"user","message":{"role":"user","content":"hello"}}' }) == "204", "the path is no conversation")
    -- The page loads again in the middle of a turn.
    it:line("+Claude", "run while [ ! -e later ]; do sleep 0.1; done; echo later")
    it:is("the call", "its.text('+Claude').includes('ran while [ ! -e later ]')", true)
    it:reload()
    it:line("home.md", "echo > later")
    it:text("+Claude", "It printed later.")
    -- A window that closes ends its turn.
    busy(it, "+Claude", bridge.home .. "/.use-bridge/work")
    runs(bridge, "claude", 1)
    it:command("+Claude", "Del")
    runs(bridge, "claude", 0)
  end)
end

--- More agents at once than a browser has connections to a server, an agent that asks another one, and a bridge that starts again.
local function test_many_agents_of_a_bridge()
  with(function(it: Page, bridge: Bridge, first: string)
    sign_in(it, first)
    local function name(n: integer): string
      return "+Claude" .. (if n > 1 then tostring(n) else "" end)
    end
    for n = 1, 8 do
      it:line("home.md", "Claude")
      it:text(name(n), "answers here")
    end
    for n = 1, 8 do
      it:line(name(n), "run while [ ! -e go ]; do sleep 0.1; done; echo " .. tostring(n) .. tostring(n))
    end
    for n = 1, 8 do
      it:text(name(n), "ran while")
    end
    it:line("home.md", "echo > go")
    for n = 1, 8 do
      it:text(name(n), "It printed " .. tostring(n) .. tostring(n) .. ".")
    end
    say(it, "+Claude", "ask +Claude3 hello", "It says: You said")
    -- The person signs in with the same passkey, and the conversation is there.
    assert(bridge.process!:stop())
    local again = bridge:start()
    assert(again == it.url .. "sign-in", again)
    say(it, "+Claude", "hello", "Sign in at")
    print("again", Clock.monotonic_ns() // 1000000)
    local ok, why = pcall(function() sign_in(it, again) end)
    print("signed", Clock.monotonic_ns() // 1000000, ok, why)
    local out = assert(Child.run({ "/bin/sh", "-c", "ps -eo pid,stat,rss,vsz,pcpu,etimes,args --sort=-rss | cut -c1-260 | head -14; free -m" }, { timeout_ns = Clock.seconds(20) }))
    print(out.stdout)
    assert(ok)
    say(it, "+Claude", "recall", "ask +Claude3 hello, recall.")
    -- Claude Code deleted the conversation.
    forget(bridge.home .. "/.use-bridge/work")
    it:line("+Claude", "anew")
    it:text("+Claude", "no longer has the earlier conversation")
    it:text("+Claude", "You said anew.")
  end)
end

local function test_antigravity_by_the_bridge()
  with(function(it: Page, bridge: Bridge, first: string)
    sign_in(it, first)
    local folder, its = bridge.home .. "/.use-bridge/antigravity", "+Antigravity"
    it:line("home.md", "Antigravity helium low")
    it:text(its, "antigravity/helium answers here by Antigravity, with low effort")
    say(it, its, "who are you", "gemini-helium-low, told agent.md.")
    say(it, its, "run while [ ! -s second ]; do sleep 0.1; done; cat second beside echo met > second", "It printed met.")
    it:line(its, "run while [ ! -e go ]; do sleep 0.1; done; echo slept")
    it:text(its, "ran while [ ! -e go ]")
    it:line(its, "and this")
    it:line("home.md", "echo > go")
    it:text(its, "It printed slept. Also heard: and this.")
    busy(it, its, folder)
    runs(bridge, "agy", 1)
    it:command(its, "Stop")
    it:text(its, "stopped")
    say(it, its, "recall", "echo slept, wait, recall.")
    it:line("home.md", "Claude")
    it:text("+Claude", "answers here")
    say(it, its, "ask +Claude hello", "It says: You said")
    runs(bridge, "agy", 0)
    forget(folder)
    it:line(its, "anew")
    it:text(its, "no longer has the earlier conversation")
    it:text(its, "You said anew.")
    local got = sent(it, { program = "antigravity" }, { '{"jsonrpc":"2.0","id":1,"method":"session/load","params":{}}', '{"jsonrpc":"2.0","id":1,"method":"session/fork","params":{}}', '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' })
    assert(got == "400,400,204", tostring(got))
    -- One window changes from Claude Code to Antigravity and back.
    it:command("+Claude", "Model")
    it:text("+Claude", "Which model?")
    say(it, "+Claude", "antigravity/neon", "antigravity/neon answers here by Antigravity")
    say(it, "+Claude", "hello neon", "You said hello neon.")
    it:command("+Claude", "Model")
    it:is("the question again", "its.window('+Claude').querySelector('.body').textContent.split('Which model?').length", 3)
    say(it, "+Claude", "haiku", "haiku answers here by Claude Code")
    say(it, "+Claude", "recall", "I know recall.")
    runs(bridge, "agy", 0)
    assert(#assert(Fs.list(folder .. "/.agents/agents")) == 0, "no file of an agent stays")
  end)
end
