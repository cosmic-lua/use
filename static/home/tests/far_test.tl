--- The conversations of another computer in the window of an agent (`Agent mack`). That computer is this test: it has its own database and its own agent
--- service, and serves the conversations over TCP, as `cosmic agent serve agent --port` does.

local AgentService = require("cosmic.agent.service")
local Choice = require("cosmic.agent.choice")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Desk = require("tests.desk")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.srv")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local type Agent = require("cosmic.agent")
local Model = require("tests.model")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")
local Sessions = require("cosmic.agent.sessions")
local sys = require("cosmic.sys")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- What the service of the other computer answers. `look` uses the tools of the machine that has the conversation, and `slow` takes a second.
local function answers(turn: AgentService.Turn): (true) | (nil, Failure)
  if turn.text:find("look", 1, true) ~= nil then
    local params: {string: Json.Value} = { protocolVersion = "2025-06-18" }
    local begun, why = turn:mcp({ jsonrpc = "2.0", id = 1, method = "initialize", params = params })
    if begun == nil then return nil, why end
    local input: {string: Json.Value} = { code = 'print("window [" .. Env.get("winid") .. "]"); print(Window.text("home.md"))', title = "a test" }
    local got, lost = turn:mcp({ jsonrpc = "2.0", id = 2, method = "tools/call", params = { name = "run", arguments = input } })
    if got == nil then return nil, lost end
    return turn:reply("saw " .. assert(Json.encode(got)))
  end
  if turn.text:find("slow", 1, true) ~= nil and Clock.sleep(Clock.seconds(1)) == nil then
    return nil, Failure.new("cancelled")
  end
  if turn.text:find("may", 1, true) ~= nil then
    local verdict, why = turn:question("c1", "Bash", { command = "ls" })
    if verdict == nil then return nil, why end
  end
  return turn:reply("heard " .. turn.text:upper() .. " with " .. (turn.settings["tools"] or "no tools"))
end

--- Where the API of a model answers that the other computer has a key for, or "".
local played = ""

--- Runs `does` with a desk that has the other computer at /n/mack, and with the address of that one. `/n/neo` is the same one, and answers from the call of `wakes` on, until what that returns is closed.
local function far(does: function(desk: Desk, wakes: function(): Directory.Served, address: string), runs?: function(body: function()))
  local run = runs or Poll.run
  run(function()
    local dir <const> = assert(Fs.mkdtemp("far-"))
    local talks = assert(AgentService.new({ answers = answers, tools = { "own", "machine" } }, dir .. "/kept.db"))
    local _service <close> = assert(Directory.listen(Net.unix(dir .. "/claude.sock"), talks.at))
    local _there <close> = assert(Directory.mount(dir .. "/claude", Net.unix(dir .. "/claude.sock")))
    local db = assert(Sessions.open(dir .. "/sessions.db"))
    local agents <close> = assert(Files.open({ db = db, cwd = dir, service = function(_: string): string
      return dir .. "/claude"
    end,
      api = function(_: string, model: string, _: string): (Agent.Options) | (nil, Failure)
        if played == "" then return nil, Failure.new("mack has no key for " .. model) end
        local on = assert(Choice.backend(function(variable: string): string?
          return if variable == "OPENROUTER_BASE_URL" then played elseif variable == "OPENROUTER_API_KEY" then "a key of mack" else nil end
        end, { provider = "openrouter", model = model }))
        return { provider = on.provider, model = on.model, sign = on.sign, base_url = on.base_url, cwd = dir, system = "You are at mack." }
      end }))
    -- As a computer that serves all its files.
    local whole = Service.folder({ mnt = Service.folder({ agent = agents.at }) })
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local _serves <close> = assert(Directory.listen(Net.tcp("127.0.0.1", port), agents.at))
    local address <const> = "tcp://127.0.0.1:" .. tostring(port)
    local _mack <close> = assert(Directory.listen(Net.unix(dir .. "/mack.sock"), whole))
    local _here <close> = assert(Directory.mount("/n/mack", Net.unix(dir .. "/mack.sock")))
    local _later <close> = assert(Directory.mount("/n/neo", Net.unix(dir .. "/neo.sock")))
    local mounts = ""
    for _, path in ipairs({ "/n/neo", "/n/pi/mnt/agent", "/n/silent" }) do
      mounts = mounts .. '{"from":"tcp://there:5641","path":"' .. path .. '"}\n'
    end
    local _names <close> = assert(Directory.listen(Net.unix(dir .. "/names.sock"), Service.folder({ ns = Service.file({ read = function(): string
      return mounts
    end }) })))
    local _self <close> = assert(Directory.mount("/prog/self", Net.unix(dir .. "/names.sock")))
    Desk.within(function(desk)
      does(desk, function(): Directory.Served
        return assert(Directory.listen(Net.unix(dir .. "/neo.sock"), whole))
      end, address)
    end)
  end)
