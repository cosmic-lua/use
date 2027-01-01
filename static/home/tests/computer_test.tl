--- Agents that answer from the person's computer, over its Unix sockets: Claude Code at the socket `computer` or at one of its own, and an API at a socket with its name. The
--- computer is a `cosmic machine --listen`, and its Claude Code is the stand-in of tests/computer. Because that is not in this tree, a test in the
--- sandbox cannot start it: `COSMIC_TREE=. USE_ROOT=../.. COSMIC_TEST_SANDBOX=0 ../../bin/cosmic test tests/computer_test.tl`.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Model = require("tests.model")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Sqlite = require("cosmic.sqlite")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, env = { "DESK_CACHE", "USE_ROOT", "PATH" }, requires = { "env:USE_ROOT" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local ROOT <const> = assert(Fs.absolute(Env.get("USE_ROOT") or "."))

--- A computer in a home folder of its own.
local class Computer
  --- The folder of the conversations of its Claude Code.
  home: string
  --- The folder of its sockets.
  sockets: string
  mut process?: Child.Handle

  --- Starts it.
  function start(self)
    local path <const>, cosmic <const> = self.sockets .. "/computer.sock", assert(Proc.executable())
    self.process = assert(Child.start({ cosmic, "machine", "--listen", path }, {
      cwd = self.home, env = { HOME = self.home, XDG_CACHE_HOME = Desk.cache_of(self.home), COSMIC = cosmic, PATH = ROOT .. "/tests/computer:" .. (Env.get("PATH") or "") },
      ends_with_parent = true, timeout_ns = Child.FOREVER,
    }))
    while Fs.stat(path) == nil do
      assert(Clock.sleep(Clock.ms(5)))
    end
  end

  --- Ends it, with all that it runs.
  function stop(self)
    local process = assert(self.process)
    assert(process:stop())
    assert(process:wait())
  end
end

--- Runs `does` with a computer, and a desk that has its sockets.
local function with(does: function(desk: Desk, computer: Computer))
  local computer: Computer = { home = assert(Fs.mkdtemp("computer-")), sockets = assert(Fs.mkdtemp("sockets-")), process = nil }
  computer:start()
  Desk.within(function(desk) does(desk, computer) end, { env = { COSMIC_SOCKETS = computer.sockets } })
  computer:stop()
end

--- Types `words` for the agent `name`, and waits for `answer` in its window and for the end of the turn.
local function say(desk: Desk, name: string, words: string, answer: string)
  desk:line(name, words)
  desk:text(name, answer)
  desk:status(name, "done")
end

--- Returns how often `text` is in the window `name`.
local function times(desk: Desk, name: string, text: string): integer
  local _, count = desk:window(name).body:gsub((text:gsub("%p", "%%%0")), "")
  return count
end

--- What the database of the sessions says to `query`.
local function asked(desk: Desk, query: string): string
  local db <close> = assert(Sqlite.open(desk.home .. "/.local/share/cosmic/agent/sessions.db", { writable = true }))
  return assert(db:rows(query))[1]!:as_text(1) or ""
end

local function test_claude_code_of_the_computer()
  Poll.run(function()
    with(function(desk, computer)
      desk:line("home.md", "Claude sonnet low")
      desk:text("+Claude", "claude/sonnet answers here by Claude Code, with low effort")
      say(desk, "+Claude", "who are you", "sonnet with low, told agent.md.")
      say(desk, "+Claude", "run echo $((6*7)) > six; cat six", "It printed 42.")
      -- Words that come while a line runs go to Claude Code with its result.
      desk:line("+Claude", "run while [ ! -e go ]; do sleep 0.1; done; echo slept")
      desk:text("+Claude", "ran `` while [ ! -e go ]")
      desk:line("+Claude", "and this")
      desk:line("home.md", "echo > go")
      desk:text("+Claude", "Also heard: and this.")
      desk:status("+Claude", "done")
      -- Stop ends the turn, and the conversation goes on.
      desk:line("+Claude", "wait")
      desk:status("+Claude", "working")
      desk:press("+Claude", "Stop")
      desk:text("+Claude", "stopped")
      say(desk, "+Claude", "back", "You said back.")
      desk:press("+Claude", "Key")
      desk:text("+Claude", "uses its own sign-in and no key")
      desk:line("+Claude", "expired")
      desk:text("+Claude", "needs a new sign-in")
      assert(times(desk, "+Claude", "session expired") == 1, desk:picture())
      -- The computer starts again. The conversation continues in a new process.
      computer:stop()
      computer:start()
      say(desk, "+Claude", "recall", "who are you, ")
      -- The page starts again.
      local again = Desk.again(desk)
      say(again, "+Claude", "later", "You said later.")
      -- One session has all of it.
      assert(asked(again, "SELECT count(DISTINCT session) || ' ' || count(*) FROM messages WHERE message LIKE '%who are you%' OR message LIKE '%\"tool_use\"%' OR message LIKE '%You said later.%'") == "1 5", asked(again, "SELECT group_concat(message, char(10)) FROM messages"))
      again:close()
    end)
  end)
end

--- The API is at a socket, so it needs no key here. A window changes from it to Claude Code and back, and each is told what was said.
local function test_an_api_at_a_socket_and_claude_code_in_one_window()
  Model.serves(function(said) return "I heard " .. said:sub(1, 20) end, function(env, model)
    local port = assert(math.tointeger(tonumber(env["OPENROUTER_BASE_URL"]!:match("%d+$"))))
    with(function(desk, computer)
      local listener = assert(Net.listen(Net.unix(computer.sockets .. "/openrouter.sock")))
      local serving = Poll.spawn(function()
        while true do
          local here, _ = listener:accept()
          if here == nil then return end
          local there = assert(Net.connect(Net.tcp("127.0.0.1", port)))
          for _, pair in ipairs({ { here, there }, { there, here } }) do
            Poll.spawn(function()
              local _, _ = Stream.copy(pair[1]!, pair[2]!)
              local _, _ = pair[2]!:shutdown("write")
            end)
          end
        end
      end)
      desk:line("home.md", "Agent openrouter maker/played")
      desk:text("+Agent", "maker/played answers here by the API of OpenRouter")
      say(desk, "+Agent", "one", "I heard one")
      desk:line("+Agent", "Model claude/haiku")
      desk:text("+Agent", "claude/haiku answers here by Claude Code")
      say(desk, "+Agent", "two", "I was told: all of it.")
      desk:line("+Agent", "Model maker/played")
      desk:wait("the second answer to Model", function(): true?
        return if times(desk, "+Agent", "maker/played answers here") == 2 then true else nil end
      end)
      say(desk, "+Agent", "three", "I heard three")
      -- The system prompt, two turns, and the new words.
      assert(model.messages == 6, tostring(model.messages))
      serving:cancel()
      assert(listener:close())
    end)
  end)
end

--- Without a way to the computer, the window says how to get one, and the words wait.
local function test_a_computer_that_comes_later()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    Desk.within(function(desk)
      desk:line("home.md", "Agent")
      desk:text("+Agent", "Which model?")
      assert(times(desk, "+Agent", "Claude Code of this computer") == 0, desk:picture())
      desk:line("home.md", "Claude sonnet low")
      desk:text("+Claude", "[Sign in](http://localhost:8100/sign-in)")
      desk:line("+Claude", "hello")
      desk:text("+Claude", "Your words wait for Claude Code")
      local computer: Computer = { home = assert(Fs.mkdtemp("computer-")), sockets = sockets, process = nil }
      computer:start()
      desk:follow("+Claude", "Try again")
      desk:text("+Claude", "You said hello.")
      assert(times(desk, "+Claude", "You said hello.") == 1, desk:picture())
      desk:line("home.md", "Agent")
      desk:text("+Agent2", "Claude Code of this computer")
      computer:stop()
    end, { env = { COSMIC_SOCKETS = sockets, COMPUTER = "http://localhost:8100" } })
  end)
