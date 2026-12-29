--- A bridge and an app without a page ("An app in place of the page" in cmd/bridge/README.md): the person starts the bridge, and the app signs in.
--- The test is the app. The agents are the stand-ins of tests/bridge. Because the bridge is not in this tree, a test in the sandbox cannot start
--- it: `USE_ROOT=../.. COSMIC_TEST_SANDBOX=0 ../../bin/cosmic test tests/bridge_test.tl`.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Cookies = require("cosmic.web.cookies")
local Desk = require("tests.desk")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local type Host = require("lib.host")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Model = require("tests.model")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Sqlite = require("cosmic.sqlite")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, env = { "DESK_CACHE", "USE_ROOT", "PATH" }, requires = { "env:USE_ROOT" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "practice", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local ROOT <const> = assert(Fs.absolute(Env.get("USE_ROOT") or "."))

--- A bridge in a home folder of its own.
local record Bridge
  home: string
  url: string
  --- The code that it printed, and the cookie of a session.
  code: string
  cookie: string
  process: Child.Handle
end

--- Returns the processes of the stand-in `name` that this bridge runs.
local function processes(bridge: Bridge, name: string): {integer}
  local out: mut {integer} = {}
  for _, id in ipairs(assert(Fs.list("/proc"))) do
    if id:find("^%d+$") ~= nil then
      local words, _ = Fs.read("/proc/" .. id .. "/cmdline")
      local folder, _ = Fs.readlink("/proc/" .. id .. "/cwd")
      if words ~= nil and folder ~= nil and words:find("/bridge/" .. name .. ".tl\0", 1, true) ~= nil and folder:sub(1, #bridge.home) == bridge.home then
        out[#out + 1] = assert(math.tointeger(tonumber(id)))
      end
    end
  end
  return out
end

--- Ends the processes of the stand-in `name` that this bridge runs.
local function kill(bridge: Bridge, name: string)
  for _, id in ipairs(processes(bridge, name)) do
    assert(assert(Child.run({ "/bin/sh", "-c", "kill -9 " .. tostring(id) }, { timeout_ns = Clock.seconds(20) })).code == 0)
  end
end

--- Waits until this bridge runs `wanted` processes of the stand-in `name`.
local function runs(desk: Desk, bridge: Bridge, name: string, wanted: integer)
  desk:wait(tostring(wanted) .. " processes of " .. name, function(): true?
    return if #processes(bridge, name) == wanted then true else nil end
  end)
end

--- Signs in to the bridge at `url` with `key`, and returns its answer.
local function sign_in(url: string, key: string, code: string): Http.Reply
  return assert(Http.request("POST", url .. "/sign-in", { body = assert(Json.encode({ key = key, code = code })), timeout_ns = Clock.seconds(20) }))
end

--- Asks the bridge as the app does.
local function ask(bridge: Bridge, method: string, path: string, body?: string, cookie?: string): Http.Reply
  return assert(Http.request(method, bridge.url .. path, { headers = { cookie = cookie or bridge.cookie, ["sec-fetch-site"] = "same-origin" }, body = body, timeout_ns = Clock.seconds(20) }))
end

--- Starts an agent with `options`, and returns its id.
local function started(bridge: Bridge, options: string): string
  return assert(Json.string_of(assert(Json.decode_object(ask(bridge, "POST", "/agents", options).body))["id"]))
end

--- Sends `lines` to a new agent with `options`, and returns the status of each answer.
local function sent(bridge: Bridge, options: string, lines: {string}): string
  local id = started(bridge, options)
  local out: mut {string} = {}
  for _, line in ipairs(lines) do
    out[#out + 1] = tostring(ask(bridge, "POST", "/agents/" .. id, line).status)
  end
  assert(ask(bridge, "DELETE", "/agents/" .. id).status < 300)
  return table.concat(out, ",")
end

--- Waits until the status of the page says `words`.
local function told(desk: Desk, words: string)
  desk:heard("status", function(said: Host.Message): boolean
    return said.id == "page" and (said.html or ""):find(words, 1, true) ~= nil
  end)
end

--- Runs `does` with a desk whose agents run at a new bridge. The computer has no Claude Code and no Antigravity if it is `bare`. The app has
--- signed in, but not if it is `new`. With `more`, the variables of [`Model.serves`], agents can use its model too.
local function bridged(does: function(desk: Desk, bridge: Bridge), how?: "bare" | "new", more?: {string: string})
  local home <const> = assert(Fs.mkdtemp("bridge-"))
  local cosmic <const> = assert(Proc.executable())
  local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
  local port <const> = tostring(assert(free.address.port))
  assert(free:close())
  local env: {string: string} = { HOME = home, XDG_CACHE_HOME = Desk.cache_of(home), COSMIC = cosmic, PATH = home .. "/programs:" .. (if how == "bare" then "/usr/bin:/bin" else ROOT .. "/tests/bridge:" .. (Env.get("PATH") or "") end) }
  local process = assert(Child.start({ cosmic, ROOT .. "/cmd/bridge/main.tl", port }, {
    env = env,
    stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
  }))
  local first = ""
  for line in Stream.lines(assert(process.stdout_stream)):each() do
    first = line
    break
  end
  -- Another test can take the port before the bridge does.
  if first == "" then return bridged(does, how, more) end
  local url <const>, code <const> = "http://localhost:" .. port, assert(first:match("#(.+)$"))
  local cookie = Cookies.parse_set_cookie(assert(sign_in(url, "key of a page", code).headers["set-cookie"]))!
  local bridge: Bridge = { home = home, url = url, code = code, cookie = cookie.name .. "=" .. cookie.value, process = process }
  local its: mut {string: string} = { BRIDGE = url }
  for name, value in pairs(more or {}) do
    its[name] = value
  end
  Desk.within(function(desk)
    if how ~= "new" then
      desk:write("page/bridge", "key " .. code)
      told(desk, "Signed in to the bridge")
    end
    does(desk, bridge)
  end, { env = its, files = if more ~= nil then { ["keys.json"] = '{"openrouter":"key:openrouter.ai"}' } else nil end })
  local _, _ = process:stop()
end

--- [`bridged`] in tasks of its own.
local function with(does: function(desk: Desk, bridge: Bridge), how?: "bare" | "new")
  Poll.run(function() bridged(does, how) end)
end

--- Types `words` for the agent `name`, and waits for `answer` in its window.
local function say(desk: Desk, name: string, words: string, answer: string)
  desk:line(name, words)
  desk:text(name, answer)
end

--- Types `wait` for the agent `name`, and waits until its stand-in has the word, in a conversation in `folder`. Then it works until something ends
--- its turn. Words that come before that go to the agent together with the next ones.
local function busy(desk: Desk, name: string, folder: string)
  desk:line(name, "wait")
  desk:wait(name .. " has the word", function(): true?
    for _, file in ipairs(assert(Fs.list(folder))) do
      local kept, _ = Fs.read(folder .. "/" .. file)
      if kept ~= nil and kept:find('"wait"]', 1, true) ~= nil then return true end
    end
    return nil
  end)
end

--- Removes the conversations that a stand-in keeps in `folder`.
local function forget(folder: string)
  for _, name in ipairs(assert(Fs.list(folder))) do
    if name:find("%.json$") ~= nil then assert(Fs.remove(folder .. "/" .. name)) end
  end
end

--- Returns how often `text` is in the window `name`.
local function times(desk: Desk, name: string, text: string): integer
  local _, count = desk:window(name).body:gsub((text:gsub("%p", "%%%0")), "")
  return count
end

--- The words of a turn, also those that the person types while the agent works, and the calls of its tools.
local function turns(desk: Desk, name: string)
  say(desk, name, "run echo $((6*7)) > six; cat six", "It printed 42.")
  desk:line(name, "run while [ ! -e go ]; do sleep 0.1; done; echo slept")
  desk:text(name, "ran `` while [ ! -e go ]")
  desk:line(name, "and this")
  desk:line("home.md", "echo > go")
  desk:text(name, "It printed slept. Also heard: and this.")
  -- Two calls run at the same time, and each is in the transcript once.
  say(desk, name, "run while [ ! -s second ]; do sleep 0.1; done; cat second beside echo met > second", "It printed met.")
  assert(times(desk, name, "ran `` while [ ! -s second ]; do sleep 0.1; done; cat second") == 1 and times(desk, name, "ran `` echo met > second") == 1, desk:picture())
end

--- What the database of the sessions says to `query`, as text.
local function asked(desk: Desk, query: string): string
  local db <close> = assert(Sqlite.open(desk.home .. "/.local/share/cosmic/agent/sessions.db", { writable = true }))
  local out: mut {string} = {}
  for _, row in ipairs(assert(db:rows(query))) do
    out[#out + 1] = row:as_text(1) or ""
  end
  return table.concat(out, "\n")
end

--- Waits until the database says `wanted` to `query`. An answer is in the window a moment before it is in the database.
local function stored(desk: Desk, query: string, wanted: string)
  desk:wait(wanted .. " from " .. query, function(): true?
    return if asked(desk, query) == wanted then true else nil end
  end)
end

--- The conversation of [`turns`] is in the session of the window `name`: the words of the person, the calls and their results, and the answers.
local function recorded(desk: Desk, name: string)
  local all = asked(desk, "SELECT message ->> '$.role' || ' ' || (message ->> '$.content') FROM messages WHERE session = '" .. desk:window(name).id .. "' ORDER BY seq")
  local at = 1
  for _, one in ipairs({ "user run echo", "six; cat six", '"tool_use"', "user [", "42", "It printed 42.", "user run while", "slept", "It printed slept. Also heard: and this." }) do
    local _, last = all:find(one, at, true)
    if last == nil then
      error("no " .. one .. " after " .. all:sub(1, at) .. "\n---\n" .. all:sub(at), 2)
    end
    at = last
  end
end

local function test_claude_code_by_the_bridge()
  with(function(desk, bridge)
    local work <const> = bridge.home .. "/.use-bridge/work"
    desk:line("home.md", "Claude sonnet low")
    desk:text("+Claude", "claude/sonnet answers here by Claude Code, with low effort")
    say(desk, "+Claude", "who are you", "sonnet with low, told agent.md.")
    turns(desk, "+Claude")
    recorded(desk, "+Claude")
    assert(asked(desk, "SELECT DISTINCT cost FROM requests") == "0.25" and asked(desk, "SELECT DISTINCT reply ->> '$.type' FROM requests") == "result")
    runs(desk, bridge, "claude", 0)
    -- Stop ends the turn, and the conversation goes on.
    busy(desk, "+Claude", work)
    runs(desk, bridge, "claude", 1)
    desk:press("+Claude", "Stop")
    desk:text("+Claude", "stopped")
    say(desk, "+Claude", "back", "You said back.")
    say(desk, "+Claude", "recall", "and this,")
    -- The sign-in on the computer has expired. The reason stands there once.
    desk:line("+Claude", "expired")
    desk:text("+Claude", "needs a new sign-in")
    assert(times(desk, "+Claude", "session expired") == 1 and times(desk, "+Claude", "another model") == 0, desk:picture())
    -- Claude Code deleted the conversation.
    runs(desk, bridge, "claude", 0)
    forget(work)
    desk:line("+Claude", "anew")
    desk:text("+Claude", "no longer has the earlier conversation")
    desk:text("+Claude", "You said anew.")
    -- The program stores its records with the first one that comes a second after the last ones.
    say(desk, "+Claude", "run sleep 4.1; echo stored", "It printed stored.")
    say(desk, "+Claude", "last", "You said last.")
    -- A request does not count the wait for the agent, which was longer than 4 seconds.
    desk:line("home.md", "Measure \"SELECT name, sum(failed), max(most) < 4000 FROM summary WHERE kind IN ('request', 'span') AND (name = 'localhost' OR name LIKE 'bridge %') GROUP BY name ORDER BY name\"")
    desk:text("+Measure", "bridge send\t0\t1\nbridge start\t0\t1\nbridge stop\t0\t1\nlocalhost\t0\t1\n")
    local all = asked(desk, "SELECT message ->> '$.content' FROM messages")
    assert(select(2, all:gsub("anew\n", "")) == 1, "the words are stored once: " .. all)
    -- A new start of the page continues the session.
    desk:status("+Claude", "done")
    local again = Desk.again(desk)
    say(again, "+Claude", "later", "You said later.")
    stored(again, "SELECT count(*) FROM messages WHERE message LIKE '%You said later.%'", "1")
    stored(again, "SELECT count(*) FROM sessions", "1")
    again:close()
  end)
end

local function test_antigravity_by_the_bridge()
  with(function(desk, bridge)
    local folder <const>, its <const> = bridge.home .. "/.use-bridge/antigravity", "+Antigravity"
    desk:line("home.md", "Antigravity helium low")
    desk:text(its, "antigravity/helium answers here by Antigravity, with low effort")
    say(desk, its, "who are you", "gemini-helium-low, told agent.md.")
    turns(desk, its)
    recorded(desk, its)
    busy(desk, its, folder)
    runs(desk, bridge, "agy", 1)
    desk:press(its, "Stop")
    desk:text(its, "stopped")
    say(desk, its, "recall", "wait, recall.")
    desk:line("home.md", "Claude")
    desk:text("+Claude", "answers here")
    say(desk, its, "ask +Claude hello", "It says: You said")
    runs(desk, bridge, "agy", 0)
    forget(folder)
    desk:line(its, "anew")
    desk:text(its, "no longer has the earlier conversation")
    desk:text(its, "You said anew.")
    -- One window changes from Claude Code to Antigravity and back.
    desk:press("+Claude", "Model")
    desk:text("+Claude", "Which model?")
    say(desk, "+Claude", "antigravity/neon", "antigravity/neon answers here by Antigravity")
    say(desk, "+Claude", "hello neon", "You said hello neon.")
    desk:press("+Claude", "Model")
    desk:wait("the question again", function(): true?
      return if times(desk, "+Claude", "Which model?") == 2 then true else nil end
    end)
    say(desk, "+Claude", "claude/haiku", "claude/haiku answers here by Claude Code")
    say(desk, "+Claude", "recall", "I know recall.")
    -- The window has one session, whoever answers.
    stored(desk, "SELECT count(DISTINCT session) FROM messages WHERE message LIKE '%hello neon%' OR message LIKE '%I know recall.%'", "1")
    runs(desk, bridge, "agy", 0)
    assert(#assert(Fs.list(folder .. "/.agents/agents")) == 0, "no file of an agent stays")
  end)
end

--- Where there is a bridge, the name of the model still says whether Claude Code or the API answers.
local function test_both_ways_to_run_claude()
  with(function(desk, bridge)
    desk:line("home.md", "Agent anthropic opus")
    desk:text("+Agent", "**opus** needs a key of Anthropic")
    desk:ctl("+Agent", "typed key:api.anthropic.com")
    desk:text("+Agent", "answers here by the API of Anthropic, with medium effort")
    desk:line("home.md", "Agent")
    desk:text("+Agent2", "Claude Code of this computer")
    desk:follow("+Agent2", "claude/haiku")
    desk:text("+Agent2", "claude/haiku answers here by Claude Code, with medium effort")
    say(desk, "+Agent2", "who are you", "haiku with medium, told agent.md.")
    desk:press("+Agent2", "Key")
    desk:text("+Agent2", "uses its own sign-in and no key")
    -- A window goes from one way to the other, and the model learns how to start others of its kind.
    desk:line("+Agent2", "Model opus")
    desk:text("+Agent2", "claude-opus-5-6 answers here by the API of Anthropic")
    desk:line("+Agent2", "Model claude/haiku")
    desk:wait("Claude Code again", function(): true?
      return if times(desk, "+Agent2", "claude/haiku answers here by Claude Code") == 2 then true else nil end
    end)
    say(desk, "+Agent2", "recall", "who are you")
    -- The next agent begins in the same way.
    desk:line("home.md", "Agent")
    desk:text("+Agent3", "claude/haiku answers here by Claude Code")
    runs(desk, bridge, "claude", 0)
  end)
end

--- A window changes from an API to Antigravity and back. It keeps one session, and the API receives only its own calls and results.
local function test_the_api_and_antigravity_in_one_window()
  Model.serves(function(said) return "I heard " .. said end, function(env)
    bridged(function(desk, bridge)
      desk:line("home.md", "Agent openrouter maker/played")
      desk:text("+Agent", "maker/played answers here by the API of OpenRouter")
      say(desk, "+Agent", "one", "I heard one")
      desk:status("+Agent", "done")
      desk:line("+Agent", "Model antigravity/helium")
      desk:text("+Agent", "Antigravity does not know what the last model said. It can read it in the session of this window.")
      -- It ends while its call still runs.
      desk:line("+Agent", "run while [ ! -e go ]; do sleep 0.1; done; echo > late")
      desk:text("+Agent", "ran `` while [ ! -e go ]")
      runs(desk, bridge, "agy", 1)
      kill(bridge, "agy")
      desk:text("+Agent", "The turn failed")
      desk:line("+Agent", "Model maker/played")
      desk:text("+Agent", "This model does not know what was said here before.")
      say(desk, "+Agent", "two", "I heard two")
      desk:status("+Agent", "done")
      desk:line("home.md", "echo > go")
      desk:wait("the end of the call", function(): true?
        return if Fs.stat(desk.home .. "/late") ~= nil then true else nil end
      end)
      -- Its result arrives a moment later.
      assert(Clock.sleep(Clock.seconds(1)))
      say(desk, "+Agent", "three", "I heard three")
      desk:status("+Agent", "done")
      local id <const> = desk:window("+Agent").id
      stored(desk, "SELECT group_concat(id) FROM sessions", id)
      -- After the mark where the API begins anew, there are only its own four messages.
      stored(desk, "SELECT count(*) || ' ' || max(message LIKE '%had the last turn in this window%') FROM messages WHERE seq > (SELECT max(seq) FROM messages WHERE message LIKE '%\"clear\"%')", "4 1")
    end, nil, env)
  end)
end

local function test_a_computer_that_gets_claude_code_later()
  with(function(desk, bridge)
    desk:line("home.md", "Claude sonnet low")
    desk:text("+Claude", "has no program `claude` in its PATH")
    desk:line("+Claude", "hello")
    desk:text("+Claude", "Your words wait for Claude Code")
    assert(Fs.mkdirs(bridge.home .. "/programs"))
    assert(Fs.write(bridge.home .. "/programs/claude", "#!/bin/sh\nexec '" .. ROOT .. "/tests/bridge/claude' \"$@\"\n"))
    assert(Fs.chmod(bridge.home .. "/programs/claude", 0x1ed))
    desk:follow("+Claude", "Try again")
    desk:text("+Claude", "You said hello.")
    assert(times(desk, "+Claude", "You said hello.") == 1, desk:picture())
  end, "bare")
end

--- The app cannot start a bridge, so it signs in to that of the person.
local function test_a_bridge_of_the_person()
  with(function(desk, bridge)
    desk:line("home.md", "Claude sonnet low")
    desk:text("+Claude", "[Sign in to the bridge](" .. bridge.url .. "/sign-in)")
    desk:line("+Claude", "hello")
    desk:text("+Claude", "Your words wait for Claude Code")
    -- The bridge does not know the key of the app, so the app must ask for the code.
    desk:write("page/bridge", "key ")
    desk:heard("browse", function(said: Host.Message): boolean
      return said.text == bridge.url .. "/sign-in#new"
    end)
    desk:write("page/bridge", "key wrong")
    told(desk, "Not signed in to the bridge: this is not the code that it printed last")
    -- The key of a page signed in first, and both stay.
    local function status(key: string): integer
      return sign_in(bridge.url, key, "").status
    end
    desk:write("page/bridge", "key " .. bridge.code)
    told(desk, "Signed in to the bridge")
    assert(status("key of a page") == 204 and status("key") == 204 and status("other") == 403)
    desk:follow("+Claude", "Try again")
    desk:text("+Claude", "You said hello.")
    say(desk, "+Claude", "recall", "hello,")
    -- The bridge ends, and the app says how to start it.
    assert(bridge.process:stop())
    desk:line("home.md", "Claude sonnet low")
    desk:text("+Claude2", "No bridge answers at " .. bridge.url)
  end, "new")
end

--- A line that would start a program on the computer does not reach an agent, and Claude Code reads no file as a conversation.
local function test_lines_that_do_not_reach_an_agent()
  with(function(_, bridge)
    assert(ask(bridge, "GET", "/agents", nil, "").status == 401 and ask(bridge, "GET", "/agents", nil, bridge.cookie .. "x").status == 401 and ask(bridge, "GET", "/agents").status == 200, "only a session opens it")
    local got = sent(bridge, "{}", { '{"type":"control_request","request_id":"x","request":{"subtype":"mcp_set_servers","servers":{}}}', '{"type":"control_request","request_id":"x","request":{"subtype":"initialize"}}', "words", '{"type":"user",\n"message":{"role":"user","content":"hello"}}' })
    assert(got == "400,400,400,204", got)
    got = sent(bridge, '{"program":"antigravity"}', { '{"jsonrpc":"2.0","id":1,"method":"session/load","params":{}}', '{"jsonrpc":"2.0","id":1,"method":"session/fork","params":{}}', '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' })
    assert(got == "400,400,204", got)
    -- The stand-in ends with an error if it gets a path. Else it asks for the tools of the page.
    local id = started(bridge, '{"resume":"/tmp/none/t.jsonl"}')
    local came = assert(ask(bridge, "GET", "/agents?" .. id .. "=0").body)
    assert(came:find("initialize", 1, true) ~= nil and came:find('"ended":false', 1, true) ~= nil, came)
    -- The headers come while the agent is quiet, or this would take 20 seconds and find that it goes on.
    local waiting = assert(Http.open(bridge.url .. "/agents?" .. id .. "=1", { headers = { cookie = bridge.cookie, ["sec-fetch-site"] = "same-origin" }, timeout_ns = Clock.seconds(40) }))
    ask(bridge, "DELETE", "/agents/" .. id)
    came = assert(Stream.read_all(waiting.body))
    assert(came:find('"ended":true', 1, true) ~= nil, came)
  end)
end

local function test_an_agent_that_ends_with_an_error()
  with(function(desk, bridge)
    desk:line("home.md", "Claude")
    desk:text("+Claude", "answers here")
    -- An agent that no longer reads its input, so that the words after its answer do not reach it, and then ends with an error.
    local broken <const> = bridge.home .. "/programs/claude"
    assert(Fs.mkdirs(bridge.home .. "/programs"))
    assert(Fs.write(broken, [[
#!/bin/sh
exec 0<&-
echo >"$HOME/closed"
while [ ! -e "$HOME/go" ]; do sleep 0.02; done
echo '{"type":"result"}'
sleep 1
echo 'no model' >&2
exit 3
]]))
    assert(Fs.chmod(broken, 0x1ed))
    desk:line("+Claude", "hello")
    desk:wait("the agent closes its input", function(): true?
      return if Fs.stat(bridge.home .. "/closed") ~= nil then true else nil end
    end)
    desk:line("+Claude", "more")
    desk:status("+Claude", "working: 1 waiting")
    assert(Fs.write(bridge.home .. "/go", ""))
    desk:text("+Claude", "Claude Code ended: no model")
    assert(Fs.remove(broken))
    -- The bridge ends in the middle of a turn, and its agent with it.
    busy(desk, "+Claude", bridge.home .. "/.use-bridge/work")
    runs(desk, bridge, "claude", 1)
    assert(bridge.process:stop())
    runs(desk, bridge, "claude", 0)
  end)
end