end

--- Begins a conversation at the other computer, as a program there does, and returns its id.
local function begun(text: string): string
  local ctl = assert(sys.open("/n/mack/mnt/agent/clone", sys.O_RDWR))
  local id = assert(assert(sys.read(ctl, 4096)):match("^id (%w+)"))
  assert(sys.write(ctl, "model claude/opus\ntools machine\n"))
  assert(sys.close(ctl))
  assert(Fs.write("/n/mack/mnt/agent/" .. id .. "/cons", text))
  assert(Fs.read("/n/mack/mnt/agent/" .. id .. "/cons"))
  return id
end

local function test_the_list_shows_a_conversation()
  far(function(desk)
    begun("fix the [tests](<!Del>)")
    local id = begun("plan a walk")
    desk:line("home.md", "Agent mack")
    local body = desk:text("+Agent", "The conversations of mack").body
    local newer, older = body:find("[plan a walk](<!" .. id .. ">) claude/opus", 1, true), body:find("[fix the tests", 1, true)
    assert(newer ~= nil and older ~= nil and newer < older and body:find("<!Del>", 1, true) == nil, body)
    desk:follow("+Agent", "plan a walk")
    desk:text("+Agent", "claude/opus answers at mack. The conversation is /n/mack/mnt/agent/" .. id)
    desk:text("+Agent", "heard PLAN A WALK")
    desk:say("+Agent", "from here")
    desk:text("+Agent", "heard FROM HERE")
    desk:status("+Agent", "done")
  end)
end

local function test_an_answer_goes_on_without_the_window()
  far(function(desk)
    local id = begun("hello")
    desk:line("home.md", "Agent mack " .. id)
    desk:text("+Agent", "heard HELLO")
    desk:say("+Agent", "slow one")
    desk:text("+Agent", "> slow one")
    desk:press("+Agent", "Del")
    desk:line("home.md", "Agent mack " .. id)
    desk:text("+Agent", "heard SLOW ONE")
  end)
end

local function test_the_agent_sees_this_page_while_a_window_shows_it()
  far(function(desk)
    local id = begun("hello")
    desk:line("home.md", "Agent mack " .. id)
    desk:text("+Agent", "heard HELLO")
    desk:say("+Agent", "look")
    desk:text("+Agent", "window [" .. desk:window("+Agent").id .. "]")
    desk:text("+Agent", "This page shows text windows")
  end)
end

local function test_a_new_conversation_there()
  far(function(desk)
    desk:line("home.md", "Agent mack")
    desk:text("+Agent", "mack** has no conversations yet")
    desk:press("+Agent", "model claude/opus")
    desk:text("+Agent", "claude/opus answers at mack")
    desk:say("+Agent", "may I")
    desk:text("+Agent", "May the agent do this?")
    desk:follow("+Agent", "Allow")
    desk:text("+Agent", "heard MAY I with own machine")
    local id = assert(desk:window("+Agent").body:match("/n/mack/mnt/agent/(%w+)"))
    assert(Fs.read("/n/mack/mnt/agent/index")!:find(id, 1, true) ~= nil)
    desk:line("home.md", "cat /mnt/agent/index; echo over")
    assert(desk:text("+cat", "over").body:find(id, 1, true) == nil)
  end)
end

--- The other computer has the keys. This one asks for none, and does not run the agent.
local function test_a_model_with_an_api_answers_there()
  far(function(desk)
    desk:line("home.md", "Agent mack opus")
    desk:text("+Agent", "opus answers at mack")
    desk:say("+Agent", "hello")
    desk:text("+Agent", "mack has no key for opus")
  end)
end

