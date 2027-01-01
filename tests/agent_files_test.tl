--- The conversations of the machine at /mnt/agent (static/home/services/agent.tl), in a page that loads again in the middle of an answer. The agent is a
--- service at a socket of the computer. Without a page, cosmic/agent/files_test.tl has the rest.

local AgentService = require("cosmic.agent.service")
local Channel = require("cosmic.channel")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Child = require("cosmic.child")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Page = require("tests.page")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER", "COSMIC_TOOL", "XDG_CACHE_HOME" }, requires = { "env:COSMIC_BROWSER" } }

--- The program in the page. It begins a conversation, and prints each piece of the answer and then the transcript.
local ASKS <const> = [=[
local Fs = require("cosmic.fs")
local Poll = require("cosmic.poll")
local sys = require("cosmic.sys")

Poll.run(function()
  local ctl = assert(sys.open("/mnt/agent/new/ctl", sys.O_RDWR))
  assert(sys.write(ctl, "model echo\n"))
  local id = assert(assert(sys.read(ctl, 100)):match("^id (%w+)"))
  assert(sys.close(ctl))
  assert(Fs.write("/mnt/agent/" .. id .. "/cons", "tell me"))
  local cons <close> = assert(Fs.open_read("/mnt/agent/" .. id .. "/cons"))
  while true do
    local piece, why = cons:read(100)
    assert(why == nil, tostring(why))
    if not (piece is string) then break end
    print("got " .. piece)
    assert(Fs.stdout:sync())
  end
  -- Each text has its time before it.
  local body = assert(Fs.read("/mnt/agent/" .. id .. "/body")):gsub("%d+%-%d+%-%d+T[%d:]+Z\n\n", "")
  print("from here\n" .. body .. "to here")
end)
]=]

local function test_a_page_that_loads_again_has_the_whole_answer()
  Page.run({}, function(it: Page)
    it:passkeys()
    local home <const> = assert(Fs.mkdtemp("agents-"))
    local goes_on: Channel.Queue<boolean> = Channel.new({ capacity = 1 })
    local said: Channel.Queue<boolean> = Channel.new({ capacity = 1 })
    local talks = assert(AgentService.new({ answers = function(turn: AgentService.Turn): (true) | (nil, Failure)
      assert(turn:reply("before"))
      assert(goes_on:receive() == true)
      assert(turn:reply(" and after"))
      assert(said:send(true))
      return true
    end }, home .. "/kept.db"))
    local service <close> = assert(Directory.listen(Net.unix(home .. "/echo.sock"), talks.at))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local cosmic = assert(Fs.absolute("bin/cosmic"))
    local computer <close> = assert(Child.start({ cosmic, "machine", "--page", tostring(port), "--site", it.url:sub(1, -2), "--service", home .. "/echo.sock" }, {
      cwd = home, stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
      env = { HOME = home, XDG_CACHE_HOME = Env.get("XDG_CACHE_HOME") or ((Env.get("HOME") or "") .. "/.cache"), COSMIC = cosmic, COSMIC_TOOL = Env.get("COSMIC_TOOL") or "", PATH = Env.get("PATH") or "" },
    }))
    local sign_in = Stream.lines(assert(computer.stdout_stream)):next()
    assert(sign_in is string)
    it.url = "http://localhost:" .. tostring(port) .. "/"
    assert(it.page:go(sign_in))
    it:click("button")
    it:is("the page after the sign-in", "location.pathname", "/")
    it:ready()
    it:put("asks.tl", ASKS)
    -- The service starts a moment after the page.
    it:line("home.md", "until ls /mnt/agent > /dev/null 2>&1; do sleep 0.1; done; cosmic asks.tl")
    it:text("+until", "got before")
    -- The machine goes with its page, and the agent works on without it. The program goes on in the next page.
    assert(it.page:go(it.url .. "sign-in"))
    assert(goes_on:send(true))
    assert(said:receive() == true)
    it:go()
    it:text("+until", "got before\ngot  and after\nfrom here\n> tell me\n\nbefore and after\nto here")
    service:close()
    talks.close()
    assert(computer:stop())
  end, true)
end
