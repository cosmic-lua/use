--- Agents that run on the person's computer, at /n/agent or a bind, with a model that the test plays (tests/model.tl).

local Desk = require("tests.desk")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.srv")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Model = require("tests.model")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local type Runner = require("cosmic.agent.runner")
local Sessions = require("cosmic.agent.sessions")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic", "system" }, grants = { { path = "o/bin", letters = "rx" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns the conversations of the person's computer, where `runner` is Claude Code. They are kept in the folder `dir`.
local function computer(dir: string, runner: Runner): Files.Set
  return assert(Files.open({ db = assert(Sessions.open(dir .. "/sessions.db")), cwd = dir, runners = { claude = runner } }))
end

--- The computer names the service, and its program does not run.
local function test_a_service_that_is_not_started()
  Poll.run(function()
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(assert(Fs.mkdtemp("sockets-")) .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Claude opus")
      desk:text("+Claude", "no way to the **Claude Code** of your computer")
    end)
  end)
end

--- The Claude Code of the computer answers in the same window, and a second window shows the same conversation.
local function test_a_service_of_the_computer()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      if turn.text:find("^may") ~= nil then
        local verdict, why = turn:question("c1", "run", { line = "ls" })
        if verdict == nil then return nil, why end
      end
      return turn:reply("heard " .. turn.text:upper())
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Agent")
      desk:text("+Agent", "Claude Code of your computer")
      desk:line("home.md", "Claude opus high")
      desk:text("+Claude", "claude/opus, with high effort, answers at your computer")
      desk:line("+Claude", "one")
      desk:text("+Claude", "heard ONE")
      desk:status("+Claude", "done")
      desk:press("+Claude", "Key")
      desk:text("+Claude", "Your computer uses its own keys")
      desk:line("home.md", "Claude " .. Model.talk_of(desk, "+Claude"))
      desk:text("+Claude2", "heard ONE")
      desk:line("+Claude2", "may I")
      desk:text("+Claude", "May the agent do this?")
      desk:follow("+Claude", "Allow")
      desk:text("+Claude2", "heard MAY I")
      desk:text("+Claude", "heard MAY I")
      assert(desk:window("+Claude").body:find("May the agent", 1, true) == nil, desk:picture())
      -- Nobody touches the windows, and both show what a program sends to the agent.
      local id = Model.talk_of(desk, "+Claude")
      desk:line("home.md", "echo foo > /n/agent/" .. id .. "/cons")
      desk:text("+Claude", "heard FOO")
      desk:text("+Claude2", "heard FOO")
      desk:wait("the same text in both", function(): true?
        return if desk:window("+Claude").body == desk:window("+Claude2").body then true else nil end
      end)
      desk:line("home.md", "ls /n/agent | grep '[0-9]'; echo listed")
      assert(desk:text("+ls", "listed").body == id .. "\nlisted\n", "a word that names nothing began a conversation: " .. desk:picture())
      desk:line("home.md", "Agents")
      assert(desk:text("+Agents", "## your computer").body:find("There are no conversations yet", 1, true) ~= nil, desk:picture())
      desk:press("+Claude2", "Del")
      desk:follow("+Agents", "one")
      assert(desk:has("+Claude2") == nil)
      desk:press("+Claude", "Del")
      desk:follow("+Agents", "one")
      desk:text("+Claude", "The conversation is /n/agent/" .. id)
      desk:press("+Agents", "Del")
      -- A conversation stays with its service.
      desk:line("+Claude", "Model sonnet")
      desk:text("+Claude", "begin a new one for 'sonnet'")
    end)
  end)
end