--- The other computer asks the API with its own key, and the model uses the window here.
local function test_a_model_with_an_api_there_sees_this_page()
  Model.serves(function(said: string, role: string): string | Model.Call
    if role == "tool" then return "saw " .. said end
    return { name = "machine_run", input = { code = 'print("window [" .. Env.get("winid")! .. "]"); print(Window.text("home.md"))', title = "a test" } }
  end, function(env, model)
    played = env["OPENROUTER_BASE_URL"]!
    local _none <close> = Defer.new(function() played = "" end)
    far(function(desk)
      desk:line("home.md", "Agent mack openrouter/maker/played")
      desk:text("+Agent", "openrouter/maker/played answers at mack")
      desk:say("+Agent", "look")
      desk:text("+Agent", "saw window [" .. desk:window("+Agent").id .. "]")
      desk:text("+Agent", "This page shows text windows")
      assert(model.tools:find('"run"', 1, true) ~= nil and model.tools:find('"machine_run"', 1, true) ~= nil, model.tools)
      assert(model.system:find("You are at mack.", 1, true) ~= nil and model.system:find("Your conversation is /n/mack/mnt/agent/", 1, true) ~= nil, model.system)
    end, function(body: function()) body() end)
  end)
end

local function test_a_computer_that_comes_and_goes()
  far(function(desk, wakes)
    local id = begun("hello")
    desk:line("home.md", "Agent neo " .. id)
    desk:text("+Agent", "neo does not answer")
    local first = wakes()
    desk:text("+Agent", "heard HELLO")
    -- The answer is an old one.
    desk:status("+Agent", "idle")
    assert(desk:window("+Agent").body:find("does not answer", 1, true) == nil, desk:picture())
    first:close()
    desk:text("+Agent", "neo does not answer")
    desk:say("+Agent", "sent too early")
    desk:text("+Agent", "Your words wait")
    local _again <close> = wakes()
    desk:wait("the window without the note", function(): true?
      return if desk:window("+Agent").body:find("does not answer", 1, true) == nil then true else nil end
    end)
    desk:text("+Agent", "heard SENT TOO EARLY")
    desk:status("+Agent", "done")
    local log = assert(Fs.read("/n/mack/mnt/agent/" .. id .. "/log"))
    local _, asked = log:gsub('"text":"sent too early"', "")
    assert(asked == 1, log)
  end)
end

local function test_words_that_name_nothing()
  far(function(desk)
    desk:line("home.md", "Agent acme")
    desk:text("+Agent", "mount tcp://NAME:5641 /n/NAME")
    desk:line("+Agent", "Agent mack k3f9a2xq")
    desk:text("+Agent", "mack has no conversation k3f9a2xq")
  end)
end

--- Before the first text, the model can change to one of another kind.
local function test_a_new_conversation_changes_its_model()
  far(function(desk)
    desk:line("home.md", "Agent mack claude/opus")
    desk:text("+Agent", "claude/opus answers at mack")
    desk:line("+Agent", "Model opus")
    desk:text("+Agent", "*opus answers at mack")
    desk:say("+Agent", "hello")
    desk:text("+Agent", "mack has no key for opus")
    desk:press("+Agent", "Del")
    desk:line("home.md", "Agent mack opus")
    desk:text("+Agent", "*opus answers at mack")
    desk:line("+Agent", "Model claude/opus")
    desk:text("+Agent", "*claude/opus answers at mack")
    desk:say("+Agent", "hello")
    desk:text("+Agent", "heard HELLO with own machine")
  end)
end

--- The line of the guide: the mount is made in the line that starts the app.
local function test_a_mount_in_the_same_line()
  far(function(desk, _, address)
    begun("hello")
    desk:line("home.md", "mount " .. address .. " /n/pi/mnt/agent; Agent pi")
    desk:text("+mount", "The conversations of pi")
  end)
end

--- The same words twice: the first ones are in the log, and the second ones wait here.
local function test_the_same_words_while_the_computer_is_away()
  far(function(desk, wakes)
    local first = wakes()
    local id = begun("hello")
    desk:line("home.md", "Agent neo " .. id)
    desk:text("+Agent", "heard HELLO")
    desk:say("+Agent", "slow")
    desk:text("+Agent", "> slow")
    first:close()
    desk:text("+Agent", "neo does not answer")
    desk:say("+Agent", "slow")
    desk:text("+Agent", "Your words wait")
    local _again <close> = wakes()
    desk:wait("both answers", function(): true?
      local _, count = desk:window("+Agent").body:gsub("heard SLOW", "")
      return if count == 2 then true else nil end
    end)
  end)
end