end

--- Serves the stand-in for Claude Code at the socket `path`, as doc/guides/host.md of cosmic describes it: one run for each connection. It adds the
--- arguments that came to `told`.
local function claude_at(path: string, home: string, told: mut {string}): (Net.Listener, Poll.Task)
  local listener = assert(Net.listen(Net.unix(path)))
  local env = { HOME = home, XDG_CACHE_HOME = Desk.cache_of(home), COSMIC = assert(Proc.executable()), PATH = Env.get("PATH") or "" }
  return listener, Poll.spawn(function()
    while true do
      local conn, _ = listener:accept()
      if conn == nil then return end
      Poll.spawn(function()
        local lines = Stream.lines(conn, 1 << 30)
        local first, _ = lines:next()
        if not (first is string) then return end
        told[#told + 1] = first
        local words: mut {string} = { ROOT .. "/tests/computer/claude" }
        for _, word in ipairs(assert(Json.decode_array(first))) do
          words[#words + 1] = assert(Json.string_of(word))
        end
        local child <close> = assert(Child.start(words, { cwd = home, env = env, stdin = "stream", stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER }))
        local hearing = Poll.spawn(function()
          local _, _ = Stream.copy(assert(child.stdout_stream), conn)
        end)
        while true do
          local line, _ = lines:next()
          if not (line is string) then break end
          local sent, _ = assert(child.stdin_stream):write(line .. "\n")
          if sent == nil then break end
        end
        hearing:cancel()
        local _, _ = conn:close()
      end)
    end
  end)
end

--- Claude Code answers at a socket of its own, and this machine has no socket `computer`.
local function test_claude_code_at_its_own_socket()
  Poll.run(function()
    local home <const>, sockets <const> = assert(Fs.mkdtemp("computer-")), assert(Fs.mkdtemp("sockets-"))
    local told: mut {string} = {}
    local listener, serving = claude_at(sockets .. "/claude.sock", home, told)
    Desk.within(function(desk)
      desk:line("home.md", "Agent")
      desk:text("+Agent", "Claude Code of this computer")
      desk:line("home.md", "Claude opus high")
      desk:text("+Claude", "claude/opus answers here by Claude Code")
      say(desk, "+Claude", "who are you", "opus with high, told agent.md.")
      say(desk, "+Claude", "run echo $((6 * 7))", "It printed 42.")
      assert(#told == 1 and told[1]!:find('"--model=opus"', 1, true) ~= nil, table.concat(told, "\n"))
    end, { env = { COSMIC_SOCKETS = sockets, COMPUTER = "http://localhost:8100" } })
    serving:cancel()
    assert(listener:close())
  end)
end

--- The host of the page gives another socket, but no way to Claude Code.
local function test_a_host_without_claude_code()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local listener = assert(Net.listen(Net.unix(sockets .. "/build.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Claude")
      desk:text("+Claude", "The host of this page does not offer Claude Code")
    end, { env = { COSMIC_SOCKETS = sockets, COMPUTER = "http://localhost:8100" } })
    assert(listener:close())
  end)
end

--- The setting names the socket.
local function test_the_setting_with_the_path_of_the_socket()
  Poll.run(function()
    local home <const> = assert(Fs.mkdtemp("computer-"))
    local path <const> = assert(Fs.mkdtemp("elsewhere-")) .. "/mine"
    local listener, serving = claude_at(path, home, {})
    Desk.within(function(desk)
      desk:line("home.md", "Claude opus high")
      desk:text("+Claude", "claude/opus answers here by Claude Code")
      say(desk, "+Claude", "hello", "You said hello.")
    end, { files = { ["settings.tl"] = ('local Settings = require("lib.settings")\n\nlocal settings: Settings.File = { agent = { claude_socket = %q } }\nreturn settings\n'):format(path) } })
    serving:cancel()
    assert(listener:close())
  end)
end
