--- The conversations of the computer at /n/agent, in a page that loads again in the middle of an answer. Without a page, cosmic/agent/srv_test.tl has the rest.

local Channel = require("cosmic.channel")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Child = require("cosmic.child")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.srv")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Page = require("tests.page")
local type Runner = require("cosmic.agent.runner")
local Sessions = require("cosmic.agent.sessions")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" } }, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The program in the page. It begins a conversation, writes its id to the file `talk`, and prints each piece of the answer.
local ASKS <const> = [=[
local Fs = require("cosmic.fs")
local Poll = require("cosmic.poll")
local sys = require("cosmic.sys")

Poll.run(function()
  local ctl = assert(sys.open("/n/agent/clone", sys.O_RDWR))
  assert(sys.write(ctl, "model echo/one\n"))
  local id = assert(assert(sys.read(ctl, 100)):match("^(%w+)\n"))
  assert(sys.close(ctl))
  assert(Fs.write("talk", id))
  assert(Fs.write("/n/agent/" .. id .. "/cons", "tell me"))
  local cons <close> = assert(Fs.open_read("/n/agent/" .. id .. "/cons"))
  while true do
    local piece, why = cons:read(100)
    assert(why == nil, tostring(why))
    if not (piece is string) then break end
    print("got " .. piece)
    assert(Fs.stdout:sync())
  end
end)
]=]

local function test_a_page_that_loads_again_has_the_whole_answer()
  Page.run({}, function(it: Page)
    it:passkeys()
    local home <const> = assert(Fs.mkdtemp("agents-"))
    local goes_on: Channel.Queue<boolean> = Channel.new({ capacity = 1 })
    local said: Channel.Queue<boolean> = Channel.new({ capacity = 1 })
    local echo: Runner = { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      assert(turn:reply("before"))
      assert(goes_on:receive() == true)
      assert(turn:reply(" and after"))
      assert(said:send(true))
      return true
    end }
    local talks = assert(Files.open({ db = assert(Sessions.open(home .. "/sessions.db")), cwd = home, runners = { echo = echo } }))
    local service <close> = assert(Directory.listen(Net.unix(home .. "/agent.sock"), talks.at))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local started = Test.cosmic({ "machine", "--page", tostring(port), "--site", it.url:sub(1, -2), "--service", home .. "/agent.sock" }, {
      cwd = home, stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
      env = { HOME = home, PATH = Env.get("PATH") or "" },
    })
    local computer <close> = assert(Child.start(started.argv, started.options))
    local sign_in = Stream.lines(assert(computer.stdout_stream)):next()
    assert(sign_in is string)
    it.url = "http://localhost:" .. tostring(port) .. "/"
    assert(it.page:go(sign_in))
    it:click("button")
    it:is("the page after the sign-in", "location.pathname", "/")
    it:ready()
    it:put("asks.tl", ASKS)
    -- The service starts a moment after the page.
    it:line("home.md", "until ls /n/agent > /dev/null 2>&1; do sleep 0.1; done; cosmic asks.tl")
    it:text("+until", "got before")
    -- The machine ends with its page, and so does the program. The agent works on without them.
    assert(it.page:go(it.url .. "sign-in"))
    assert(goes_on:send(true))
    assert(said:receive() == true)
    it:go()
    it:line("home.md", "until grep 'and after' /n/agent/$(cat talk)/body 2> /dev/null; do sleep 0.1; done; cat /n/agent/$(cat talk)/body")
    it:text("+until", "> tell me")
    it:text("+until", "before and after")
    service:close()
    talks:close()
    assert(computer:stop())
  end, true)
end