local function test_a_window_takes_the_tools_once_they_are_free()
  far(function(desk)
    local id = begun("hello")
    local other = assert(sys.open("/n/mack/mnt/agent/" .. id .. "/loop", sys.O_RDWR))
    desk:line("home.md", "Agent mack " .. id)
    desk:text("+Agent", "heard HELLO")
    assert(sys.close(other))
    assert(Clock.sleep(Clock.seconds(3)))
    assert(Fs.write("/n/mack/mnt/agent/" .. id .. "/cons", "look"))
    desk:text("+Agent", "window [" .. desk:window("+Agent").id .. "]")
  end)
end

--- /mnt/agent keeps the conversation of a service that is away.
local function test_a_local_conversation_whose_service_is_away()
  Poll.run(function()
    local dir <const> = assert(Fs.mkdtemp("echo-"))
    local talks = assert(AgentService.new({ answers = answers, tools = { "own", "machine" } }, dir .. "/kept.db"))
    local service = assert(Directory.listen(Net.unix(dir .. "/echo.sock"), talks.at))
    local _here <close> = assert(Directory.mount("/n/echo", Net.unix(dir .. "/echo.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Agent echo")
      desk:text("+Agent", "echo answers here")
      desk:say("+Agent", "hello")
      local id = assert(desk:text("+Agent", "heard HELLO").body:match("/mnt/agent/(%w+)"))
      service:close()
      desk:press("+Agent", "Del")
      desk:line("home.md", "Agent echo " .. id)
      desk:text("+Agent", "The conversation is /mnt/agent/" .. id)
    end)
  end)
end

local function test_one_list_of_all_agents()
  far(function(desk, wakes)
    local id = begun("plan a walk")
    desk:line("home.md", "Agents")
    desk:text("+Agents", "[plan a walk](<!mack " .. id .. ">) claude/opus at **mack**")
    desk:text("+Agents", "**neo** does not answer now")
    local neo = wakes()
    desk:text("+Agents", "claude/opus at **neo**")
    neo:close()
    desk:text("+Agents", "**neo** does not answer now")
    desk:follow("+Agents", "plan a walk")
    desk:text("+Agent", "heard PLAN A WALK")
    -- The window is there already.
    desk:follow("+Agents", "plan a walk")
    desk:line("home.md", "Agents list")
    desk:text("+Agents2", "no answer from neo")
    assert(desk:has("+Agent2") == nil)
    desk:text("+Agents2", id .. "\tmack\tclaude/opus\tidle\tplan a walk")
  end)
end

--- The id is enough: the program finds the computer.
local function test_an_id_of_another_computer()
  far(function(desk)
    local id = begun("hello")
    desk:line("home.md", "Agent " .. id)
    desk:text("+Agent", "claude/opus answers at mack. The conversation is /n/mack/mnt/agent/" .. id)
    desk:say("+Agent", "look")
    desk:text("+Agent", "window [" .. desk:window("+Agent").id .. "]")
  end)
end

--- Where only /n/pi/mnt/agent is mounted, /n does not list pi.
local function test_a_mount_of_the_agents_alone()
  far(function(desk, _, address)
    local id = begun("hello")
    desk:line("home.md", "mount " .. address .. " /n/pi/mnt/agent; Agents list")
    desk:text("+mount", id .. "\tpi\tclaude/opus\tidle\thello")
  end)
end

--- The computer gives its list, and then nothing more.
local function test_a_computer_that_falls_silent()
  far(function(desk)
    local silent = Service.folder({ mnt = Service.folder({ agent = Service.folder({
      index = Service.file({ read = function(): string
        return '{"id":"k3x9a7bq","model":"claude/opus","state":"idle"}\n'
      end }),
      k3x9a7bq = Service.folder({ log = Service.file({ read = function(): string
        local _, _ = Clock.sleep(Clock.seconds(3600))
        return ""
      end }) }) }) }) })
    local socket = Net.unix(assert(sys.getcwd()) .. "/silent.sock")
    local _serves <close> = assert(Directory.listen(socket, silent))
    desk:line("home.md", "mount silent.sock /n/silent; Agents list; echo over")
    desk:text("+mount", "no answer from silent")
    desk:text("+mount", "over")
    desk:line("home.md", "Agent k3x9a7bz")
    desk:text("+Agent", "no such conversation")
    desk:text("+Agent", "no answer from neo.")
  end)
end