--- Before the first text, a model of the other kind takes the window to the other conversations.
local function test_a_new_conversation_goes_to_the_computer_and_back()
  Model.serves(function(said, _) return "here " .. said end, function(env)
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      return turn:reply("heard " .. turn.text)
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Agent maker/played")
      desk:text("+Agent", "openrouter/maker/played answers here")
      desk:line("+Agent", "Model claude/opus")
      desk:text("+Agent", "claude/opus answers at your computer")
      desk:line("+Agent", "Model maker/played")
      desk:text("+Agent", "openrouter/maker/played answers here")
      desk:line("+Agent", "Model claude/opus")
      desk:text("+Agent", "claude/opus answers at your computer")
      desk:line("+Agent", "hello")
      desk:text("+Agent", "heard hello")
      local id = Model.talk_of(desk, "+Agent")
      desk:line("home.md", "Agent " .. id)
      desk:text("+Agent2", "heard hello")
      -- One that got a text from elsewhere stays.
      desk:line("home.md", "Agent maker/played")
      local other = Model.talk_of(desk, "+Agent3")
      desk:line("home.md", "echo from a program > /mnt/agent/" .. other .. "/cons")
      desk:text("+Agent3", "here from a program")
      desk:line("+Agent3", "Model claude/opus")
      desk:text("+Agent3", "begin a new one for 'claude/opus'")
      desk:line("home.md", "rm -r /mnt/agent/" .. other)
      desk:line("home.md", "Context " .. id)
      desk:text("+Context", "There is no answer yet whose tokens are known")
      -- The empty conversations are gone.
      desk:line("home.md", "ls /mnt/agent /n/agent | grep '[0-9]'; echo listed")
      assert(desk:text("+ls", "listed").body == id .. "\nlisted\n", desk:picture())
    end, { keys = { "openrouter.ai" }, env = env })
  end)
end

--- Claude Code of the computer works in the folder of its window also if only a bind of the window has that folder.
local function test_an_agent_in_a_folder_of_a_bind()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      local params: {string: Json.Value} = { protocolVersion = "2025-06-18" }
      local begun = assert(turn:mcp({ jsonrpc = "2.0", id = 1, method = "initialize", params = params }))
      local first = assert(Json.string_of(assert(Json.object_of(begun["result"]))["instructions"]))
      return turn:reply(first:match("Your folder is [^\n]*")!)
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "mkdir -p one two/sub; (bind two one && cd one/sub && Claude opus)")
      desk:text("+mkdir", "answers at your computer")
      desk:say("+mkdir", "one")
      desk:text("+mkdir", "/one/sub. A name")
    end)
  end)
end

--- An agent of a service gets agent.md and its own names as the instructions of MCP, and all of it fits in what Claude Code reads. It works in the folder of its window.
local function test_the_first_text_of_an_agent_elsewhere()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      local params: {string: Json.Value} = { protocolVersion = "2025-06-18" }
      local begun = assert(turn:mcp({ jsonrpc = "2.0", id = 1, method = "initialize", params = params }))
      local first = assert(Json.string_of(assert(Json.object_of(begun["result"]))["instructions"]))
      local function runs(code: string): string
        local input: {string: Json.Value} = { code = code, title = "a test" }
        return assert(Json.encode(assert(turn:mcp({ jsonrpc = "2.0", id = 2, method = "tools/call", params = { name = "run", arguments = input } }))))
      end
      if #first > 4096 or first:find("You work with a person", 1, true) == nil then
        return turn:reply(tostring(#first) .. first)
      end
      return turn:reply(first:match("Your conversation is [^\n]*")! .. runs('print(Window.sh("echo [$winid $agentid]; pwd"))'))
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "practice/plan.md")
      desk:line("practice/plan.md", "Claude opus")
      desk:line("practice/+Claude", "one")
      desk:text("practice/+Claude", "practice\\n")
      desk:text("practice/+Claude", "[" .. desk:window("practice/+Claude").id .. " " .. Model.talk_of(desk, "practice/+Claude") .. "]")
      desk:text("practice/+Claude", "Your conversation is /n/agent/" .. Model.talk_of(desk, "practice/+Claude") .. ". Your folder is ")
    end)
  end)
end
